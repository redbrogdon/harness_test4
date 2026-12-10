import 'package:todo_app/data/services/local_storage_service.dart';

/// Stateful in-memory [LocalStorageService] test double supporting raw payload
/// seeding and deterministic failure injection (zero `mockito`).
final class FakeLocalStorageService implements LocalStorageService {
  /// Creates a [FakeLocalStorageService] optionally seeded with [initialData].
  FakeLocalStorageService({Map<String, String>? initialData})
    : _store = <String, String>{...?initialData};

  final Map<String, String> _store;

  /// Optional one-shot or persistent failure thrown on [readString].
  Object? Function(String key)? onReadError;

  /// Optional one-shot or persistent failure thrown on [writeString].
  Object? Function(String key, String value)? onWriteError;

  /// Optional one-shot or persistent failure thrown on [remove].
  Object? Function(String key)? onRemoveError;

  /// Optional one-shot or persistent failure thrown on [getKeys].
  Object? Function()? onGetKeysError;

  /// Direct read-only snapshot of stored key-value pairs for assertions.
  Map<String, String> get rawEntries =>
      Map<String, String>.unmodifiable(_store);

  /// Seeds or overwrites [value] directly at [key] without triggering hooks.
  void seed(String key, String value) {
    _store[key] = value;
  }

  /// Removes [key] directly without triggering hooks.
  void deleteRaw(String key) {
    _store.remove(key);
  }

  @override
  Future<String?> readString(String key) async {
    final Object? error = onReadError?.call(key);
    if (error != null) {
      throw error;
    }
    return _store[key];
  }

  @override
  Future<void> writeString(String key, String value) async {
    final Object? error = onWriteError?.call(key, value);
    if (error != null) {
      throw error;
    }
    _store[key] = value;
  }

  @override
  Future<void> remove(String key) async {
    final Object? error = onRemoveError?.call(key);
    if (error != null) {
      throw error;
    }
    _store.remove(key);
  }

  @override
  Future<Set<String>> getKeys() async {
    final Object? error = onGetKeysError?.call();
    if (error != null) {
      throw error;
    }
    return Set<String>.of(_store.keys);
  }
}
