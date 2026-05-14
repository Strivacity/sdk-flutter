import 'package:strivacity_flutter/src/logging.dart';

/// NOOP logger for tests
class TestLogging implements Logging {
  @override
  void debug(String body, [Object? exception, StackTrace? stackTrace]) {}

  @override
  void error(String body, [Object? exception, StackTrace? stackTrace]) {}

  @override
  void info(String body, [Object? exception, StackTrace? stackTrace]) {}

  @override
  void warn(String body, [Object? exception, StackTrace? stackTrace]) {}
}

/// Logger that captures warn messages for assertion in tests
class CapturingLogging implements Logging {
  final List<String> warnMessages = [];

  @override
  void debug(String body, [Object? exception, StackTrace? stackTrace]) {}

  @override
  void error(String body, [Object? exception, StackTrace? stackTrace]) {}

  @override
  void info(String body, [Object? exception, StackTrace? stackTrace]) {}

  @override
  void warn(String body, [Object? exception, StackTrace? stackTrace]) =>
      warnMessages.add(body);
}
