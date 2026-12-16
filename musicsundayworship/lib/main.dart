import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'data/database.dart';
import 'data/song_repository.dart';
import 'data/theme_repository.dart';
import 'features/library/library_page.dart';
import 'theme/app_theme.dart';

void main() {
  final database = AppDatabase();
  runApp(
    ProviderScope(
      overrides: [appDatabaseProvider.overrideWithValue(database)],
      child: MyApp(database: database),
    ),
  );
}

class MyApp extends StatelessWidget {
  const MyApp({super.key, this.database});

  final AppDatabase? database;

  Widget _buildApp(ThemeMode themeMode) => MaterialApp(
    title: 'MusicSundayWorship',
    theme: AppTheme.light(),
    darkTheme: AppTheme.dark(),
    themeMode: themeMode,
    home: database == null
        ? const MyHomePage(title: 'Flutter Demo Home Page')
        : const LibraryPage(),
  );

  @override
  Widget build(BuildContext context) {
    if (database == null) {
      return _buildApp(ThemeMode.system);
    }
    return Consumer(
      builder: (context, ref, _) {
        final mode = ref.watch(appThemeModeProvider).value ?? ThemeMode.system;
        return _buildApp(mode);
      },
    );
  }
}

class MyHomePage extends StatefulWidget {
  const MyHomePage({super.key, required this.title});

  final String title;

  @override
  State<MyHomePage> createState() => _MyHomePageState();
}

class _MyHomePageState extends State<MyHomePage> {
  int _counter = 0;

  void _incrementCounter() {
    setState(() {
      _counter++;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Theme.of(context).colorScheme.inversePrimary,
        title: Text(widget.title),
      ),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Text('You have pushed the button this many times:'),
            Text(
              '$_counter',
              style: Theme.of(context).textTheme.headlineMedium,
            ),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: _incrementCounter,
        tooltip: 'Increment',
        child: const Icon(Icons.add),
      ),
    );
  }
}
