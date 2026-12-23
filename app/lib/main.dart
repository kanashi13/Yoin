import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core/model_assets.dart';
import 'core/rust_core.dart';
import 'core/yoin_core.dart';
import 'data/database/yoin_database.dart';
import 'data/repositories/project_repository.dart';
import 'history.dart';
import 'screens/shell.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final preferences = await SharedPreferences.getInstance();

  final savedTheme = preferences.getString('theme_mode');
  final savedModel = preferences.getString('stt_model');
  final initialModel = savedModel == 'en-fa' ? 'en-fa' : 'fa';

  final initialThemeMode = switch (savedTheme) {
    'light' => ThemeMode.light,
    'system' => ThemeMode.system,
    _ => ThemeMode.dark,
  };

  final modelDir = await ModelAssets.ensureModels();

  final database = YoinDatabase();
  final repository = ProjectRepository(database);
  final history = HistoryStore(repository);

  await history.load();

  runApp(
    YoinApp(
      core: RustCore(
        modelDir: modelDir,
        model: initialModel,
        lang: initialModel == 'fa' ? 'fa' : 'fa,en',
      ),
      preferences: preferences,
      history: history,
      database: database,
      initialThemeMode: initialThemeMode,
    ),
  );
}

class YoinApp extends StatefulWidget {
  const YoinApp({
    super.key,
    required this.core,
    required this.preferences,
    required this.history,
    required this.database,
    required this.initialThemeMode,
  });

  final YoinCore core;
  final SharedPreferences preferences;
  final HistoryStore history;
  final YoinDatabase database;
  final ThemeMode initialThemeMode;

  @override
  State<YoinApp> createState() => _YoinAppState();
}

class _YoinAppState extends State<YoinApp> {
  late ThemeMode _themeMode = widget.initialThemeMode;

  void _changeModel(String model) {
    if (widget.core.selectedModel == model) return;

    setState(() {
      widget.core.selectModel(model);
    });

    unawaited(widget.preferences.setString('stt_model', model));
  }

  void _changeThemeMode(ThemeMode mode) {
    setState(() {
      _themeMode = mode;
    });

    final value = switch (mode) {
      ThemeMode.dark => 'dark',
      ThemeMode.light => 'light',
      ThemeMode.system => 'system',
    };

    unawaited(
      widget.preferences.setString('theme_mode', value),
    );
  }

  @override
  void dispose() {
    widget.history.dispose();
    unawaited(widget.database.close());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Yoin 余韻',
      debugShowCheckedModeBanner: false,
      theme: buildLightTheme(),
      darkTheme: buildDarkTheme(),
      themeMode: _themeMode,
      locale: const Locale('fa'),
      supportedLocales: const [
        Locale('fa'),
        Locale('en'),
      ],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: Shell(
        core: widget.core,
        history: widget.history,
        themeMode: _themeMode,
        onThemeModeChanged: _changeThemeMode,
        onModelChanged: _changeModel,
      ),
    );
  }
}
