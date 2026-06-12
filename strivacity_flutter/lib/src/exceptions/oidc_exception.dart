/// An exception thrown when an OIDC/OAuth2 error response is received.
///
/// Carries the structured OAuth2 error fields as defined in RFC 6749 §5.2.
class OidcException implements Exception {
  /// The OAuth2 `error` code (e.g. `"invalid_grant"`).
  final String error;

  /// The human-readable `error_description` from the OAuth2 response.
  final String errorDescription;

  const OidcException({
    required this.error,
    required this.errorDescription,
  });

  @override
  String toString() =>
      'OidcException — error: $error, description: "$errorDescription"';
}

