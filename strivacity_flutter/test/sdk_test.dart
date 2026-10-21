// ignore_for_file: deprecated_member_use, deprecated_member_use_from_same_package
import 'dart:convert';

import 'package:cookie_jar/cookie_jar.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:strivacity_flutter/src/sdk_version.dart';
import 'package:strivacity_flutter/src/utils/http_client.dart';
import 'package:strivacity_flutter/strivacity_flutter.dart';

import 'mocks/http_client.dart';
import 'mocks/sdk_storage.dart';
import 'mocks/test_logging.dart';

void main() {
  late MockSDKStorage mockStorage;
  late TenantConfiguration tenantConfiguration;

  String fakeJwt([Map<String, dynamic> extra = const {}]) {
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final claims = <String, dynamic>{
      'sub': 'test-user',
      'iss': 'https://example.com',
      'aud': ['client_id'],
      'nonce': 'test-nonce',
      'iat': now,
      'exp': now + 3600,
      'auth_time': now,
      ...extra,
    };
    final header = base64Url.encode(utf8.encode('{"alg":"none","typ":"JWT"}'));
    final payload = base64Url.encode(utf8.encode(jsonEncode(claims)));
    return '$header.$payload.fake';
  }

  OidcSession fakeSession({
    String? accessToken = 'test-access-token',
    String? refreshToken = 'test-refresh-token',
    DateTime? expiration,
    int? expiresIn = 3600,
  }) {
    return OidcSession(
      accessToken: accessToken,
      refreshToken: refreshToken,
      expiration: expiration ?? DateTime.now().add(const Duration(hours: 1)),
      idToken: fakeJwt(),
      expiresIn: expiresIn,
    );
  }

  setUp(() {
    mockStorage = MockSDKStorage();
    tenantConfiguration = TenantConfiguration(
      issuer: 'https://example.com',
      clientId: 'client_id',
      redirectUri: 'https://example.com/redirect',
      postLogoutUri: 'https://example.com/logout',
      scopes: ['openid', 'profile', 'email'],
    );
  });

  group('SDK initialization', () {
    test('initializes correctly without networkConfiguration', () async {
      final sdk = StrivacitySDK(
        tenantConfiguration: tenantConfiguration,
        storage: mockStorage,
      );
      expectLater(await sdk.isAuthenticated, false);
      expect(sdk.tenantConfiguration.issuer, Uri.parse('https://example.com'));
      expect(sdk.tenantConfiguration.clientId, 'client_id');
      expect(
        sdk.tenantConfiguration.redirectUri,
        Uri.parse('https://example.com/redirect'),
      );
      expect(
        sdk.tenantConfiguration.postLogoutUri,
        Uri.parse('https://example.com/logout'),
      );
    });

    test('initializes correctly with networkConfiguration', () async {
      final sdk = StrivacitySDK(
        tenantConfiguration: tenantConfiguration,
        networkConfiguration: NetworkConfiguration(
          customRequestHeaderProvider: (uri, method, body) => {
            'User-Agent': 'TestApp/1.0',
            'x-sty-app-id': 'test-app',
          },
        ),
        storage: mockStorage,
      );
      expectLater(await sdk.isAuthenticated, false);
    });
  });

  group('NetworkConfiguration', () {
    test('default customRequestHeaderProvider returns no headers', () {
      final config = NetworkConfiguration();
      expect(
          config.customRequestHeaderProvider(
              Uri.parse('https://example.com'), 'GET', null),
          isEmpty);
    });

    test('accepts custom userAgent (deprecated) with at least 3 characters',
        () {
      final config = NetworkConfiguration(userAgent: 'MyApp/2.0 (Flutter)');
      expect(
        config.customRequestHeaderProvider(
            Uri.parse('https://example.com'), 'GET', null)['User-Agent'],
        'MyApp/2.0 (Flutter)',
      );
    });

    test('rejects userAgent shorter than 3 characters', () {
      expect(() => NetworkConfiguration(userAgent: 'ab'), throwsArgumentError);
    });

    test('rejects userAgent shorter than 3 characters after trimming', () {
      expect(
        () => NetworkConfiguration(userAgent: '  ab  '),
        throwsArgumentError,
      );
    });

    test('rejects empty userAgent string', () {
      expect(() => NetworkConfiguration(userAgent: '  '), throwsArgumentError);
    });

    test('accepts valid x-sty- prefixed lowercase headers (deprecated map)',
        () {
      final config = NetworkConfiguration(
        customRequestHeaders: {
          'x-sty-app-id': 'my-app',
          'x-sty-version': '1.0',
        },
      );
      final headers = config.customRequestHeaderProvider(
          Uri.parse('https://example.com'), 'GET', null);
      expect(headers['x-sty-app-id'], 'my-app');
      expect(headers['x-sty-version'], '1.0');
    });

    test('rejects header with uppercase characters', () {
      expect(
        () => NetworkConfiguration(
          customRequestHeaders: {'X-Sty-App-Id': 'my-app'},
        ),
        throwsArgumentError,
      );
    });

    test('rejects header without x-sty- prefix', () {
      expect(
        () => NetworkConfiguration(
          customRequestHeaders: {'Authorization': 'Bearer token'},
        ),
        throwsArgumentError,
      );
    });

    test('rejects bare x-sty- reserved prefix as key', () {
      expect(
        () => NetworkConfiguration(customRequestHeaders: {'x-sty-': 'value'}),
        throwsArgumentError,
      );
    });

    test(
        'throws when both customRequestHeaderProvider and userAgent are supplied',
        () {
      expect(
        () => NetworkConfiguration(
          customRequestHeaderProvider: (uri, method, body) => const {},
          userAgent: 'my-agent',
        ),
        throwsArgumentError,
      );
    });

    test(
        'throws when both customRequestHeaderProvider and customRequestHeaders are supplied',
        () {
      expect(
        () => NetworkConfiguration(
          customRequestHeaderProvider: (uri, method, body) => const {},
          customRequestHeaders: {'x-sty-foo': 'bar'},
        ),
        throwsArgumentError,
      );
    });
  });

  group('HttpClient header injection', () {
    Future<
        ({
          HttpClient client,
          List<Map<String, dynamic>> captured,
          CapturingLogging logging,
        })> buildCapturing(NetworkConfiguration config) async {
      final logging = CapturingLogging();
      final client = HttpClient(
        logging: logging,
        networkConfiguration: config,
        cookieJar: DefaultCookieJar(),
      );
      await client.initialize();
      final captured = <Map<String, dynamic>>[];
      client.dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            captured.add(Map<String, dynamic>.from(options.headers));
            handler.resolve(
              Response(requestOptions: options, statusCode: 200, data: '{}'),
            );
          },
        ),
      );
      return (client: client, captured: captured, logging: logging);
    }

    test(
        'default networkConfiguration sends default User-Agent, no extra headers',
        () async {
      final (:client, :captured, :logging) =
          await buildCapturing(NetworkConfiguration());
      await client.get('https://example.com');

      expect(captured.first['User-Agent'], 'strivacity-sdk-flutter');
      expect(
        captured.first.keys.where((k) => k.toLowerCase().startsWith('x-sty-')),
        isEmpty,
      );
    });

    test('NetworkConfiguration() (no provider) still sends default User-Agent',
        () async {
      final (:client, :captured, :logging) = await buildCapturing(
        NetworkConfiguration(customRequestHeaderProvider: null),
      );
      await client.get('https://example.com');

      expect(captured.first['User-Agent'], 'strivacity-sdk-flutter');
      expect(
        captured.first.keys.where((k) => k.toLowerCase().startsWith('x-sty-')),
        isEmpty,
      );
    });

    test('provider returning empty map still sends default User-Agent',
        () async {
      final (:client, :captured, :logging) = await buildCapturing(
        NetworkConfiguration(
            customRequestHeaderProvider: (uri, method, body) => const {}),
      );
      await client.get('https://example.com');

      expect(captured.first['User-Agent'], 'strivacity-sdk-flutter');
    });

    test('custom userAgent (deprecated) appears exactly in User-Agent header',
        () async {
      final (:client, :captured, :logging) = await buildCapturing(
        NetworkConfiguration(userAgent: 'my-custom-agent'),
      );
      await client.get('https://example.com');

      expect(captured.first['User-Agent'], 'my-custom-agent');
    });

    test('provider-supplied User-Agent overwrites the default', () async {
      final (:client, :captured, :logging) = await buildCapturing(
        NetworkConfiguration(
          customRequestHeaderProvider: (uri, method, body) => {
            'User-Agent': 'from-provider',
          },
        ),
      );
      await client.get('https://example.com');

      expect(captured.first['User-Agent'], 'from-provider');
    });

    test('two custom x-sty- headers (deprecated map) both appear in request',
        () async {
      final (:client, :captured, :logging) = await buildCapturing(
        NetworkConfiguration(
          customRequestHeaders: {'x-sty-foo': 'bar', 'x-sty-baz': 'qux'},
        ),
      );
      await client.get('https://example.com');

      final headers = captured.first;
      expect(headers['x-sty-foo'], 'bar');
      expect(headers['x-sty-baz'], 'qux');
    });

    test('reserved-prefix custom headers appear on both GET and POST requests',
        () async {
      final (:client, :captured, :logging) = await buildCapturing(
        NetworkConfiguration(
          customRequestHeaderProvider: (uri, method, body) => {
            'x-sty-foo': 'bar',
            'x-sty-baz': 'qux',
          },
        ),
      );
      await client.get('https://example.com');
      await client.post('https://example.com');

      for (final headers in captured) {
        expect(headers['x-sty-foo'], 'bar');
        expect(headers['x-sty-baz'], 'qux');
      }
    });

    test('provider can send both prefixed and non-prefixed header names',
        () async {
      final (:client, :captured, :logging) = await buildCapturing(
        NetworkConfiguration(
          customRequestHeaderProvider: (uri, method, body) => {
            'x-sty-foo': 'bar',
            'plain-header': 'value',
          },
        ),
      );
      await client.get('https://example.com');

      final headers = captured.first;
      expect(headers['x-sty-foo'], 'bar');
      expect(headers['plain-header'], 'value');
    });

    test('header values are sent verbatim including special characters',
        () async {
      const value = 'a value with spaces, symbols !@# and emoji 🎉';
      final (:client, :captured, :logging) = await buildCapturing(
        NetworkConfiguration(
          customRequestHeaderProvider: (uri, method, body) =>
              {'x-sty-special': value},
        ),
      );
      await client.get('https://example.com');

      expect(captured.first['x-sty-special'], value);
    });

    test(
        'provider cannot overwrite SDK-reserved Accept-Language header if already provided',
        () async {
      final (:client, :captured, :logging) = await buildCapturing(
        NetworkConfiguration(
          customRequestHeaderProvider: (uri, method, body) => {
            'Accept-Language': 'fr-FR',
          },
        ),
      );
      // set language
      final sdk = StrivacitySDK(
          tenantConfiguration: tenantConfiguration, storage: mockStorage);
      final loginHandler = LoginHandler(
          sdk: sdk, params: OidcParams(), httpClient: client, logging: logging);
      loginHandler.language = "en-US";
      await client.get('https://example.com');

      expect(captured.first['Accept-Language'], 'en-US');
      expect(
        logging.debugMessages.any((m) => m.contains('Accept-Language')),
        isTrue,
      );
    });

    test('provider cannot overwrite SDK-reserved Content-Type header',
        () async {
      final (:client, :captured, :logging) = await buildCapturing(
        NetworkConfiguration(
          customRequestHeaderProvider: (uri, method, body) => {
            'Content-Type': 'text/plain',
          },
        ),
      );
      await client.post('https://example.com');

      expect(captured.first['Content-Type'], 'application/json');
      expect(
        logging.debugMessages.any((m) => m.contains('Content-Type')),
        isTrue,
      );
    });

    test('Accept-Language is missing without explicit override', () async {
      // NOTE: platform default language is set via LoginHandler ctor
      // client in itself should skip Accept Language if not explicitly set by LoginHandler
      final (:client, :captured, :logging) =
          await buildCapturing(NetworkConfiguration());
      await client.get('https://example.com');

      expect(captured.first['Accept-Language'], isNull);
    });

    test('provider is invoked fresh on every request', () async {
      var counter = 0;
      final (:client, :captured, :logging) = await buildCapturing(
        NetworkConfiguration(
          customRequestHeaderProvider: (uri, method, body) => {
            'x-sty-counter': '${counter++}',
          },
        ),
      );
      await client.get('https://example.com');
      await client.get('https://example.com');

      expect(captured[0]['x-sty-counter'], '0');
      expect(captured[1]['x-sty-counter'], '1');
    });

    test(
        'networkConfigurationWithSdkVersionCustomHeader is present on the wire and composes with other headers',
        () async {
      final (:client, :captured, :logging) = await buildCapturing(
        NetworkConfiguration(
          customRequestHeaderProvider: (uri, method, body) => {
            ...networkConfigurationWithSdkVersionCustomHeader(
                uri, method, body),
            'x-sty-my-header': 'value',
          },
        ),
      );
      await client.get('https://example.com');

      expect(captured.first['x-sty-sdk-version'], packageVersion);
      expect(captured.first['x-sty-my-header'], 'value');
    });
  });

  group('isAuthenticated', () {
    test('returns true when session has a valid access token', () async {
      final sdk = StrivacitySDK(
        tenantConfiguration: tenantConfiguration,
        storage: mockStorage,
        session: fakeSession(),
      );
      expect(await sdk.isAuthenticated, true);
    });

    test('returns false when access token is expired', () async {
      final sdk = StrivacitySDK(
        tenantConfiguration: tenantConfiguration,
        storage: mockStorage,
        session: fakeSession(
          refreshToken: null,
          expiration: DateTime.now().subtract(const Duration(hours: 1)),
        ),
      );
      expect(await sdk.isAuthenticated, false);
    });

    test('does not refresh when well before expiry', () async {
      final client = _CountingTokenHttpClient(HttpResponse({
        'access_token': 'new',
        'refresh_token': 'new-rt',
        'id_token': fakeJwt(),
        'expires_in': 3600,
      }, 200, const {}));
      final sdk = StrivacitySDK(
        tenantConfiguration: tenantConfiguration,
        storage: mockStorage,
        session: fakeSession(
          expiration: DateTime.now().add(const Duration(hours: 1)),
        ),
        httpClient: client,
      );
      expect(await sdk.isAuthenticated, true);
      expect(client.callCount, 0);
    });

    test('refreshes when inside skew window', () async {
      final client = _CountingTokenHttpClient(HttpResponse({
        'access_token': 'new-access-token',
        'refresh_token': 'new-refresh-token',
        'id_token': fakeJwt(),
        'expires_in': 3600,
      }, 200, const {}));
      final sdk = StrivacitySDK(
        tenantConfiguration: tenantConfiguration,
        storage: mockStorage,
        session: fakeSession(
          expiration: DateTime.now().add(const Duration(seconds: 30)),
        ),
        httpClient: client,
      );
      expect(await sdk.isAuthenticated, true);
      expect(client.callCount, 1);
      expect(sdk.accessToken, 'new-access-token');
    });

    test('negative refreshSkew is normalized to zero', () async {
      final logging = CapturingLogging();
      final client = _CountingTokenHttpClient(HttpResponse({
        'access_token': 'new',
        'refresh_token': 'new-rt',
        'id_token': fakeJwt(),
        'expires_in': 3600,
      }, 200, const {}));
      final sdk = StrivacitySDK(
        tenantConfiguration: tenantConfiguration,
        storage: mockStorage,
        session: fakeSession(
          expiration: DateTime.now().add(const Duration(seconds: 30)),
        ),
        refreshSkew: -10,
        logging: logging,
        httpClient: client,
      );
      expect(sdk.refreshSkew, 0);
      expect(
        logging.warnMessages.any((m) => m.contains('refreshSkew was negative')),
        isTrue,
      );
      expect(await sdk.isAuthenticated, true);
      expect(client.callCount, 0);
    });

    test('refresh failure inside window keeps still-valid token authenticated',
        () async {
      final client = _CountingTokenHttpClient(HttpResponse(null, 500, const {}));
      final sdk = StrivacitySDK(
        tenantConfiguration: tenantConfiguration,
        storage: mockStorage,
        session: fakeSession(
          expiration: DateTime.now().add(const Duration(seconds: 30)),
        ),
        httpClient: client,
      );
      expect(await sdk.isAuthenticated, true);
      expect(client.callCount, 1);
      expect(sdk.session, isNotNull);
    });

    test('no refresh token inside window stays authenticated', () async {
      final sdk = StrivacitySDK(
        tenantConfiguration: tenantConfiguration,
        storage: mockStorage,
        session: fakeSession(
          refreshToken: null,
          expiration: DateTime.now().add(const Duration(seconds: 30)),
        ),
      );
      expect(await sdk.isAuthenticated, true);
      expect(sdk.session, isNotNull);
    });

    test('accessTokenExpired ignores refreshSkew', () {
      final sdk = StrivacitySDK(
        tenantConfiguration: tenantConfiguration,
        storage: mockStorage,
        session: fakeSession(
          expiration: DateTime.now().add(const Duration(seconds: 30)),
        ),
        refreshSkew: 60,
      );
      expect(sdk.accessTokenExpired, false);
    });
  });

  group('addSdkVersionCustomHeader (deprecated)', () {
    test('adds x-sty-sdk-version header', () {
      final config = NetworkConfiguration().addSdkVersionCustomHeader();
      final headers = config.customRequestHeaderProvider(
          Uri.parse('https://example.com'), 'GET', null);
      expect(headers['x-sty-sdk-version'], packageVersion);
    });

    test('retains already-defined custom headers', () {
      final config = NetworkConfiguration(
        customRequestHeaders: {'x-sty-existing': 'v1'},
      ).addSdkVersionCustomHeader();
      final headers = config.customRequestHeaderProvider(
          Uri.parse('https://example.com'), 'GET', null);
      expect(headers['x-sty-existing'], 'v1');
      expect(headers['x-sty-sdk-version'], packageVersion);
    });
  });

  group('networkConfigurationWithSdkVersionCustomHeader', () {
    test('attaches x-sty-sdk-version header', () {
      final headers = networkConfigurationWithSdkVersionCustomHeader(
        Uri.parse('https://example.com'),
        'GET',
        null,
      );
      expect(headers['x-sty-sdk-version'], packageVersion);
    });

    test('composes with an existing provider without overwriting other headers',
        () {
      final config = NetworkConfiguration(
        customRequestHeaderProvider: (uri, method, body) => {
          ...networkConfigurationWithSdkVersionCustomHeader(uri, method, body),
          'x-sty-my-header': 'value',
        },
      );
      final headers = config.customRequestHeaderProvider(
          Uri.parse('https://example.com'), 'GET', null);
      expect(headers['x-sty-sdk-version'], packageVersion);
      expect(headers['x-sty-my-header'], 'value');
    });
  });

  group('refresh', () {
    StrivacitySDK buildSdk({
      required MockSDKStorage storage,
      required HttpClient httpClient,
      OidcSession? session,
    }) {
      return StrivacitySDK(
        tenantConfiguration: tenantConfiguration,
        storage: storage,
        session: session,
        logging: TestLogging(),
        httpClient: httpClient,
      );
    }

    OidcSession expiredSession() => fakeSession(
          expiration: DateTime.now().subtract(const Duration(hours: 1)),
        );

    test('throws OidcException on 400 with parsed error fields', () async {
      final client = _TokenHttpClient(HttpResponse(
        {
          'error': 'invalid_grant',
          'error_description': 'Refresh token has been revoked'
        },
        400,
        {},
      ));
      final sdk = buildSdk(
        storage: mockStorage,
        httpClient: client,
        session: expiredSession(),
      );

      expect(
        () => sdk.refresh(),
        throwsA(
          isA<OidcException>()
              .having((e) => e.error, 'error', 'invalid_grant')
              .having((e) => e.errorDescription, 'errorDescription',
                  'Refresh token has been revoked'),
        ),
      );
    });

    test('clears session and storage on 400', () async {
      var removeCalled = false;
      final trackingStorage =
          _TrackingStorage(onRemove: () => removeCalled = true);
      final client = _TokenHttpClient(HttpResponse(
        {'error': 'invalid_grant', 'error_description': 'Token revoked'},
        400,
        {},
      ));
      final sdk = buildSdk(
        storage: trackingStorage,
        httpClient: client,
        session: expiredSession(),
      );

      try {
        await sdk.refresh();
      } on OidcException {
        // expected
      }

      expect(sdk.session, isNull);
      expect(removeCalled, isTrue);
    });

    test('isAuthenticated returns false and does not rethrow on 400', () async {
      final client = _TokenHttpClient(HttpResponse(
        {'error': 'invalid_grant', 'error_description': 'Token revoked'},
        400,
        {},
      ));
      final sdk = buildSdk(
        storage: mockStorage,
        httpClient: client,
        session: expiredSession(),
      );

      expect(await sdk.isAuthenticated, false);
    });

    test('does not clear session on 200 success', () async {
      final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
      final claims = <String, dynamic>{
        'sub': 'test-user',
        'iss': 'https://example.com',
        'aud': ['client_id'],
        'nonce': 'test-nonce',
        'iat': now,
        'exp': now + 3600,
        'auth_time': now,
      };
      final header =
          base64Url.encode(utf8.encode('{"alg":"none","typ":"JWT"}'));
      final payload = base64Url.encode(utf8.encode(jsonEncode(claims)));
      final idToken = '$header.$payload.fake';

      final tokenBody = {
        'access_token': 'new-access-token',
        'refresh_token': 'new-refresh-token',
        'id_token': idToken,
        'expires_in': 3600,
      };

      final client = _TokenHttpClient(HttpResponse(tokenBody, 200, const {}));
      final sdk = buildSdk(
        storage: mockStorage,
        httpClient: client,
        session: expiredSession(),
      );

      await sdk.refresh();

      expect(sdk.session, isNotNull);
      expect(sdk.accessToken, 'new-access-token');
    });
  });

  group('logout', () {
    test(
        'invokes end_session_endpoint with id_token_hint when openid scope is set',
        () async {
      final client = _FollowRecordingHttpClient();
      final session = fakeSession();
      final sdk = StrivacitySDK(
        tenantConfiguration: tenantConfiguration,
        storage: mockStorage,
        session: session,
        logging: TestLogging(),
        httpClient: client,
      );

      expect(tenantConfiguration.scopes, contains('openid'));

      await sdk.logout();

      expect(client.requestedUrls, hasLength(1));
      final uri = Uri.parse(client.requestedUrls.single);
      expect(uri.origin, 'https://example.com');
      expect(uri.path, '/oauth2/sessions/logout');
      expect(uri.queryParameters['id_token_hint'], session.idToken);
      expect(uri.queryParameters['post_logout_redirect_uri'],
          'https://example.com/logout');
      expect(sdk.session, isNull);
    });
  });
}

