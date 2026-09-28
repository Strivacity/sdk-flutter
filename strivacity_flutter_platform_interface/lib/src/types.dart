/// The name of a custom request header passed to the Strivacity SDK.
///
/// Headers with `x-sty-` prefix are available in Hooks.
typedef CustomHeaderFieldName = String;

/// A callback invoked before every HTTP request made by the SDK. Returns a map of
/// headers to include in the request.
///
/// Headers returned here are merged into the request using put-if-absent semantics:
/// any header already set by the SDK (e.g. `Authorization`, `Content-Type`,
/// `Accept-Language`) is preserved, and the provider's value for that key is dropped
/// (a debug log is emitted by the SDK noting the dropped header). The `User-Agent`
/// header is the one exception — the provider's value overwrites the SDK default.
///
/// The provider is invoked fresh on every request; it is never cached.
///
/// [uri] The full request URI.
/// [method] The HTTP method (e.g. `'GET'`, `'POST'`).
/// [requestBody] The request body prior to serialization, or `null` for bodyless requests.
typedef CustomRequestHeaderProvider = Map<CustomHeaderFieldName, String>
    Function(
  Uri uri,
  String method,
  dynamic requestBody,
);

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
  /// The effective header provider used by the SDK for every request.
  ///
  /// Invoked fresh before every HTTP request made by the SDK. Headers returned here are
  /// merged into the request using put-if-absent semantics: any header already set by the
  /// SDK (e.g. `Authorization`, `Content-Type`, `Accept-Language`) is preserved and the
  /// provider's value for that key is dropped (a debug log is emitted noting the dropped
  /// header). The `User-Agent` header is the one exception — the provider's value
  /// overwrites the SDK default.
  ///
  /// Unlike the deprecated [customRequestHeaders] map, header names returned by the
  /// provider are **not** restricted to the `x-sty-` prefix. Headers using the `x-sty-`
  /// prefix are forwarded to the Strivacity backend and are accessible inside server-side
  /// event Hooks.
  final CustomRequestHeaderProvider customRequestHeaderProvider;

  /// Creates a [NetworkConfiguration].
  ///
  /// Use [customRequestHeaderProvider] to supply a callback that produces per-request
  /// headers. This is the primary, recommended configuration surface.
  ///
  /// The [userAgent] and [customRequestHeaders] parameters are deprecated; they are
  /// wrapped into an internal provider for backward compatibility. They cannot be
  /// combined with [customRequestHeaderProvider] — doing so throws an [ArgumentError].
  NetworkConfiguration({
    CustomRequestHeaderProvider? customRequestHeaderProvider,
    @Deprecated('Use customRequestHeaderProvider instead') String? userAgent,
    @Deprecated('Use customRequestHeaderProvider instead')
    Map<CustomHeaderFieldName, String>? customRequestHeaders,
  }) : customRequestHeaderProvider = _resolveProvider(
          customRequestHeaderProvider,
          userAgent,
          customRequestHeaders,
        );

  static CustomRequestHeaderProvider _resolveProvider(
    CustomRequestHeaderProvider? provider,
    String? userAgent,
    Map<CustomHeaderFieldName, String>? customRequestHeaders,
  ) {
    final usesLegacy = userAgent != null || customRequestHeaders != null;
    if (provider != null && usesLegacy) {
      throw ArgumentError(
        'Cannot combine customRequestHeaderProvider with the deprecated '
        'userAgent/customRequestHeaders parameters. Use customRequestHeaderProvider only.',
      );
    }
    if (provider != null) {
      return provider;
    }
    if (usesLegacy) {
      return _fromLegacyArgs(userAgent, customRequestHeaders ?? const {});
    }
    // Default: no extra headers, the SDK's default User-Agent is applied by the HttpClient.
    return (uri, method, requestBody) => const {};
  }

  static CustomRequestHeaderProvider _fromLegacyArgs(
    String? userAgent,
    Map<CustomHeaderFieldName, String> customRequestHeaders,
  ) {
    if (userAgent != null && userAgent.trim().length < 3) {
      throw ArgumentError('User agent must be at least 3 characters.');
    }
    final validated = _validateCustomHeaders(customRequestHeaders);
    return (uri, method, requestBody) => {
          ...validated,
          if (userAgent != null) 'User-Agent': userAgent,
        };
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
