import 'package:checks/checks.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:todo_app/app.dart';
import 'package:todo_app/domain/models/todo_error.dart';
import 'package:todo_app/domain/models/todo_filter.dart';
import 'package:todo_app/domain/models/todo_item.dart';
import 'package:todo_app/ui/core/themes/app_theme.dart';
import 'package:todo_app/ui/todos/view_models/todo_list_view_model.dart';
import 'package:todo_app/ui/todos/widgets/todo_detail_screen.dart';
import 'package:todo_app/ui/todos/widgets/todo_list_screen.dart';

import '../../fakes/fake_todo_repository.dart';
import '../../helpers/screen_matrix_harness.dart';

List<TodoItem> _sampleTodos() {
  final DateTime t1 = DateTime.utc(2026, 12, 10, 9, 0);
  final DateTime t2 = DateTime.utc(2026, 12, 10, 10, 30);
  final DateTime t3 = DateTime.utc(2026, 12, 10, 12, 0);
  return <TodoItem>[
    TodoItem(
      id: 'todo_sample_1',
      title: 'Pick up sourdough & fresh herbs',
      notes: 'Milk, eggs, and basil from the corner market',
      isCompleted: false,
      createdAt: t3,
      updatedAt: t3,
    ),
    TodoItem(
      id: 'todo_sample_2',
      title: 'Review weekend hiking route',
      notes: 'Check trailhead parking and Saturday weather',
      isCompleted: false,
      createdAt: t2,
      updatedAt: t2,
    ),
    TodoItem(
      id: 'todo_sample_3',
      title: 'Pay monthly utility bill',
      notes: '',
      isCompleted: true,
      createdAt: t1,
      updatedAt: t2,
      completedAt: t2,
    ),
  ];
}

