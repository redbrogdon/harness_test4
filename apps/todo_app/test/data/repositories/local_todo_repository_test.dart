import 'dart:convert';

import 'package:checks/checks.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:todo_app/data/repositories/todo_repository.dart';
import 'package:todo_app/data/services/local_storage_service.dart';
import 'package:todo_app/domain/models/todo_error.dart';
import 'package:todo_app/domain/models/todo_item.dart';
import 'package:todo_app/domain/models/todo_validator.dart';
import 'package:todo_app/utils/result.dart';

import '../../fakes/fake_local_storage_service.dart';

void main() {
  group('LocalTodoRepository', () {
    test(
      'returns empty list on first run without writing to storage',
      () async {
        final FakeLocalStorageService storage = FakeLocalStorageService();
        final LocalTodoRepository repo = LocalTodoRepository(storage: storage);

        final Result<List<TodoItem>> result = await repo.fetchTodos();
        check(result)
            .isA<Ok<List<TodoItem>>>()
            .has('value', (Ok<List<TodoItem>> ok) => ok.value)
            .isEmpty;
        check(storage.rawEntries).isEmpty;
      },
    );

    test('supports full CRUD lifecycle and generates secure v1 IDs', () async {
      final FakeLocalStorageService storage = FakeLocalStorageService();
      DateTime now = DateTime.utc(2026, 12, 10, 14, 0);
      final LocalTodoRepository repo = LocalTodoRepository(
        storage: storage,
        clock: () {
          now = now.add(const Duration(seconds: 5));
          return now;
        },
      );

      final Result<TodoItem> createResult = await repo.createTodo(
        title: '  Buy\tgroceries  ',
        notes: 'Milk\nEggs',
      );
      check(createResult).isA<Ok<TodoItem>>();
      final TodoItem created = (createResult as Ok<TodoItem>).value;
      check(RegExp(r'^todo_[0-9a-f]{12}_[0-9a-f]{16}$').hasMatch(created.id))
          .isTrue;
      check(created.title).equals('Buy groceries');
      check(created.notes).equals('Milk\nEggs');
      check(created.isCompleted).isFalse;
      check(created.completedAt).isNull;

      final Result<TodoItem> getResult = await repo.getTodoById(created.id);
      check(getResult)
          .isA<Ok<TodoItem>>()
          .has('value', (Ok<TodoItem> ok) => ok.value)
          .equals(created);

      final Result<TodoItem> updateResult = await repo.updateTodo(
        id: created.id,
        title: 'Buy organic groceries',
        notes: 'Oat milk\nSourdough',
      );
      final TodoItem updated = (updateResult as Ok<TodoItem>).value;
      check(updated.id).equals(created.id);
      check(updated.createdAt).equals(created.createdAt);
      check(updated.title).equals('Buy organic groceries');
      check(updated.updatedAt.isAfter(created.updatedAt)).isTrue;

      final Result<TodoItem> toggleOnResult = await repo.toggleTodo(created.id);
      final TodoItem completed = (toggleOnResult as Ok<TodoItem>).value;
      check(completed.isCompleted).isTrue;
      check(completed.completedAt).isNotNull;

      final Result<TodoItem> toggleOffResult = await repo.toggleTodo(
        created.id,
      );
      final TodoItem reopened = (toggleOffResult as Ok<TodoItem>).value;
      check(reopened.isCompleted).isFalse;
      check(reopened.completedAt).isNull;

      final Result<TodoItem> deleteResult = await repo.deleteTodo(created.id);
      check(deleteResult)
          .isA<Ok<TodoItem>>()
          .has('removed id', (Ok<TodoItem> ok) => ok.value.id)
          .equals(created.id);

      final Result<List<TodoItem>> afterDelete = await repo.fetchTodos();
      check((afterDelete as Ok<List<TodoItem>>).value).isEmpty;

      // Idempotent restoreTodos re-inserts snapshot once.
      final Result<List<TodoItem>> restoreFirst = await repo.restoreTodos(
        <TodoItem>[reopened],
      );
      check((restoreFirst as Ok<List<TodoItem>>).value.length).equals(1);

      final Result<List<TodoItem>> restoreSecond = await repo.restoreTodos(
        <TodoItem>[reopened],
      );
      check((restoreSecond as Ok<List<TodoItem>>).value).isEmpty;
    });

    test(
      'clearCompleted removes only completed items and supports Undo',
      () async {
        final FakeLocalStorageService storage = FakeLocalStorageService();
        final LocalTodoRepository repo = LocalTodoRepository(storage: storage);

        final TodoItem a = ((await repo.createTodo(
          title: 'Active task',
        )) as Ok<TodoItem>).value;
        final TodoItem b = ((await repo.createTodo(
          title: 'Done task 1',
        )) as Ok<TodoItem>).value;
        final TodoItem c = ((await repo.createTodo(
          title: 'Done task 2',
        )) as Ok<TodoItem>).value;
        await repo.toggleTodo(b.id);
        await repo.toggleTodo(c.id);

        final Result<List<TodoItem>> cleared = await repo.clearCompleted();
        final List<TodoItem> removed = (cleared as Ok<List<TodoItem>>).value;
        check(removed.length).equals(2);

        final List<TodoItem> remaining =
            ((await repo.fetchTodos()) as Ok<List<TodoItem>>).value;
        check(remaining.map((TodoItem i) => i.id).toList())
            .deepEquals(<String>[a.id]);

        await repo.restoreTodos(removed);
        final List<TodoItem> restoredAll =
            ((await repo.fetchTodos()) as Ok<List<TodoItem>>).value;
        check(restoredAll.length).equals(3);
      },
    );

    test(
      'enforces pre-decode 2 MiB byte guards for ASCII and multi-byte UTF-8',
      () async {
        final FakeLocalStorageService storage = FakeLocalStorageService();
        final LocalTodoRepository repo = LocalTodoRepository(storage: storage);

        // Case 1: raw.length > 2 MiB ASCII.
        storage.seed(
          LocalTodoRepository.primaryStorageKey,
          'x' * (TodoValidator.maxEnvelopeBytes + 1),
        );
        final Result<List<TodoItem>> oversizedAscii = await repo.fetchTodos();
        check(oversizedAscii)
            .isA<Error<List<TodoItem>>>()
            .has(
              'code',
              (Error<List<TodoItem>> e) => (e.error as TodoException).code,
            )
            .equals(TodoErrorCode.storageCorrupted);

        // Case 2: raw.length <= 2 MiB, but UTF-8 encoded length > 2 MiB.
        // Each 3-byte UTF-8 character ('\u2603') uses 1 UTF-16 code unit.
        storage.seed(
          LocalTodoRepository.primaryStorageKey,
          '\u2603' * 750000, // 750k code units, 2.25M UTF-8 bytes
        );
        final Result<List<TodoItem>> oversizedUtf8 = await repo.fetchTodos();
        check(oversizedUtf8)
            .isA<Error<List<TodoItem>>>()
            .has(
              'code',
              (Error<List<TodoItem>> e) => (e.error as TodoException).code,
            )
            .equals(TodoErrorCode.storageCorrupted);
      },
    );

    test('enforces pre-encode 2 MiB write guard on createTodo', () async {
      final FakeLocalStorageService storage = FakeLocalStorageService();
      final DateTime now = DateTime.utc(2026, 12, 10, 12, 0);
      // 340 tasks with 1,990 3-byte UTF-8 chars (~6,140 bytes each = ~2.08 MB).
      final String heavyNotes = '\u2603' * 1990;
      final List<Map<String, Object?>> seededItems =
          List<Map<String, Object?>>.generate(
            340,
            (int i) => TodoItem(
              id: 'todo_heavy_$i',
              title: 'Task $i',
              notes: heavyNotes,
              isCompleted: false,
              createdAt: now,
              updatedAt: now,
            ).toJson(),
          );
      final String validNearLimit = jsonEncode(<String, Object?>{
        'schemaVersion': 1,
        'items': seededItems,
      });
      check(utf8.encode(validNearLimit).length)
          .isLessOrEqual(TodoValidator.maxEnvelopeBytes);
      storage.seed(LocalTodoRepository.primaryStorageKey, validNearLimit);

      final LocalTodoRepository repo = LocalTodoRepository(storage: storage);
      TodoErrorCode? limitCode;
      for (int attempt = 0; attempt < 20; attempt++) {
        final Result<TodoItem> res = await repo.createTodo(
          title: 'Overflow $attempt',
          notes: heavyNotes,
        );
        if (res is Error<TodoItem>) {
          limitCode = (res.error as TodoException).code;
          break;
        }
      }
      check(limitCode).equals(TodoErrorCode.storageLimitReached);
    });

    test('enforces 1,000-item cap while allowing edit/toggle/delete at cap', () async {
      final FakeLocalStorageService storage = FakeLocalStorageService();
      final DateTime now = DateTime.utc(2026, 12, 10, 12, 0);
      final List<Map<String, Object?>> items =
          List<Map<String, Object?>>.generate(
            TodoValidator.maxItemCount,
            (int index) => TodoItem(
              id: 'todo_cap_$index',
              title: 'Task $index',
              notes: '',
              isCompleted: false,
              createdAt: now,
              updatedAt: now,
            ).toJson(),
          );
      storage.seed(
        LocalTodoRepository.primaryStorageKey,
        jsonEncode(<String, Object?>{'schemaVersion': 1, 'items': items}),
      );

      final LocalTodoRepository repo = LocalTodoRepository(storage: storage);

      // Creating or restoring past 1,000 fails with storageLimitReached.
      final Result<TodoItem> createAtCap = await repo.createTodo(
        title: 'One too many',
      );
      check(createAtCap)
          .isA<Error<TodoItem>>()
          .has('code', (Error<TodoItem> e) => (e.error as TodoException).code)
          .equals(TodoErrorCode.storageLimitReached);

      final Result<List<TodoItem>> restoreAtCap = await repo.restoreTodos(
        <TodoItem>[
          TodoItem(
            id: 'todo_extra_1001',
            title: 'Extra restore',
            notes: '',
            isCompleted: false,
            createdAt: now,
            updatedAt: now,
          ),
        ],
      );
      check(restoreAtCap)
          .isA<Error<List<TodoItem>>>()
          .has(
            'code',
            (Error<List<TodoItem>> e) => (e.error as TodoException).code,
          )
          .equals(TodoErrorCode.storageLimitReached);

      // Update, toggle, clearCompleted, and delete remain allowed at capacity!
      check(
        await repo.updateTodo(
          id: 'todo_cap_0',
          title: 'Updated at cap',
          notes: 'Still works',
        ),
      ).isA<Ok<TodoItem>>();
      check(await repo.toggleTodo('todo_cap_0')).isA<Ok<TodoItem>>();
      check(await repo.clearCompleted())
          .isA<Ok<List<TodoItem>>>()
          .has('cleared count', (Ok<List<TodoItem>> ok) => ok.value.length)
          .equals(1);
      check(await repo.deleteTodo('todo_cap_1')).isA<Ok<TodoItem>>();
    });

    test(
      'handles corruption non-destructively and prunes quarantine to max 3',
      () async {
        final FakeLocalStorageService storage = FakeLocalStorageService();
        int tick = 1000;
        final LocalTodoRepository repo = LocalTodoRepository(
          storage: storage,
          clock: () {
            tick += 1000;
            return DateTime.fromMillisecondsSinceEpoch(tick, isUtc: true);
          },
        );

        const String badPayload = '{"schemaVersion":2,"items":[]}';
        storage.seed(LocalTodoRepository.primaryStorageKey, badPayload);

        final Result<List<TodoItem>> readResult = await repo.fetchTodos();
        check(readResult)
            .isA<Error<List<TodoItem>>>()
            .has(
              'code',
              (Error<List<TodoItem>> e) => (e.error as TodoException).code,
            )
            .equals(TodoErrorCode.storageCorrupted);
        // Must NOT mutate or wipe storage on read!
        check(storage.rawEntries[LocalTodoRepository.primaryStorageKey])
            .equals(badPayload);

        // Perform 5 explicit resets and verify only the 3 newest quarantine keys stay.
        for (int i = 1; i <= 5; i++) {
          storage.seed(
            LocalTodoRepository.primaryStorageKey,
            'corrupt-payload-$i',
          );
          final Result<void> resetResult = await repo.resetCorruptedStorage();
          check(resetResult).isA<Ok<void>>();
        }

        final List<String> quarantineKeys =
            storage.rawEntries.keys
                .where(
                  (String k) =>
                      k.startsWith(LocalTodoRepository.corruptBackupPrefix),
                )
                .toList()
              ..sort();
        check(quarantineKeys.length).equals(TodoValidator.maxQuarantineBackups);
        final List<String> retainedPayloads = quarantineKeys
            .map((String k) => storage.rawEntries[k]!)
            .toList();
        check(retainedPayloads).deepEquals(<String>[
          'corrupt-payload-3',
          'corrupt-payload-4',
          'corrupt-payload-5',
        ]);

        // Primary store is now a valid empty v1 envelope.
        final Result<List<TodoItem>> afterReset = await repo.fetchTodos();
        check((afterReset as Ok<List<TodoItem>>).value).isEmpty;
      },
    );

    test(
      'resetCorruptedStorage bounds oversized quarantine payloads to 2 MiB',
      () async {
        final FakeLocalStorageService storage = FakeLocalStorageService();
        final LocalTodoRepository repo = LocalTodoRepository(storage: storage);

        storage.seed(
          LocalTodoRepository.primaryStorageKey,
          'z' * (TodoValidator.maxEnvelopeBytes + 4096),
        );
        final Result<void> resetResult = await repo.resetCorruptedStorage();
        check(resetResult).isA<Ok<void>>();

        final String quarantineKey = storage.rawEntries.keys.firstWhere(
          (String k) => k.startsWith(LocalTodoRepository.corruptBackupPrefix),
        );
        final String quarantined = storage.rawEntries[quarantineKey]!;
        check(utf8.encode(quarantined).length)
            .isLessOrEqual(TodoValidator.maxEnvelopeBytes);
      },
    );

    test(
      'FIFO write queue never poisons after an unexpected Dart Error',
      () async {
        final FakeLocalStorageService storage = FakeLocalStorageService();
        final LocalTodoRepository repo = LocalTodoRepository(storage: storage);

        bool failFirstWrite = true;
        storage.onWriteError = (String key, String value) {
          if (failFirstWrite) {
            failFirstWrite = false;
            // Intentionally throw a Dart Error (not Exception) to test non-poisoning.
            return StateError('Simulated platform crash');
          }
          return null;
        };

        final Future<Result<TodoItem>> firstWrite = repo.createTodo(
          title: 'First fails with Error',
        );
        final Future<Result<TodoItem>> secondWrite = repo.createTodo(
          title: 'Second succeeds cleanly',
        );

        final Result<TodoItem> firstResult = await firstWrite;
        final Result<TodoItem> secondResult = await secondWrite;

        check(firstResult)
            .isA<Error<TodoItem>>()
            .has('code', (Error<TodoItem> e) => (e.error as TodoException).code)
            .equals(TodoErrorCode.storageIoError);

        check(secondResult)
            .isA<Ok<TodoItem>>()
            .has('title', (Ok<TodoItem> ok) => ok.value.title)
            .equals('Second succeeds cleanly');

        final List<TodoItem> persisted =
            ((await repo.fetchTodos()) as Ok<List<TodoItem>>).value;
        check(persisted.length).equals(1);
        check(persisted.first.title).equals('Second succeeds cleanly');
      },
    );

    test('rejects malformed JSON, envelope key drift, duplicate IDs, and >1,000 items on read', () async {
      final FakeLocalStorageService storage = FakeLocalStorageService();
      final LocalTodoRepository repo = LocalTodoRepository(storage: storage);
      final String nowIso = DateTime.utc(2026, 12, 10, 12, 0).toIso8601String();
      final Map<String, Object?> validItem = <String, Object?>{
        'id': 'todo_dup_1',
        'title': 'Valid',
        'notes': '',
        'isCompleted': false,
        'createdAt': nowIso,
        'updatedAt': nowIso,
        'completedAt': null,
      };

      final List<String> corruptPayloads = <String>[
        '{not valid json',
        '[]',
        jsonEncode(<String, Object?>{'schemaVersion': 1}),
        jsonEncode(<String, Object?>{
          'schemaVersion': 1,
          'items': <Object?>[],
          'extra': true,
        }),
        jsonEncode(<String, Object?>{
          'schemaVersion': 1,
          'items': <Object?>[],
          '__proto__': <String, Object?>{},
        }),
        jsonEncode(<String, Object?>{
          'schemaVersion': '1',
          'items': <Object?>[],
        }),
        jsonEncode(<String, Object?>{
          'schemaVersion': 1.5,
          'items': <Object?>[],
        }),
        jsonEncode(<String, Object?>{
          'schemaVersion': true,
          'items': <Object?>[],
        }),
        jsonEncode(<String, Object?>{'schemaVersion': 1, 'items': 'bad'}),
        // Duplicate IDs inside envelope.
        jsonEncode(<String, Object?>{
          'schemaVersion': 1,
          'items': <Object?>[validItem, validItem],
        }),
        // > 1,000 items on read.
        jsonEncode(<String, Object?>{
          'schemaVersion': 1,
          'items': List<Map<String, Object?>>.generate(
            TodoValidator.maxItemCount + 1,
            (int i) => <String, Object?>{...validItem, 'id': 'todo_over_$i'},
          ),
        }),
      ];

      for (final String payload in corruptPayloads) {
        storage.seed(LocalTodoRepository.primaryStorageKey, payload);
        final Result<List<TodoItem>> result = await repo.fetchTodos();
        check(result)
            .isA<Error<List<TodoItem>>>()
            .has(
              'code',
              (Error<List<TodoItem>> e) => (e.error as TodoException).code,
            )
            .equals(TodoErrorCode.storageCorrupted);
        // Non-destructive read invariant: payload remains untouched.
        check(storage.rawEntries[LocalTodoRepository.primaryStorageKey])
            .equals(payload);
      }
    });

    test('serializes concurrent createTodo writes in FIFO order without lost updates', () async {
      final FakeLocalStorageService storage = FakeLocalStorageService();
      DateTime now = DateTime.utc(2026, 12, 10, 15, 0);
      final LocalTodoRepository repo = LocalTodoRepository(
        storage: storage,
        clock: () {
          now = now.add(const Duration(seconds: 1));
          return now;
        },
      );

      final List<Future<Result<TodoItem>>> pending =
          List<Future<Result<TodoItem>>>.generate(
            5,
            (int i) => repo.createTodo(title: 'Concurrent task $i'),
          );
      final List<Result<TodoItem>> results = await Future.wait(pending);
      for (final Result<TodoItem> result in results) {
        check(result).isA<Ok<TodoItem>>();
      }

      final List<TodoItem> persisted =
          ((await repo.fetchTodos()) as Ok<List<TodoItem>>).value;
      check(persisted.length).equals(5);
      // Newest createdAt sorts first (task 4 down to task 0).
      check(persisted.map((TodoItem i) => i.title).toList())
          .deepEquals(<String>[
            'Concurrent task 4',
            'Concurrent task 3',
            'Concurrent task 2',
            'Concurrent task 1',
            'Concurrent task 0',
          ]);
    });

    test('SharedPrefsLocalStorageService.isManagedKey restricts namespace strictly', () {
      check(SharedPrefsLocalStorageService.isManagedKey('todo_items_v1'))
          .isTrue;
      check(
        SharedPrefsLocalStorageService.isManagedKey(
          'todo_items_v1_corrupt_1765370000000',
        ),
      ).isTrue;
      check(SharedPrefsLocalStorageService.isManagedKey('other_app_key'))
          .isFalse;
      check(
        SharedPrefsLocalStorageService.isManagedKey(
          'todo_items_v1_corrupt_${'1' * 43}',
        ),
      ).isFalse;
      check(
        SharedPrefsLocalStorageService.isManagedKey(
          'todo_items_v1_corrupt_../bad',
        ),
      ).isFalse;
    });
  });
}
