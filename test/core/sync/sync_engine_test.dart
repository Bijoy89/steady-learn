import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:steady_learn/core/network/api_exception.dart';
import 'package:steady_learn/core/storage/app_database.dart';
import 'package:steady_learn/core/sync/mutation_queue.dart';
import 'package:steady_learn/core/sync/sync_engine.dart';
import 'package:steady_learn/core/sync/sync_remote.dart';

class FakeRemote implements SyncRemote {
  final pushed = <List<PendingMutation>>[];
  final pulledCursors = <String?>[];

  List<PushResult> Function(List<PendingMutation> batch)? onPush;
  PullPage Function(String? cursor)? onPull;

  @override
  Future<List<PushResult>> push(List<PendingMutation> mutations) async {
    pushed.add(mutations);
    return onPush?.call(mutations) ??
        [
          for (final mutation in mutations)
            PushResult(mutationId: mutation.id, status: PushStatus.applied),
        ];
  }

  @override
  Future<PullPage> pull(String? cursor) async {
    pulledCursors.add(cursor);
    return onPull?.call(cursor) ??
        const PullPage(changes: [], cursor: 'c1', hasMore: false);
  }
}

Map<String, dynamic> noteRecord(String id, String body, int rev) => {
  'id': id,
  'lessonId': 'lesson-1',
  'body': body,
  'atSeconds': null,
  'rev': rev,
  'updatedAt': '2026-01-01T00:00:00.000Z',
};

void main() {
  late AppDatabase db;
  late MutationQueue queue;
  late FakeRemote remote;
  late SyncEngine engine;

  setUpAll(sqfliteFfiInit);

  setUp(() async {
    db = await AppDatabase.open(
      factory: databaseFactoryFfi,
      path: inMemoryDatabasePath,
    );
    queue = MutationQueue(db);
    remote = FakeRemote();
    engine = SyncEngine(db, queue, remote);
    await db.writeMeta(SyncEngine.cursorKey, 'c0');
  });

  tearDown(() => db.close());

  Future<void> editNote(String body, {int? rev}) =>
      queue.record({Tables.notes}, (txn) async {
        await txn.insert(Tables.notes, {
          'id': 'note-1',
          'lesson_id': 'lesson-1',
          'body': body,
          'rev': rev,
          'updated_at': '2026-01-01T00:00:00.000Z',
        }, conflictAlgorithm: ConflictAlgorithm.replace);
        await MutationQueue.enqueue(
          txn,
          type: MutationTypes.noteUpsert,
          entityKey: 'note:note-1',
          baseRev: rev,
          data: {'id': 'note-1', 'lessonId': 'lesson-1', 'body': body},
        );
      });

  test('unsent edits of one entity collapse into the latest', () async {
    await editNote('first');
    await editNote('second');

    final batch = await queue.nextBatch();

    expect(batch, hasLength(1));
    expect(batch.single.data['body'], 'second');
  });

  test('a lost reply retries with the same mutationId', () async {
    await editNote('hello');
    var isOffline = true;
    remote.onPush = (batch) {
      if (isOffline) {
        throw const ApiException(code: ErrorCodes.network, message: 'offline');
      }
      return [
        PushResult(mutationId: batch.single.id, status: PushStatus.applied),
      ];
    };

    await expectLater(engine.run(), throwsA(isA<ApiException>()));
    isOffline = false;
    await engine.run();

    expect(remote.pushed, hasLength(2));
    expect(remote.pushed[0].single.id, remote.pushed[1].single.id);
    expect(await queue.nextBatch(), isEmpty);
  });

  test('an edit made after a send is rebased on the new revision', () async {
    await editNote('v1');
    await queue.markSent(await queue.nextBatch());
    await editNote('v2');
    var rev = 6;
    remote.onPush = (batch) => [
      PushResult(
        mutationId: batch.single.id,
        status: PushStatus.applied,
        record: noteRecord('note-1', '${batch.single.data['body']}', ++rev),
      ),
    ];

    await engine.run();

    expect(remote.pushed, hasLength(2));
    expect(remote.pushed[1].single.baseRev, 7);
    final notes = await db.query('SELECT body, rev FROM notes');
    expect(notes.single, {'body': 'v2', 'rev': 8});
  });

  test('a note conflict keeps both texts', () async {
    await editNote('my text', rev: 1);
    remote.onPush = (batch) => [
      if (batch.single.entityKey == 'note:note-1')
        PushResult(
          mutationId: batch.single.id,
          status: PushStatus.conflict,
          record: noteRecord('note-1', 'server text', 2),
        )
      else
        PushResult(
          mutationId: batch.single.id,
          status: PushStatus.applied,
          record: noteRecord(batch.single.entityId, 'my text', 1),
        ),
    ];
    remote.onPull = (_) => PullPage(
      changes: [
        SyncChange(
          entity: 'note',
          id: 'note-1',
          isDelete: false,
          record: noteRecord('note-1', 'server text', 2),
        ),
        SyncChange(
          entity: 'note',
          id: remote.pushed.last.single.entityId,
          isDelete: false,
          record: noteRecord(remote.pushed.last.single.entityId, 'my text', 1),
        ),
      ],
      cursor: 'c1',
      hasMore: false,
    );

    await engine.run();

    final notes = await db.query('SELECT body FROM notes ORDER BY body');
    expect(notes.map((row) => row['body']), ['my text', 'server text']);
  });

  test('a rejected change is undone, reported and pulled again', () async {
    await editNote('not allowed');
    remote.onPush = (batch) => [
      PushResult(
        mutationId: batch.single.id,
        status: PushStatus.rejected,
        errorCode: 'NOT_ENROLLED',
        errorMessage: 'Enroll first',
      ),
    ];

    await engine.run();

    expect(await db.query('SELECT * FROM notes'), isEmpty);
    final issues = await db.query('SELECT message, detail FROM sync_issues');
    expect(issues.single, {'message': 'Enroll first', 'detail': 'not allowed'});
    expect(remote.pulledCursors, [null]);
  });

  test('one malformed change does not block the others', () async {
    await editNote('good');
    await queue.record({Tables.bookmarks}, (txn) async {
      await MutationQueue.enqueue(
        txn,
        type: MutationTypes.bookmarkUpsert,
        entityKey: 'bookmark:bad',
        data: {'courseId': 'bad'},
      );
    });
    remote.onPush = (batch) {
      if (batch.any((mutation) => mutation.entityId == 'bad')) {
        throw const ApiException(
          code: 'VALIDATION_ERROR',
          message: 'Invalid',
          statusCode: 422,
        );
      }
      return [
        PushResult(
          mutationId: batch.single.id,
          status: PushStatus.applied,
          record: noteRecord('note-1', 'good', 1),
        ),
      ];
    };

    await engine.run();

    expect(await queue.nextBatch(), isEmpty);
    expect(await db.query('SELECT * FROM sync_issues'), hasLength(1));
  });

  test('an invalid cursor restarts the pull from scratch', () async {
    await db.writeMeta(SyncEngine.cursorKey, 'broken');
    remote.onPull = (cursor) {
      if (cursor == 'broken') {
        throw const ApiException(
          code: ErrorCodes.invalidCursor,
          message: 'Invalid cursor',
          statusCode: 400,
        );
      }
      return const PullPage(changes: [], cursor: 'fresh', hasMore: false);
    };

    await engine.run();

    expect(remote.pulledCursors, ['broken', null]);
    expect(await db.readMeta(SyncEngine.cursorKey), 'fresh');
  });
}
