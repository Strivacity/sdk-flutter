class OIDCError implements Exception {
  final String error;
  final String errorDescription;

  OIDCError(this.error, this.errorDescription);

  @override
  String toString() {
    return '$error - $errorDescription';
  }
}

class FallbackError implements Exception {
  final Uri? uri;

  FallbackError([this.uri]);
}

class PasskeyException implements Exception {
  final String message;
  final String? code;
  final dynamic details;

  PasskeyException(this.message, {this.code, this.details});

  @override
  String toString() => 'PasskeyException: $message (code: $code)';
}
