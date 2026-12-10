import 'package:flutter/foundation.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../config/app_env.dart';
import '../ui/core/themes/design_tokens.dart';
import '../ui/core/ui/app_button.dart';
import '../ui/core/ui/app_card.dart';
import '../ui/core/ui/app_status_badge.dart';
import '../ui/core/ui/launcher_icon_preview.dart';
import '../ui/core/workbench/design_system_workbench_screen.dart';
import 'routes.dart';

/// Creates the declarative [GoRouter] for [TodoApp], mounting the interactive
/// `/dev/design-system` workbench strictly behind [kDebugMode].
GoRouter createAppRouter({String initialLocation = Routes.home}) {
  return GoRouter(
    initialLocation: initialLocation,
    routes: <RouteBase>[
      GoRoute(
        path: Routes.home,
        builder: (BuildContext context, GoRouterState state) {
          return _MilestoneLandingScreen(
            onOpenWorkbench: kDebugMode
                ? () => context.push(Routes.designSystem)
                : null,
          );
        },
      ),
      if (kDebugMode)
        GoRoute(
          path: Routes.designSystem,
          builder: (BuildContext context, GoRouterState state) {
            return const DesignSystemWorkbenchScreen();
          },
        ),
    ],
  );
}

final class const _MilestoneLandingScreen({
  required final VoidCallback? onOpenWorkbench,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final TextTheme textTheme = Theme.of(context).textTheme;
    final AppDesignTokens tokens = AppDesignTokens.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text(AppEnv.displayName),
        actions: <Widget>[
          if (onOpenWorkbench != null)
            IconButton(
              tooltip: 'Open Design System Workbench',
              onPressed: onOpenWorkbench,
              icon: const Icon(Icons.palette_outlined),
            ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.all(tokens.spaceMd),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: AppCard(
                padding: EdgeInsets.all(tokens.spaceLg),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    const AppStatusBadge(
                      label: 'Milestone 0 • Design System',
                      tone: AppStatusTone.primary,
                      icon: Icons.auto_awesome_outlined,
                    ),
                    SizedBox(height: tokens.spaceMd),
                    Semantics(
                      header: true,
                      child: Text(
                        'Design System Ready for Review',
                        style: textTheme.headlineSmall,
                      ),
                    ),
                    SizedBox(height: tokens.spaceSm),
                    Text(
                      'Explore 10 multi-axis Light & Dark themes and the '
                      'reusable Todo component catalog in the workbench. '
                      'V1 Todo task screens will build directly on the locked '
                      'theme.',
                      style: textTheme.bodyMedium,
                    ),
                    SizedBox(height: tokens.spaceMd),
                    const LauncherIconConceptPair(iconSize: 52),
                    if (onOpenWorkbench != null) ...<Widget>[
                      SizedBox(height: tokens.spaceLg),
                      AppButton(
                        label: 'Open Design System Workbench',
                        icon: Icons.palette_outlined,
                        expand: true,
                        onPressed: onOpenWorkbench,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
