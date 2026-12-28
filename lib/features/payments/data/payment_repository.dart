import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/app_config.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_endpoints.dart';
import '../../../core/storage/app_database.dart';

enum PaymentStatus { pending, paid, failed, cancelled }

class PaymentRepository {
  PaymentRepository(this._api, this._db);

  static const _checks = 5;
  static const _checkInterval = Duration(seconds: 2);

  final ApiClient _api;
  final AppDatabase _db;

  static String _pendingKey(String courseId) => 'pending_order:$courseId';

  Future<Uri> checkout(String courseId) async {
    final data = await _api.post(ApiEndpoints.checkout(courseId));
    final order = data['order'] as Json;
    await _db.writeMeta(_pendingKey(courseId), order['id'] as String);
    return AppConfig.resolve(data['paymentUrl'] as String);
  }

  Future<PaymentStatus?> settle(String courseId) async {
    final orderId = await _db.readMeta(_pendingKey(courseId));
    if (orderId == null) return null;
    for (var check = 1; ; check++) {
      final order = await _api.getObject(ApiEndpoints.order(orderId));
      final status = PaymentStatus.values.byName(order['status'] as String);
      if (status != PaymentStatus.pending) {
        await _db.writeMeta(_pendingKey(courseId), null);
        return status;
      }
      if (check >= _checks) return status;
      await Future<void>.delayed(_checkInterval);
    }
  }
}

final paymentRepositoryProvider = Provider<PaymentRepository>(
  (ref) => PaymentRepository(
    ref.watch(apiClientProvider),
    ref.watch(appDatabaseProvider),
  ),
);
