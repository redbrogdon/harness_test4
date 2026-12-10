import 'dart:async';
import 'dart:convert';
import 'dart:math';

import '../../domain/models/todo_error.dart';
import '../../domain/models/todo_item.dart';
import '../../domain/models/todo_validator.dart';
import '../../utils/result.dart';
import '../services/local_storage_service.dart';

/// Single source of truth for reading and mutating local [TodoItem] records.
abstract interface class TodoRepository {
  /// Loads and sorts all stored todos, returning [TodoErrorCode.storageCorrupted]
  /// without mutating storage if persisted bytes fail validation.
  Future<Result<List<TodoItem>>> fetchTodos();

  /// Fetches a single todo by [id], or [TodoErrorCode.notFound] if absent.
  Future<Result<TodoItem>> getTodoById(String id);

  /// Validates and persists a new incomplete todo.
  Future<Result<TodoItem>> createTodo({
    required String title,
    String notes = '',
  });

  /// Updates [title] and [notes] on an existing todo, refreshing `updatedAt`.
  Future<Result<TodoItem>> updateTodo({
    required String id,
    required String title,
    required String notes,
  });

  /// Toggles `isCompleted` on [id], setting or clearing `completedAt`.
  Future<Result<TodoItem>> toggleTodo(String id);

  /// Deletes [id] and returns the removed snapshot for Undo support.
  Future<Result<TodoItem>> deleteTodo(String id);

  /// Re-inserts previously deleted snapshots (idempotent by `id`) for Undo.
  Future<Result<List<TodoItem>>> restoreTodos(List<TodoItem> items);

  /// Deletes all completed todos and returns the removed snapshots for Undo.
  Future<Result<List<TodoItem>>> clearCompleted();

  /// Quarantines any unreadable raw payload (up to 3 retained backups) and
  /// initializes an empty v1 store after explicit user confirmation.
  Future<Result<void>> resetCorruptedStorage();
}

/// On-device [TodoRepository] backed by a versioned v1 JSON envelope stored
/// via [LocalStorageService], enforcing byte/item safety caps, non-destructive
/// corruption recovery, and a non-poisoning serialized FIFO write queue.
final class LocalTodoRepository implements TodoRepository {
  /// Creates a [LocalTodoRepository] using [_storage], optional UTC [clock],
  /// and optional [_idGenerator] (defaults to [Random.secure] v1 IDs).
  LocalTodoRepository({
    required this._storage,
    DateTime Function()? clock,
    this._idGenerator,
  }) : _clock = clock ?? _defaultUtcClock;

  /// Primary storage key for the versioned v1 JSON envelope.
  static const String primaryStorageKey =
      SharedPrefsLocalStorageService.primaryStorageKey;

  /// Key prefix for quarantined corrupted payloads.
  static const String corruptBackupPrefix =
      SharedPrefsLocalStorageService.corruptBackupPrefix;

  /// Supported schema version stored inside the v1 JSON envelope.
  static const int currentSchemaVersion = 1;

  static const Set<String> _envelopeKeys = <String>{'schemaVersion', 'items'};

  final LocalStorageService _storage;
  final DateTime Function() _clock;
  final String Function()? _idGenerator;
  final Random _secureRandom = Random.secure();

  Future<void> _writeQueue = Future<void>.value();

  static DateTime _defaultUtcClock() => DateTime.now().toUtc();

  String _generateTodoId() {
    final String Function()? customGenerator = _idGenerator;
    if (customGenerator != null) {
      return customGenerator();
    }

    final int epochMs = _clock().toUtc().millisecondsSinceEpoch;
    final String rawHex = epochMs.toRadixString(16);
    final String timestampHex = rawHex.length >= 12
        ? rawHex.substring(rawHex.length - 12)
        : rawHex.padLeft(12, '0');

    final StringBuffer randomHex = StringBuffer();
    for (int i = 0; i < 8; i++) {
      randomHex.write(
        _secureRandom.nextInt(256).toRadixString(16).padLeft(2, '0'),
      );
    }
    return 'todo_${timestampHex}_$randomHex';
  }

