import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:steady_learn/core/network/api_exception.dart';

DioException failure(int status, Object? body, {Map<String, String>? headers}) {
  final options = RequestOptions(path: '/test');
  return DioException(
    requestOptions: options,
    response: Response<dynamic>(
      requestOptions: options,
      statusCode: status,
      data: body,
      headers: Headers.fromMap({
        for (final entry in (headers ?? {}).entries) entry.key: [entry.value],
      }),
    ),
  );
}

void main() {
  test('a missing response is a retryable network error', () {
    final error = ApiException.fromDio(
      DioException(requestOptions: RequestOptions(path: '/test')),
    );

    expect(error.isNetwork, isTrue);
    expect(error.isRetryable, isTrue);
  });

  test('validation errors expose their fields', () {
    final error = ApiException.fromDio(
      failure(422, {
        'success': false,
        'error': {
          'code': 'VALIDATION_ERROR',
          'message': 'Check the form',
          'details': [
            {'field': 'email', 'message': 'Invalid email'},
          ],
        },
      }),
    );

    expect(error.code, 'VALIDATION_ERROR');
    expect(error.fieldErrors, {'email': 'Invalid email'});
    expect(error.isRetryable, isFalse);
  });

  test('rate limiting carries the wait time', () {
    final error = ApiException.fromDio(
      failure(429, null, headers: {'retry-after': '7'}),
    );

    expect(error.retryAfter, const Duration(seconds: 7));
    expect(error.isRetryable, isTrue);
  });

  test('a feature that is not configured is never retried', () {
    final error = ApiException.fromDio(
      failure(503, {
        'error': {'code': 'FEATURE_NOT_CONFIGURED', 'message': 'Off'},
      }),
    );

    expect(error.isRetryable, isFalse);
  });
}
