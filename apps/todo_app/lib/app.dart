import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'config/app_env.dart';
import 'routing/app_router.dart';
import 'ui/core/themes/app_theme.dart';

/// Root widget for the local-only Todo Flutter application.
final class const TodoApp({
  /// Optional [ThemeMode] override (defaults to [ThemeMode.system]).
  final ThemeMode themeMode = ThemeMode.system,

  /// Optional custom [GoRouter] injected by tests.
  final GoRouter? routerConfig,
  super.key,
}) extends StatefulWidget {
  /// Creates a [TodoApp].
  this;

  @override
  State<TodoApp> createState() => _TodoAppState();
}

class _TodoAppState extends State<TodoApp> {
  GoRouter? _ownedRouter;

  GoRouter get _effectiveRouter =>
      widget.routerConfig ?? (_ownedRouter ??= createAppRouter());

  @override
  void dispose() {
    _ownedRouter?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: AppEnv.displayName,
      debugShowCheckedModeBanner: false,
      themeMode: widget.themeMode,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      routerConfig: _effectiveRouter,
    );
  }
}
