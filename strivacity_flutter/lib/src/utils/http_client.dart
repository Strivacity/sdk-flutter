import 'dart:io';

import 'package:meta/meta.dart';
import 'package:path_provider/path_provider.dart';
import 'package:dio/dio.dart';
import 'package:dio_cookie_manager/dio_cookie_manager.dart';
import 'package:cookie_jar/cookie_jar.dart';

import '../logging.dart';
import 'package:strivacity_flutter_platform_interface/strivacity_flutter_platform_interface.dart'
    show NetworkConfiguration;

class HttpClient {
  HttpClient({
    required this.logging,
    required this.networkConfiguration,
    CookieJar? cookieJar,
  }) : _providedCookieJar = cookieJar;

  final Logging logging;
  final NetworkConfiguration networkConfiguration;

  final CookieJar? _providedCookieJar;
  final Dio dio = Dio();
  late final CookieJar _cookieJar;
  bool initialized = false;
  String language = '';

  Future<void> _init() async {
    if (initialized) return;

    _cookieJar = _providedCookieJar ??
        PersistCookieJar(
          ignoreExpires: false,
          storage: FileStorage((await getApplicationCacheDirectory()).path),
        );
    dio.options.headers = {'Content-Type': 'application/json'};
    dio.interceptors.add(CookieManager(_cookieJar));
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          // User-Agent defaults to the SDK value; it is the one header a provider is
          // explicitly allowed to overwrite (see the `isUserAgent` exception below).
          options.headers['User-Agent'] = 'strivacity-sdk-flutter';

          if (language.isNotEmpty) {
            options.headers['Accept-Language'] = language;
          }

          final extraHeaders = networkConfiguration.customRequestHeaderProvider(
            options.uri,
            options.method,
            options.data,
          );
          extraHeaders.forEach((key, value) {
            final isUserAgent = key.toLowerCase() == 'user-agent';
            final alreadySet = options.headers.keys.any(
              (existing) => existing.toLowerCase() == key.toLowerCase(),
            );
            if (!isUserAgent && alreadySet) {
              logging.debug(
                'Dropped custom header as it conflicts with SDK set header: $key',
              );
              return;
            }
            options.headers[key] = value;
          });

          logging.debug('HTTP ${options.method}: ${options.uri.path}');
          return handler.next(options);
        },
        onResponse: (response, handler) async {
          const redirects = {
            HttpStatus.movedPermanently,
            HttpStatus.found,
            HttpStatus.seeOther,
            HttpStatus.temporaryRedirect,
            HttpStatus.permanentRedirect,
          };
          final locationHeader = response.headers.value(
            HttpHeaders.locationHeader,
          );
          final shouldLogRedirect =
              locationHeader != null && redirects.contains(response.statusCode);
          if (shouldLogRedirect) {
            final locationUri = Uri.parse(locationHeader);
            logging.debug(
              'HTTP ${response.requestOptions.uri.path} [${response.statusCode}]: redirecting to ${locationUri.scheme}://${locationUri.authority}${locationUri.path}',
            );
          } else {
            logging.debug(
              'HTTP ${response.requestOptions.uri.path} [${response.statusCode}]',
            );
          }

          final eventId = response.headers["X-Event-ID"]?.join(" ");
          if (eventId != null) {
            logging.debug('X-Event-ID: $eventId');
          }
          return handler.next(response);
        },
        onError: (DioException e, handler) async {
          logging.debug(
            'HTTP ${e.response?.requestOptions.uri.path} [${e.response?.statusCode}]: ${e.message} ${e.error}',
          );
          return handler.next(e);
        },
      ),
    );
    initialized = true;
  }

  /// Runs [_init] eagerly. Exposed for testing so that test interceptors can be
  /// added to [dio] after the SDK interceptors are already in place.
  @visibleForTesting
  Future<void> initialize() => _init();

  /// Sends a GET request to the specified [path].
  ///
  /// Returns an [HttpResponse] containing the response data, status code, and headers.
  Future<HttpResponse> get(String path) async {
    await _init();

    final options = RequestOptions(
      path: path,
      method: 'GET',
      validateStatus: (status) => true,
    );
    final response = await dio.fetch(options);

    return HttpResponse(
      response.data,
      response.statusCode,
      response.headers.map,
    );
  }

  /// Sends a POST request to the specified [path].
  ///
  /// Optionally takes [headers] and a request [data] body.
  /// Returns an [HttpResponse] containing the response data, status code, and headers.
  Future<HttpResponse> post(
    String path, {
    Map<String, dynamic>? headers,
    dynamic data,
  }) async {
    await _init();

    final options = RequestOptions(
      path: path,
      method: 'POST',
      headers: {'Content-Type': 'application/json', ...?headers},
      data: data,
    );

    final response = await dio.fetch(options);

    return HttpResponse(
      response.data,
      response.statusCode,
      response.headers.map,
    );
  }

  /// Sends a token request to the specified [path].
  ///
  /// Optionally takes a request [data] body.
  /// Returns an [HttpResponse] containing the response data, status code, and headers.
  Future<HttpResponse> sendTokenRequest(String path, {dynamic data}) async {
    await _init();

    final options = RequestOptions(
      path: path,
      method: 'POST',
      headers: {'Content-Type': 'application/x-www-form-urlencoded'},
      followRedirects: false,
      validateStatus: (status) => true,
      data: data,
    );

    final response = await dio.fetch(options);

    return HttpResponse(
      response.data,
      response.statusCode,
      response.headers.map,
    );
  }

  /// Follows redirects until the specified [predicate] is satisfied.
  ///
  /// Takes a [path] and a [predicate] function that checks the [HttpResponse].
  /// Returns the [HttpResponse] if the predicate is satisfied within 10 redirects.
  /// Throws an exception if the predicate is not satisfied within 10 redirects.
  Future<HttpResponse> followUntil(
    String path,
    bool Function(HttpResponse) predicate,
  ) async {
    int redirectionCounter = 0;
    HttpResponse response;

    do {
      await _init();

      final options = RequestOptions(
        path: path,
        method: 'GET',
        followRedirects: false,
        validateStatus: (status) => true,
      );
      final dioResponse = await dio.fetch(options);
      response = HttpResponse(
        dioResponse.data,
        dioResponse.statusCode,
        dioResponse.headers.map,
      );

      if (predicate(response)) {
        return response;
      }

      if (response.responseCode != 301 &&
          response.responseCode != 302 &&
          response.responseCode != 303) {
        throw Exception('No such element');
      }

      path = Uri.parse(response.headers['location']!.first).toString();
    } while (redirectionCounter++ < 10);

    throw Exception('No such element');
  }
}

class HttpResponse {
  final dynamic body;
  final int? responseCode;
  final Map<String, List<String>> headers;

  HttpResponse(this.body, this.responseCode, this.headers);

  /// Creates an [HttpResponse] from a [Response] stream.
  ///
  /// Takes a [Response] object and extracts the body, headers, and status code.
  /// Returns an [HttpResponse] containing the extracted data.
  static Future<HttpResponse> fromStream(Response response) async {
    final body = response.data;
    final headers = response.headers.map;
    final responseCode = response.statusCode!;

    return HttpResponse(body, responseCode, headers);
  }
}
