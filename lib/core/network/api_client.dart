import 'dart:math';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/app_config.dart';
import '../storage/token_store.dart';
import 'api_exception.dart';
import 'auth_interceptor.dart';
import 'session_manager.dart';

typedef Json = Map<String, dynamic>;

class ApiClient {
  ApiClient(this._dio);

  static const _maxGetRetries = 2;
  static const _maxWait = Duration(seconds: 10);

  final Dio _dio;
  final _random = Random();

  Future<Json> getObject(String path, {Json? query}) async =>
      (await _get(path, query))['data'] as Json;

  Future<List<Json>> getList(String path, {Json? query}) async =>
      _asList((await _get(path, query))['data']);

  Future<({List<Json> items, bool hasNext})> getPage(
    String path, {
    Json? query,
  }) async {
    final body = await _get(path, query);
    final meta = body['meta'];
    return (
      items: _asList(body['data']),
      hasNext: meta is Map && meta['hasNext'] == true,
    );
  }

  Future<Json> post(String path, {Json? data, bool withAuth = true}) =>
      _write('POST', path, data, withAuth);

  Future<Json> put(String path, {Json? data}) =>
      _write('PUT', path, data, true);

  Future<Json> _write(
    String method,
    String path,
    Json? data,
    bool withAuth,
  ) async {
    final body = await _send(method, path, data: data, withAuth: withAuth);
    final result = body['data'];
    return result is Json ? result : <String, dynamic>{};
  }

  Future<Json> _get(String path, Json? query) async {
    for (var attempt = 0; ; attempt++) {
      try {
        return await _send('GET', path, query: query);
      } on ApiException catch (error) {
        final wait = error.retryAfter ?? _backoff(attempt);
        if (!error.isRetryable ||
            attempt >= _maxGetRetries ||
            wait > _maxWait) {
          rethrow;
        }
        await Future<void>.delayed(wait);
      }
    }
  }

  Future<Json> _send(
    String method,
    String path, {
    Json? query,
    Json? data,
    bool withAuth = true,
  }) async {
    try {
      final response = await _dio.request<dynamic>(
        path,
        queryParameters: query,
        data: data,
        options: Options(
          method: method,
          extra: {AuthInterceptor.skipAuth: !withAuth},
        ),
      );
      final body = response.data;
      return body is Json ? body : <String, dynamic>{};
    } on DioException catch (exception) {
      throw ApiException.fromDio(exception);
    }
  }

  Duration _backoff(int attempt) =>
      Duration(milliseconds: 500 * (1 << attempt) + _random.nextInt(300));

  static List<Json> _asList(Object? data) =>
      data is List ? data.cast<Json>() : const [];
}

BaseOptions _baseOptions() => BaseOptions(
  baseUrl: AppConfig.apiBaseUrl,
  connectTimeout: const Duration(seconds: 15),
  receiveTimeout: const Duration(seconds: 30),
  sendTimeout: const Duration(seconds: 30),
  headers: {'Accept': 'application/json'},
);

final sessionManagerProvider = Provider<SessionManager>(
  (ref) => SessionManager(ref.watch(tokenStoreProvider), Dio(_baseOptions())),
);

final apiClientProvider = Provider<ApiClient>((ref) {
  final dio = Dio(_baseOptions());
  dio.interceptors.add(AuthInterceptor(dio, ref.watch(sessionManagerProvider)));
  return ApiClient(dio);
});
