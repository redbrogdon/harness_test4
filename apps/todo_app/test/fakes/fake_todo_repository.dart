import 'dart:async';

import 'package:todo_app/data/repositories/todo_repository.dart';
import 'package:todo_app/domain/models/todo_error.dart';
import 'package:todo_app/domain/models/todo_item.dart';
import 'package:todo_app/domain/models/todo_validator.dart';
import 'package:todo_app/utils/result.dart';

/// Stateful in-memory [TodoRepository] test double supporting deterministic
/// timestamps, error injection, and async completer gates (zero `mockito`).
final class FakeTodoRepository implements TodoRepository {
  /// Creates a [FakeTodoRepository] optionally pre-populated with [seedItems].
  FakeTodoRepository({
    List<TodoItem> seedItems = const <TodoItem>[],
    DateTime? initialClock,
  }) : _clock = (initialClock ?? DateTime.utc(2026, 12, 10, 14, 30)),
       _items = List<TodoItem>.of(seedItems)
         ..sort(TodoItem.compareDisplayOrder);

  final List<TodoItem> _items;
  DateTime _clock;
  int _idCounter = 1;

  /// Optional completer that pauses [fetchTodos] until completed by a test.
  Completer<void>? fetchGate;

  /// Optional completer that pauses [createTodo] until completed by a test.
  Completer<void>? createGate;

  /// Optional forced error returned by [fetchTodos].
  TodoException? fetchError;

  /// Optional forced error returned by [createTodo].
  TodoException? createError;

  /// Optional forced error returned by [updateTodo].
  TodoException? updateError;

  /// Optional forced error returned by [toggleTodo].
  TodoException? toggleError;

  /// Optional forced error returned by [deleteTodo].
  TodoException? deleteError;

  /// Optional forced error returned by [restoreTodos].
  TodoException? restoreError;

  /// Optional forced error returned by [clearCompleted].
  TodoException? clearCompletedError;

  /// Optional forced error returned by [resetCorruptedStorage].
  TodoException? resetError;

  /// Number of times [resetCorruptedStorage] was invoked.
  int resetCallCount = 0;

  /// Snapshot of stored items in canonical display order.
  List<TodoItem> get items => List<TodoItem>.unmodifiable(_items);

  DateTime _tick() {
    _clock = _clock.add(const Duration(seconds: 1));
    return _clock;
  }

  @override
  Future<Result<List<TodoItem>>> fetchTodos() async {
    if (fetchGate != null) {
      await fetchGate!.future;
    }
    if (fetchError != null) {
      return Result<List<TodoItem>>.error(fetchError!);
    }
    return Result<List<TodoItem>>.ok(List<TodoItem>.unmodifiable(_items));
  }

  @override
  Future<Result<TodoItem>> getTodoById(String id) async {
    if (!TodoValidator.isValidId(id)) {
      return const Result<TodoItem>.error(TodoException.notFound());
    }
    if (fetchError != null) {
      return Result<TodoItem>.error(fetchError!);
    }
    for (final TodoItem item in _items) {
      if (item.id == id) {
        return Result<TodoItem>.ok(item);
      }
    }
    return const Result<TodoItem>.error(TodoException.notFound());
  }

  @override
  Future<Result<TodoItem>> createTodo({
    required String title,
    String notes = '',
  }) async {
    if (createGate != null) {
      await createGate!.future;
    }
    if (createError != null) {
      return Result<TodoItem>.error(createError!);
    }
    try {
      final String validTitle = TodoValidator.validateTitle(
        title,
        isFromStorage: false,
      );
      final String validNotes = TodoValidator.validateNotes(notes);
      final DateTime now = _tick();
      final TodoItem created = TodoItem(
        id: 'todo_fake_${_idCounter++}',
        title: validTitle,
        notes: validNotes,
        isCompleted: false,
        createdAt: now,
        updatedAt: now,
      );
      _items
        ..add(created)
        ..sort(TodoItem.compareDisplayOrder);
      return Result<TodoItem>.ok(created);
    } on TodoException catch (exception) {
      return Result<TodoItem>.error(exception);
    }
  }

  @override
  Future<Result<TodoItem>> updateTodo({
    required String id,
    required String title,
    required String notes,
  }) async {
    if (updateError != null) {
      return Result<TodoItem>.error(updateError!);
    }
    try {
      final String validTitle = TodoValidator.validateTitle(
        title,
        isFromStorage: false,
      );
      final String validNotes = TodoValidator.validateNotes(notes);
      final int index = _items.indexWhere((TodoItem item) => item.id == id);
      if (index == -1) {
        return const Result<TodoItem>.error(TodoException.notFound());
      }
      final TodoItem updated = _items[index].copyWith(
        title: validTitle,
        notes: validNotes,
        updatedAt: _tick(),
      );
      _items
        ..[index] = updated
        ..sort(TodoItem.compareDisplayOrder);
      return Result<TodoItem>.ok(updated);
    } on TodoException catch (exception) {
      return Result<TodoItem>.error(exception);
    }
  }

  @override
  Future<Result<TodoItem>> toggleTodo(String id) async {
    if (toggleError != null) {
      return Result<TodoItem>.error(toggleError!);
    }
    final int index = _items.indexWhere((TodoItem item) => item.id == id);
    if (index == -1) {
      return const Result<TodoItem>.error(TodoException.notFound());
    }
    final TodoItem existing = _items[index];
    final DateTime now = _tick();
    final bool nextCompleted = !existing.isCompleted;
    final TodoItem toggled = existing.copyWith(
      isCompleted: nextCompleted,
      updatedAt: now,
      completedAt: nextCompleted ? now : null,
      clearCompletedAt: !nextCompleted,
    );
    _items
      ..[index] = toggled
      ..sort(TodoItem.compareDisplayOrder);
    return Result<TodoItem>.ok(toggled);
  }

  @override
  Future<Result<TodoItem>> deleteTodo(String id) async {
    if (deleteError != null) {
      return Result<TodoItem>.error(deleteError!);
    }
    final int index = _items.indexWhere((TodoItem item) => item.id == id);
    if (index == -1) {
      return const Result<TodoItem>.error(TodoException.notFound());
    }
    final TodoItem removed = _items.removeAt(index);
    return Result<TodoItem>.ok(removed);
  }

  @override
  Future<Result<List<TodoItem>>> restoreTodos(List<TodoItem> items) async {
    if (restoreError != null) {
      return Result<List<TodoItem>>.error(restoreError!);
    }
    final Set<String> existingIds = _items.map((TodoItem i) => i.id).toSet();
    final List<TodoItem> added = <TodoItem>[];
    for (final TodoItem item in items) {
      if (existingIds.add(item.id)) {
        _items.add(item);
        added.add(item);
      }
    }
    _items.sort(TodoItem.compareDisplayOrder);
    return Result<List<TodoItem>>.ok(List<TodoItem>.unmodifiable(added));
  }

  @override
  Future<Result<List<TodoItem>>> clearCompleted() async {
    if (clearCompletedError != null) {
      return Result<List<TodoItem>>.error(clearCompletedError!);
    }
    final List<TodoItem> removed = _items
        .where((TodoItem item) => item.isCompleted)
        .toList(growable: false);
    _items.removeWhere((TodoItem item) => item.isCompleted);
    return Result<List<TodoItem>>.ok(List<TodoItem>.unmodifiable(removed));
  }

  @override
  Future<Result<void>> resetCorruptedStorage() async {
    resetCallCount += 1;
    if (resetError != null) {
      return Result<void>.error(resetError!);
    }
    fetchError = null;
    _items.clear();
    return const Result<void>.ok(null);
  }
}
