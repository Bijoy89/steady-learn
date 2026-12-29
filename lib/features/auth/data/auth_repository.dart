import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_endpoints.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/storage/app_database.dart';
import '../../../core/storage/download_directory.dart';
import '../../../core/storage/token_store.dart';
import '../domain/app_user.dart';

class AuthRepository {
  AuthRepository(this._api, this._tokens, this._db);

  static const _userKey = 'user';

  final ApiClient _api;
  final TokenStore _tokens;
  final AppDatabase _db;

  Future<AppUser?> restore() async {
    if (await _tokens.read() == null) return null;
    return _savedUser();
  }

  Future<AppUser> login({required String email, required String password}) =>
      _authenticate(ApiEndpoints.login, {'email': email, 'password': password});

  Future<AppUser> register({
    required String name,
    required String email,
    required String password,
  }) => _authenticate(ApiEndpoints.register, {
    'name': name,
    'email': email,
    'password': password,
  });

  Future<void> logout() async {
    final tokens = await _tokens.read();
    if (tokens != null) {
      try {
        await _api.post(
          ApiEndpoints.logout,
          data: {'refreshToken': tokens.refreshToken},
        );
      } on ApiException {}
    }
    await _tokens.clear();
    await _clearLocalData();
  }

  Future<AppUser> _authenticate(String path, Json credentials) async {
    final data = await _api.post(
      path,
      withAuth: false,
      data: {...credentials, 'deviceName': Platform.operatingSystem},
    );
    final user = AppUser.fromJson(data['user'] as Json);

    final previous = await _savedUser();
    if (previous != null && previous.id != user.id) await _clearLocalData();

    await _tokens.save(AuthTokens.fromJson(data));
    await _db.writeMeta(_userKey, jsonEncode(user.toJson()));
    return user;
  }

  Future<AppUser?> _savedUser() async {
    final saved = await _db.readMeta(_userKey);
    if (saved == null) return null;
    return AppUser.fromJson(jsonDecode(saved) as Json);
  }

  Future<void> _clearLocalData() async {
    await _db.clear();
    await deleteAllDownloadedFiles();
  }
}

final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => AuthRepository(
    ref.watch(apiClientProvider),
    ref.watch(tokenStoreProvider),
    ref.watch(appDatabaseProvider),
  ),
);
