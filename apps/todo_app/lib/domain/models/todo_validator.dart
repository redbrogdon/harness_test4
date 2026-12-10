import 'todo_error.dart';

/// Input validation, normalization, and safety bounds for local Todo records.
abstract final class TodoValidator {
  /// Maximum allowed UTF-16 code units for a task title.
  static const int maxTitleLength = 120;

  /// Soft threshold at which UI displays a subtle title character counter.
  static const int titleCounterThreshold = 100;

  /// Maximum allowed UTF-16 code units for task notes.
  static const int maxNotesLength = 2000;

  /// Soft threshold at which UI displays a subtle notes character counter.
  static const int notesCounterThreshold = 1800;

  /// Maximum number of tasks stored in the local v1 envelope.
  static const int maxItemCount = 1000;

  /// Maximum allowed serialized UTF-8 byte length for the v1 storage envelope.
  static const int maxEnvelopeBytes = 2097152; // 2 MiB

  /// Maximum retained quarantine backups after explicit corruption resets.
  static const int maxQuarantineBackups = 3;

  /// Route segments reserved by navigation and disallowed as task IDs.
  static const Set<String> reservedRouteSegments = <String>{
    'new',
    'create',
    'edit',
    'dev',
  };

  /// Dangerous object keys rejected across all decoded JSON payloads.
  static const Set<String> forbiddenJsonKeys = <String>{
    '__proto__',
    'constructor',
    'prototype',
  };

  static final RegExp _validIdPattern = RegExp(r'^[a-zA-Z0-9_-]{1,64}$');
  static final RegExp _titleWhitespacePattern = RegExp(r'[\r\n\t]+');
  static final RegExp _explicitUtcOrOffsetPattern = RegExp(
    r'(?:Z|z|[+-]\d{2}:?\d{2})$',
  );

  /// Returns `true` when [id] matches `^[a-zA-Z0-9_-]{1,64}$` and is not a
  /// reserved route segment (`new`, `create`, `edit`, `dev`).
  static bool isValidId(String id) {
    if (!_validIdPattern.hasMatch(id)) {
      return false;
    }
    return !reservedRouteSegments.contains(id.toLowerCase());
  }

  /// Collapses pasted `\r`, `\n`, and `\t` runs into single spaces and trims
  /// surrounding whitespace.
  static String normalizeTitleInput(String raw) {
    return raw.replaceAll(_titleWhitespacePattern, ' ').trim();
  }

  /// Validates a task [title], returning the normalized title or throwing a
  /// [TodoException].
  ///
  /// When [isFromStorage] is `true`, rejects untrimmed titles or invalid bounds
  /// with [TodoErrorCode.storageCorrupted]. Otherwise normalizes pasted
  /// line breaks/tabs first and throws [TodoErrorCode.validationFailed].
  static String validateTitle(String title, {required bool isFromStorage}) {
    final String candidate = isFromStorage ? title : normalizeTitleInput(title);

    final bool isInvalid =
        (isFromStorage && title != title.trim()) ||
        candidate.isEmpty ||
        candidate.length > maxTitleLength ||
        _containsAsciiControlChars(candidate);

    if (isInvalid) {
      if (isFromStorage) {
        throw const TodoException.storageCorrupted(
          debugDetail: 'Stored todo title violated length or control bounds.',
        );
      }
      throw const TodoException.validationTitle();
    }
    return candidate;
  }

  /// Validates optional multi-line task [notes], trimming surrounding whitespace
  /// and permitting `\n` and `\t` while rejecting NUL (`\u0000`) and other
  /// ASCII control characters.
  static String validateNotes(String notes, {bool isFromStorage = false}) {
    final String normalizedLineEndings = isFromStorage
        ? notes
        : notes.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    final String trimmed = normalizedLineEndings.trim();

    final bool isInvalid =
        trimmed.length > maxNotesLength ||
        _containsForbiddenNotesControlChars(trimmed);

    if (isInvalid) {
      if (isFromStorage) {
        throw const TodoException.storageCorrupted(
          debugDetail: 'Stored todo notes violated length or control bounds.',
        );
      }
      throw const TodoException.validationNotes();
    }
    return trimmed;
  }

  /// Validates that [rawMap] contains only string keys matching [allowedKeys]
  /// exactly and zero prototype-pollution keys.
  static Map<String, Object?> validateStrictJsonMap(
    Object? rawMap, {
    required Set<String> allowedKeys,
    required String contextLabel,
  }) {
    if (rawMap is! Map<Object?, Object?>) {
      throw TodoException.storageCorrupted(
        debugDetail: '$contextLabel is not a JSON object.',
      );
    }

    final Map<String, Object?> typed = <String, Object?>{};
    for (final MapEntry<Object?, Object?> entry in rawMap.entries) {
      final Object? rawKey = entry.key;
      if (rawKey is! String) {
        throw TodoException.storageCorrupted(
          debugDetail: '$contextLabel contains a non-string key.',
        );
      }
      if (forbiddenJsonKeys.contains(rawKey) || !allowedKeys.contains(rawKey)) {
        throw TodoException.storageCorrupted(
          debugDetail: '$contextLabel contains disallowed key "$rawKey".',
        );
      }
      typed[rawKey] = entry.value;
    }

    if (typed.length != allowedKeys.length) {
      throw TodoException.storageCorrupted(
        debugDetail: '$contextLabel is missing one or more required keys.',
      );
    }

    return typed;
  }

  /// Parses an ISO-8601 timestamp string requiring an explicit UTC `Z` suffix
  /// or numeric offset, returning the normalized UTC [DateTime].
  static DateTime parseUtcTimestamp(
    Object? value, {
    required String fieldName,
  }) {
    if (value is! String || !_explicitUtcOrOffsetPattern.hasMatch(value)) {
      throw TodoException.storageCorrupted(
        debugDetail: 'Field "$fieldName" is not an explicit UTC timestamp.',
      );
    }
    final DateTime? parsed = DateTime.tryParse(value);
    if (parsed == null) {
      throw TodoException.storageCorrupted(
        debugDetail: 'Field "$fieldName" could not be parsed as ISO-8601.',
      );
    }
    return parsed.toUtc();
  }

  static bool _containsAsciiControlChars(String value) {
    for (int index = 0; index < value.length; index++) {
      final int codeUnit = value.codeUnitAt(index);
      if (codeUnit <= 0x1F || codeUnit == 0x7F) {
        return true;
      }
    }
    return false;
  }

  static bool _containsForbiddenNotesControlChars(String value) {
    for (int index = 0; index < value.length; index++) {
      final int codeUnit = value.codeUnitAt(index);
      if (codeUnit == 0x0A || codeUnit == 0x09) {
        continue;
      }
      if (codeUnit <= 0x1F || codeUnit == 0x7F) {
        return true;
      }
    }
    return false;
  }
}
