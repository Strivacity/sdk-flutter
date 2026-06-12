import 'package:plugin_platform_interface/plugin_platform_interface.dart';

import 'method_channel_passkey.dart';

abstract class PasskeyPlatform extends PlatformInterface {
  PasskeyPlatform() : super(token: _token);

  static final Object _token = Object();

  static PasskeyPlatform _instance = MethodChannelPasskey();

  static PasskeyPlatform get instance => _instance;

  static set instance(PasskeyPlatform instance) {
    PlatformInterface.verifyToken(instance, _token);
    _instance = instance;
  }

  Future<Map<String, dynamic>> authenticate(
    Map<String, dynamic> assertionOptions,
  ) {
    throw UnimplementedError('authenticate() has not been implemented.');
  }

  Future<Map<String, dynamic>> enroll(
    Map<String, dynamic> enrollOptions,
  ) {
    throw UnimplementedError('enroll() has not been implemented.');
  }

  Future<bool> isAvailable() {
    throw UnimplementedError('isAvailable() has not been implemented.');
  }
}
