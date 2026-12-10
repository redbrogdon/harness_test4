import 'package:material_ui/material_ui.dart';

/// Returns `true` when the enclosing [ModalRoute] for [context] is currently
/// active and safe to launch a modal dialog or bottom sheet from.
bool canOpenModalFrom(BuildContext context) {
  final ModalRoute<Object?>? callerRoute = ModalRoute.of(context);
  return callerRoute == null || callerRoute.isCurrent;
}

/// Pops only the enclosing [ModalRoute] for [context] when it is still the
/// active topmost non-root route on its [Navigator].
///
/// Prevents downward bottom-sheet drags, same-frame scrim taps, or async
/// completion callbacks from accidentally popping the underlying root route.
void popOwnModalRoute<T>(BuildContext context, [T? result]) {
  final ModalRoute<Object?>? route = ModalRoute.of(context);
  if (route == null || !route.isCurrent || route.isFirst) {
    return;
  }
  Navigator.of(context).pop<T>(result);
}
