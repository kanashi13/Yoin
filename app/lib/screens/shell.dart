import 'package:flutter/material.dart';

import '../core/yoin_core.dart';
import '../history.dart';
import 'history_screen.dart';
import 'home_screen.dart';
import 'new_file_screen.dart';
import 'settings_screen.dart';

class Shell extends StatefulWidget {
  const Shell({
    super.key,
    required this.core,
    required this.history,
    required this.themeMode,
    required this.onThemeModeChanged,
    required this.onModelChanged,
  });

  final YoinCore core;
  final HistoryStore history;
  final ThemeMode themeMode;
  final ValueChanged<ThemeMode> onThemeModeChanged;
  final ValueChanged<String> onModelChanged;

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int _i = 0;

  static const _labels = [
    'خانه',
    'فایل جدید',
    'تاریخچه',
    'تنظیمات',
  ];

  static const _icons = [
    Icons.mic,
    Icons.audio_file,
    Icons.history,
    Icons.settings,
  ];

  @override
  Widget build(BuildContext context) {
    final pages = [
      HomeScreen(
        core: widget.core,
        history: widget.history,
      ),
      NewFileScreen(
        core: widget.core,
        history: widget.history,
      ),
      HistoryScreen(
        history: widget.history,
      ),
      SettingsScreen(
        core: widget.core,
        themeMode: widget.themeMode,
        onThemeModeChanged: widget.onThemeModeChanged,
        onModelChanged: widget.onModelChanged,
      ),
    ];

    final wide = MediaQuery.sizeOf(context).width >= 600;

    return Scaffold(
      body: SafeArea(
        child: Row(
          children: [
            if (wide)
              NavigationRail(
                selectedIndex: _i,
                onDestinationSelected: (v) {
                  setState(() => _i = v);
                },
                labelType: NavigationRailLabelType.all,
                destinations: [
                  for (var k = 0; k < 4; k++)
                    NavigationRailDestination(
                      icon: Icon(_icons[k]),
                      label: Text(_labels[k]),
                    ),
                ],
              ),

            Expanded(
              child: IndexedStack(
                index: _i,
                children: pages,
              ),
            ),
          ],
        ),
      ),

      bottomNavigationBar: wide
          ? null
          : NavigationBar(
              selectedIndex: _i,
              onDestinationSelected: (v) {
                setState(() => _i = v);
              },
              destinations: [
                for (var k = 0; k < 4; k++)
                  NavigationDestination(
                    icon: Icon(_icons[k]),
                    label: _labels[k],
                  ),
              ],
            ),
    );
  }
}