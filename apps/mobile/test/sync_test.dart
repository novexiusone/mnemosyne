import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mnemosyne_mobile/mnemosyne_backend.dart';
import 'package:mnemosyne_mobile/src/database/app_database.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'auth_test.dart' show session;

final class FakeSyncServer {
  final records = <String, SyncChange>{};
  final receipts = <String, String>{};
  final bodies = <String>[];
  final keys = <String>[];
  var failNextPush = false;
  var pullLimit = 1;

  Future<http.Response> handle(http.Request request) async {
    if (request.url.path == '/v1/sync/push') {
      final key = request.headers['idempotency-key']!;
      keys.add(key);
      bodies.add(request.body);
      if (failNextPush) {
        failNextPush = false;
        throw http.ClientException('Connection lost after sending');
      }
      final receiptKey = '$key:${request.body}';
      final previous = receipts[key];
      if (previous != null) {
        if (previous != receiptKey) {
          return http.Response(
            jsonEncode({
              'error': {'code': 'IDEMPOTENCY_CONFLICT', 'message': 'Changed'},
            }),
            409,
          );
        }
        return http.Response(request.body, 200);
      }
      final input = jsonDecode(request.body)['changes'] as List;
      final results = <Map<String, Object?>>[];
      for (final raw in input) {
        final change = raw as Map<String, Object?>;
        final id = '${change['entityType']}:${change['entityId']}';
        final current = records[id];
        final base = change['baseVersion']! as int;
        if ((current == null && base != 0) ||
            (current != null && current.version != base)) {
          results.add({
            'entityId': change['entityId'],
            'entityType': change['entityType'],
            'status': 'conflict',
            'change': null,
            'current': current?.toJson(),
          });
          continue;
        }
        final applied = SyncChange.fromJson({
          ...change,
          'version': (current?.version ?? 0) + 1,
          'sequence': records.length + 1,
          'updatedAt': 1700000000000,
        });
        records[id] = applied;
        results.add({
          'entityId': applied.entityId,
          'entityType': applied.entityType,
          'status': 'applied',
          'change': applied.toJson(),
          'current': null,
        });
      }
      receipts[key] = receiptKey;
      return http.Response(jsonEncode({'results': results}), 200);
    }
    if (request.url.path == '/v1/sync/pull') {
      final input = jsonDecode(request.body) as Map<String, Object?>;
      final cursor = int.tryParse(input['cursor'] as String? ?? '0') ?? 0;
      final changes =
          records.values.where((change) => change.sequence > cursor).toList()
            ..sort((a, b) => a.sequence.compareTo(b.sequence));
      final page = changes.take(pullLimit).toList();
      return http.Response(
        jsonEncode({
          'changes': page.map((change) => change.toJson()).toList(),
          'nextCursor': '${page.isEmpty ? cursor : page.last.sequence}',
          'hasMore': changes.length > page.length,
        }),
        200,
      );
    }
    return http.Response(
      jsonEncode({
        'error': {'code': 'NOT_FOUND', 'message': 'Not found'},
      }),
      404,
    );
  }

  void insert(
    SyncChangeInput input,
    int version,
    int sequence, {
    bool? deleted,
  }) {
    final change = SyncChange.fromJson({
      ...input.toJson(),
      'version': version,
      'sequence': sequence,
      'updatedAt': 1700000000000,
      'deleted': ?deleted,
    });
    records['${change.entityType}:${change.entityId}'] = change;
  }
}

