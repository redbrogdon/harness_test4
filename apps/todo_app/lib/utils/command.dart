import 'package:flutter/foundation.dart';

import 'result.dart';

/// Signature for a zero-argument asynchronous action returning a [Result].
typedef CommandAction0<T> = Future<Result<T>> Function();

/// Signature for a single-argument asynchronous action returning a [Result].
typedef CommandAction1<T, A> = Future<Result<T>> Function(A argument);

/// Base observable command coordinating async execution state, re-entrancy
/// protection, and disposal-safe notifications for UI triggers.
abstract base class Command<T> extends ChangeNotifier {
  bool _running = false;
  bool _disposed = false;
  Result<T>? _result;

  /// Whether this command is currently executing.
  bool get running => _running;

  /// Whether the most recent execution finished with an [Error].
  bool get error => _result is Error<T>;

  /// Whether the most recent execution finished with an [Ok].
  bool get completed => _result is Ok<T>;

  /// Result from the most recent execution, or `null` if not yet run or cleared.
  Result<T>? get result => _result;

  /// Clears the stored [result] and notifies active listeners.
  void clearResult() {
    if (_disposed) {
      return;
    }
    _result = null;
    notifyListeners();
  }

  /// Executes [action] while preventing overlapping concurrent invocations and
  /// guarding listener notifications after disposal.
  @protected
  Future<void> executeAction(CommandAction0<T> action) async {
    if (_running || _disposed) {
      return;
    }

    _running = true;
    _result = null;
    notifyListeners();

    try {
      final Result<T> outcome = await action();
      if (_disposed) {
        return;
      }
      _result = outcome;
    } on Exception catch (exception) {
      if (_disposed) {
        return;
      }
      _result = Result<T>.error(exception);
    } finally {
      _running = false;
      if (!_disposed) {
        notifyListeners();
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

/// Zero-argument [Command] encapsulating an asynchronous UI action.
final class Command0<T> extends Command<T> {
  /// Creates a [Command0] wrapping [_action].
  Command0(this._action);

  final CommandAction0<T> _action;

  /// Runs the command if not already running or disposed.
  Future<void> execute() => executeAction(_action);
}

/// Single-argument [Command] encapsulating an asynchronous UI action.
final class Command1<T, A> extends Command<T> {
  /// Creates a [Command1] wrapping [_action].
  Command1(this._action);

  final CommandAction1<T, A> _action;

  /// Runs the command with [argument] if not already running or disposed.
  Future<void> execute(A argument) => executeAction(() => _action(argument));
}
