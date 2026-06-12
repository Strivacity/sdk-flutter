# strivacity_flutter_ios

The iOS implementation of the [`strivacity_flutter`](https://pub.dev/packages/strivacity_flutter) plugin.

This package provides the iOS-specific passkey (WebAuthn) support using the [AuthenticationServices](https://developer.apple.com/documentation/authenticationservices) framework (`ASAuthorization`). It handles passkey authentication and enrollment on iOS devices.

## Requirements

- iOS **15.0** or higher
- Flutter **3.0.0** or higher

## Usage

This package is the **endorsed** iOS implementation of `strivacity_flutter` and is included automatically — you do **not** need to add it as a direct dependency. Add `strivacity_flutter` to your project instead:

```sh
flutter pub add strivacity_flutter
```

For full setup instructions, see the [`strivacity_flutter` documentation](https://pub.dev/packages/strivacity_flutter).

## Contributing

Please see our [contributing guide](https://github.com/Strivacity/sdk-flutter/blob/main/strivacity_flutter/CONTRIBUTING.md).