void main() {
  setUpAll(sqfliteFfiInit);

  late FakeSyncServer server;
  late AppDatabase database;
  late LocalStore store;
  late ContentCipher cipher;
  late SyncService sync;
  var id = 0;

  setUp(() async {
    server = FakeSyncServer();
    database = await AppDatabase.open(
      path: inMemoryDatabasePath,
      factory: databaseFactoryFfi,
      clock: () => 1700000000000,
      idGenerator: () => 'id-${++id}',
    );
    store = LocalStore(database);
    final secrets = MemorySecureStore();
    cipher = ContentCipher(secrets);
    await cipher.initialize();
    final auth = AuthClient(
      baseUri: Uri.parse('http://localhost:3000'),
      secureStore: secrets,
      httpClient: MockClient(server.handle),
      clock: () => 1700000000000,
    );
    await auth.saveSession(session(expires: 1800000000000));
    sync = SyncService(
      database: database,
      auth: auth,
      cipher: cipher,
      aiConfig: AiConfigStore(secrets),
      pullLimit: 1,
    );
  });

  tearDown(() => store.close());

  test(
    'failed push retries the exact persisted body and idempotency key',
    () async {
      await store.createDeck(const DeckInput(name: 'Offline deck'));
      server.failNextPush = true;
      await expectLater(
        sync.pushPending(),
        throwsA(isA<http.ClientException>()),
      );

      final result = await sync.pushPending();

      expect(result.pushed, 1);
      expect(server.bodies, hasLength(2));
      expect(server.bodies[0], server.bodies[1]);
      expect(server.keys[0], server.keys[1]);
      expect(server.bodies.last, isNot(contains('Offline deck')));
      expect(await sync.pendingChanges(), 0);
    },
  );

  test(
    'paginated pull applies remote deck and notes transactionally',
    () async {
      final deck = await cipher.encrypt(
        entityType: 'deck',
        entityId: 'remote-deck',
        payload: const Deck(
          id: 'remote-deck',
          name: 'Remote',
          description: '',
          favorite: false,
          newCardsPerDay: 20,
          createdAt: 1,
          updatedAt: 1,
        ).toJson(),
      );
      server.insert(deck, 1, 1);
      final note = await cipher.encrypt(
        entityType: 'note',
        entityId: 'remote-note',
        payload: const NoteView(
          id: 'remote-note',
          deckId: 'remote-deck',
          deckName: '',
          kind: CardKind.basic,
          front: 'Question',
          back: 'Answer',
          tags: '',
          createdAt: 1,
          updatedAt: 1,
        ).toJson(),
      );
      server.insert(note, 1, 2);

      final result = await sync.pullRemote();

      expect(result.pulled, 2);
      expect((await store.listDecks()).single.name, 'Remote');
      expect((await store.listNotes()).single.front, 'Question');
    },
  );

  test(
    'retryLocal preserves offline edit and bases it on remote version',
    () async {
      final deck = await store.createDeck(const DeckInput(name: 'Local'));
      final remote = await cipher.encrypt(
        entityType: 'deck',
        entityId: deck.id,
        payload: Deck(
          id: deck.id,
          name: 'Remote',
          description: '',
          favorite: false,
          newCardsPerDay: 20,
          createdAt: deck.createdAt,
          updatedAt: deck.updatedAt,
        ).toJson(),
      );
      server.insert(remote, 1, 1);

      expect((await sync.pushPending()).conflicts, 1);
      final conflict = (await sync.listConflicts()).single;
      expect(conflict.localPayload['name'], 'Local');
      expect(conflict.remotePayload['name'], 'Remote');

      await sync.resolveConflict(
        'deck',
        deck.id,
        ConflictResolution.retryLocal,
      );
      expect((await sync.pushPending()).pushed, 1);

      expect(server.records['deck:${deck.id}']!.version, 2);
      expect((await store.listDecks()).single.name, 'Local');
      expect(
        jsonDecode(server.bodies.last)['changes'].single['baseVersion'],
        1,
      );
    },
  );

  test('acceptServer applies remote value and discards only the conflicted outbox row', () async {
    final deck = await store.createDeck(const DeckInput(name: 'Local'));
    final remote = await cipher.encrypt(
      entityType: 'deck',
      entityId: deck.id,
      payload: Deck(
        id: deck.id,
        name: 'Remote',
        description: '',
        favorite: false,
        newCardsPerDay: 20,
        createdAt: deck.createdAt,
        updatedAt: deck.updatedAt,
      ).toJson(),
    );
    server.insert(remote, 1, 1);
    await sync.pushPending();

    await sync.resolveConflict(
      'deck',
      deck.id,
      ConflictResolution.acceptServer,
    );

    expect((await store.listDecks()).single.name, 'Remote');
    expect(await sync.listConflicts(), isEmpty);
    expect(await sync.pendingChanges(), 0);
  });

  test(
    'an edit queued behind a conflicted batch joins that conflict',
    () async {
      final deck = await store.createDeck(const DeckInput(name: 'Local'));
      server.failNextPush = true;
      await expectLater(
        sync.pushPending(),
        throwsA(isA<http.ClientException>()),
      );
      await store.updateDeck(deck.id, const DeckInput(name: 'Edited'));
      server.insert(await _remoteDeck(cipher, deck), 1, 1);

      expect((await sync.pushPending()).conflicts, 1);

      expect(server.bodies, hasLength(2));
      final conflict = (await sync.listConflicts()).single;
      expect(conflict.localPayload['name'], 'Edited');
      expect(await database.db.query('sync_outbox'), hasLength(1));

      await sync.resolveConflict(
        'deck',
        deck.id,
        ConflictResolution.retryLocal,
      );
      expect((await sync.pushPending()).pushed, 1);
      expect(server.records['deck:${deck.id}']!.version, 2);
      expect((await store.listDecks()).single.name, 'Edited');
    },
  );

  test(
    'resolving a conflict drops rows an earlier conflict left behind',
    () async {
      final deck = await store.createDeck(const DeckInput(name: 'Local'));
      server.insert(await _remoteDeck(cipher, deck), 1, 1);
      await sync.pushPending();
      await database.db.insert('sync_outbox', {
        'entity_type': 'deck',
        'entity_id': 'resolved-earlier',
        'base_version': 0,
        'payload_json': '{}',
        'state': 'conflict',
      });

      await sync.resolveConflict(
        'deck',
        deck.id,
        ConflictResolution.acceptServer,
      );

      expect(await database.db.query('sync_outbox'), isEmpty);
    },
  );
}

Future<SyncChangeInput> _remoteDeck(ContentCipher cipher, Deck deck) =>
    cipher.encrypt(
      entityType: 'deck',
      entityId: deck.id,
      payload: Deck(
        id: deck.id,
        name: 'Remote',
        description: '',
        favorite: false,
        newCardsPerDay: 20,
        createdAt: deck.createdAt,
        updatedAt: deck.updatedAt,
      ).toJson(),
    );
