import 'dart:convert';
import 'dart:io';
import 'package:meta/meta.dart';
import 'package:strivacity_flutter_platform_interface/strivacity_flutter_platform_interface.dart';
import 'package:strivacity_flutter/src/sdk_version.dart';

import 'exceptions/oidc_exception.dart';
import 'login_handler.dart';
import 'utils/http_client.dart';
import 'logging.dart';

extension NetworkConfigurationExtension on NetworkConfiguration {
  /// Deprecated: returns a copy of this [NetworkConfiguration] with the
  /// `x-sty-sdk-version` header composed into its provider.
  @Deprecated('Use networkConfigurationWithSdkVersionCustomHeader instead')
  NetworkConfiguration addSdkVersionCustomHeader() {
    final currentProvider = customRequestHeaderProvider;
    return NetworkConfiguration(
      customRequestHeaderProvider: (uri, method, requestBody) => {
        ...currentProvider(uri, method, requestBody),
        'x-sty-sdk-version': packageVersion,
      },
    );
  }
}

/// A pre-built [CustomRequestHeaderProvider] that attaches the `x-sty-sdk-version`
/// header with the current SDK version. Useful for correlating server-side Hook events
/// with a specific SDK release.
///
/// This is a top-level helper (rather than a static member on [NetworkConfiguration],
/// unlike the Kotlin/iOS native SDKs) because [NetworkConfiguration] lives in
/// `strivacity_flutter_platform_interface`, which does not depend on this package's
/// [packageVersion] constant.
///
/// Compose with an existing configuration's provider if you need both:
/// ```dart
/// NetworkConfiguration(
///   customRequestHeaderProvider: (uri, method, body) => {
///     ...networkConfigurationWithSdkVersionCustomHeader(uri, method, body),
///     'x-sty-my-header': 'value',
///   },
/// )
/// ```
Map<CustomHeaderFieldName, String>
    networkConfigurationWithSdkVersionCustomHeader(
  Uri uri,
  String method,
  dynamic requestBody,
) =>
        {'x-sty-sdk-version': packageVersion};

class StrivacitySDK extends StrivacityFlutterPlatform {
  // ignore: constant_identifier_names
  static const String STORE_KEY = 'Strivacity';

  late final HttpClient _httpClient;
  final SDKStorage _storage;
  final Logging _logging;
  final NetworkConfiguration _networkConfiguration;
  bool _initialized = false;
  Future<bool>? _isAuthenticated;

  /// Configuration for the tenant.
  final TenantConfiguration tenantConfiguration;

  /// The amount of time (in seconds) before the access token's expiration that the
  /// SDK should attempt to refresh it. Defaults to 60.
  final int refreshSkew;

  /// Current OIDC session.
  OidcSession? session;

  /// Current OIDC state.
  OidcState? state;

  /// Returns the ID token claims.
  IdTokenClaims? get idTokenClaims {
    return session?.idTokenClaims;
  }

  /// Returns the stored access token without refreshing.
  ///
  /// Callers that need a fresh token should `await isAuthenticated` first.
  String? get accessToken {
    return session?.accessToken;
  }

  /// Checks if the access token is expired (raw expiry, without [refreshSkew]).
  bool get accessTokenExpired {
    return session?.isExpired(0) ?? true;
  }

  /// Returns the refresh token.
  String? get refreshToken {
    return session?.refreshToken;
  }

  /// Checks if the user is authenticated.
  ///
  /// Refreshes an expired (or about-to-expire, see [refreshSkew]) access token when
  /// a refresh token is available.
  Future<bool> get isAuthenticated async {
    if (_isAuthenticated != null) {
      return _isAuthenticated!;
    }

    while (!_initialized) {
      await Future.delayed(Duration(milliseconds: 10));
    }

    _isAuthenticated = Future<bool>(() async {
      try {
        if (refreshToken != null && _shouldRefreshAccessToken()) {
          await refresh();
        }
      } on OidcException {
        // Session already cleared in refresh(); surface as unauthenticated.
        _isAuthenticated = null;
        return false;
      } catch (e) {
        // Non-OIDC errors (network, etc.) are silently ignored.
      }

      bool isAuthenticated = !accessTokenExpired;
      _isAuthenticated = null;
      return isAuthenticated;
    });

    return _isAuthenticated!;
  }

  bool _shouldRefreshAccessToken() {
    _logging.debug("Checking if session needs refreshing with skew: $refreshSkew");
    return session?.isExpired(refreshSkew) ?? true;
  }