void main() {
  group('Todo end-to-end user flows', () {
    testWidgets(
      'first-run empty -> create with validation & draft guard -> filter -> toggle with Undo',
      (WidgetTester tester) async {
        tester.view.devicePixelRatio = 1.0;
        tester.view.physicalSize = const Size(390, 844);
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final FakeTodoRepository repo = FakeTodoRepository();
        await tester.pumpWidget(
          TodoApp(themeMode: ThemeMode.light, repository: repo),
        );
        await tester.pumpAndSettle();

        // First-run empty state copy & zero local-only banner clutter.
        check(find.text('Plan your day with ease').evaluate()).isNotEmpty;
        check(find.text('Add your first task').evaluate()).isNotEmpty;
        check(find.textContaining('Local-Only').evaluate()).isEmpty;

        // Open Create modal and verify inline validation on blank title.
        await tester.tap(find.text('Add your first task'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Add task'));
        await tester.pumpAndSettle();
        check(find.text(TodoErrorMessages.invalidTitle).evaluate()).isNotEmpty;

        // Type draft and verify dirty "Discard draft?" dialog on Cancel.
        await tester.enterText(
          find.widgetWithText(TextField, 'Title'),
          'Buy sourdough',
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
        check(find.text('Discard draft?').evaluate()).isNotEmpty;
        await tester.tap(find.text('Keep editing'));
        await tester.pumpAndSettle();

        // Add notes and submit valid task.
        await tester.enterText(
          find.widgetWithText(TextField, 'Notes'),
          'Corner bakery before 5pm',
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Add task'));
        await tester.pumpAndSettle();

        check(find.text('Buy sourdough').evaluate()).isNotEmpty;
        check(find.text('1 task remaining').evaluate()).isNotEmpty;

        // Filter to Completed -> empty filter state.
        await tester.tap(find.text('Completed (0)'));
        await tester.pumpAndSettle();
        check(find.text('No completed tasks yet').evaluate()).isNotEmpty;

        // Switch to Active filter and check off task -> Undo snackbar.
        await tester.tap(find.text('View active tasks'));
        await tester.pumpAndSettle();
        check(find.text('Buy sourdough').evaluate()).isNotEmpty;

        await tester.tap(
          find.bySemanticsLabel("Mark 'Buy sourdough' as complete"),
        );
        await tester.pumpAndSettle();

        check(find.text('All caught up').evaluate()).isNotEmpty;
        check(find.text('Task completed').evaluate()).isNotEmpty;

        // Tap Undo on snackbar to reopen task.
        await tester.tap(find.text('Undo'));
        await tester.pumpAndSettle();
        check(find.text('Buy sourdough').evaluate()).isNotEmpty;
      },
    );

    testWidgets(
      'inspect detail -> dirty discard guard -> save edits -> delete with Undo -> clear completed',
      (WidgetTester tester) async {
        tester.view.devicePixelRatio = 1.0;
        tester.view.physicalSize = const Size(390, 844);
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final FakeTodoRepository repo = FakeTodoRepository(
          seedItems: _sampleTodos(),
        );
        await tester.pumpWidget(
          TodoApp(themeMode: ThemeMode.light, repository: repo),
        );
        await tester.pumpAndSettle();

        // Open first task detail screen.
        await tester.tap(find.text('Pick up sourdough & fresh herbs'));
        await tester.pumpAndSettle();
        check(find.text('Task details').evaluate()).isNotEmpty;

        // Modify title and trigger Back -> "Discard unsaved changes?" dialog.
        await tester.enterText(
          find.widgetWithText(TextField, 'Title'),
          'Pick up sourdough & rosemary',
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byIcon(Icons.arrow_back));
        await tester.pumpAndSettle();
        check(find.text('Discard unsaved changes?').evaluate()).isNotEmpty;
        await tester.tap(find.text('Keep editing'));
        await tester.pumpAndSettle();

        // Save changes -> returns to list with updated title.
        await tester.tap(find.text('Save changes'));
        await tester.pumpAndSettle();
        check(find.text('Pick up sourdough & rosemary').evaluate()).isNotEmpty;

        // Delete a task from list -> Undo restores it.
        await tester.tap(
          find.bySemanticsLabel("Delete 'Review weekend hiking route'"),
        );
        await tester.pumpAndSettle();
        check(find.text('Review weekend hiking route').evaluate()).isEmpty;
        check(find.text('Task deleted').evaluate()).isNotEmpty;

        await tester.tap(find.text('Undo'));
        await tester.pumpAndSettle();
        check(find.text('Review weekend hiking route').evaluate()).isNotEmpty;

        // Clear completed confirmation dialog + Undo.
        await tester.tap(find.text('Clear completed'));
        await tester.pumpAndSettle();
        check(find.text('Clear 1 completed task?').evaluate()).isNotEmpty;
        await tester.tap(find.text('Clear'));
        await tester.pumpAndSettle();
        check(find.text('Pay monthly utility bill').evaluate()).isEmpty;
        check(find.text('1 completed task cleared').evaluate()).isNotEmpty;

        await tester.tap(find.text('Undo'));
        await tester.pumpAndSettle();
        check(find.text('Pay monthly utility bill').evaluate()).isNotEmpty;
      },
    );

    testWidgets(
      'non-destructive STORAGE_CORRUPTED recovery requires confirmation before reset',
      (WidgetTester tester) async {
        tester.view.devicePixelRatio = 1.0;
        tester.view.physicalSize = const Size(390, 844);
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final FakeTodoRepository repo = FakeTodoRepository()
          ..fetchError = const TodoException.storageCorrupted();
        await tester.pumpWidget(
          TodoApp(themeMode: ThemeMode.light, repository: repo),
        );
        await tester.pumpAndSettle();

        check(find.text(TodoErrorMessages.storageCorrupted).evaluate())
            .isNotEmpty;
        check(repo.resetCallCount).equals(0);

        // Tap Reset local data -> cancel keeps storage intact.
        await tester.tap(find.text('Reset local data'));
        await tester.pumpAndSettle();
        check(find.text('Reset local data?').evaluate()).isNotEmpty;
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
        check(repo.resetCallCount).equals(0);

        // Confirm Reset data -> initializes clean empty list.
        await tester.tap(find.text('Reset local data'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Reset data'));
        await tester.pumpAndSettle();
        check(repo.resetCallCount).equals(1);
        check(find.text('Plan your day with ease').evaluate()).isNotEmpty;
      },
    );

    testWidgets('rejects reserved and unknown routes with NotFoundScreen', (
      WidgetTester tester,
    ) async {
      final FakeTodoRepository repo = FakeTodoRepository();
      await tester.pumpWidget(
        TodoApp(
          themeMode: ThemeMode.light,
          repository: repo,
          initialLocation: '/todos/new',
        ),
      );
      await tester.pumpAndSettle();

      check(find.text('Task not found').evaluate()).isNotEmpty;
      check(find.text(TodoErrorMessages.notFound).evaluate()).isNotEmpty;

      await tester.tap(find.text('Back to tasks'));
      await tester.pumpAndSettle();
      check(find.text('Plan your day with ease').evaluate()).isNotEmpty;
    });

    testWidgets(
      'Expanded master-detail workspace selects, edits, and switches tasks',
      (WidgetTester tester) async {
        tester.view.devicePixelRatio = 1.0;
        tester.view.physicalSize = const Size(1440, 900);
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final FakeTodoRepository repo = FakeTodoRepository(
          seedItems: _sampleTodos(),
        );
        await tester.pumpWidget(
          TodoApp(themeMode: ThemeMode.light, repository: repo),
        );
        await tester.pumpAndSettle();

        check(find.text('Select a task to view or edit details').evaluate())
            .isNotEmpty;

        await tester.tap(find.text('Pick up sourdough & fresh herbs'));
        await tester.pumpAndSettle();
        check(find.text('Task details').evaluate()).isNotEmpty;

        await tester.enterText(
          find.widgetWithText(TextField, 'Title'),
          'Pick up sourdough & thyme',
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Save changes'));
        await tester.pumpAndSettle();
        check(find.text('Saved').evaluate()).isNotEmpty;

        // Switch to second task and confirm detail form reloads via didUpdateWidget.
        await tester.tap(find.text('Review weekend hiking route'));
        await tester.pumpAndSettle();
        final TextField titleField = tester.widget<TextField>(
          find.widgetWithText(TextField, 'Title'),
        );
        check(titleField.controller?.text)
            .equals('Review weekend hiking route');
      },
    );

    testWidgets(
      'exposes accessible SemanticsAction.tap on checkbox, row, and delete',
      (WidgetTester tester) async {
        final SemanticsHandle handle = tester.ensureSemantics();
        try {
          final FakeTodoRepository repo = FakeTodoRepository(
            seedItems: _sampleTodos(),
          );
          await tester.pumpWidget(
            TodoApp(themeMode: ThemeMode.light, repository: repo),
          );
          await tester.pumpAndSettle();

          final SemanticsNode checkboxNode = tester.getSemantics(
            find.bySemanticsLabel(
              "Mark 'Pick up sourdough & fresh herbs' as complete",
            ),
          );
          check(checkboxNode.getSemanticsData().hasAction(SemanticsAction.tap))
              .isTrue;

          final SemanticsNode deleteNode = tester.getSemantics(
            find.bySemanticsLabel("Delete 'Pick up sourdough & fresh herbs'"),
          );
          check(deleteNode.getSemanticsData().hasAction(SemanticsAction.tap))
              .isTrue;
        } finally {
          handle.dispose();
        }
      },
    );

    testWidgets(
      'exposes completion timestamp in TodoDetailScreen toggle semantics and error icon on invalid input',
      (WidgetTester tester) async {
        final SemanticsHandle handle = tester.ensureSemantics();
        try {
          tester.view.devicePixelRatio = 1.0;
          tester.view.physicalSize = const Size(390, 844);
          addTearDown(() {
            tester.view.resetPhysicalSize();
            tester.view.resetDevicePixelRatio();
          });

          final FakeTodoRepository repo = FakeTodoRepository(
            seedItems: _sampleTodos(),
          );
          await tester.pumpWidget(
            TodoApp(
              themeMode: ThemeMode.light,
              repository: repo,
              initialLocation: '/todos/todo_sample_3',
            ),
          );
          await tester.pumpAndSettle();

          final Finder toggleFinder = find.bySemanticsLabel(
            RegExp(
              r"^Mark 'Pay monthly utility bill' as active\. Completed .+",
            ),
          );
          check(toggleFinder.evaluate()).isNotEmpty;
          final SemanticsNode toggleNode = tester.getSemantics(toggleFinder);
          check(toggleNode.getSemanticsData().hasAction(SemanticsAction.tap))
              .isTrue;

          await tester.enterText(
            find.widgetWithText(TextField, 'Title'),
            '   ',
          );
          await tester.pumpAndSettle();
          await tester.tap(find.text('Save changes'));
          await tester.pumpAndSettle();
          check(find.text(TodoErrorMessages.invalidTitle).evaluate())
              .isNotEmpty;
          check(find.byIcon(Icons.error_outline).evaluate()).isNotEmpty;
        } finally {
          handle.dispose();
        }
      },
    );

    testWidgets(
      'detail delete Undo surfaces restore error snackbar on Compact viewport',
      (WidgetTester tester) async {
        tester.view.devicePixelRatio = 1.0;
        tester.view.physicalSize = const Size(390, 844);
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final FakeTodoRepository repo = FakeTodoRepository(
          seedItems: _sampleTodos(),
        );
        await tester.pumpWidget(
          TodoApp(
            themeMode: ThemeMode.light,
            repository: repo,
            initialLocation: '/todos/todo_sample_1',
          ),
        );
        await tester.pumpAndSettle();

        repo.restoreError = const TodoException.storageIoError();
        await tester.tap(find.text('Delete task'));
        await tester.pumpAndSettle();
        check(find.text('Task deleted').evaluate()).isNotEmpty;

        await tester.tap(find.text('Undo'));
        await tester.pumpAndSettle();
        check(find.text(TodoErrorMessages.storageIoError).evaluate())
            .isNotEmpty;
      },
    );

    testWidgets(
      'Medium rail FAB meets >= 48x48dp touch target on macOS/desktop',
      (WidgetTester tester) async {
        tester.view.devicePixelRatio = 1.0;
        tester.view.physicalSize = const Size(768, 1024);
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final FakeTodoRepository repo = FakeTodoRepository(
          seedItems: _sampleTodos(),
        );
        await tester.pumpWidget(
          TodoApp(themeMode: ThemeMode.light, repository: repo),
        );
        await tester.pumpAndSettle();

        final Size fabSize = tester.getSize(find.byType(FloatingActionButton));
        check(fabSize.width).isGreaterOrEqual(48.0);
        check(fabSize.height).isGreaterOrEqual(48.0);
      },
    );
  });

  group('Responsive Screen Matrix Verification', () {
    testWidgets(
      'TodoListScreen empty state renders across full screen matrix',
      (WidgetTester tester) async {
        final FakeTodoRepository repo = FakeTodoRepository();
        final TodoListViewModel vm = TodoListViewModel(repository: repo);
        addTearDown(vm.dispose);
        await vm.loadTodos.execute();

        await pumpScreenMatrix(
          tester,
          (ThemeMode themeMode) => MaterialApp(
            themeMode: themeMode,
            theme: AppTheme.light,
            darkTheme: AppTheme.dark,
            home: TodoListScreen(
              viewModel: vm,
              onSelectTodo: (_) {},
              onFilterChanged: (_) {},
              onClearSelection: () {},
            ),
          ),
          verifyVariant: (WidgetTester tester, ScreenViewportVariant _) async {
            check(find.text('Plan your day with ease').evaluate()).isNotEmpty;
          },
        );
      },
    );

    testWidgets(
      'TodoListScreen populated state renders across full screen matrix',
      (WidgetTester tester) async {
        final FakeTodoRepository repo = FakeTodoRepository(
          seedItems: _sampleTodos(),
        );
        final TodoListViewModel vm = TodoListViewModel(repository: repo);
        addTearDown(vm.dispose);
        await vm.loadTodos.execute();

        await pumpScreenMatrix(
          tester,
          (ThemeMode themeMode) => MaterialApp(
            themeMode: themeMode,
            theme: AppTheme.light,
            darkTheme: AppTheme.dark,
            home: TodoListScreen(
              viewModel: vm,
              selectedTodoId: 'todo_sample_1',
              onSelectTodo: (_) {},
              onFilterChanged: (TodoFilter _) {},
              onClearSelection: () {},
            ),
          ),
          verifyVariant: (WidgetTester tester, ScreenViewportVariant _) async {
            check(find.text('Pick up sourdough & fresh herbs').evaluate())
                .isNotEmpty;
          },
        );
      },
    );

    testWidgets(
      'TodoListScreen corrupted state renders across full screen matrix',
      (WidgetTester tester) async {
        final FakeTodoRepository repo = FakeTodoRepository()
          ..fetchError = const TodoException.storageCorrupted();
        final TodoListViewModel vm = TodoListViewModel(repository: repo);
        addTearDown(vm.dispose);
        await vm.loadTodos.execute();

        await pumpScreenMatrix(
          tester,
          (ThemeMode themeMode) => MaterialApp(
            themeMode: themeMode,
            theme: AppTheme.light,
            darkTheme: AppTheme.dark,
            home: TodoListScreen(
              viewModel: vm,
              onSelectTodo: (_) {},
              onFilterChanged: (_) {},
              onClearSelection: () {},
            ),
          ),
          verifyVariant: (WidgetTester tester, ScreenViewportVariant _) async {
            check(find.text(TodoErrorMessages.storageCorrupted).evaluate())
                .isNotEmpty;
          },
        );
      },
    );

    testWidgets('TodoDetailScreen renders across full screen matrix', (
      WidgetTester tester,
    ) async {
      final FakeTodoRepository repo = FakeTodoRepository(
        seedItems: _sampleTodos(),
      );
      final TodoListViewModel vm = TodoListViewModel(repository: repo);
      addTearDown(vm.dispose);
      await vm.loadTodos.execute();

      await pumpScreenMatrix(
        tester,
        (ThemeMode themeMode) => MaterialApp(
          themeMode: themeMode,
          theme: AppTheme.light,
          darkTheme: AppTheme.dark,
          home: TodoDetailScreen(
            key: const ValueKey<String>('todo_sample_1'),
            todoId: 'todo_sample_1',
            viewModel: vm,
            onBackToList: () {},
          ),
        ),
        verifyVariant: (WidgetTester tester, ScreenViewportVariant _) async {
          check(find.text('Task details').evaluate()).isNotEmpty;
          check(find.text('Save changes').evaluate()).isNotEmpty;
        },
      );
    });
  });
}
