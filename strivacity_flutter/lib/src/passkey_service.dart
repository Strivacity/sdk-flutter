import 'package:strivacity_flutter_platform_interface/strivacity_flutter_platform_interface.dart';

export 'package:strivacity_flutter_platform_interface/strivacity_flutter_platform_interface.dart'
    show PasskeyException;

/// Service for handling passkey (WebAuthn) operations.
///
/// This service provides methods for passkey authentication and enrollment
/// using platform-specific implementations (Android Credential Manager API
/// and iOS ASAuthorization API).
class PasskeyService {
  /// Authenticates a user using a passkey (WebAuthn assertion).
  ///
  /// Takes [assertionOptions] containing the WebAuthn PublicKeyCredentialRequestOptions
  /// from the server and returns the WebAuthn assertion response.
  ///
  /// Throws [PasskeyException] if the authentication fails or is cancelled.
  ///
  /// Example:
  /// ```dart
  /// final result = await passkeyService.authenticate({
  ///   'challenge': 'base64-challenge',
  ///   'rpId': 'example.com',
  ///   'allowCredentials': [...]
  /// });
  /// ```
  Future<Map<String, dynamic>> authenticate(
      Map<String, dynamic> assertionOptions) {
    return PasskeyPlatform.instance.authenticate(assertionOptions);
  }

  /// Registers a new passkey (WebAuthn attestation).
  ///
  /// Takes [enrollOptions] containing the WebAuthn PublicKeyCredentialCreationOptions
  /// from the server and returns the WebAuthn attestation response.
  ///
  /// Throws [PasskeyException] if the enrollment fails or is cancelled.
  ///
  /// Example:
  /// ```dart
  /// final result = await passkeyService.enroll({
  ///   'challenge': 'base64-challenge',
  ///   'rp': {'id': 'example.com', 'name': 'Example'},
  ///   'user': {...},
  ///   'pubKeyCredParams': [...]
  /// });
  /// ```
  Future<Map<String, dynamic>> enroll(Map<String, dynamic> enrollOptions) {
    return PasskeyPlatform.instance.enroll(enrollOptions);
  }

  /// Checks if passkey is available on the current device.
  ///
  /// Returns `true` if the device supports passkey operations, `false` otherwise.
  Future<bool> isAvailable() {
    return PasskeyPlatform.instance.isAvailable();
  }
}
