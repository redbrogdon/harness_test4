/// Represents the outcome of a fallible operation as either [Ok] or [Error].
sealed class Result<T> {
  /// Creates a [Result].
  const Result();

  /// Creates a successful [Result] containing [value].
  const factory Result.ok(T value) = Ok<T>;

  /// Creates a failed [Result] containing [error].
  const factory Result.error(Exception error) = Error<T>;
}

/// Successful [Result] holding a typed [value].
final class const Ok<T>(
  /// Value produced by the successful operation.
  final T value,
) extends Result<T> {
  /// Creates an [Ok] result with [value].
  this;

  @override
  String toString() => 'Result<$T>.ok($value)';
}

/// Failed [Result] holding an [error].
final class const Error<T>(
  /// Exception describing why the operation failed.
  final Exception error,
) extends Result<T> {
  /// Creates an [Error] result with [error].
  this;

  @override
  String toString() => 'Result<$T>.error($error)';
}
