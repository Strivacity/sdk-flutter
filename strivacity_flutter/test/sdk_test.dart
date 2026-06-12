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
  }) {
    return OidcSession(
      accessToken: accessToken,
      refreshToken: refreshToken,
      expiration: expiration ?? DateTime.now().add(const Duration(hours: 1)),
      idToken: fakeJwt(),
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
          userAgent: 'TestApp/1.0',
          customRequestHeaders: {'x-sty-app-id': 'test-app'},
        ),
        storage: mockStorage,
      );
      expectLater(await sdk.isAuthenticated, false);
    });
  });

  group('NetworkConfiguration', () {
    test('uses default userAgent when not specified', () {
      final config = NetworkConfiguration();
      expect(config.userAgent, 'strivacity-sdk-flutter');
    });

    test('accepts custom userAgent with at least 3 characters', () {
      final config = NetworkConfiguration(userAgent: 'MyApp/2.0 (Flutter)');
      expect(config.userAgent, 'MyApp/2.0 (Flutter)');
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

    test('accepts empty customRequestHeaders', () {
      final config = NetworkConfiguration();
      expect(config.customRequestHeaders, isEmpty);
    });

    test('accepts valid x-sty- prefixed lowercase headers', () {
      final config = NetworkConfiguration(
        customRequestHeaders: {
          'x-sty-app-id': 'my-app',
          'x-sty-version': '1.0',
        },
      );
      expect(config.customRequestHeaders['x-sty-app-id'], 'my-app');
      expect(config.customRequestHeaders['x-sty-version'], '1.0');
    });

    test('rejects header with uppercase characters', () {
      expect(
        () => NetworkConfiguration(customRequestHeaders: {'X-Sty-App-Id': 'my-app'},
        ),
        throwsArgumentError,
      );
    });

    test('rejects header without x-sty- prefix', () {
      expect(
        () => NetworkConfiguration(customRequestHeaders: {'Authorization': 'Bearer token'},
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

    test('customRequestHeaders map is unmodifiable', () {
      final config = NetworkConfiguration(
        customRequestHeaders: {'x-sty-foo': 'bar'},
      );
      expect(() => config.customRequestHeaders['x-sty-new'] = 'value', throwsUnsupportedError,
      );
    });
  });

  group('HttpClient header injection', () {
    Future<({HttpClient client, List<Map<String, dynamic>> captured})> buildCapturing(NetworkConfiguration config) async {
      final client = HttpClient(
        logging: TestLogging(),
        networkConfiguration: config,
        cookieJar: DefaultCookieJar(),
      );
      await client.initialize();
      final captured = <Map<String, dynamic>>[];
      client.dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            captured.add(Map<String, dynamic>.from(options.headers));
            handler.resolve(Response(requestOptions: options, statusCode: 200, data: '{}'),
            );
          },
        ),
      );
      return (client: client, captured: captured);
    }

    test('default networkConfiguration sends default User-Agent', () async {
      final (:client, :captured) = await buildCapturing(NetworkConfiguration());
      await client.get('https://example.com');

      expect(captured.first['User-Agent'], 'strivacity-sdk-flutter');
    });

    test('custom userAgent appears exactly in User-Agent header', () async {
      final (:client, :captured) = await buildCapturing(
        NetworkConfiguration(userAgent: 'my-custom-agent'),
      );
      await client.get('https://example.com');

      expect(captured.first['User-Agent'], 'my-custom-agent');
    });

    test('two custom x-sty- headers both appear in request', () async {
      final (:client, :captured) = await buildCapturing(
        NetworkConfiguration(customRequestHeaders: {'x-sty-foo': 'bar', 'x-sty-baz': 'qux'},
        ),
      );
      await client.get('https://example.com');

      final headers = captured.first;
      expect(headers['x-sty-foo'], 'bar');
      expect(headers['x-sty-baz'], 'qux');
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
  });

  group('addSdkVersionCustomHeader', () {
    test('adds x-sty-sdk-version header', () {
      final config = NetworkConfiguration().addSdkVersionCustomHeader();
      expect(config.customRequestHeaders['x-sty-sdk-version'], packageVersion);
    });

    test('retains already-defined custom headers', () {
      final config = NetworkConfiguration(
        customRequestHeaders: {'x-sty-existing': 'v1'},
      ).addSdkVersionCustomHeader();
      expect(config.customRequestHeaders['x-sty-existing'], 'v1');
      expect(config.customRequestHeaders['x-sty-sdk-version'], packageVersion);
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
        {'error': 'invalid_grant', 'error_description': 'Refresh token has been revoked'},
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
              .having((e) => e.errorDescription, 'errorDescription', 'Refresh token has been revoked'),
        ),
      );
    });

    test('clears session and storage on 400', () async {
      var removeCalled = false;
      final trackingStorage = _TrackingStorage(onRemove: () => removeCalled = true);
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
      final header = base64Url.encode(utf8.encode('{"alg":"none","typ":"JWT"}'));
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
}

/// HttpClient stub that returns a fixed response from [sendTokenRequest].
class _TokenHttpClient extends MockHttpClient {
  final HttpResponse _response;

  _TokenHttpClient(this._response);

  @override
  Future<HttpResponse> sendTokenRequest(String path, {dynamic data}) async => _response;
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