  /// Chains mutating storage operations through a single FIFO queue.
  ///
  /// Catches `on Object` so any unexpected runtime `Error` completes cleanly
  /// for the caller without poisoning subsequent queued writes.
  Future<Result<T>> _enqueueWrite<T>(Future<Result<T>> Function() operation) {
    final Completer<Result<T>> completer = Completer<Result<T>>();
    _writeQueue = _writeQueue.then((_) async {
      try {
        final Result<T> result = await operation();
        completer.complete(result);
      } on TodoException catch (exception) {
        completer.complete(Result<T>.error(exception));
      } on Object catch (error) {
        completer.complete(
          Result<T>.error(
            TodoException.storageIoError(debugDetail: error.toString()),
          ),
        );
      }
    });
    return completer.future;
  }

  @override
  Future<Result<List<TodoItem>>> fetchTodos() async {
    await _writeQueue;
    try {
      final List<TodoItem> items = await _readAndValidateItems();
      return Result<List<TodoItem>>.ok(List<TodoItem>.unmodifiable(items));
    } on TodoException catch (exception) {
      return Result<List<TodoItem>>.error(exception);
    } on Object catch (error) {
      return Result<List<TodoItem>>.error(
        TodoException.storageIoError(debugDetail: error.toString()),
      );
    }
  }

  @override
  Future<Result<TodoItem>> getTodoById(String id) async {
    if (!TodoValidator.isValidId(id)) {
      return const Result<TodoItem>.error(
        TodoException.notFound(debugDetail: 'Requested todo ID is invalid.'),
      );
    }

    await _writeQueue;
    try {
      final List<TodoItem> items = await _readAndValidateItems();
      for (final TodoItem item in items) {
        if (item.id == id) {
          return Result<TodoItem>.ok(item);
        }
      }
      return const Result<TodoItem>.error(TodoException.notFound());
    } on TodoException catch (exception) {
      return Result<TodoItem>.error(exception);
    } on Object catch (error) {
      return Result<TodoItem>.error(
        TodoException.storageIoError(debugDetail: error.toString()),
      );
    }
  }

  @override
  Future<Result<TodoItem>> createTodo({
    required String title,
    String notes = '',
  }) async {
    final String validatedTitle;
    final String validatedNotes;
    try {
      validatedTitle = TodoValidator.validateTitle(title, isFromStorage: false);
      validatedNotes = TodoValidator.validateNotes(notes);
    } on TodoException catch (exception) {
      return Result<TodoItem>.error(exception);
    }

    return _enqueueWrite<TodoItem>(() async {
      final List<TodoItem> items = await _readAndValidateItems();
      if (items.length >= TodoValidator.maxItemCount) {
        return const Result<TodoItem>.error(
          TodoException.storageLimitReached(
            debugDetail: 'Cannot exceed 1,000 stored items.',
          ),
        );
      }

      final Set<String> existingIds = items.map((TodoItem i) => i.id).toSet();
      String newId = _generateTodoId();
      while (existingIds.contains(newId) || !TodoValidator.isValidId(newId)) {
        newId = _generateTodoId();
      }

      final DateTime now = _clock().toUtc();
      final TodoItem created = TodoItem(
        id: newId,
        title: validatedTitle,
        notes: validatedNotes,
        isCompleted: false,
        createdAt: now,
        updatedAt: now,
      );

      final List<TodoItem> updated = <TodoItem>[...items, created]
        ..sort(TodoItem.compareDisplayOrder);
      await _writeValidatedItems(updated);
      return Result<TodoItem>.ok(created);
    });
  }

  @override
  Future<Result<TodoItem>> updateTodo({
    required String id,
    required String title,
    required String notes,
  }) async {
    final String validatedTitle;
    final String validatedNotes;
    try {
      validatedTitle = TodoValidator.validateTitle(title, isFromStorage: false);
      validatedNotes = TodoValidator.validateNotes(notes);
    } on TodoException catch (exception) {
      return Result<TodoItem>.error(exception);
    }

    if (!TodoValidator.isValidId(id)) {
      return const Result<TodoItem>.error(
        TodoException.notFound(debugDetail: 'Target todo ID is invalid.'),
      );
    }

    return _enqueueWrite<TodoItem>(() async {
      final List<TodoItem> items = await _readAndValidateItems();
      final int index = items.indexWhere((TodoItem item) => item.id == id);
      if (index == -1) {
        return const Result<TodoItem>.error(TodoException.notFound());
      }

      final DateTime now = _clock().toUtc();
      final TodoItem updatedItem = items[index].copyWith(
        title: validatedTitle,
        notes: validatedNotes,
        updatedAt: now,
      );

      final List<TodoItem> updatedList = List<TodoItem>.of(items)
        ..[index] = updatedItem
        ..sort(TodoItem.compareDisplayOrder);
      await _writeValidatedItems(updatedList);
      return Result<TodoItem>.ok(updatedItem);
    });
  }

