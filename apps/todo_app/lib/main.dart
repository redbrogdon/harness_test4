import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'data/repositories/todo_repository.dart';
import 'data/services/local_storage_service.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final LocalStorageService storage = SharedPrefsLocalStorageService();
  final TodoRepository repository = LocalTodoRepository(storage: storage);
  runApp(TodoApp(repository: repository));
}
