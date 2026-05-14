/// The name of a custom request header passed to the Strivacity SDK.
///
/// Every value must use the `x-sty-` prefix (lowercase), e.g.
/// `x-sty-app-id`. Headers without this prefix are rejected at construction
/// time with an [ArgumentError].
typedef CustomHeaderFieldName = String;

class TenantConfiguration {
  final Uri issuer;
  final String clientId;
  final Uri redirectUri;
  final Uri postLogoutUri;
  final List<String> scopes;

  TenantConfiguration({
    required dynamic issuer,
    required this.clientId,
    required dynamic redirectUri,
    required dynamic postLogoutUri,
    required this.scopes,
  })  : issuer = issuer is Uri ? issuer : Uri.parse(issuer),
        redirectUri = redirectUri is Uri ? redirectUri : Uri.parse(redirectUri),
        postLogoutUri =
            postLogoutUri is Uri ? postLogoutUri : Uri.parse(postLogoutUri);
}

class NetworkConfiguration {
  /// User-Agent string sent with every SDK request.
  /// Defaults to `strivacity-sdk-flutter`. Must be at least 3 characters after trimming.
  final String userAgent;

  /// Optional additional headers sent with every SDK request.
  /// Every key must start with the `x-sty-` prefix (lowercase).
  final Map<CustomHeaderFieldName, String> customRequestHeaders;

  NetworkConfiguration({
    this.userAgent = 'strivacity-sdk-flutter',
    Map<CustomHeaderFieldName, String> customRequestHeaders = const {},
  }) : customRequestHeaders = _validateCustomHeaders(customRequestHeaders) {
    if (userAgent.trim().length < 3) {
      throw ArgumentError('User agent must be at least 3 characters.');
    }
  }

  static Map<CustomHeaderFieldName, String> _validateCustomHeaders(
      Map<CustomHeaderFieldName, String> headers) {
    for (final key in headers.keys) {
      if (key != key.toLowerCase()) {
        throw ArgumentError(
            'Custom request header "$key" must be lowercase, e.g. `x-sty-my-header`.');
      }
      if (!key.startsWith('x-sty-')) {
        throw ArgumentError(
            'Custom header "$key" must start with the "x-sty-" prefix.');
      }
      if (key.trim() == 'x-sty-') {
        throw ArgumentError(
            'Cannot add "x-sty-" header as it is a reserved header prefix.');
      }
    }
    return Map.unmodifiable(headers);
  }
}

abstract class SDKStorage {
  Future<void> put(String key, String value);
  Future<String?> get(String key);
  Future<void> remove(String key);
  Future<void> clear();
}
