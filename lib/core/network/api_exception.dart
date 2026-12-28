import 'package:dio/dio.dart';

abstract final class ErrorCodes {
  static const network = 'NETWORK_ERROR';
  static const unknown = 'UNKNOWN_ERROR';
  static const tokenExpired = 'TOKEN_EXPIRED';
  static const invalidCursor = 'INVALID_CURSOR';
  static const notFound = 'NOT_FOUND';
  static const attemptClosed = 'ATTEMPT_CLOSED';
  static const alreadyEnrolled = 'ALREADY_ENROLLED';
  static const featureNotConfigured = 'FEATURE_NOT_CONFIGURED';

  static const sessionEnded = {
    'TOKEN_MISSING',
    'TOKEN_INVALID',
    'SESSION_REVOKED',
    'REFRESH_TOKEN_INVALID',
    'REFRESH_TOKEN_REUSED',
  };
}

class ApiException implements Exception {
  const ApiException({
    required this.code,
    required this.message,
    this.statusCode,
    this.fieldErrors = const {},
    this.retryAfter,
  });

  factory ApiException.fromDio(DioException exception) {
    final inner = exception.error;
    if (inner is ApiException) return inner;

    final response = exception.response;
    if (response == null) {
      return const ApiException(
        code: ErrorCodes.network,
        message: 'No connection. Check your internet and try again.',
      );
    }

    final body = response.data;
    final error = body is Map ? body['error'] : null;
    final seconds = int.tryParse(response.headers.value('retry-after') ?? '');

    return ApiException(
      code: error is Map ? '${error['code']}' : ErrorCodes.unknown,
      message: error is Map && error['message'] is String
          ? error['message'] as String
          : 'Something went wrong. Please try again.',
      statusCode: response.statusCode,
      fieldErrors: _parseFields(error is Map ? error['details'] : null),
      retryAfter: seconds == null ? null : Duration(seconds: seconds),
    );
  }

  final String code;
  final String message;
  final int? statusCode;
  final Map<String, String> fieldErrors;
  final Duration? retryAfter;

  bool get isNetwork => code == ErrorCodes.network;

  bool get isRetryable =>
      isNetwork ||
      statusCode == 429 ||
      ((statusCode ?? 0) >= 500 && code != ErrorCodes.featureNotConfigured);

  static Map<String, String> _parseFields(Object? details) {
    if (details is! List) return const {};
    return {
      for (final item in details)
        if (item is Map && item['field'] != null)
          '${item['field']}': '${item['message'] ?? 'Invalid value'}',
    };
  }

  @override
  String toString() => 'ApiException($code, $statusCode): $message';
}

String friendlyMessage(Object error) => error is ApiException
    ? error.message
    : 'Something went wrong. Please try again.';