  /// Initializes the SDK with the given tenant configuration and storage.
  ///
  /// [refreshSkew] is the amount of time (in seconds) before the access token's
  /// expiration that the SDK should attempt to refresh it. Defaults to 60.
  StrivacitySDK({
    required this.tenantConfiguration,
    required SDKStorage storage,
    this.session,
    Logging? logging,
    NetworkConfiguration? networkConfiguration,
    int refreshSkew = 60,
    @visibleForTesting HttpClient? httpClient,
  })  : _storage = storage,
        _networkConfiguration = networkConfiguration ?? NetworkConfiguration(),
        _logging = logging ?? const DefaultLogging(),
        refreshSkew = _normalizeRefreshSkew(
          refreshSkew,
          logging ?? const DefaultLogging(),
        ) {
    _httpClient = httpClient ??
        HttpClient(
          logging: _logging,
          networkConfiguration: _networkConfiguration,
        );
    _logging.debug("Loading session from storage");
    _storage.get(STORE_KEY).then((data) {
      if (data != null && session == null) {
        _logging.debug("Session loaded successfully from storage");
        session = OidcSession.fromJson(jsonDecode(data));
      }
      _logging.info("Session initialized");
      _initialized = true;
    });
  }

  static int _normalizeRefreshSkew(int value, Logging logging) {
    if (value < 0) {
      logging.warn('refreshSkew was negative ($value); using 0');
      return 0;
    }
    return value;
  }

  /// Initiates the login process with optional OIDC parameters.
  @override
  LoginHandler login([OidcParams? params]) {
    if (params?.prompt != 'create') {
      _logging.info("Login initiated");
    }
    params ??= OidcParams(scopes: tenantConfiguration.scopes);

    return LoginHandler(
      sdk: this,
      params: params,
      httpClient: _httpClient,
      logging: _logging,
    );
  }

  /// Initiates the registration process with optional OIDC parameters.
  @override
  LoginHandler register([OidcParams? params]) {
    _logging.info("Registration initiated");
    params ??= OidcParams(prompt: 'create');

    return login(params);
  }

  /// Logs out the user and clears the session.
  @override
  Future<void> logout() async {
    _logging.debug("Logout initiated");

    final sessionToLogout = session;
    session = null;
    await _storage.remove(STORE_KEY);
    _logging.debug("Profile removed from storage");

    if (sessionToLogout?.idToken == null) {
      return;
    }

    try {
      final logoutRequestUrl =
          Uri.parse('${tenantConfiguration.issuer}/oauth2/sessions/logout')
              .replace(
        queryParameters: {
          'id_token_hint': sessionToLogout!.idToken,
          'post_logout_redirect_uri':
              tenantConfiguration.postLogoutUri.toString(),
        },
      ).toString();

      String? lastLocationHeader;

      await _httpClient.followUntil(logoutRequestUrl, (resp) {
        // follow until location header is unset or is custom protocol or logout redirect url
        lastLocationHeader = resp.headers[HttpHeaders.locationHeader]?.first;
        if (lastLocationHeader == null) {
          return true;
        }
        if (!lastLocationHeader!.startsWith("http") &&
            !lastLocationHeader!.startsWith("https")) {
          return true;
        }
        return lastLocationHeader!.startsWith(
          tenantConfiguration.postLogoutUri.toString(),
        );
      });
      if (tenantConfiguration.postLogoutUri.toString().toLowerCase() !=
          lastLocationHeader) {
        _logging.warn(
          "Logout redirect does not match expected logout URL. "
          "This is likely a misconfiguration of `TenantConfiguration.postLogoutURI`",
        );
      }
    } catch (e) {
      // ignored
    } finally {
      _logging.info("User was logged out");
    }
  }

  /// Refreshes the access token using the refresh token.
  @override
  Future<void> refresh() async {
    _logging.info("Refreshing user session");
    if (session?.refreshToken == null) {
      return;
    }

    final response = await _httpClient.sendTokenRequest(
      '${tenantConfiguration.issuer}/oauth2/token',
      data: {
        'grant_type': 'refresh_token',
        'client_id': tenantConfiguration.clientId,
        'refresh_token': session!.refreshToken,
      },
    );

    if (response.responseCode == 400) {
      final data = response.body is Map ? response.body as Map : {};
      final error = (data['error'] as String?) ?? 'unknown_error';
      final errorDescription = (data['error_description'] as String?) ?? '';

      session = null;
      await _storage.remove(STORE_KEY);

      _logging.error(
        'Token refresh failed — error: $error, description: "$errorDescription", session cleared',
      );
      throw OidcException(error: error, errorDescription: errorDescription);
    }

    session = OidcSession.fromOidcResponse(response.body);

    await _storage.put(STORE_KEY, jsonEncode(session!.toJson()));
    _logging.debug("Session saved to storage successfully");
  }

  /// Revokes the current session tokens.
  @override
  Future<void> revoke() async {
    if (session == null) {
      return;
    }

    try {
      if (session!.refreshToken != null && session!.refreshToken!.isNotEmpty) {
        await _httpClient.sendTokenRequest(
          '${tenantConfiguration.issuer}/oauth2/revoke',
          data: {
            'client_id': tenantConfiguration.clientId,
            'token_type_hint': 'refresh_token',
            'token': session!.refreshToken,
          },
        );
      } else if (session!.accessToken != null &&
          session!.accessToken!.isNotEmpty) {
        await _httpClient.sendTokenRequest(
          '${tenantConfiguration.issuer}/oauth2/revoke',
          data: {
            'client_id': tenantConfiguration.clientId,
            'token_type_hint': 'access_token',
            'token': session!.accessToken,
          },
        );
      }
    } catch (e) {
      // ignored
    } finally {
      session = null;
      await _storage.remove(STORE_KEY);
      _logging.debug("Profile removed from storage");
    }
  }