  @override
  Future<Result<TodoItem>> toggleTodo(String id) async {
    if (!TodoValidator.isValidId(id)) {
      return const Result<TodoItem>.error(
        TodoException.notFound(debugDetail: 'Target todo ID is invalid.'),
      );
    }

    return _enqueueWrite<TodoItem>(() async {
      final List<TodoItem> items = await _readAndValidateItems();
      final int index = items.indexWhere((TodoItem item) => item.id == id);
      if (index == -1) {
        return const Result<TodoItem>.error(TodoException.notFound());
      }

      final TodoItem existing = items[index];
      final DateTime now = _clock().toUtc();
      final bool nextCompleted = !existing.isCompleted;
      final TodoItem toggled = existing.copyWith(
        isCompleted: nextCompleted,
        updatedAt: now,
        completedAt: nextCompleted ? now : null,
        clearCompletedAt: !nextCompleted,
      );

      final List<TodoItem> updatedList = List<TodoItem>.of(items)
        ..[index] = toggled
        ..sort(TodoItem.compareDisplayOrder);
      await _writeValidatedItems(updatedList);
      return Result<TodoItem>.ok(toggled);
    });
  }

  @override
  Future<Result<TodoItem>> deleteTodo(String id) async {
    if (!TodoValidator.isValidId(id)) {
      return const Result<TodoItem>.error(
        TodoException.notFound(debugDetail: 'Target todo ID is invalid.'),
      );
    }

    return _enqueueWrite<TodoItem>(() async {
      final List<TodoItem> items = await _readAndValidateItems();
      final int index = items.indexWhere((TodoItem item) => item.id == id);
      if (index == -1) {
        return const Result<TodoItem>.error(TodoException.notFound());
      }

      final List<TodoItem> updatedList = List<TodoItem>.of(items);
      final TodoItem removed = updatedList.removeAt(index);
      await _writeValidatedItems(updatedList);
      return Result<TodoItem>.ok(removed);
    });
  }

  @override
  Future<Result<List<TodoItem>>> restoreTodos(List<TodoItem> items) async {
    if (items.isEmpty) {
      return const Result<List<TodoItem>>.ok(<TodoItem>[]);
    }

    // Validate caller-provided snapshots before entering the write queue.
    final List<TodoItem> sanitized = <TodoItem>[];
    final Set<String> seenInputIds = <String>{};
    try {
      for (final TodoItem candidate in items) {
        if (!TodoValidator.isValidId(candidate.id)) {
          return const Result<List<TodoItem>>.error(
            TodoException.validationTitle(
              debugDetail: 'Cannot restore a todo with an invalid ID.',
            ),
          );
        }
        final String validTitle = TodoValidator.validateTitle(
          candidate.title,
          isFromStorage: false,
        );
        final String validNotes = TodoValidator.validateNotes(candidate.notes);
        if (candidate.isCompleted && candidate.completedAt == null) {
          return const Result<List<TodoItem>>.error(
            TodoException.validationTitle(
              debugDetail: 'Completed restored item is missing completedAt.',
            ),
          );
        }
        if (!candidate.isCompleted && candidate.completedAt != null) {
          return const Result<List<TodoItem>>.error(
            TodoException.validationTitle(
              debugDetail: 'Active restored item must not have completedAt.',
            ),
          );
        }
        if (seenInputIds.add(candidate.id)) {
          sanitized.add(
            TodoItem(
              id: candidate.id,
              title: validTitle,
              notes: validNotes,
              isCompleted: candidate.isCompleted,
              createdAt: candidate.createdAt.toUtc(),
              updatedAt: candidate.updatedAt.toUtc(),
              completedAt: candidate.completedAt?.toUtc(),
            ),
          );
        }
      }
    } on TodoException catch (exception) {
      return Result<List<TodoItem>>.error(exception);
    }

    return _enqueueWrite<List<TodoItem>>(() async {
      final List<TodoItem> current = await _readAndValidateItems();
      final Set<String> existingIds = current.map((TodoItem i) => i.id).toSet();
      final List<TodoItem> toInsert = sanitized
          .where((TodoItem item) => !existingIds.contains(item.id))
          .toList(growable: false);

      if (toInsert.isEmpty) {
        return const Result<List<TodoItem>>.ok(<TodoItem>[]);
      }

      if (current.length + toInsert.length > TodoValidator.maxItemCount) {
        return const Result<List<TodoItem>>.error(
          TodoException.storageLimitReached(
            debugDetail: 'Restoring tasks would exceed 1,000 stored items.',
          ),
        );
      }

      final List<TodoItem> combined = <TodoItem>[...current, ...toInsert]
        ..sort(TodoItem.compareDisplayOrder);
      await _writeValidatedItems(combined);
      final List<TodoItem> restoredSorted = List<TodoItem>.of(toInsert)
        ..sort(TodoItem.compareDisplayOrder);
      return Result<List<TodoItem>>.ok(
        List<TodoItem>.unmodifiable(restoredSorted),
      );
    });
  }

