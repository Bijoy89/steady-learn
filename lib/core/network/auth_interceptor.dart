import 'package:dio/dio.dart';

import 'api_exception.dart';
import 'session_manager.dart';

class AuthInterceptor extends Interceptor {
  AuthInterceptor(this._dio, this._session);

  static const skipAuth = 'skipAuth';
  static const _hasRetried = 'hasRetried';

  final Dio _dio;
  final SessionManager _session;

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    if (options.extra[skipAuth] != true) {
      final tokens = await _session.currentTokens();
      if (tokens != null) {
        options.headers['Authorization'] = 'Bearer ${tokens.accessToken}';
      }
    }
    handler.next(options);
  }

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    final options = err.requestOptions;
    if (err.response?.statusCode != 401 || options.extra[skipAuth] == true) {
      return handler.next(err);
    }

    final error = ApiException.fromDio(err);
    if (ErrorCodes.sessionEnded.contains(error.code)) {
      await _session.expire();
      return handler.next(err);
    }
    if (error.code != ErrorCodes.tokenExpired ||
        options.extra[_hasRetried] == true) {
      return handler.next(err);
    }

    try {
      final header = '${options.headers['Authorization'] ?? ''}';
      final tokens = await _session.refresh(
        staleAccessToken: header.replaceFirst('Bearer ', ''),
      );
      options.headers['Authorization'] = 'Bearer ${tokens.accessToken}';
      options.extra[_hasRetried] = true;
      handler.resolve(await _dio.fetch<dynamic>(options));
    } on DioException catch (retryError) {
      handler.next(retryError);
    } on ApiException catch (refreshError) {
      handler.next(DioException(requestOptions: options, error: refreshError));
    }
  }
}
