## Unreleased

## 2.0.1 (2026-12-02)

### Fixes

- Ensure that missing `sdk_version.dart` is part of the published artifact

## 2.0.0 (2026-12-01)

### Features

- Add support for Passkeys and WebAuthn
- Improve language handling (IN-278)
- Add OIDC exception handling and improve token refresh error handling
- `StrivacitySDK` now accepts an optional `refreshSkew` (seconds, default `60`) so
  `isAuthenticated` refreshes an access token before its actual expiration (capped
  at half of the token lifetime)
- `OidcParams` now supports `resources`, sending each value as a separate
  `resource` query parameter on the authorization request per
  [RFC 8707](https://datatracker.ietf.org/doc/html/rfc8707)
- `NetworkConfiguration` now supports a `customRequestHeaderProvider` callback for
  per-request header customization, applied with put-if-absent semantics (SDK-set headers
  are preserved, except `User-Agent` which the provider may always override)
- Add the top-level `networkConfigurationWithSdkVersionCustomHeader` helper to attach an
  `x-sty-sdk-version` header

### Fixes

- Read the logout redirect URL from the `Location` header and warn if it does not match the expected URL
- Correct the order of logout operations
- Correct handling of the `openid` scope
- Build login parameters correctly from deep links in the example app

### Chores

- Update GitHub Actions workflows and prevent merging fixup commits
- Disable unsupported platforms
- Replace `flutter_custom_tabs` with `flutter_web_auth_2` in the example app
- Raise the example app's minimum SDK version to `3.47.0`

### Deprecations

- `NetworkConfiguration`'s `userAgent` / `customRequestHeaders` named parameters are
  deprecated in favor of `customRequestHeaderProvider`
- `NetworkConfigurationExtension.addSdkVersionCustomHeader()` is deprecated in favor of
  `networkConfigurationWithSdkVersionCustomHeader`

## 1.3.0 (2025-11-20)

### Features

- close widget added
- entry flow handling implemented

## 1.2.0 (2025-02-25)

### Features

- add clear button and calendar icon to date widget

## 1.1.1 (2025-01-29)

### Chores

- minor fallback screen tweaks

## 1.1.0 (2025-01-29)

### Features

- submit widget hints added
- option added to continue the current session

### Chores

- access token expiration handling fixed
- fallback handling updated in the example app
- use debugPrint to print debug information

### Fixes

- handle missing widget or form correctly

## 1.0.4 (2025-01-24)

### Fixes

- example app link fixed

## 1.0.3 (2025-01-24)

### Fixes

- add missing labelType for CheckboxWidget

## 1.0.2 (2025-01-23)

### Fixes

- check issuer domain during fallback redirection
- revoke request options fixed

## 1.0.1 (2025-01-23)

### Fixes

- README links fixed

## 1.0.0 (2025-01-22)

### Features

- feat: strivacity_flutter package implemented
