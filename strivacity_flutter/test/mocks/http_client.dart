import 'package:dio/dio.dart';
import 'package:strivacity_flutter/src/utils/http_client.dart';
import 'package:strivacity_flutter/strivacity_flutter.dart';

class MockHttpClient implements HttpClient {
  @override
  bool initialized = true;

  @override
  String language = '';

  @override
  Dio get dio => throw UnimplementedError();

  @override
  NetworkConfiguration get networkConfiguration => NetworkConfiguration();

  @override
  Future<HttpResponse> followUntil(
    String path,
    bool Function(HttpResponse p1) predicate,
  ) {
    throw UnimplementedError();
  }

  @override
  Future<HttpResponse> get(String path) {
    throw UnimplementedError();
  }

  @override
  Future<HttpResponse> post(
    String path, {
    Map<String, dynamic>? headers,
    dynamic data,
  }) {
    throw UnimplementedError();
  }

  @override
  Future<HttpResponse> sendTokenRequest(String path, {dynamic data}) {
    throw UnimplementedError();
  }

  @override
  Logging get logging => throw UnimplementedError();

  @override
  Future<void> initialize() async {}
}
