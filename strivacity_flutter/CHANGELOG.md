## Unreleased

### Features

- `StrivacitySDK` now accepts an optional `refreshSkew` (seconds, default `60`) so
  `isAuthenticated` refreshes an access token before its actual expiration (capped
  at half of the token lifetime)

## 1.5.0 (2026-09-22)

### Features

- `OidcParams` now supports `resources`, sending each value as a separate
  `resource` query parameter on the authorization request per
  [RFC 8707](https://datatracker.ietf.org/doc/html/rfc8707)

## 1.4.0 (2026-07-28)

### Features

- `NetworkConfiguration` now supports a `customRequestHeaderProvider` callback for
  per-request header customization, applied with put-if-absent semantics (SDK-set headers
  are preserved, except `User-Agent` which the provider may always override)
- added top-level `networkConfigurationWithSdkVersionCustomHeader` helper to attach an
  `x-sty-sdk-version` header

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
