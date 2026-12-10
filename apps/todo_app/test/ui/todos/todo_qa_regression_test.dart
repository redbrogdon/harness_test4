import 'dart:async';

import 'package:checks/checks.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:todo_app/app.dart';
import 'package:todo_app/domain/models/todo_error.dart';
import 'package:todo_app/domain/models/todo_item.dart';
import 'package:todo_app/ui/todos/widgets/todo_list_screen.dart';

import '../../fakes/fake_todo_repository.dart';
import '../../helpers/screen_matrix_harness.dart';

List<TodoItem> _qaSampleTodos() {
  final DateTime t1 = DateTime.utc(2026, 12, 10, 9, 0);
  final DateTime t2 = DateTime.utc(2026, 12, 10, 10, 0);
  return <TodoItem>[
    TodoItem(
      id: 'todo_qa_1',
      title: 'Draft release notes',
      notes: 'Include local storage highlights',
      isCompleted: false,
      createdAt: t2,
      updatedAt: t2,
    ),
    TodoItem(
      id: 'todo_qa_2',
      title: 'Archive sprint board',
      notes: '',
      isCompleted: true,
      createdAt: t1,
      updatedAt: t2,
      completedAt: t2,
    ),
  ];
}

void main() {
  group('QA State Coverage: Loading, IO Error & Deep Links', () {
    testWidgets(
      'displays loading skeleton while fetch is pending, then IO error card with Retry recovery',
      (WidgetTester tester) async {
        tester.view.devicePixelRatio = 1.0;
        tester.view.physicalSize = const Size(390, 844);
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final Completer<void> gate = Completer<void>();
        final FakeTodoRepository repo =
            FakeTodoRepository(seedItems: _qaSampleTodos())
              ..fetchGate = gate
              ..fetchError = const TodoException.storageIoError();

        await tester.pumpWidget(
          TodoApp(themeMode: ThemeMode.light, repository: repo),
        );
        await tester.pump();

        // While initial load is pending: FAB is hidden and tasks are not shown yet.
        check(find.byType(FloatingActionButton).evaluate()).isEmpty;
        check(find.text('Draft release notes').evaluate()).isEmpty;

        // Resolve initial fetch with STORAGE_IO_ERROR -> retryable error card.
        gate.complete();
        await tester.pumpAndSettle();

        check(find.text('Unable to load tasks').evaluate()).isNotEmpty;
        check(find.text(TodoErrorMessages.storageIoError).evaluate())
            .isNotEmpty;

        // Clear error and tap Retry -> populated list renders cleanly.
        repo.fetchGate = null;
        repo.fetchError = null;
        await tester.tap(find.text('Retry'));
        await tester.pumpAndSettle();

        check(find.text('Draft release notes').evaluate()).isNotEmpty;
        check(find.text('1 task remaining').evaluate()).isNotEmpty;
      },
    );

    testWidgets(
      'rejects all reserved route segments and unknown paths with NotFoundScreen',
      (WidgetTester tester) async {
        for (final String badLocation in <String>[
          '/todos/create',
          '/todos/edit',
          '/todos/dev',
          '/todos/nonexistent_task_99',
          '/unknown/nested/path',
        ]) {
          final FakeTodoRepository repo = FakeTodoRepository(
            seedItems: _qaSampleTodos(),
          );
          await tester.pumpWidget(
            TodoApp(
              themeMode: ThemeMode.light,
              repository: repo,
              initialLocation: badLocation,
            ),
          );
          await tester.pumpAndSettle();

          check(
            because: 'Expected NotFoundScreen for "$badLocation"',
            find.text('Task not found').evaluate(),
          ).isNotEmpty;
          check(find.text(TodoErrorMessages.notFound).evaluate()).isNotEmpty;
        }
      },
    );

    testWidgets(
      'initializes filter from URL query and normalizes invalid query to All',
      (WidgetTester tester) async {
        tester.view.devicePixelRatio = 1.0;
        tester.view.physicalSize = const Size(390, 844);
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final FakeTodoRepository repoCompleted = FakeTodoRepository(
          seedItems: _qaSampleTodos(),
        );
        await tester.pumpWidget(
          TodoApp(
            key: const ValueKey<String>('filter-completed'),
            themeMode: ThemeMode.light,
            repository: repoCompleted,
            initialLocation: '/?filter=completed',
          ),
        );
        await tester.pumpAndSettle();

        check(find.text('Archive sprint board').evaluate()).isNotEmpty;
        check(find.text('Draft release notes').evaluate()).isEmpty;

        final FakeTodoRepository repoInvalid = FakeTodoRepository(
          seedItems: _qaSampleTodos(),
        );
        await tester.pumpWidget(
          TodoApp(
            key: const ValueKey<String>('filter-invalid'),
            themeMode: ThemeMode.light,
            repository: repoInvalid,
            initialLocation: '/?filter=invalid_value',
          ),
        );
        await tester.pumpAndSettle();

        check(find.text('Draft release notes').evaluate()).isNotEmpty;
        check(find.text('Archive sprint board').evaluate()).isNotEmpty;
      },
    );
  });

  group('QA Create Modal Validation, Errors & Filter Visibility', () {
    testWidgets(
      'validates notes > 2,000 chars, surfaces limit & IO errors preserving draft, and switches Completed filter to All on create',
      (WidgetTester tester) async {
        tester.view.devicePixelRatio = 1.0;
        tester.view.physicalSize = const Size(390, 844);
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final FakeTodoRepository repo = FakeTodoRepository(
          seedItems: _qaSampleTodos(),
        );
        await tester.pumpWidget(
          TodoApp(
            themeMode: ThemeMode.light,
            repository: repo,
            initialLocation: '/?filter=completed',
          ),
        );
        await tester.pumpAndSettle();

        // Open Create modal while on Completed filter.
        await tester.tap(find.text('New task'));
        await tester.pumpAndSettle();

        // Notes > 2,000 chars triggers inline error preserving input.
        await tester.enterText(
          find.widgetWithText(TextField, 'Title'),
          'Write QA checklist',
        );
        await tester.enterText(
          find.widgetWithText(TextField, 'Notes'),
          'n' * 2001,
        );
        await tester.tap(find.text('Add task'));
        await tester.pumpAndSettle();
        check(find.text(TodoErrorMessages.invalidNotes).evaluate()).isNotEmpty;

        // Trim notes back into bounds, inject STORAGE_LIMIT_REACHED.
        await tester.enterText(
          find.widgetWithText(TextField, 'Notes'),
          'Keep draft intact',
        );
        repo.createError = const TodoException.storageLimitReached();
        await tester.tap(find.text('Add task'));
        await tester.pumpAndSettle();
        check(find.text(TodoErrorMessages.storageLimitReached).evaluate())
            .isNotEmpty;

        // Inject STORAGE_IO_ERROR -> draft still intact, user can retry.
        repo.createError = const TodoException.storageIoError();
        await tester.tap(find.text('Add task'));
        await tester.pumpAndSettle();
        check(find.text(TodoErrorMessages.storageIoError).evaluate())
            .isNotEmpty;
        final TextField titleField = tester.widget<TextField>(
          find.widgetWithText(TextField, 'Title'),
        );
        check(titleField.controller?.text).equals('Write QA checklist');

        // Clear error and retry -> succeeds and switches Completed -> All so
        // the newly created active task is immediately visible.
        repo.createError = null;
        await tester.tap(find.text('Add task'));
        await tester.pumpAndSettle();

        check(find.text('Write QA checklist').evaluate()).isNotEmpty;
        check(find.text('Draft release notes').evaluate()).isNotEmpty;
      },
    );
  });

  group('QA Detail Flows: Toggle, Delete+Undo, Dirty Switch & Errors', () {
    testWidgets(
      'toggles completion in detail view, deletes with Undo back to list, and surfaces save IO error preserving edits',
      (WidgetTester tester) async {
        tester.view.devicePixelRatio = 1.0;
        tester.view.physicalSize = const Size(390, 844);
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final FakeTodoRepository repo = FakeTodoRepository(
          seedItems: _qaSampleTodos(),
        );
        await tester.pumpWidget(
          TodoApp(themeMode: ThemeMode.light, repository: repo),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Draft release notes'));
        await tester.pumpAndSettle();
        check(find.text('Task details').evaluate()).isNotEmpty;

        // Toggle completion directly inside TodoDetailScreen.
        await tester.tap(
          find.bySemanticsLabel("Mark 'Draft release notes' as complete"),
        );
        await tester.pumpAndSettle();
        check(find.text('Completed').evaluate()).isNotEmpty;
        check(find.textContaining('Completed ').evaluate()).isNotEmpty;

        // Inject STORAGE_IO_ERROR on save -> inline error banner preserves unsaved text.
        repo.updateError = const TodoException.storageIoError();
        await tester.enterText(
          find.widgetWithText(TextField, 'Title'),
          'Draft final release notes',
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Save changes'));
        await tester.pumpAndSettle();
        check(find.text(TodoErrorMessages.storageIoError).evaluate())
            .isNotEmpty;
        final TextField titleField = tester.widget<TextField>(
          find.widgetWithText(TextField, 'Title'),
        );
        check(titleField.controller?.text).equals('Draft final release notes');
        repo.updateError = null;

        // Delete directly from detail view -> returns to list + Undo restores task.
        await tester.tap(find.text('Delete task'));
        await tester.pumpAndSettle();
        check(find.byType(TodoListScreen).evaluate()).isNotEmpty;
        check(find.text('Draft release notes').evaluate()).isEmpty;
        check(find.text('Task deleted').evaluate()).isNotEmpty;

        await tester.tap(find.text('Undo'));
        await tester.pumpAndSettle();
        check(find.text('Draft release notes').evaluate()).isNotEmpty;
      },
    );

    testWidgets(
      'Expanded master-detail prompts Discard unsaved changes before switching tasks',
      (WidgetTester tester) async {
        tester.view.devicePixelRatio = 1.0;
        tester.view.physicalSize = const Size(1440, 900);
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final FakeTodoRepository repo = FakeTodoRepository(
          seedItems: _qaSampleTodos(),
        );
        await tester.pumpWidget(
          TodoApp(themeMode: ThemeMode.light, repository: repo),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Draft release notes'));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.widgetWithText(TextField, 'Title'),
          'Unsaved title draft',
        );
        await tester.pumpAndSettle();

        // Tap second task -> Discard dialog guards unsaved edits.
        await tester.tap(find.text('Archive sprint board'));
        await tester.pumpAndSettle();
        check(find.text('Discard unsaved changes?').evaluate()).isNotEmpty;

        // Keep editing keeps current task and unsaved draft.
        await tester.tap(find.text('Keep editing'));
        await tester.pumpAndSettle();
        final TextField keptField = tester.widget<TextField>(
          find.widgetWithText(TextField, 'Title'),
        );
        check(keptField.controller?.text).equals('Unsaved title draft');

        // Confirm Discard switches to second task cleanly.
        await tester.tap(find.text('Archive sprint board'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Discard'));
        await tester.pumpAndSettle();
        final TextField switchedField = tester.widget<TextField>(
          find.widgetWithText(TextField, 'Title'),
        );
        check(switchedField.controller?.text).equals('Archive sprint board');
      },
    );

    testWidgets(
      'TodoDetailScreen displays non-destructive recovery card on STORAGE_CORRUPTED',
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
          TodoApp(
            themeMode: ThemeMode.light,
            repository: repo,
            initialLocation: '/todos/todo_qa_1',
          ),
        );
        await tester.pumpAndSettle();

        check(find.text(TodoErrorMessages.storageCorrupted).evaluate())
            .isNotEmpty;
        check(find.text('Retry').evaluate()).isNotEmpty;
        check(find.text('Reset local data').evaluate()).isNotEmpty;
        check(find.text('Back to tasks').evaluate()).isNotEmpty;
      },
    );
  });

  group('QA Modal Safety under GoRouter & Semantics Verification', () {
    testWidgets(
      'mid-submit bottom-sheet drag dismissal never pops the root GoRouter page',
      (WidgetTester tester) async {
        tester.view.devicePixelRatio = 1.0;
        tester.view.physicalSize = const Size(390, 844);
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final Completer<void> createGate = Completer<void>();
        final FakeTodoRepository repo = FakeTodoRepository(
          seedItems: _qaSampleTodos(),
        )..createGate = createGate;

        await tester.pumpWidget(
          TodoApp(themeMode: ThemeMode.light, repository: repo),
        );
        await tester.pumpAndSettle();

        // Open compact bottom sheet and start async submit.
        await tester.tap(find.text('New task'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.widgetWithText(TextField, 'Title'),
          'Mid-submit drag task',
        );
        await tester.pump();

        await tester.tap(find.text('Add task'));
        await tester.pump();

        // Drag the bottom sheet downward while createTodo is still in flight.
        await tester.fling(
          find.text('New task').last,
          const Offset(0, 600),
          1200,
        );
        await tester.pump();

        // Complete the async write after/during sheet dismissal.
        createGate.complete();
        await tester.pumpAndSettle();

        // Underlying root TodoListScreen must remain mounted and intact.
        check(tester.takeException()).isNull;
        check(find.byType(TodoListScreen).evaluate()).isNotEmpty;
        check(find.text('Mid-submit drag task').evaluate()).isNotEmpty;
      },
    );

    testWidgets(
      'same-frame scrim tap on CreateTodoModal dialog never pops root GoRouter page',
      (WidgetTester tester) async {
        tester.view.devicePixelRatio = 1.0;
        tester.view.physicalSize = const Size(1024, 768);
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final FakeTodoRepository repo = FakeTodoRepository(
          seedItems: _qaSampleTodos(),
        );
        await tester.pumpWidget(
          TodoApp(themeMode: ThemeMode.light, repository: repo),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('New task'));
        await tester.pumpAndSettle();
        check(find.byType(Dialog).evaluate()).isNotEmpty;

        // Rapid double scrim tap in same frame sequence.
        await tester.tapAt(const Offset(10, 10));
        await tester.tapAt(const Offset(10, 10));
        await tester.pumpAndSettle();

        check(tester.takeException()).isNull;
        check(find.byType(TodoListScreen).evaluate()).isNotEmpty;
        check(find.byType(Dialog).evaluate()).isEmpty;
      },
    );

    testWidgets(
      'exposes SemanticsAction.tap on task body row and detail completion toggle',
      (WidgetTester tester) async {
        tester.view.devicePixelRatio = 1.0;
        tester.view.physicalSize = const Size(390, 844);
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final SemanticsHandle handle = tester.ensureSemantics();
        try {
          final FakeTodoRepository repo = FakeTodoRepository(
            seedItems: _qaSampleTodos(),
          );
          await tester.pumpWidget(
            TodoApp(themeMode: ThemeMode.light, repository: repo),
          );
          await tester.pumpAndSettle();

          final Finder bodyFinder = find.bySemanticsLabel(
            'Draft release notes. Active. Include local storage highlights. '
            'Open details',
          );
          final SemanticsNode bodyNode = tester.getSemantics(bodyFinder);
          check(bodyNode.getSemanticsData().hasAction(SemanticsAction.tap))
              .isTrue;

          await tester.tap(bodyFinder);
          await tester.pumpAndSettle();

          final SemanticsNode detailToggleNode = tester.getSemantics(
            find.bySemanticsLabel("Mark 'Draft release notes' as complete"),
          );
          check(
            detailToggleNode.getSemanticsData().hasAction(SemanticsAction.tap),
          ).isTrue;
        } finally {
          handle.dispose();
        }
      },
    );

    testWidgets(
      'CreateTodoModal renders without overflow across compact, landscape+keyboard, 200% text, and desktop',
      (WidgetTester tester) async {
        const List<ScreenViewportVariant> modalVariants =
            <ScreenViewportVariant>[
              ScreenViewportVariant(
                name: 'modal-compact-320x568',
                logicalSize: Size(320, 568),
                platform: TargetPlatform.iOS,
              ),
              ScreenViewportVariant(
                name: 'modal-phone-keyboard-390x844',
                logicalSize: Size(390, 844),
                viewPadding: EdgeInsets.only(top: 47),
                platform: TargetPlatform.iOS,
              ),
              ScreenViewportVariant(
                name: 'modal-phone-200pct-360x800',
                logicalSize: Size(360, 800),
                textScaleFactor: 2.0,
                platform: TargetPlatform.android,
              ),
              ScreenViewportVariant(
                name: 'modal-landscape-keyboard-844x390',
                logicalSize: Size(844, 390),
                platform: TargetPlatform.iOS,
              ),
              ScreenViewportVariant(
                name: 'modal-desktop-dark-1440x900',
                logicalSize: Size(1440, 900),
                platform: TargetPlatform.macOS,
                themeMode: ThemeMode.dark,
              ),
            ];

        await pumpScreenMatrix(
          tester,
          (ThemeMode themeMode) => TodoApp(
            key: ValueKey<String>(
              'modal-host-${themeMode.name}-${tester.view.physicalSize}',
            ),
            themeMode: themeMode,
            repository: FakeTodoRepository(seedItems: _qaSampleTodos()),
          ),
          variants: modalVariants,
          verifyVariant: (WidgetTester tester, ScreenViewportVariant variant) async {
            final List<FlutterErrorDetails> modalErrors =
                <FlutterErrorDetails>[];
            final void Function(FlutterErrorDetails)? previousOnError =
                FlutterError.onError;
            FlutterError.onError = (FlutterErrorDetails details) {
              modalErrors.add(details);
            };
            try {
              final Finder trigger = find.text('New task').evaluate().isNotEmpty
                  ? find.text('New task').first
                  : find.byTooltip('New task').first;
              await tester.tap(trigger);
              await tester.pumpAndSettle();

              if (variant.name.contains('keyboard')) {
                tester.view.viewInsets = const FakeViewPadding(bottom: 320);
                await tester.pumpAndSettle();
              }

              check(
                because: 'Modal failed to open on ${variant.name}',
                find.text('Add task').evaluate(),
              ).isNotEmpty;
              check(
                because: 'Layout exception on ${variant.name}',
                tester.takeException(),
              ).isNull;
              check(
                because:
                    'FlutterError(s) on ${variant.name}: '
                    '${modalErrors.map((FlutterErrorDetails e) => e.exceptionAsString()).join('; ')}',
                modalErrors,
              ).isEmpty;

              tester.view.resetViewInsets();
              await tester.pumpAndSettle();

              await tester.tap(find.byTooltip('Close'));
              await tester.pumpAndSettle();
            } finally {
              FlutterError.onError = previousOnError;
            }
          },
        );
      },
    );
  });
}
