import 'package:checks/checks.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:todo_app/app.dart';
import 'package:todo_app/ui/core/themes/app_theme.dart';
import 'package:todo_app/ui/core/workbench/design_system_workbench_screen.dart';

import 'fakes/fake_todo_repository.dart';
import 'helpers/screen_matrix_harness.dart';

void main() {
  group('TodoApp shell & Design System Workbench', () {
    testWidgets('renders TodoApp cleanly across the full screen matrix', (
      WidgetTester tester,
    ) async {
      await pumpScreenMatrix(
        tester,
        (ThemeMode themeMode) =>
            TodoApp(themeMode: themeMode, repository: FakeTodoRepository()),
        verifyVariant: (WidgetTester tester, ScreenViewportVariant _) async {
          check(find.text('Plan your day with ease').evaluate()).isNotEmpty;
        },
      );
    });

    testWidgets(
      'opens Design System Workbench from debug route and cycles themes',
      (WidgetTester tester) async {
        await tester.pumpWidget(
          TodoApp(themeMode: ThemeMode.light, repository: FakeTodoRepository()),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byIcon(Icons.palette_outlined));
        await tester.pumpAndSettle();

        check(find.text('1/10: Warm Sage Paper').evaluate()).isNotEmpty;

        await tester.tap(
          find.descendant(
            of: find.byType(AppBar),
            matching: find.byIcon(Icons.chevron_right),
          ),
        );
        await tester.pumpAndSettle();

        check(find.text('2/10: Crisp Editorial').evaluate()).isNotEmpty;
      },
    );
  });

  group('DesignSystemWorkbenchScreen', () {
    testWidgets(
      'renders without overflow across responsive & 200% text matrix',
      (WidgetTester tester) async {
        const List<ScreenViewportVariant> workbenchVariants =
            <ScreenViewportVariant>[
              ScreenViewportVariant(
                name: 'compact-320x568',
                logicalSize: Size(320, 568),
                platform: TargetPlatform.iOS,
              ),
              ScreenViewportVariant(
                name: 'phone-200pct-360x800',
                logicalSize: Size(360, 800),
                textScaleFactor: 2.0,
                platform: TargetPlatform.android,
              ),
              ScreenViewportVariant(
                name: 'landscape-844x390',
                logicalSize: Size(844, 390),
                platform: TargetPlatform.iOS,
              ),
              ScreenViewportVariant(
                name: 'desktop-dark-1440x900',
                logicalSize: Size(1440, 900),
                platform: TargetPlatform.macOS,
                themeMode: ThemeMode.dark,
              ),
            ];

        await pumpScreenMatrix(
          tester,
          (ThemeMode themeMode) => MaterialApp(
            themeMode: themeMode,
            theme: AppTheme.light,
            darkTheme: AppTheme.dark,
            home: const DesignSystemWorkbenchScreen(),
          ),
          variants: workbenchVariants,
          verifyVariant: (WidgetTester tester, ScreenViewportVariant _) async {
            check(find.text('1/10: Warm Sage Paper').evaluate()).isNotEmpty;
          },
        );
      },
    );
  });
}