  @override
  Future<Result<List<TodoItem>>> clearCompleted() {
    return _enqueueWrite<List<TodoItem>>(() async {
      final List<TodoItem> items = await _readAndValidateItems();
      final List<TodoItem> remaining = <TodoItem>[];
      final List<TodoItem> removed = <TodoItem>[];

      for (final TodoItem item in items) {
        if (item.isCompleted) {
          removed.add(item);
        } else {
          remaining.add(item);
        }
      }

      if (removed.isEmpty) {
        return const Result<List<TodoItem>>.ok(<TodoItem>[]);
      }

      await _writeValidatedItems(remaining);
      removed.sort(TodoItem.compareDisplayOrder);
      return Result<List<TodoItem>>.ok(List<TodoItem>.unmodifiable(removed));
    });
  }

  @override
  Future<Result<void>> resetCorruptedStorage() {
    return _enqueueWrite<void>(() async {
      final String? rawPayload = await _safeReadRaw(primaryStorageKey);
      final Set<String> existingKeys = await _safeGetKeys();

      if (rawPayload != null) {
        // Prune older quarantine backups first to keep storage quota bounded
        // before writing a new snapshot.
        await _pruneQuarantineBackups(
          existingKeys,
          maxRetained: TodoValidator.maxQuarantineBackups - 1,
        );

        int stampMs = _clock().toUtc().millisecondsSinceEpoch;
        String quarantineKey = '$corruptBackupPrefix$stampMs';
        while (existingKeys.contains(quarantineKey)) {
          stampMs += 1;
          quarantineKey = '$corruptBackupPrefix$stampMs';
        }
        final String boundedPayload = _truncateToMaxUtf8Bytes(
          rawPayload,
          TodoValidator.maxEnvelopeBytes,
        );
        await _safeWriteRaw(quarantineKey, boundedPayload);
        existingKeys.add(quarantineKey);
      } else {
        await _pruneQuarantineBackups(
          existingKeys,
          maxRetained: TodoValidator.maxQuarantineBackups,
        );
      }

      final String emptyEnvelope = jsonEncode(<String, Object?>{
        'schemaVersion': currentSchemaVersion,
        'items': <Object?>[],
      });
      await _safeWriteRaw(primaryStorageKey, emptyEnvelope);
      return const Result<void>.ok(null);
    });
  }

  static String _truncateToMaxUtf8Bytes(String input, int maxBytes) {
    if (input.length * 3 <= maxBytes) {
      return input;
    }
    final List<int> bytes = utf8.encode(input);
    if (bytes.length <= maxBytes) {
      return input;
    }
    return utf8.decode(bytes.sublist(0, maxBytes), allowMalformed: true);
  }

  Future<List<TodoItem>> _readAndValidateItems() async {
    final String? raw = await _safeReadRaw(primaryStorageKey);
    if (raw == null) {
      return <TodoItem>[];
    }

    // Pre-decode anti-DoS byte guards: check UTF-16 length BEFORE utf8.encode,
    // then verify exact UTF-8 byte count BEFORE jsonDecode.
    if (raw.length > TodoValidator.maxEnvelopeBytes) {
      throw const TodoException.storageCorrupted(
        debugDetail: 'Stored payload exceeds 2 MiB code-unit ceiling.',
      );
    }
    if (utf8.encode(raw).length > TodoValidator.maxEnvelopeBytes) {
      throw const TodoException.storageCorrupted(
        debugDetail: 'Stored payload exceeds 2 MiB UTF-8 byte ceiling.',
      );
    }

    final Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } on Object catch (error) {
      throw TodoException.storageCorrupted(
        debugDetail: 'JSON decode failed: $error',
      );
    }

