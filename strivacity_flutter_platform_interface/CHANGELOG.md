## Unreleased

### Features

- `OidcSession` now persists an optional `expiresIn` field (OIDC `expires_in`) used
  to cap refresh skew at half the token lifetime
- `OidcSession.isExpired(skew, {now})` computes skew-aware access-token expiry,
  capping at half the token lifetime when `expiresIn` is known

## 1.5.0 (2026-09-22)

### Features

- `OidcParams` now supports a `resources` field (RFC 8707 resource indicators)

## 1.4.0 (2026-07-28)

### Features

- `NetworkConfiguration` now supports a `customRequestHeaderProvider` callback
  (`CustomRequestHeaderProvider`) invoked fresh before every SDK HTTP request

### Deprecations

- `NetworkConfiguration`'s `userAgent` / `customRequestHeaders` named parameters are
  deprecated in favor of `customRequestHeaderProvider`

## 1.3.0 (2025-11-20)

### Features

- close widget added
- entry flow handling implemented

## 1.1.0 (2025-01-29)

### Features

- submit widget hints added

## 1.0.1 (2025-01-24)

### Fixes

- fix: add missing labelType for CheckboxWidget

## 1.0.0 (2025-01-22)

### Features

- strivacity_flutter_platform_interface package implemented
