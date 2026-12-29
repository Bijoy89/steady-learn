import 'dart:async';

import 'package:dio/dio.dart';

import '../storage/token_store.dart';
import 'api_endpoints.dart';
import 'api_exception.dart';

class SessionManager {
  SessionManager(this._store, this._dio);

  final TokenStore _store;

  final Dio _dio;

  final _expired = StreamController<void>.broadcast();
  Future<AuthTokens>? _refreshing;

  Stream<void> get onExpired => _expired.stream;

  Future<AuthTokens?> currentTokens() => _store.read();

  Future<AuthTokens> refresh({String? staleAccessToken}) async {
    final current = await _store.read();
    if (current != null &&
        staleAccessToken != null &&
        current.accessToken != staleAccessToken) {
      return current;
    }
    return _refreshing ??= _refresh().whenComplete(() {
      _refreshing = null;
    });
  }

  Future<void> expire() async {
    if (await _store.read() == null) return;
    await _store.clear();
    _expired.add(null);
  }

  Future<AuthTokens> _refresh() async {
    final current = await _store.read();
    if (current == null) {
      throw const ApiException(
        code: 'TOKEN_MISSING',
        message: 'Please sign in again.',
        statusCode: 401,
      );
    }
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        ApiEndpoints.refresh,
        data: {'refreshToken': current.refreshToken},
      );
      final tokens = AuthTokens.fromJson(
        response.data!['data'] as Map<String, dynamic>,
      );
      await _store.save(tokens);
      return tokens;
    } on DioException catch (exception) {
      final error = ApiException.fromDio(exception);
      if (error.statusCode == 401 || error.statusCode == 403) await expire();
      throw error;
    }
  }
}
