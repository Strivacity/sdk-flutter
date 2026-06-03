import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'errors.dart';
import 'passkey_platform.dart';

class MethodChannelPasskey extends PasskeyPlatform {
  @visibleForTesting
  final methodChannel = const MethodChannel('strivacity_flutter/passkey');

  @override
  Future<Map<String, dynamic>> authenticate(
    Map<String, dynamic> assertionOptions,
  ) async {
    try {
      final result = await methodChannel.invokeMethod(
        'authenticate',
        assertionOptions,
      );
      return Map<String, dynamic>.from(result as Map);
    } on PlatformException catch (e) {
      throw PasskeyException(
        'Authentication failed: ${e.message}',
        code: e.code,
        details: e.details,
      );
    }
  }

  @override
  Future<Map<String, dynamic>> enroll(
    Map<String, dynamic> enrollOptions,
  ) async {
    try {
      final result = await methodChannel.invokeMethod('enroll', enrollOptions);
      return Map<String, dynamic>.from(result as Map);
    } on PlatformException catch (e) {
      throw PasskeyException(
        'Enrollment failed: ${e.message}',
        code: e.code,
        details: e.details,
      );
    }
  }

  @override
  Future<bool> isAvailable() async {
    try {
      final result = await methodChannel.invokeMethod<bool>('isAvailable');
      return result ?? false;
    } catch (e) {
      return false;
    }
  }
}
