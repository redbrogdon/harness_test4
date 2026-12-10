import 'package:checks/checks.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:todo_app/domain/models/todo_error.dart';
import 'package:todo_app/domain/models/todo_filter.dart';
import 'package:todo_app/domain/models/todo_item.dart';
import 'package:todo_app/domain/models/todo_validator.dart';

void main() {
  group('TodoFilter', () {
    test('normalizes valid, missing, and unknown query strings safely', () {
      check(TodoFilter.fromQuery('all')).equals(TodoFilter.all);
      check(TodoFilter.fromQuery('active')).equals(TodoFilter.active);
      check(TodoFilter.fromQuery('COMPLETED')).equals(TodoFilter.completed);
      check(TodoFilter.fromQuery('  active  ')).equals(TodoFilter.active);
      check(TodoFilter.fromQuery(null)).equals(TodoFilter.all);
      check(TodoFilter.fromQuery('')).equals(TodoFilter.all);
      check(TodoFilter.fromQuery('archived')).equals(TodoFilter.all);
      check(TodoFilter.active.queryValue).equals('active');
      check(TodoFilter.completed.queryValue).equals('completed');
    });
  });

  group('TodoValidator', () {
    test('accepts valid IDs and rejects malformed or reserved route IDs', () {
      check(TodoValidator.isValidId('todo_0196a1b2c3d4_8f3a1b2c9d0e4f5a'))
          .isTrue;
      check(TodoValidator.isValidId('a' * 64)).isTrue;
      check(TodoValidator.isValidId('')).isFalse;
      check(TodoValidator.isValidId('a' * 65)).isFalse;
      check(TodoValidator.isValidId('bad id')).isFalse;
      check(TodoValidator.isValidId('../etc')).isFalse;
      check(TodoValidator.isValidId('new')).isFalse;
      check(TodoValidator.isValidId('create')).isFalse;
      check(TodoValidator.isValidId('edit')).isFalse;
      check(TodoValidator.isValidId('dev')).isFalse;
      check(TodoValidator.isValidId('NEW')).isFalse;
    });

    test('normalizes and validates titles on input and from storage', () {
      check(TodoValidator.normalizeTitleInput('  Buy\r\nmilk\tand\neggs  '))
          .equals('Buy milk and eggs');
      check(TodoValidator.validateTitle('  Buy\tmilk  ', isFromStorage: false))
          .equals('Buy milk');
      check(TodoValidator.validateTitle('a' * 120, isFromStorage: false))
          .equals('a' * 120);

      check(() => TodoValidator.validateTitle('   ', isFromStorage: false))
          .throws<TodoException>()
        ..has(
          'code',
          (TodoException e) => e.code,
        ).equals(TodoErrorCode.validationFailed)
        ..has(
          'userMessage',
          (TodoException e) => e.userMessage,
        ).equals(TodoErrorMessages.invalidTitle);

      check(() => TodoValidator.validateTitle('a' * 121, isFromStorage: false))
          .throws<TodoException>()
          .has('code', (TodoException e) => e.code)
          .equals(TodoErrorCode.validationFailed);

      check(
            () => TodoValidator.validateTitle(
              'bad\u0000title',
              isFromStorage: false,
            ),
          )
          .throws<TodoException>()
          .has('code', (TodoException e) => e.code)
          .equals(TodoErrorCode.validationFailed);

      check(
            () =>
                TodoValidator.validateTitle(' untrimmed ', isFromStorage: true),
          )
          .throws<TodoException>()
          .has('code', (TodoException e) => e.code)
          .equals(TodoErrorCode.storageCorrupted);
    });

    test('validates multi-line notes and rejects forbidden control chars', () {
      check(TodoValidator.validateNotes('  Line 1\nLine 2\titem  '))
          .equals('Line 1\nLine 2\titem');
      check(TodoValidator.validateNotes('a' * 2000)).equals('a' * 2000);

      check(() => TodoValidator.validateNotes('a' * 2001))
          .throws<TodoException>()
        ..has(
          'code',
          (TodoException e) => e.code,
        ).equals(TodoErrorCode.validationFailed)
        ..has(
          'userMessage',
          (TodoException e) => e.userMessage,
        ).equals(TodoErrorMessages.invalidNotes);

      check(() => TodoValidator.validateNotes('bad\u0000note'))
          .throws<TodoException>()
          .has('code', (TodoException e) => e.code)
          .equals(TodoErrorCode.validationFailed);
    });
  });

  group('TodoItem', () {
    final DateTime t1 = DateTime.utc(2026, 12, 10, 10, 0);
    final DateTime t2 = DateTime.utc(2026, 12, 10, 11, 0);
    final DateTime t3 = DateTime.utc(2026, 12, 10, 12, 0);

    test('sorts active createdAt DESC, completed completedAt DESC, id ASC', () {
      final TodoItem activeOld = TodoItem(
        id: 'todo_b',
        title: 'Active old',
        notes: '',
        isCompleted: false,
        createdAt: t1,
        updatedAt: t1,
      );
      final TodoItem activeNewB = TodoItem(
        id: 'todo_b_same',
        title: 'Active new B',
        notes: '',
        isCompleted: false,
        createdAt: t2,
        updatedAt: t2,
      );
      final TodoItem activeNewA = TodoItem(
        id: 'todo_a_same',
        title: 'Active new A',
        notes: '',
        isCompleted: false,
        createdAt: t2,
        updatedAt: t2,
      );
      final TodoItem doneOld = TodoItem(
        id: 'todo_done_1',
        title: 'Done old',
        notes: '',
        isCompleted: true,
        createdAt: t1,
        updatedAt: t2,
        completedAt: t2,
      );
      final TodoItem doneNew = TodoItem(
        id: 'todo_done_2',
        title: 'Done new',
        notes: '',
        isCompleted: true,
        createdAt: t1,
        updatedAt: t3,
        completedAt: t3,
      );

      final List<TodoItem> sorted = <TodoItem>[
        doneOld,
        activeOld,
        doneNew,
        activeNewB,
        activeNewA,
      ]..sort(TodoItem.compareDisplayOrder);

      check(sorted.map((TodoItem i) => i.id).toList()).deepEquals(<String>[
        'todo_a_same',
        'todo_b_same',
        'todo_b',
        'todo_done_2',
        'todo_done_1',
      ]);
    });

    test('round-trips JSON and tolerates device clock skew on updatedAt', () {
      final Map<String, Object?> skewedJson = <String, Object?>{
        'id': 'todo_skew_1',
        'title': 'Clock skewed task',
        'notes': 'Line 1\nLine 2',
        'isCompleted': false,
        'createdAt': t2.toIso8601String(),
        'updatedAt': t1.toIso8601String(),
        'completedAt': null,
      };

      final TodoItem item = TodoItem.fromJson(skewedJson);
      check(item.id).equals('todo_skew_1');
      check(item.updatedAt).equals(t1);
      check(item.createdAt).equals(t2);
      check(item.toJson()).deepEquals(skewedJson);
    });

    test(
      'rejects forbidden prototype keys, extra keys, and mismatched state',
      () {
        final Map<String, Object?> base = <String, Object?>{
          'id': 'todo_ok_1',
          'title': 'Valid title',
          'notes': '',
          'isCompleted': false,
          'createdAt': t1.toIso8601String(),
          'updatedAt': t1.toIso8601String(),
          'completedAt': null,
        };

        for (final String badKey in <String>[
          '__proto__',
          'constructor',
          'prototype',
          'extraField',
        ]) {
          final Map<String, Object?> poisoned = Map<String, Object?>.of(base)
            ..[badKey] = 'injected';
          check(() => TodoItem.fromJson(poisoned))
              .throws<TodoException>()
              .has('code', (TodoException e) => e.code)
              .equals(TodoErrorCode.storageCorrupted);
        }

        // Active task with non-null completedAt.
        final Map<String, Object?> activeWithCompleted =
            Map<String, Object?>.of(base)
              ..['completedAt'] = t2.toIso8601String();
        check(() => TodoItem.fromJson(activeWithCompleted))
            .throws<TodoException>()
            .has('code', (TodoException e) => e.code)
            .equals(TodoErrorCode.storageCorrupted);

        // Completed task with null completedAt.
        final Map<String, Object?> completedWithoutTimestamp =
            Map<String, Object?>.of(base)..['isCompleted'] = true;
        check(() => TodoItem.fromJson(completedWithoutTimestamp))
            .throws<TodoException>()
            .has('code', (TodoException e) => e.code)
            .equals(TodoErrorCode.storageCorrupted);

        // Non-UTC timestamp (no Z or offset).
        final Map<String, Object?> localOnlyTimestamp = Map<String, Object?>.of(
          base,
        )..['createdAt'] = '2026-12-10T10:00:00.000';
        check(() => TodoItem.fromJson(localOnlyTimestamp))
            .throws<TodoException>()
            .has('code', (TodoException e) => e.code)
            .equals(TodoErrorCode.storageCorrupted);
      },
    );
  });
}