    try {
      final Map<String, Object?> envelope = TodoValidator.validateStrictJsonMap(
        decoded,
        allowedKeys: _envelopeKeys,
        contextLabel: 'Envelope',
      );

      final Object? version = envelope['schemaVersion'];
      if (version is! int || version != currentSchemaVersion) {
        throw TodoException.storageCorrupted(
          debugDetail: 'Unsupported schemaVersion "$version".',
        );
      }

      final Object? rawItems = envelope['items'];
      if (rawItems is! List<Object?>) {
        throw const TodoException.storageCorrupted(
          debugDetail: 'Envelope "items" is not a JSON list.',
        );
      }

      if (rawItems.length > TodoValidator.maxItemCount) {
        throw const TodoException.storageCorrupted(
          debugDetail: 'Stored envelope exceeds 1,000-item ceiling.',
        );
      }

      final List<TodoItem> parsed = <TodoItem>[];
      final Set<String> seenIds = <String>{};
      for (final Object? entry in rawItems) {
        final TodoItem item = TodoItem.fromJson(entry);
        if (!seenIds.add(item.id)) {
          throw TodoException.storageCorrupted(
            debugDetail: 'Duplicate todo ID "${item.id}" in stored envelope.',
          );
        }
        parsed.add(item);
      }

      parsed.sort(TodoItem.compareDisplayOrder);
      return parsed;
    } on TodoException {
      rethrow;
    } on Object catch (error) {
      throw TodoException.storageCorrupted(
        debugDetail: 'Unexpected validation failure: $error',
      );
    }
  }

  Future<void> _writeValidatedItems(List<TodoItem> items) async {
    final String encoded = jsonEncode(<String, Object?>{
      'schemaVersion': currentSchemaVersion,
      'items': items
          .map((TodoItem item) => item.toJson())
          .toList(growable: false),
    });

    // Pre-write anti-DoS byte guards: check code units BEFORE utf8.encode,
    // then verify exact UTF-8 byte length before persisting.
    if (encoded.length > TodoValidator.maxEnvelopeBytes ||
        utf8.encode(encoded).length > TodoValidator.maxEnvelopeBytes) {
      throw const TodoException.storageLimitReached(
        debugDetail: 'Serialized payload exceeds 2 MiB UTF-8 byte limit.',
      );
    }

    await _safeWriteRaw(primaryStorageKey, encoded);
  }

  Future<void> _pruneQuarantineBackups(
    Set<String> allKeys, {
    required int maxRetained,
  }) async {
    final List<({String key, int timestampMs})> backups =
        <({String key, int timestampMs})>[];
    for (final String key in allKeys) {
      if (!key.startsWith(corruptBackupPrefix)) {
        continue;
      }
      final String suffix = key.substring(corruptBackupPrefix.length);
      final int timestampMs = int.tryParse(suffix) ?? 0;
      backups.add((key: key, timestampMs: timestampMs));
    }

    if (backups.length <= maxRetained) {
      return;
    }

    backups.sort((a, b) {
      final int timeOrder = b.timestampMs.compareTo(a.timestampMs);
      if (timeOrder != 0) {
        return timeOrder;
      }
      return b.key.compareTo(a.key);
    });

    for (int index = maxRetained; index < backups.length; index++) {
      await _safeRemoveRaw(backups[index].key);
      allKeys.remove(backups[index].key);
    }
  }

  Future<String?> _safeReadRaw(String key) async {
    try {
      return await _storage.readString(key);
    } on Object catch (error) {
      throw TodoException.storageIoError(debugDetail: error.toString());
    }
  }

  Future<void> _safeWriteRaw(String key, String value) async {
    try {
      await _storage.writeString(key, value);
    } on Object catch (error) {
      throw TodoException.storageIoError(debugDetail: error.toString());
    }
  }

  Future<void> _safeRemoveRaw(String key) async {
    try {
      await _storage.remove(key);
    } on Object catch (error) {
      throw TodoException.storageIoError(debugDetail: error.toString());
    }
  }

  Future<Set<String>> _safeGetKeys() async {
    try {
      return Set<String>.of(await _storage.getKeys());
    } on Object catch (error) {
      throw TodoException.storageIoError(debugDetail: error.toString());
    }
  }
}
