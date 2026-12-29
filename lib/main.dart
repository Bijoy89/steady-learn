import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/app.dart';
import 'core/storage/app_database.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final database = await AppDatabase.open();
  runApp(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [appDatabaseProvider.overrideWithValue(database)],
      child: const SteadyLearnApp(),
    ),
  );
}
