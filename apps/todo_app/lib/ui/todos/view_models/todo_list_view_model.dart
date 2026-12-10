import 'package:flutter/foundation.dart';

import '../../../data/repositories/todo_repository.dart';
import '../../../domain/models/todo_error.dart';
import '../../../domain/models/todo_filter.dart';
import '../../../domain/models/todo_item.dart';
import '../../../utils/command.dart';
import '../../../utils/result.dart';

/// Input payload for creating a new task via [TodoListViewModel.createTodo].
typedef CreateTodoInput = ({String title, String notes});

/// Input payload for updating an existing task via [TodoListViewModel.updateTodo].
typedef UpdateTodoInput = ({String id, String title, String notes});

/// Observable MVVM ViewModel managing the local Todo list, active filter,
/// derived counters, typed error states, and disposal-safe [Command] actions.
final class TodoListViewModel extends ChangeNotifier {
  /// Creates a [TodoListViewModel] backed by [_repository].
  TodoListViewModel({required this._repository}) {
    loadTodos = Command0<List<TodoItem>>(_loadTodos);
    createTodo = Command1<TodoItem, CreateTodoInput>(_createTodo);
    updateTodo = Command1<TodoItem, UpdateTodoInput>(_updateTodo);
    toggleTodo = Command1<TodoItem, String>(_toggleTodo);
    deleteTodo = Command1<TodoItem, String>(_deleteTodo);
    restoreTodos = Command1<List<TodoItem>, List<TodoItem>>(_restoreTodos);
    clearCompleted = Command0<List<TodoItem>>(_clearCompleted);
    resetCorruptedStorage = Command0<void>(_resetCorruptedStorage);

    loadTodos.addListener(_notifySafe);
  }

  final TodoRepository _repository;

  List<TodoItem> _todos = <TodoItem>[];
  TodoFilter _filter = TodoFilter.all;
  bool _hasLoadedOnce = false;
  TodoException? _loadError;
  bool _disposed = false;

  /// Loads and sorts all stored todos from [_repository].
  late final Command0<List<TodoItem>> loadTodos;

  /// Creates and persists a new task.
  late final Command1<TodoItem, CreateTodoInput> createTodo;

  /// Updates title and notes on an existing task.
  late final Command1<TodoItem, UpdateTodoInput> updateTodo;

  /// Toggles completion state on an existing task.
  late final Command1<TodoItem, String> toggleTodo;

  /// Deletes a single task, returning its snapshot for Undo.
  late final Command1<TodoItem, String> deleteTodo;

  /// Re-inserts previously deleted snapshots idempotently for Undo.
  late final Command1<List<TodoItem>, List<TodoItem>> restoreTodos;

  /// Clears all completed tasks, returning removed snapshots for Undo.
  late final Command0<List<TodoItem>> clearCompleted;

  /// Quarantines corrupted local storage and initializes a clean v1 store.
  late final Command0<void> resetCorruptedStorage;

  /// All stored tasks sorted in canonical display order.
  List<TodoItem> get allTodos => List<TodoItem>.unmodifiable(_todos);

  /// Currently active list filter (`all`, `active`, or `completed`).
  TodoFilter get filter => _filter;

  /// Whether the very first local storage load is still resolving.
  bool get isInitialLoading => !_hasLoadedOnce && loadTodos.running;

  /// Whether at least one load attempt has completed.
  bool get hasLoadedOnce => _hasLoadedOnce;

  /// Latest load-level [TodoException] (e.g., corruption or read I/O failure).
  TodoException? get loadError => _loadError;

  /// Whether local persistence is currently in a non-destructive corrupted state.
  bool get isStorageCorrupted =>
      _loadError?.code == TodoErrorCode.storageCorrupted;

  /// Total number of stored tasks.
  int get totalCount => _todos.length;

  /// Number of incomplete tasks.
  int get activeCount =>
      _todos.where((TodoItem item) => !item.isCompleted).length;

  /// Number of completed tasks.
  int get completedCount =>
      _todos.where((TodoItem item) => item.isCompleted).length;

  /// Tasks matching the current [filter], preserving canonical sort order.
  List<TodoItem> get filteredTodos {
    return switch (_filter) {
      TodoFilter.all => List<TodoItem>.unmodifiable(_todos),
      TodoFilter.active => List<TodoItem>.unmodifiable(
        _todos.where((TodoItem item) => !item.isCompleted),
      ),
      TodoFilter.completed => List<TodoItem>.unmodifiable(
        _todos.where((TodoItem item) => item.isCompleted),
      ),
    };
  }

  /// Looks up a loaded task by [id], or returns `null` if absent.
  TodoItem? todoById(String id) {
    for (final TodoItem item in _todos) {
      if (item.id == id) {
        return item;
      }
    }
    return null;
  }

  /// Updates the active [TodoFilter] and notifies listeners when changed.
  void setFilter(TodoFilter nextFilter) {
    if (_filter == nextFilter || _disposed) {
      return;
    }
    _filter = nextFilter;
    _notifySafe();
  }

  /// Synchronizes [filter] from route state during widget initialization or
  /// updates without notifying listeners synchronously during a build pass.
  void syncFilterFromRoute(TodoFilter nextFilter) {
    if (_disposed) {
      return;
    }
    _filter = nextFilter;
  }

  /// Extracts a typed [TodoException] from a failed [Result], normalizing any
  /// unexpected [Exception] to [TodoException.storageIoError].
  static TodoException extractException<T>(Error<T> errorResult) {
    final Exception raw = errorResult.error;
    if (raw is TodoException) {
      return raw;
    }
    return TodoException.storageIoError(debugDetail: raw.toString());
  }

