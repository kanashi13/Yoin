import 'package:flutter/material.dart';

import '../core/yoin_core.dart';
import '../theme.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({
    super.key,
    required this.core,
    required this.themeMode,
    required this.onThemeModeChanged,
    required this.onModelChanged,
  });

  final YoinCore core;
  final ThemeMode themeMode;
  final ValueChanged<ThemeMode> onThemeModeChanged;
  final ValueChanged<String> onModelChanged;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;

    final (label, color) = switch (core.modelState) {
      ModelState.ready => ('مدل آماده است', YoinColors.success),
      ModelState.downloading => ('در حال دانلود مدل…', YoinColors.warning),
      ModelState.missing => ('مدل نصب نشده', YoinColors.warning),
    };

    return Padding(
      padding: const EdgeInsets.all(16),
      child: ListView(
        children: [
          Text('تنظیمات', style: t.titleLarge),
          const SizedBox(height: 20),
          Text('ظاهر برنامه', style: t.titleMedium),
          const SizedBox(height: 8),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.palette_outlined),
                      SizedBox(width: 10),
                      Text('انتخاب پوسته'),
                    ],
                  ),
                  const SizedBox(height: 16),
                  SegmentedButton<ThemeMode>(
                    showSelectedIcon: false,
                    expandedInsets: EdgeInsets.zero,
                    segments: const [
                      ButtonSegment(
                        value: ThemeMode.dark,
                        icon: Icon(Icons.dark_mode_outlined),
                        label: Text('تاریک'),
                      ),
                      ButtonSegment(
                        value: ThemeMode.light,
                        icon: Icon(Icons.light_mode_outlined),
                        label: Text('روشن'),
                      ),
                      ButtonSegment(
                        value: ThemeMode.system,
                        icon: Icon(Icons.settings_suggest_outlined),
                        label: Text('سیستم'),
                      ),
                    ],
                    selected: {themeMode},
                    onSelectionChanged: (selection) {
                      onThemeModeChanged(selection.first);
                    },
                  ),
                  const SizedBox(height: 12),
                  Text(
                    switch (themeMode) {
                      ThemeMode.dark => 'پوسته تاریک فعال است.',
                      ThemeMode.light => 'پوسته روشن فعال است.',
                      ThemeMode.system =>
                        'ظاهر برنامه با تنظیمات سیستم‌عامل هماهنگ می‌شود.',
                    },
                    style: t.bodySmall,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),
          Text('مدل و پردازش', style: t.titleMedium),
          const SizedBox(height: 8),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.memory),
                      SizedBox(width: 10),
                      Text('مدل تشخیص گفتار'),
                    ],
                  ),
                  const SizedBox(height: 16),
                  SegmentedButton<String>(
                    showSelectedIcon: false,
                    expandedInsets: EdgeInsets.zero,
                    segments: const [
                      ButtonSegment(
                        value: 'fa',
                        label: Text('فقط فارسی'),
                      ),
                      ButtonSegment(
                        value: 'en-fa',
                        label: Text('فارسی + انگلیسی'),
                      ),
                    ],
                    selected: {core.selectedModel},
                    onSelectionChanged: (selection) {
                      onModelChanged(selection.first);
                    },
                  ),
                  const SizedBox(height: 12),
                  Text(
                    core.selectedModel == 'fa'
                        ? 'مدل فارسی برای تشخیص گفتار فارسی انتخاب شده است.'
                        : 'مدل دوزبانه برای تشخیص گفتار فارسی و انگلیسی انتخاب شده است.',
                    style: t.bodySmall,
                  ),
                  const SizedBox(height: 12),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(Icons.circle, size: 12, color: color),
                    title: Text(label),
                    subtitle: Text(
                      core.selectedModel == 'fa'
                          ? 'fa.tzf'
                          : 'en-fa.tzf',
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'همهٔ پردازش روی دستگاه انجام می‌شود. '
            'مدل انتخاب‌شده برای رونویسی فایل و ضبط زنده استفاده خواهد شد.',
            style: t.bodySmall,
          ),
        ],
      ),
    );
  }
}
