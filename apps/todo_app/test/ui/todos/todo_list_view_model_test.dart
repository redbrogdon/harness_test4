import 'dart:async';

import 'package:checks/checks.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:todo_app/domain/models/todo_error.dart';
import 'package:todo_app/domain/models/todo_filter.dart';
import 'package:todo_app/domain/models/todo_item.dart';
import 'package:todo_app/ui/todos/view_models/todo_list_view_model.dart';
import 'package:todo_app/utils/result.dart';

import '../../fakes/fake_todo_repository.dart';

void main() {
  group('TodoListViewModel', () {
    test('loads, filters, computes counts, and looks up tasks by ID', () async {
      final DateTime t1 = DateTime.utc(2026, 12, 10, 9, 0);
      final DateTime t2 = DateTime.utc(2026, 12, 10, 10, 0);
      final FakeTodoRepository repo = FakeTodoRepository(
        seedItems: <TodoItem>[
          TodoItem(
            id: 'todo_active_1',
            title: 'Active task',
            notes: 'Notes',
            isCompleted: false,
            createdAt: t2,
            updatedAt: t2,
          ),
          TodoItem(
            id: 'todo_done_1',
            title: 'Completed task',
            notes: '',
            isCompleted: true,
            createdAt: t1,
            updatedAt: t2,
            completedAt: t2,
          ),
        ],
      );

      final TodoListViewModel vm = TodoListViewModel(repository: repo);
      addTearDown(vm.dispose);

      await vm.loadTodos.execute();
      check(vm.hasLoadedOnce).isTrue;
      check(vm.loadError).isNull;
      check(vm.totalCount).equals(2);
      check(vm.activeCount).equals(1);
      check(vm.completedCount).equals(1);
      check(vm.todoById('todo_active_1')?.title).equals('Active task');
      check(vm.todoById('missing')).isNull;

      vm.setFilter(TodoFilter.active);
      check(vm.filteredTodos.map((TodoItem i) => i.id).toList())
          .deepEquals(<String>['todo_active_1']);

      vm.setFilter(TodoFilter.completed);
      check(vm.filteredTodos.map((TodoItem i) => i.id).toList())
          .deepEquals(<String>['todo_done_1']);

      vm.setFilter(TodoFilter.all);
      check(vm.filteredTodos.length).equals(2);
    });

    test(
      'executes CRUD, Undo restore, clearCompleted, and reset commands',
      () async {
        final FakeTodoRepository repo = FakeTodoRepository();
        final TodoListViewModel vm = TodoListViewModel(repository: repo);
        addTearDown(vm.dispose);

        await vm.loadTodos.execute();
        await vm.createTodo.execute((title: 'Draft plan', notes: 'Outline V1'));
        check(vm.totalCount).equals(1);

        final TodoItem created = vm.allTodos.first;
        await vm.updateTodo.execute((
          id: created.id,
          title: 'Finalize plan',
          notes: 'Updated notes',
        ));
        check(vm.todoById(created.id)?.title).equals('Finalize plan');

        await vm.toggleTodo.execute(created.id);
        check(vm.completedCount).equals(1);
        check(vm.activeCount).equals(0);

        await vm.clearCompleted.execute();
        check(vm.totalCount).equals(0);

        final List<TodoItem> removedBatch =
            (vm.clearCompleted.result! as Ok<List<TodoItem>>).value;
        await vm.restoreTodos.execute(removedBatch);
        check(vm.totalCount).equals(1);
        check(vm.completedCount).equals(1);

        await vm.deleteTodo.execute(created.id);
        check(vm.totalCount).equals(0);

        final TodoItem removedSingle =
            (vm.deleteTodo.result! as Ok<TodoItem>).value;
        await vm.restoreTodos.execute(<TodoItem>[removedSingle]);
        check(vm.totalCount).equals(1);
      },
    );

    test(
      'propagates storageCorrupted and recovers via resetCorruptedStorage',
      () async {
        final FakeTodoRepository repo = FakeTodoRepository()
          ..fetchError = const TodoException.storageCorrupted();
        final TodoListViewModel vm = TodoListViewModel(repository: repo);
        addTearDown(vm.dispose);

        await vm.loadTodos.execute();
        check(vm.isStorageCorrupted).isTrue;
        check(vm.loadError?.userMessage)
            .equals(TodoErrorMessages.storageCorrupted);

        await vm.resetCorruptedStorage.execute();
        check(repo.resetCallCount).equals(1);
        check(vm.isStorageCorrupted).isFalse;
        check(vm.loadError).isNull;
        check(vm.totalCount).equals(0);
      },
    );

    test(
      'remains disposal-safe when async fetch completes after dispose',
      () async {
        final Completer<void> gate = Completer<void>();
        final FakeTodoRepository repo = FakeTodoRepository()..fetchGate = gate;
        final TodoListViewModel vm = TodoListViewModel(repository: repo);

        final Future<void> pendingLoad = vm.loadTodos.execute();
        check(vm.isInitialLoading).isTrue;

        vm.dispose();
        gate.complete();
        await pendingLoad;
        // Reaching here without throwing FlutterError confirms disposal safety.
        check(vm.loadTodos.running).isFalse;
      },
    );
  });
}
