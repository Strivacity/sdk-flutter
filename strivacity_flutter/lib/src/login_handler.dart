import 'dart:convert';
import 'dart:ui' as ui;

import 'package:dio/dio.dart';
import 'package:strivacity_flutter/src/logging.dart';
import 'package:meta/meta.dart';
import 'package:strivacity_flutter_platform_interface/strivacity_flutter_platform_interface.dart';

import 'sdk.dart';
import 'utils/crypto.dart';
import 'utils/http_client.dart';

/// Screen's value
typedef _Screen = String;

typedef JSON = Map<String, dynamic>;

extension type JsonResponse(JSON _) implements JSON {
  bool get hasMessage => this['messages']?.isNotEmpty ?? false;
  bool get hasScreen => containsKey('screen');
  bool get isScreenMessageUpdate => !hasScreen && hasMessage;

  String? get screen => this['screen'] as String?;

  Iterable<String> get formIds => [
        ...this['forms']?.map<String>((form) => JsonForm(form).id) ?? [],
      ];
}

extension type JsonForm(JSON _) implements JSON {
  String get id => this['id'] as String;
}

/// Handles the login process for the Strivacity SDK.
class LoginHandler {
  final HttpClient _httpClient;
  final StrivacitySDK _sdk;
  final OidcParams _params;
  final Logging _logging;

  String get language => _httpClient.language;
  set language(String value) => _httpClient.language = value;

  /// internal session ID state
  String? _sessionId;

  /// internal last screen state
  _Screen? _lastScreen;

  LoginHandler({
    required StrivacitySDK sdk,
    required OidcParams params,
    required HttpClient httpClient,
    required Logging logging,
  })  : _logging = logging,
        _sdk = sdk,
        _params = params,
        _httpClient = httpClient {
    language = ui.PlatformDispatcher.instance.locale.toLanguageTag();
  }

  /// Starts a new session and returns the session data.
  ///
  /// Throws an [OIDCError] if there is an issue starting the session.
  Future<Map<String, dynamic>> startSession(
    String? sessionId,
    String? language,
  ) async {
    if (language != null) {
      this.language = language;
    }

    // If a session ID is provided, use it to continue the session.
    if (sessionId != null) {
      _sessionId = sessionId;
      return submitForm();
    }

    _sdk.state = _generateState();
    var uri = generateAuthorizationUri();
    final scopes = {
      ..._sdk.tenantConfiguration.scopes,
      ..._params.scopes ?? const [],
    };
    uri = uri.replace(
      queryParameters: {
        ...uri.queryParameters,
        'state': _sdk.state!.id,
        'code_challenge': _sdk.state!.codeChallenge,
        if (scopes.contains('openid')) 'nonce': _sdk.state!.nonce,
      },
    );

    final response = await _httpClient.followUntil(uri.toString(), (
      HttpResponse httpResponse,
    ) {
      if (!httpResponse.headers.containsKey('location')) {
        return true;
      }

      final redirectUri = Uri.parse(httpResponse.headers['location']!.first);
      return _sdk.tenantConfiguration.redirectUri.host == redirectUri.host ||
          (_sdk.tenantConfiguration.issuer.host == redirectUri.host &&
              redirectUri.path == 'oauth2/error');
    });

    if (response.headers['location'] == null) {
      throw OIDCError('OIDC Error', response.body);
    }

    final redirectUri = Uri.parse(response.headers['location']!.first);

    if (redirectUri.queryParameters['error'] != null) {
      throw OIDCError(
        redirectUri.queryParameters['error']!,
        redirectUri.queryParameters['error_description']!,
      );
    }

    if (redirectUri.queryParameters['code'] != null) {
      if (!redirectUri.toString().startsWith(
            _sdk.tenantConfiguration.redirectUri.toString(),
          )) {
        throw OIDCError('OIDC Error', 'Invalid redirect URI');
      }

      await _sdk.tokenExchange(redirectUri.queryParameters);
    }

    if (redirectUri.queryParameters['session_id'] == null) {
      throw OIDCError('Failed to start a session', '"session_id" is missing');
    }

    if (redirectUri.queryParameters['language'] != null) {
      this.language = redirectUri.queryParameters['language']!;
    }

    _sessionId = redirectUri.queryParameters['session_id'];

    return submitForm();
  }

