import 'package:shared_preferences/shared_preferences.dart';

/// Low-level asynchronous key-value string storage abstraction.
abstract interface class LocalStorageService {
  /// Reads the raw string stored at [key], or `null` if absent.
  Future<String?> readString(String key);

  /// Persists [value] at [key].
  Future<void> writeString(String key, String value);

  /// Removes the entry at [key] if present.
  Future<void> remove(String key);

  /// Returns all stored keys visible to this storage namespace.
  Future<Set<String>> getKeys();
}

/// Cross-platform [LocalStorageService] backed by [SharedPreferencesAsync],
/// scoped exclusively to the Todo storage namespace (`todo_items_v1` and
/// `todo_items_v1_corrupt_*`).
final class SharedPrefsLocalStorageService implements LocalStorageService {
  /// Creates a [SharedPrefsLocalStorageService] wrapping [preferences].
  SharedPrefsLocalStorageService({SharedPreferencesAsync? preferences})
    : _preferences = preferences ?? SharedPreferencesAsync();

  /// Primary storage key for the v1 Todo JSON envelope.
  static const String primaryStorageKey = 'todo_items_v1';

  /// Prefix for quarantined unreadable storage snapshots.
  static const String corruptBackupPrefix = 'todo_items_v1_corrupt_';

  static final RegExp _corruptBackupKeyPattern = RegExp(
    r'^todo_items_v1_corrupt_[a-zA-Z0-9_-]{1,42}$',
  );

  final SharedPreferencesAsync _preferences;

  /// Returns `true` when [key] belongs to the Todo local storage namespace.
  static bool isManagedKey(String key) {
    return key == primaryStorageKey || _corruptBackupKeyPattern.hasMatch(key);
  }

  void _assertManagedKey(String key) {
    if (!isManagedKey(key)) {
      throw ArgumentError.value(
        key,
        'key',
        'Key is outside the managed Todo local storage namespace.',
      );
    }
  }

  @override
  Future<String?> readString(String key) {
    _assertManagedKey(key);
    return _preferences.getString(key);
  }

  @override
  Future<void> writeString(String key, String value) {
    _assertManagedKey(key);
    return _preferences.setString(key, value);
  }

  @override
  Future<void> remove(String key) {
    _assertManagedKey(key);
    return _preferences.remove(key);
  }

  @override
  Future<Set<String>> getKeys() async {
    final Set<String> allKeys = await _preferences.getKeys();
    return allKeys.where(isManagedKey).toSet();
  }
}
