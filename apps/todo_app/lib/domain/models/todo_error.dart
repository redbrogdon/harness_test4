/// Machine-readable error codes for local Todo validation and persistence.
enum TodoErrorCode {
  /// User input violated title, notes, or identifier constraints.
  validationFailed,

  /// Target task identifier does not exist or is not valid.
  notFound,

  /// Adding or restoring items would exceed internal capacity limits.
  storageLimitReached,

  /// Persisted JSON envelope or item data failed integrity validation.
  storageCorrupted,

  /// Underlying local storage platform call failed unexpectedly.
  storageIoError,
}

/// Canonical human-safe UI copy mapped from [TodoErrorCode] per contract.
abstract final class TodoErrorMessages {
  /// Inline validation error for invalid task titles.
  static const String invalidTitle = 'Enter a title up to 120 characters.';

  /// Inline validation error for invalid task notes.
  static const String invalidNotes = 'Notes must be 2,000 characters or fewer.';

  /// Recovery copy when a task is missing or a route ID is invalid.
  static const String notFound =
      'This task could not be found. It may have been deleted.';

  /// Warning copy when the maximum task count or storage budget is reached.
  static const String storageLimitReached =
      'Task limit reached. Delete or clear completed tasks to add more.';

  /// Non-destructive recovery copy when persisted local storage is unreadable.
  static const String storageCorrupted =
      'Your saved tasks could not be read. Retry or reset local data to start fresh.';

  /// Retryable error copy for platform storage I/O failures.
  static const String storageIoError =
      'Could not save changes on this device. Please try again.';
}

/// Typed exception surfaced by the Todo domain and repository layers.
///
/// UI widgets render exclusively [userMessage] and never expose [debugDetail].
final class TodoException implements Exception {
  /// Creates a [TodoException] with a typed [code], human-safe [userMessage],
  /// and optional internal [debugDetail] for diagnostics.
  const TodoException({
    required this.code,
    required this.userMessage,
    this.debugDetail,
  });

  /// Creates a validation exception for an invalid task title.
  const TodoException.validationTitle({this.debugDetail})
    : code = TodoErrorCode.validationFailed,
      userMessage = TodoErrorMessages.invalidTitle;

  /// Creates a validation exception for invalid task notes.
  const TodoException.validationNotes({this.debugDetail})
    : code = TodoErrorCode.validationFailed,
      userMessage = TodoErrorMessages.invalidNotes;

  /// Creates a not-found exception for missing or invalid task IDs.
  const TodoException.notFound({this.debugDetail})
    : code = TodoErrorCode.notFound,
      userMessage = TodoErrorMessages.notFound;

  /// Creates a storage-limit exception when capacity caps are exceeded.
  const TodoException.storageLimitReached({this.debugDetail})
    : code = TodoErrorCode.storageLimitReached,
      userMessage = TodoErrorMessages.storageLimitReached;

  /// Creates a storage-corrupted exception when persisted bytes fail parsing.
  const TodoException.storageCorrupted({this.debugDetail})
    : code = TodoErrorCode.storageCorrupted,
      userMessage = TodoErrorMessages.storageCorrupted;

  /// Creates a storage-I/O exception for platform read/write failures.
  const TodoException.storageIoError({this.debugDetail})
    : code = TodoErrorCode.storageIoError,
      userMessage = TodoErrorMessages.storageIoError;

  /// Machine-readable classification of the failure.
  final TodoErrorCode code;

  /// Plain-language message safe to render directly in end-user UI.
  final String userMessage;

  /// Optional internal diagnostic detail; must never be rendered in UI.
  final String? debugDetail;

  @override
  String toString() => 'TodoException(${code.name}: $userMessage)';
}