  Future<Result<List<TodoItem>>> _loadTodos() async {
    final Result<List<TodoItem>> result = await _repository.fetchTodos();
    if (_disposed) {
      return result;
    }

    _hasLoadedOnce = true;
    switch (result) {
      case Ok<List<TodoItem>>(value: final List<TodoItem> items):
        _todos = List<TodoItem>.of(items)..sort(TodoItem.compareDisplayOrder);
        _loadError = null;
      case Error<List<TodoItem>>():
        _loadError = extractException(result);
    }
    _notifySafe();
    return result;
  }

  Future<Result<TodoItem>> _createTodo(CreateTodoInput input) async {
    final Result<TodoItem> result = await _repository.createTodo(
      title: input.title,
      notes: input.notes,
    );
    if (_disposed) {
      return result;
    }

    switch (result) {
      case Ok<TodoItem>(value: final TodoItem created):
        _todos = <TodoItem>[..._todos, created]
          ..sort(TodoItem.compareDisplayOrder);
        _hasLoadedOnce = true;
        _loadError = null;
        _notifySafe();
      case Error<TodoItem>():
        _handleMutationError(extractException(result));
    }
    return result;
  }

  Future<Result<TodoItem>> _updateTodo(UpdateTodoInput input) async {
    final Result<TodoItem> result = await _repository.updateTodo(
      id: input.id,
      title: input.title,
      notes: input.notes,
    );
    if (_disposed) {
      return result;
    }

    switch (result) {
      case Ok<TodoItem>(value: final TodoItem updated):
        _replaceOrInsert(updated);
        _loadError = null;
        _notifySafe();
      case Error<TodoItem>():
        _handleMutationError(extractException(result));
    }
    return result;
  }

  Future<Result<TodoItem>> _toggleTodo(String id) async {
    final Result<TodoItem> result = await _repository.toggleTodo(id);
    if (_disposed) {
      return result;
    }

    switch (result) {
      case Ok<TodoItem>(value: final TodoItem toggled):
        _replaceOrInsert(toggled);
        _loadError = null;
        _notifySafe();
      case Error<TodoItem>():
        _handleMutationError(extractException(result));
    }
    return result;
  }

  Future<Result<TodoItem>> _deleteTodo(String id) async {
    final Result<TodoItem> result = await _repository.deleteTodo(id);
    if (_disposed) {
      return result;
    }

    switch (result) {
      case Ok<TodoItem>(value: final TodoItem removed):
        _todos = _todos
            .where((TodoItem item) => item.id != removed.id)
            .toList(growable: false);
        _loadError = null;
        _notifySafe();
      case Error<TodoItem>():
        _handleMutationError(extractException(result));
    }
    return result;
  }

  Future<Result<List<TodoItem>>> _restoreTodos(List<TodoItem> items) async {
    final Result<List<TodoItem>> result = await _repository.restoreTodos(items);
    if (_disposed) {
      return result;
    }

    switch (result) {
      case Ok<List<TodoItem>>(value: final List<TodoItem> restored):
        if (restored.isNotEmpty) {
          final Set<String> existingIds = _todos
              .map((TodoItem item) => item.id)
              .toSet();
          final List<TodoItem> merged = <TodoItem>[
            ..._todos,
            ...restored.where(
              (TodoItem item) => !existingIds.contains(item.id),
            ),
          ]..sort(TodoItem.compareDisplayOrder);
          _todos = merged;
        }
        _loadError = null;
        _notifySafe();
      case Error<List<TodoItem>>():
        _handleMutationError(extractException(result));
    }
    return result;
  }

  Future<Result<List<TodoItem>>> _clearCompleted() async {
    final Result<List<TodoItem>> result = await _repository.clearCompleted();
    if (_disposed) {
      return result;
    }

    switch (result) {
      case Ok<List<TodoItem>>():
        _todos = _todos
            .where((TodoItem item) => !item.isCompleted)
            .toList(growable: false);
        _loadError = null;
        _notifySafe();
      case Error<List<TodoItem>>():
        _handleMutationError(extractException(result));
    }
    return result;
  }

  Future<Result<void>> _resetCorruptedStorage() async {
    final Result<void> result = await _repository.resetCorruptedStorage();
    if (_disposed) {
      return result;
    }

    switch (result) {
      case Ok<void>():
        _todos = <TodoItem>[];
        _hasLoadedOnce = true;
        _loadError = null;
        _notifySafe();
      case Error<void>():
        _handleMutationError(extractException(result));
    }
    return result;
  }

  void _replaceOrInsert(TodoItem updated) {
    final List<TodoItem> next = List<TodoItem>.of(_todos);
    final int index = next.indexWhere((TodoItem item) => item.id == updated.id);
    if (index == -1) {
      next.add(updated);
    } else {
      next[index] = updated;
    }
    next.sort(TodoItem.compareDisplayOrder);
    _todos = next;
  }

  void _handleMutationError(TodoException exception) {
    if (exception.code == TodoErrorCode.storageCorrupted) {
      _loadError = exception;
      _notifySafe();
    }
  }

  void _notifySafe() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    loadTodos.removeListener(_notifySafe);
    loadTodos.dispose();
    createTodo.dispose();
    updateTodo.dispose();
    toggleTodo.dispose();
    deleteTodo.dispose();
    restoreTodos.dispose();
    clearCompleted.dispose();
    resetCorruptedStorage.dispose();
    super.dispose();
  }
}