  /// Finalizes the session using the provided [finalizeUrl].
  ///
  /// Throws an [OIDCError] if there is an issue finalizing the session.
  Future<void> finalizeSession(String finalizeUrl) async {
    final response = await _httpClient.followUntil(finalizeUrl, (
      HttpResponse httpResponse,
    ) {
      if (!httpResponse.headers.containsKey('location')) {
        return true;
      }

      final redirectUri = Uri.parse(httpResponse.headers['location']!.first);
      return _sdk.tenantConfiguration.redirectUri.host == redirectUri.host ||
          (_sdk.tenantConfiguration.issuer.host == redirectUri.host &&
              redirectUri.path == 'oauth2/error');
    });

    if (response.headers['location'] == null) {
      _logging.error('Finalize session failed: No location header in response');
      throw OIDCError('OIDC Error', response.body);
    }

    final redirectUri = Uri.parse(response.headers['location']!.first);

    if (!redirectUri.toString().startsWith(
          _sdk.tenantConfiguration.redirectUri.toString(),
        )) {
      _logging.error('Finalize session failed: Invalid redirect URI');
      throw OIDCError('OIDC Error', 'Invalid redirect URI');
    }

    await _sdk.tokenExchange(redirectUri.queryParameters);
  }

  /// Submits a form with the optional [formId] and [data].
  ///
  /// Returns the response body as a [Map<String, dynamic>].
  ///
  /// Throws a [FallbackError] if there is an issue with the form submission.
  Future<Map<String, dynamic>> submitForm([
    String? formId,
    Map<String, dynamic>? data,
  ]) async {
    formId = formId != null ? 'form/$formId' : 'init';
    _logging.debug("Submitting form $formId");
    var body = JsonResponse({});

    try {
      final response = await _httpClient.post(
        '${_sdk.tenantConfiguration.issuer}/flow/api/v1/$formId',
        headers: {'Authorization': 'Bearer $_sessionId'},
        data: jsonEncode(data ?? {}),
      );

      body = JsonResponse(response.body);
      _lastScreen = body.screen;
      if (body['finalizeUrl'] != null) {
        try {
          await finalizeSession(body['finalizeUrl']);
        } catch (e) {
          rethrow;
        }
      } else if (body['hostedUrl'] != null &&
          body['forms'] == null &&
          body['messages'] == null) {
        _logging.warn('Triggering cloud initiated fallback');
        throw FallbackError(Uri.parse(body['hostedUrl']));
      }
    } on DioException catch (e) {
      if (e.response?.statusCode == 400 && e.response?.data != null) {
        body = JsonResponse(e.response!.data);
      } else if (e.response?.statusCode == 403 ||
          e.response?.data['hostedUrl'] != null) {
        _logging.warn(
          'Triggering cloud initiated fallback due to error: ${e.message}',
        );
        throw FallbackError(
          e.response?.data['hostedUrl'] != null
              ? Uri.parse(e.response!.data['hostedUrl'])
              : null,
        );
      } else {
        rethrow;
      }
    }

    if (body.isScreenMessageUpdate) {
      _logging.info(
        'Updating screen: `$_lastScreen` with forms: ${body.formIds}. Has messages',
      );
    } else if (body.hasScreen) {
      _logging.info(
        'Displaying screen: `${body.screen}` with forms: ${body.formIds}',
      );
    }

    return body;
  }

  /// Generates the authorization URI based on the provided [params].
  @visibleForTesting
  Uri generateAuthorizationUri() {
    final uri = Uri.parse('${_sdk.tenantConfiguration.issuer}/oauth2/auth');

    return uri.replace(
      queryParameters: {
        'client_id': _sdk.tenantConfiguration.clientId,
        'redirect_uri': _sdk.tenantConfiguration.redirectUri.toString(),
        'response_type': 'code',
        'response_mode': 'query',
        'scope': {
          ..._sdk.tenantConfiguration.scopes,
          ..._params.scopes ?? const [],
        }.join(' '),
        'code_challenge_method': 'S256',
        'ui_locales': _params.uiLocales.isNotEmpty
            ? _params.uiLocales.join(' ')
            : 'en-US',
        if (_params.prompt?.trim() case final prompt? when prompt.isNotEmpty)
          'prompt': prompt,
        if (_params.acrValues?.nonBlanks case final acrValues?
            when acrValues.isNotEmpty)
          'acr_values': acrValues.join(' '),
        if (_params.loginHint?.trim() case final loginHint?
            when loginHint.isNotEmpty)
          'login_hint': loginHint,
        if (_params.audiences?.nonBlanks case final audiences?
            when audiences.isNotEmpty)
          'audience': audiences.join(' '),
        if (_params.resources?.nonBlanks case final resources?
            when resources.isNotEmpty)
          'resource': resources,
      },
    );
  }

  /// Generates a new OIDC state.
  OidcState _generateState() {
    final codeVerifier = Crypto.generateRandomString(32);
    final codeChallenge = Crypto.generateCodeChallenge(codeVerifier);

    return OidcState(
      id: Crypto.generateRandomString(16),
      nonce: Crypto.generateRandomString(16),
      codeVerifier: codeVerifier,
      codeChallenge: codeChallenge,
    );
  }
}

extension on Iterable<String> {
  Iterable<String> get nonBlanks =>
      where((element) => element.trim().isNotEmpty);
}
