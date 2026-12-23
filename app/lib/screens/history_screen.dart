import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../history.dart';

class HistoryScreen extends StatelessWidget {
  const HistoryScreen({super.key, required this.history});

  final HistoryStore history;

  Future<void> _rename(BuildContext context, TranscriptEntry entry) async {
    final controller = TextEditingController(text: entry.title);

    final title = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('تغییر نام'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'نام رونویسی',
          ),
          onSubmitted: (value) => Navigator.pop(context, value.trim()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('انصراف'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            child: const Text('ذخیره'),
          ),
        ],
      ),
    );

    controller.dispose();

    if (title == null || title.isEmpty || !context.mounted) return;

    try {
      await history.rename(entry.id, title);
    } catch (error) {
      if (context.mounted) {
        _showMessage(context, 'تغییر نام انجام نشد: $error');
      }
    }
  }

  Future<void> _delete(BuildContext context, TranscriptEntry entry) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('حذف رونویسی'),
        content: Text('آیا از حذف «${entry.title}» مطمئن هستید؟'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('انصراف'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('حذف'),
          ),
        ],
      ),
    );

    if (confirmed != true || !context.mounted) return;

    try {
      await history.delete(entry.id);
      if (context.mounted) {
        _showMessage(context, 'رونویسی حذف شد.');
      }
    } catch (error) {
      if (context.mounted) {
        _showMessage(context, 'حذف انجام نشد: $error');
      }
    }
  }

  Future<void> _togglePin(
    BuildContext context,
    TranscriptEntry entry,
  ) async {
    try {
      await history.setPinned(entry.id, !entry.pinned);
    } catch (error) {
      if (context.mounted) {
        _showMessage(context, 'تغییر وضعیت پین انجام نشد: $error');
      }
    }
  }

  void _showMessage(BuildContext context, String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;

    return ListenableBuilder(
      listenable: history,
      builder: (context, _) {
        final items = history.items;

        return Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('تاریخچه', style: t.titleLarge),
              const SizedBox(height: 16),
              if (items.isEmpty)
                Text(
                  'هنوز رونویسی‌ای ذخیره نشده است.',
                  style: t.bodySmall,
                ),
              Expanded(
                child: ListView.separated(
                  itemCount: items.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (context, i) {
                    final entry = items[i];

                    return Card(
                      child: ListTile(
                        leading: entry.pinned
                            ? const Icon(Icons.push_pin)
                            : const Icon(Icons.description_outlined),
                        title: Text(entry.title, style: t.titleMedium),
                        subtitle: Text(
                          entry.text.isEmpty
                              ? 'متنی برای این رونویسی ثبت نشده است.'
                              : entry.text,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        onTap: () {
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) =>
                                  TranscriptDetailScreen(entry: entry),
                            ),
                          );
                        },
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip: 'اشتراک‌گذاری',
                              icon: const Icon(Icons.share),
                              onPressed: () => Share.share(entry.text),
                            ),
                            PopupMenuButton<String>(
                              tooltip: 'مدیریت رونویسی',
                              onSelected: (value) {
                                switch (value) {
                                  case 'rename':
                                    _rename(context, entry);
                                  case 'pin':
                                    _togglePin(context, entry);
                                  case 'delete':
                                    _delete(context, entry);
                                }
                              },
                              itemBuilder: (context) => [
                                const PopupMenuItem(
                                  value: 'rename',
                                  child: ListTile(
                                    leading: Icon(Icons.edit),
                                    title: Text('تغییر نام'),
                                  ),
                                ),
                                PopupMenuItem(
                                  value: 'pin',
                                  child: ListTile(
                                    leading: Icon(
                                      entry.pinned
                                          ? Icons.push_pin_outlined
                                          : Icons.push_pin,
                                    ),
                                    title: Text(
                                      entry.pinned ? 'برداشتن پین' : 'پین کردن',
                                    ),
                                  ),
                                ),
                                const PopupMenuItem(
                                  value: 'delete',
                                  child: ListTile(
                                    leading: Icon(Icons.delete_outline),
                                    title: Text('حذف'),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class TranscriptDetailScreen extends StatelessWidget {
  const TranscriptDetailScreen({
    super.key,
    required this.entry,
  });

  final TranscriptEntry entry;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        title: Text(entry.title),
        actions: [
          IconButton(
            tooltip: 'کپی متن',
            icon: const Icon(Icons.copy),
            onPressed: () async {
              await Clipboard.setData(
                ClipboardData(text: entry.text),
              );

              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('متن کپی شد.')),
                );
              }
            },
          ),
          IconButton(
            tooltip: 'اشتراک‌گذاری',
            icon: const Icon(Icons.share),
            onPressed: () => Share.share(entry.text),
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '${entry.createdAt.year}/'
              '${entry.createdAt.month.toString().padLeft(2, '0')}/'
              '${entry.createdAt.day.toString().padLeft(2, '0')}',
              style: t.bodySmall,
            ),
            const SizedBox(height: 16),
            Expanded(
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: SingleChildScrollView(
                    child: SelectableText(
                      entry.text.isEmpty
                          ? 'متنی برای این رونویسی ثبت نشده است.'
                          : entry.text,
                      style: t.bodyMedium,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
