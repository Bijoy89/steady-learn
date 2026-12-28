import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../network/api_client.dart';
import '../network/api_endpoints.dart';
import 'mutation_queue.dart';

enum PushStatus { applied, conflict, rejected }

class PushResult {
  const PushResult({
    required this.mutationId,
    required this.status,
    this.record,
    this.errorCode,
    this.errorMessage,
  });

  factory PushResult.fromJson(Json json) {
    final error = json['error'] as Json?;
    return PushResult(
      mutationId: json['mutationId'] as String,
      status: PushStatus.values.byName(json['status'] as String),
      record: json['record'] as Json?,
      errorCode: error?['code'] as String?,
      errorMessage: error?['message'] as String?,
    );
  }

  final String mutationId;
  final PushStatus status;
  final Json? record;
  final String? errorCode;
  final String? errorMessage;
}

class SyncChange {
  const SyncChange({
    required this.entity,
    required this.id,
    required this.isDelete,
    this.record,
  });

  factory SyncChange.fromJson(Json json) => SyncChange(
    entity: json['entity'] as String,
    id: json['id'] as String,
    isDelete: json['op'] == 'delete',
    record: json['record'] as Json?,
  );

  final String entity;
  final String id;
  final bool isDelete;
  final Json? record;
}

class PullPage {
  const PullPage({
    required this.changes,
    required this.cursor,
    required this.hasMore,
  });

  final List<SyncChange> changes;
  final String cursor;
  final bool hasMore;
}

abstract interface class SyncRemote {
  Future<List<PushResult>> push(List<PendingMutation> mutations);

  Future<PullPage> pull(String? cursor);
}

class ApiSyncRemote implements SyncRemote {
  ApiSyncRemote(this._api);

  final ApiClient _api;

  @override
  Future<List<PushResult>> push(List<PendingMutation> mutations) async {
    final data = await _api.post(
      ApiEndpoints.syncPush,
      data: {
        'mutations': [for (final mutation in mutations) mutation.toJson()],
      },
    );
    return (data['results'] as List)
        .cast<Json>()
        .map(PushResult.fromJson)
        .toList();
  }

  @override
  Future<PullPage> pull(String? cursor) async {
    final data = await _api.getObject(
      ApiEndpoints.syncPull,
      query: {if (cursor != null) 'cursor': cursor, 'limit': 200},
    );
    return PullPage(
      changes: (data['changes'] as List)
          .cast<Json>()
          .map(SyncChange.fromJson)
          .toList(),
      cursor: data['cursor'] as String,
      hasMore: data['hasMore'] as bool,
    );
  }
}

final syncRemoteProvider = Provider<SyncRemote>(
  (ref) => ApiSyncRemote(ref.watch(apiClientProvider)),
);