/// HttpClient stub that records URLs passed to [followUntil].
class _FollowRecordingHttpClient extends MockHttpClient {
  final List<String> requestedUrls = [];

  @override
  Future<HttpResponse> followUntil(
    String path,
    bool Function(HttpResponse p1) predicate,
  ) async {
    requestedUrls.add(path);
    return HttpResponse(null, 302, {
      'location': ['https://example.com/logout'],
    });
  }
}

/// HttpClient stub that returns a fixed response from [sendTokenRequest].
class _TokenHttpClient extends MockHttpClient {
  final HttpResponse _response;

  _TokenHttpClient(this._response);

  @override
  Future<HttpResponse> sendTokenRequest(String path, {dynamic data}) async =>
      _response;
}

/// Like [_TokenHttpClient] but counts how many token requests were made.
class _CountingTokenHttpClient extends _TokenHttpClient {
  int callCount = 0;

  _CountingTokenHttpClient(super.response);

  @override
  Future<HttpResponse> sendTokenRequest(String path, {dynamic data}) async {
    callCount++;
    return super.sendTokenRequest(path, data: data);
  }
}

/// MockSDKStorage that fires [onRemove] when [remove] is called.
class _TrackingStorage extends MockSDKStorage {
  final void Function() onRemove;

  _TrackingStorage({required this.onRemove});

  @override
  Future<void> remove(String key) {
    onRemove();
    return super.remove(key);
  }
}
