import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:yoin/core/yoin_core.dart';
import 'package:yoin/data/database/yoin_database.dart';
import 'package:yoin/data/repositories/project_repository.dart';
import 'package:yoin/history.dart';
import 'package:yoin/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('app starts on home screen in RTL Persian', (tester) async {
    SharedPreferences.setMockInitialValues({});

    final preferences = await SharedPreferences.getInstance();

    final database = YoinDatabase.forTesting(
      NativeDatabase.memory(),
    );

    final repository = ProjectRepository(database);
    final history = HistoryStore(repository);

    await history.load();

    await tester.pumpWidget(
      YoinApp(
        core: MockCore(),
        preferences: preferences,
        history: history,
        database: database,
        initialThemeMode: ThemeMode.dark,
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('رونویسی زنده'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());

    await tester.pumpAndSettle();
  });
}
