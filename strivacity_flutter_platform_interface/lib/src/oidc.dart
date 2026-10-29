import 'jwt.dart';

class IdTokenClaims {
  final Map<String, dynamic> data;

  final DateTime authenticationTime;
  final DateTime expirationTime;
  final DateTime issuedAt;
  final Uri issuer;
  final String nonce;
  final String subject;
  final List<String> audience;

  IdTokenClaims(this.data)
      : authenticationTime =
            DateTime.fromMillisecondsSinceEpoch(data['auth_time'] * 1000),
        expirationTime =
            DateTime.fromMillisecondsSinceEpoch(data['exp'] * 1000),
        issuedAt = DateTime.fromMillisecondsSinceEpoch(data['iat'] * 1000),
        issuer = Uri.parse(data['iss']),
        nonce = data['nonce'],
        subject = data['sub'],
        audience = List<String>.from(data['aud']);

  String getString(String key) {
    return data[key];
  }

  Map<String, dynamic> toJson() {
    return data;
  }
}

class OidcParams {
  final String? prompt;
  final String? loginHint;
  final List<String>? acrValues;
  final List<String>? scopes;
  final List<String> uiLocales;
  final List<String>? audiences;
  final List<String>? resources;

  const OidcParams({
    this.prompt,
    this.loginHint,
    this.acrValues,
    this.scopes,
    this.audiences,
    this.resources,
    this.uiLocales = const ['en-US'],
  });
}

class OidcState {
  String id;
  String codeVerifier;
  String nonce;
  String codeChallenge;

  OidcState(
      {required this.id,
      required this.codeVerifier,
      required this.nonce,
      required this.codeChallenge});

  static OidcState fromJSON(Map<String, String> data) {
    return OidcState(
        id: data['id'] as String,
        codeVerifier: data['codeVerifier'] as String,
        nonce: data['nonce'] as String,
        codeChallenge: data['codeChallenge'] as String);
  }
}

class OidcSession {
  final String? accessToken;
  final String? refreshToken;
  final DateTime expiration;
  final String idToken;
  /// OIDC `expires_in` lifetime in seconds, used to cap refresh skew at half the
  /// token lifetime. Absent on sessions stored before this field existed.
  final int? expiresIn;
  IdTokenClaims? idTokenClaims;

  OidcSession(
      {this.accessToken,
      this.refreshToken,
      required this.expiration,
      required this.idToken,
      this.expiresIn}) {
    idTokenClaims = IdTokenClaims(JWT.decode(idToken));
  }

  Map<String, dynamic> toJson() {
    return {
      'accessToken': accessToken,
      'refreshToken': refreshToken,
      'expiration': expiration.toIso8601String(),
      'idToken': idToken,
      if (expiresIn != null) 'expiresIn': expiresIn,
    };
  }

  static OidcSession fromJson(Map<String, dynamic> json) {
    return OidcSession(
      accessToken: json['accessToken'],
      refreshToken: json['refreshToken'],
      expiration: DateTime.parse(json['expiration']),
      idToken: json['idToken'],
      expiresIn: json['expiresIn'] as int?,
    );
  }

  static OidcSession fromOidcResponse(Map<String, dynamic> json) {
    final expiresIn = json['expires_in'] as int;
    return OidcSession(
      accessToken: json['access_token'],
      refreshToken: json['refresh_token'],
      expiration: DateTime.now().add(Duration(seconds: expiresIn)),
      idToken: json['id_token'],
      expiresIn: expiresIn,
    );
  }

  /// Whether the access token is expired (or within [skew] seconds of expiry).
  ///
  /// Caps [skew] at half of [expiresIn] when that lifetime is positive. A missing
  /// or non-positive [expiresIn] applies [skew] uncapped. Pass [now] to make the
  /// check deterministic in tests.
  bool isExpired(int skew, {DateTime? now}) {
    if (accessToken == null) {
      return true;
    }
    final current = now ?? DateTime.now();
    final lifetime = expiresIn;
    final int effectiveSkew;
    if (lifetime != null && lifetime > 0) {
      final halfLifetime = lifetime ~/ 2;
      effectiveSkew = skew < halfLifetime ? skew : halfLifetime;
    } else {
      effectiveSkew = skew;
    }
    return !expiration.isAfter(current.add(Duration(seconds: effectiveSkew)));
  }
}