  /// Handles the entry process.
  @override
  Future<Map<String, String>> entry([
    Map<String, String> params = const {},
  ]) async {
    final entryUri = Uri.parse(
      '${tenantConfiguration.issuer}/provider/flow/entry',
    );

    final queryParams = <String, String>{
      'client_id': tenantConfiguration.clientId,
      'redirect_uri': tenantConfiguration.redirectUri.toString(),
      ...params,
    };

    final finalUri = entryUri.replace(queryParameters: queryParams);

    try {
      final response = await _httpClient.followUntil(finalUri.toString(), (
        HttpResponse httpResponse,
      ) {
        if (!httpResponse.headers.containsKey('location')) {
          return true;
        }

        final redirectUri = Uri.parse(httpResponse.headers['location']!.first);
        return tenantConfiguration.redirectUri.host == redirectUri.host ||
            (tenantConfiguration.issuer.host == redirectUri.host &&
                redirectUri.path == '/oauth2/error');
      });

      if (response.responseCode == 400) {
        String message = 'Entry request failed with status 400';

        final data = jsonDecode(response.body);

        if (data is Map<String, dynamic>) {
          if (data['error'] != null) {
            message = '${data['error']}: ${data['error_description'] ?? ''}';
          } else if (data['errorKey'] != null) {
            message = data['errorKey'];
          }
        }

        throw OIDCError('Entry Error', message);
      }

      if (response.headers['location'] == null) {
        throw OIDCError('OIDC Error', response.body);
      }

      final redirectUri = Uri.parse(response.headers['location']!.first);

      if (!redirectUri.toString().startsWith(
            tenantConfiguration.redirectUri.toString(),
          )) {
        throw OIDCError('OIDC Error', 'Invalid redirect URI');
      }

      final sessionId = redirectUri.queryParameters['session_id'];

      if (sessionId == null || sessionId.isEmpty) {
        throw OIDCError('OIDC Error', 'Session ID not found in entry response');
      }

      return Map<String, String>.from(redirectUri.queryParameters);
    } catch (e) {
      if (e is OIDCError) {
        rethrow;
      }

      throw OIDCError('Entry Error', e.toString());
    }
  }

  /// Exchanges the authorization code for tokens.
  @override
  Future<void> tokenExchange([Map<String, String> params = const {}]) async {
    if (state == null) {
      _logging.error('Invalid or missing state');
      throw OIDCError('OIDC Error', 'Invalid or missing state');
    }
    if (params['error'] != null) {
      _logging.error(
        'OIDC Error: ${params['error']} ${params['error_description']}',
      );
      throw OIDCError(params['error']!, params['error_description']!);
    }
    if (params['code'] == null) {
      _logging.error('Invalid state');
      throw OIDCError('OIDC Error', 'Invalid state');
    }
    if (params['state'] != state?.id) {
      _logging.error('Invalid or missing codd');
      throw OIDCError('OIDC Error', 'Invalid or missing code');
    }

    final response = await _httpClient.sendTokenRequest(
      '${tenantConfiguration.issuer}/oauth2/token',
      data: {
        'grant_type': 'authorization_code',
        'client_id': tenantConfiguration.clientId,
        'redirect_uri': tenantConfiguration.redirectUri.toString(),
        'code_verifier': state!.codeVerifier,
        'code': params['code'],
      },
    );

    final sessionProposal = OidcSession.fromOidcResponse(response.body);

    if (sessionProposal.idTokenClaims != null) {
      if (sessionProposal.idTokenClaims!.nonce != state!.nonce) {
        _logging.error('Invalid nonce');
        throw OIDCError('OIDC Error', 'Invalid nonce');
      }
      if (sessionProposal.idTokenClaims!.issuer.scheme !=
              tenantConfiguration.issuer.scheme ||
          sessionProposal.idTokenClaims!.issuer.host !=
              tenantConfiguration.issuer.host) {
        _logging.error('Invalid issuer');
        throw OIDCError('OIDC Error', 'Invalid issuer');
      }
      if (sessionProposal.idTokenClaims!.audience.first !=
          tenantConfiguration.clientId) {
        _logging.error('Invalid audience');
        throw OIDCError('OIDC Error', 'Invalid audience');
      }
    }

    await _storage.put(STORE_KEY, jsonEncode(sessionProposal.toJson()));
    _logging.debug("Session saved to storage successfully");

    session = sessionProposal;
    _logging.info("User logged in successfully");
    state = null;
  }
}
