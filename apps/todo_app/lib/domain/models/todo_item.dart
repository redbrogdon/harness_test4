import 'package:flutter/foundation.dart';

import 'todo_error.dart';
import 'todo_validator.dart';

/// Immutable personal task entity persisted locally in the v1 JSON store.
@immutable
final class const TodoItem({
  /// Immutable unique task identifier (`^[a-zA-Z0-9_-]{1,64}$`).
  required final String id,

  /// Short task title (`1..120` UTF-16 code units).
  required final String title,

  /// Optional multi-line notes (`0..2000` UTF-16 code units).
  required final String notes,

  /// Whether this task has been marked complete.
  required final bool isCompleted,

  /// Immutable UTC timestamp recording when the task was created.
  required final DateTime createdAt,

  /// UTC timestamp recording the most recent modification.
  required final DateTime updatedAt,

  /// UTC timestamp recording completion; non-null iff [isCompleted] is `true`.
  final DateTime? completedAt,
}) {
  /// Creates an immutable [TodoItem].
  this;

  /// Exact JSON key whitelist accepted by [TodoItem.fromJson].
  static const Set<String> jsonKeys = <String>{
    'id',
    'title',
    'notes',
    'isCompleted',
    'createdAt',
    'updatedAt',
    'completedAt',
  };

  /// Deterministic display comparator:
  /// 1. Active (`!isCompleted`) before Completed (`isCompleted`).
  /// 2. Within Active: `createdAt` descending.
  /// 3. Within Completed: `completedAt` descending (fallback `updatedAt` desc).
  /// 4. Tie-breaker: `id` ascending.
  static int compareDisplayOrder(TodoItem a, TodoItem b) {
    if (a.isCompleted != b.isCompleted) {
      return a.isCompleted ? 1 : -1;
    }

    if (!a.isCompleted) {
      final int createdOrder = b.createdAt.compareTo(a.createdAt);
      if (createdOrder != 0) {
        return createdOrder;
      }
    } else {
      final DateTime aCompleted = a.completedAt ?? a.updatedAt;
      final DateTime bCompleted = b.completedAt ?? b.updatedAt;
      final int completedOrder = bCompleted.compareTo(aCompleted);
      if (completedOrder != 0) {
        return completedOrder;
      }
    }

    return a.id.compareTo(b.id);
  }

  /// Parses and validates a [TodoItem] from untrusted JSON, enforcing the exact
  /// [jsonKeys] whitelist, field types, bounds, and completion invariants.
  ///
  /// Tolerates device clock skew where `updatedAt < createdAt`.
  factory TodoItem.fromJson(Object? raw) {
    final Map<String, Object?> map = TodoValidator.validateStrictJsonMap(
      raw,
      allowedKeys: jsonKeys,
      contextLabel: 'TodoItem',
    );

    final Object? rawId = map['id'];
    if (rawId is! String || !TodoValidator.isValidId(rawId)) {
      throw const TodoException.storageCorrupted(
        debugDetail: 'TodoItem "id" is missing or invalid.',
      );
    }

    final Object? rawTitle = map['title'];
    if (rawTitle is! String) {
      throw const TodoException.storageCorrupted(
        debugDetail: 'TodoItem "title" is not a string.',
      );
    }
    final String title = TodoValidator.validateTitle(
      rawTitle,
      isFromStorage: true,
    );

    final Object? rawNotes = map['notes'];
    if (rawNotes is! String) {
      throw const TodoException.storageCorrupted(
        debugDetail: 'TodoItem "notes" is not a string.',
      );
    }
    final String notes = TodoValidator.validateNotes(
      rawNotes,
      isFromStorage: true,
    );

    final Object? rawIsCompleted = map['isCompleted'];
    if (rawIsCompleted is! bool) {
      throw const TodoException.storageCorrupted(
        debugDetail: 'TodoItem "isCompleted" is not a boolean.',
      );
    }

    final DateTime createdAt = TodoValidator.parseUtcTimestamp(
      map['createdAt'],
      fieldName: 'createdAt',
    );
    final DateTime updatedAt = TodoValidator.parseUtcTimestamp(
      map['updatedAt'],
      fieldName: 'updatedAt',
    );

    final Object? rawCompletedAt = map['completedAt'];
    final DateTime? completedAt;
    if (rawIsCompleted) {
      if (rawCompletedAt == null) {
        throw const TodoException.storageCorrupted(
          debugDetail: 'Completed TodoItem must include "completedAt".',
        );
      }
      completedAt = TodoValidator.parseUtcTimestamp(
        rawCompletedAt,
        fieldName: 'completedAt',
      );
    } else {
      if (rawCompletedAt != null) {
        throw const TodoException.storageCorrupted(
          debugDetail: 'Active TodoItem must have null "completedAt".',
        );
      }
      completedAt = null;
    }

    return TodoItem(
      id: rawId,
      title: title,
      notes: notes,
      isCompleted: rawIsCompleted,
      createdAt: createdAt,
      updatedAt: updatedAt,
      completedAt: completedAt,
    );
  }

  /// Serializes this task into the canonical v1 JSON representation.
  Map<String, Object?> toJson() {
    return <String, Object?>{
      'id': id,
      'title': title,
      'notes': notes,
      'isCompleted': isCompleted,
      'createdAt': createdAt.toUtc().toIso8601String(),
      'updatedAt': updatedAt.toUtc().toIso8601String(),
      'completedAt': completedAt?.toUtc().toIso8601String(),
    };
  }

  /// Returns an updated copy preserving immutable [id] and [createdAt].
  TodoItem copyWith({
    String? title,
    String? notes,
    bool? isCompleted,
    DateTime? updatedAt,
    DateTime? completedAt,
    bool clearCompletedAt = false,
  }) {
    return TodoItem(
      id: id,
      title: title ?? this.title,
      notes: notes ?? this.notes,
      isCompleted: isCompleted ?? this.isCompleted,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      completedAt: clearCompletedAt ? null : (completedAt ?? this.completedAt),
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is TodoItem &&
            other.id == id &&
            other.title == title &&
            other.notes == notes &&
            other.isCompleted == isCompleted &&
            other.createdAt == createdAt &&
            other.updatedAt == updatedAt &&
            other.completedAt == completedAt;
  }

  @override
  int get hashCode => Object.hash(
    id,
    title,
    notes,
    isCompleted,
    createdAt,
    updatedAt,
    completedAt,
  );
}
