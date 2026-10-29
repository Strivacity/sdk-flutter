import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:strivacity_flutter_platform_interface/strivacity_flutter_platform_interface.dart';

void main() {
  String fakeJwt() {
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
    return '$header.$payload.fake';
  }

  group('OidcSession', () {
    test('fromOidcResponse stores expiresIn', () {
      final session = OidcSession.fromOidcResponse({
        'access_token': 'at',
        'refresh_token': 'rt',
        'id_token': fakeJwt(),
        'expires_in': 3600,
      });
      expect(session.expiresIn, 3600);
    });

    test('toJson/fromJson round-trips expiresIn', () {
      final original = OidcSession(
        accessToken: 'at',
        refreshToken: 'rt',
        expiration: DateTime.parse('2030-01-01T00:00:00.000Z'),
        idToken: fakeJwt(),
        expiresIn: 1800,
      );
      final restored = OidcSession.fromJson(original.toJson());
      expect(restored.expiresIn, 1800);
      expect(restored.accessToken, 'at');
      expect(restored.expiration, original.expiration);
    });

    test('fromJson tolerates legacy sessions without expiresIn', () {
      final restored = OidcSession.fromJson({
        'accessToken': 'at',
        'refreshToken': 'rt',
        'expiration': '2030-01-01T00:00:00.000Z',
        'idToken': fakeJwt(),
      });
      expect(restored.expiresIn, isNull);
    });

    test('toJson omits expiresIn when null', () {
      final session = OidcSession(
        accessToken: 'at',
        refreshToken: 'rt',
        expiration: DateTime.parse('2030-01-01T00:00:00.000Z'),
        idToken: fakeJwt(),
      );
      expect(session.toJson().containsKey('expiresIn'), isFalse);
    });

    group('isExpired', () {
      final expiration = DateTime.parse('2026-10-27T10:00:00.000Z');

      OidcSession session({
        String? accessToken = 'at',
        int? expiresIn = 3600,
      }) {
        return OidcSession(
          accessToken: accessToken,
          refreshToken: 'rt',
          expiration: expiration,
          idToken: fakeJwt(),
          expiresIn: expiresIn,
        );
      }

      test('no access token is expired', () {
        expect(
          session(accessToken: null).isExpired(
            60,
            now: expiration.subtract(const Duration(hours: 1)),
          ),
          isTrue,
        );
      });

      test('skew below half lifetime uses skew', () {
        final s = session(expiresIn: 3600);
        expect(
          s.isExpired(60, now: expiration.subtract(const Duration(seconds: 61))),
          isFalse,
        );
        expect(
          s.isExpired(60, now: expiration.subtract(const Duration(seconds: 60))),
          isTrue,
        );
      });

      test('skew above half lifetime caps at half lifetime', () {
        final s = session(expiresIn: 60);
        expect(
          s.isExpired(60, now: expiration.subtract(const Duration(seconds: 31))),
          isFalse,
        );
        expect(
          s.isExpired(60, now: expiration.subtract(const Duration(seconds: 30))),
          isTrue,
        );
      });

      test('missing expiresIn applies uncapped skew', () {
        final s = session(expiresIn: null);
        expect(
          s.isExpired(60, now: expiration.subtract(const Duration(seconds: 61))),
          isFalse,
        );
        expect(
          s.isExpired(60, now: expiration.subtract(const Duration(seconds: 60))),
          isTrue,
        );
      });

      test('raw skew zero is expired at exact expiration', () {
        final s = session(expiresIn: 3600);
        expect(
          s.isExpired(0, now: expiration.subtract(const Duration(seconds: 1))),
          isFalse,
        );
        expect(s.isExpired(0, now: expiration), isTrue);
      });
    });
  });
}
