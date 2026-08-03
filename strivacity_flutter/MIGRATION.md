# Migration Guide

## `NetworkConfiguration`: `customRequestHeaderProvider` replaces `userAgent` / `customRequestHeaders`

Starting with `1.4.0`, `NetworkConfiguration` exposes a new primary configuration surface:
`customRequestHeaderProvider`, a callback invoked fresh before every HTTP request made by the SDK.

### What changed

- The `userAgent` and `customRequestHeaders` named constructor parameters on `NetworkConfiguration`
  are **deprecated** (but still work) in favor of `customRequestHeaderProvider`.
- `addSdkVersionCustomHeader()` (the extension method on `NetworkConfiguration`) is **deprecated**
  in favor of the top-level `networkConfigurationWithSdkVersionCustomHeader` helper function.
- Headers returned by `customRequestHeaderProvider` are merged into every request using
  **put-if-absent** semantics: a header already set by the SDK (e.g. `Authorization`,
  `Content-Type`, `Accept-Language`) is preserved, and the provider's value for that key is
  dropped, with a debug log emitted noting the dropped header. **`User-Agent` is the one
  exception** — the provider's value always overwrites the SDK default.
- The `x-sty-` prefix restriction that applied to `customRequestHeaders` is **lifted** for
  `customRequestHeaderProvider` — the provider may return arbitrary header names.
- **`customRequestHeaderProvider` cannot be combined** with the deprecated `userAgent` /
  `customRequestHeaders` parameters in the same `NetworkConfiguration` call — doing so throws an
  `ArgumentError`.

### Before

```dart
NetworkConfiguration(
  userAgent: 'MyApp/1.0.0 (Flutter)',
  customRequestHeaders: {
    'x-sty-app-id': 'my-app',
  },
).addSdkVersionCustomHeader();
```

### After

```dart
NetworkConfiguration(
  customRequestHeaderProvider: (uri, method, requestBody) => {
    ...networkConfigurationWithSdkVersionCustomHeader(uri, method, requestBody),
    'User-Agent': 'MyApp/1.0.0 (Flutter)',
    'x-sty-app-id': 'my-app',
  },
);
```

### Deprecated parameter validation rules (for reference)

If you haven't migrated yet, the deprecated `userAgent` / `customRequestHeaders` parameters still
enforce their original validation rules:

- **`userAgent`** must be at least 3 characters after trimming; an `ArgumentError` is thrown at
  construction time otherwise.
- **`customRequestHeaders`** keys must be prefixed with `x-sty-`, entirely lowercase, and not equal
  to the bare `"x-sty-"` prefix; violating any of these rules throws an `ArgumentError`. This
  restriction does **not** apply to `customRequestHeaderProvider`, which may return arbitrary
  header names.

### Know-how: `x-sty-` headers and Event Hooks

Headers using the `x-sty-` prefix are forwarded to the Strivacity backend and are accessible
inside server-side **event Hooks**, allowing server-side logic to act on values passed from the
mobile app (e.g. app version, feature flags). This applies regardless of whether the header was
set via the deprecated `customRequestHeaders` map or via `customRequestHeaderProvider`.

The callback is only invoked for network requests made by the SDK itself. Requests made outside
the SDK (e.g. by a browser during a webview-based flow) are not affected.

### No action required

If you're not ready to migrate, no changes are required — the deprecated `userAgent` /
`customRequestHeaders` parameters and `addSdkVersionCustomHeader()` continue to work exactly as
before. They will only be removed in a future major version.

