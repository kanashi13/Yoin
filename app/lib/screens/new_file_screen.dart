import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../core/transcript_exporter.dart';
import '../core/yoin_core.dart';
import '../history.dart';
import '../models/transcript_segment.dart';
import '../theme.dart';

class NewFileScreen extends StatefulWidget {
  const NewFileScreen({
    super.key,
    required this.core,
    required this.history,
  });

  final YoinCore core;
  final HistoryStore history;

  @override
  State<NewFileScreen> createState() => _NewFileScreenState();
}

class _NewFileScreenState extends State<NewFileScreen> {
  StreamSubscription<CoreEvent>? _subscription;

  final List<TranscriptSegment> _segments = [];

  double? _progress;
  String? _result;
  String? _name;
  String? _audioPath;
  String? _status;

  bool _processing = false;
  bool _cancelling = false;
  bool _completed = false;
  bool _exporting = false;
  bool _saving = false;

  String _buildTranscript() {
    return TranscriptExporter.toTxt(_segments);
  }

  Future<void> _pick() async {
    if (_processing || _exporting || _saving) return;

    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: [
        'wav',
        'mp3',
        'flac',
        'ogg',
        'm4a',
        'aac',
        'mp4',
      ],
    );

    if (!mounted || result == null || result.files.isEmpty) return;

    final selected = result.files.single;
    final path = selected.path;

    if (path == null) {
      setState(() => _status = 'مسیر فایل قابل دسترسی نیست.');
      return;
    }

    await _subscription?.cancel();
    if (!mounted) return;

    setState(() {
      _name = selected.name;
      _audioPath = path;
      _segments.clear();
      _result = '';
      _progress = 0;
      _status = 'در حال آماده‌سازی...';
      _processing = true;
      _cancelling = false;
      _completed = false;
      _saving = false;
    });

    try {
      _subscription = widget.core.transcribeFile(path).listen(
        _onEvent,
        onError: (Object error, StackTrace stackTrace) {
          if (!mounted) return;

          setState(() {
            _processing = false;
            _progress = null;
            _completed = false;
            _status = 'خطا در پردازش فایل';
            _result = '$error';
          });
        },
        onDone: () {
          if (!mounted) return;

          if (_processing) {
            setState(() {
              _processing = false;
              _progress = null;
              _status ??= 'پردازش پایان یافت.';
            });
          }
        },
      );
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _processing = false;
        _progress = null;
        _completed = false;
        _status = 'خطا در شروع پردازش';
        _result = '$error';
      });
    }
  }

  void _onEvent(CoreEvent event) {
    if (!mounted) return;

    if (event is Progress) {
      setState(() {
        final total = event.totalMs;

        _progress =
            total <= 0 ? 0 : (event.doneMs / total).clamp(0.0, 1.0).toDouble();

        _status = 'در حال تبدیل گفتار به متن...';
      });
    } else if (event is Partial) {
      setState(() {
        _result = event.text;
      });
    } else if (event is Final) {
      setState(() {
        _segments.add(
          TranscriptSegment(
            text: event.text,
            startMs: event.startMs,
            endMs: event.endMs,
          ),
        );

        _result = _buildTranscript();
      });
    } else if (event is CoreError) {
      setState(() {
        _processing = false;
        _cancelling = false;
        _progress = null;
        _completed = false;
        _status = 'پردازش با خطا متوقف شد.';
        _result = event.message;
      });
    } else if (event is Cancelled) {
      setState(() {
        _processing = false;
        _cancelling = false;
        _progress = null;
        _completed = false;
        _status = 'پردازش لغو شد.';
      });
    } else if (event is Completed) {
      _finishTranscription();
    }
  }

  Future<void> _finishTranscription() async {
    final transcript = List<TranscriptSegment>.unmodifiable(_segments);
    final text = TranscriptExporter.toTxt(transcript);

    setState(() {
      _processing = false;
      _cancelling = false;
      _progress = null;
      _completed = transcript.isNotEmpty;
      _status = 'تبدیل با موفقیت انجام شد.';
      _result = text;
    });

    if (text.trim().isEmpty || _audioPath == null) return;

    setState(() {
      _saving = true;
      _status = 'در حال ذخیره در تاریخچه...';
    });

    try {
      await widget.history.addFile(
        title: _name ?? 'فایل',
        audioPath: _audioPath!,
        transcript: transcript,
      );

      if (!mounted) return;

      setState(() {
        _status = 'تبدیل و ذخیره با موفقیت انجام شد.';
      });
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _status = 'خطا در ذخیره تاریخچه: $error';
      });
    } finally {
      if (mounted) {
        setState(() {
          _saving = false;
        });
      }
    }
  }

  void _cancel() {
    if (!_processing || _cancelling) return;

    setState(() {
      _cancelling = true;
      _status = 'درخواست لغو ارسال شد...';
    });

    widget.core.cancel();
  }

  String _baseFileName() {
    final name = _name ?? 'transcript';
    final dot = name.lastIndexOf('.');

    if (dot > 0) return name.substring(0, dot);
    return name;
  }

  Future<void> _export({required bool asSrt}) async {
    if (!_completed || _segments.isEmpty || _exporting || _saving) {
      return;
    }

    final extension = asSrt ? 'srt' : 'txt';
    final content = asSrt
        ? TranscriptExporter.toSrt(_segments)
        : TranscriptExporter.toTxt(_segments);

    final fileName = '${_baseFileName()}.$extension';
    final bytes = Uint8List.fromList(utf8.encode(content));

    setState(() {
      _exporting = true;
      _status = 'در حال آماده‌سازی خروجی...';
    });

    try {
      if (Platform.isAndroid || Platform.isIOS) {
        final savedPath = await FilePicker.platform.saveFile(
          dialogTitle: 'ذخیره فایل ${extension.toUpperCase()}',
          fileName: fileName,
          type: FileType.custom,
          allowedExtensions: [extension],
          bytes: bytes,
        );

        if (!mounted) return;

        setState(() {
          _status = savedPath == null
              ? 'ذخیره لغو شد.'
              : 'فایل $extension با موفقیت ذخیره شد.';
        });
      } else {
        final path = await FilePicker.platform.saveFile(
          dialogTitle: 'ذخیره فایل ${extension.toUpperCase()}',
          fileName: fileName,
          type: FileType.custom,
          allowedExtensions: [extension],
        );

        if (!mounted) return;

        if (path == null) {
          setState(() => _status = 'ذخیره لغو شد.');
          return;
        }

        final outputPath = path.toLowerCase().endsWith('.$extension')
            ? path
            : '$path.$extension';

        await File(outputPath).writeAsBytes(bytes, flush: true);

        if (!mounted) return;

        setState(() {
          _status = 'فایل $extension با موفقیت ذخیره شد.';
        });
      }
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _status = 'خطا در ذخیره فایل: $error';
      });
    } finally {
      if (mounted) {
        setState(() => _exporting = false);
      }
    }
  }

  @override
  void dispose() {
    if (_processing) widget.core.cancel();
    _subscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('فایل جدید', style: textTheme.titleLarge),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _processing || _exporting || _saving ? null : _pick,
            icon: const Icon(Icons.upload_file),
            label: const Text('انتخاب فایل صوتی'),
          ),
          if (_name != null) ...[
            const SizedBox(height: 8),
            Text(
              _name!,
              style: textTheme.bodySmall,
              textAlign: TextAlign.center,
            ),
          ],
          if (_processing) ...[
            const SizedBox(height: 16),
            LinearProgressIndicator(
              value: _progress,
              color: YoinColors.warning,
            ),
            const SizedBox(height: 8),
            Text(
              _status ?? 'در حال پردازش...',
              style: textTheme.bodySmall,
              textAlign: TextAlign.center,
            ),
            TextButton(
              onPressed: _cancelling ? null : _cancel,
              child: Text(
                _cancelling ? 'در حال لغو...' : 'لغو پردازش',
              ),
            ),
          ] else if (_status != null) ...[
            const SizedBox(height: 12),
            Text(
              _status!,
              style: textTheme.bodySmall,
              textAlign: TextAlign.center,
            ),
          ],
          if (_saving) ...[
            const SizedBox(height: 8),
            const LinearProgressIndicator(),
          ],
          if (_completed) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _exporting || _saving
                        ? null
                        : () => _export(asSrt: false),
                    icon: const Icon(Icons.description_outlined),
                    label: const Text('خروجی TXT'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _exporting || _saving
                        ? null
                        : () => _export(asSrt: true),
                    icon: const Icon(Icons.subtitles_outlined),
                    label: const Text('خروجی SRT'),
                  ),
                ),
              ],
            ),
            if (_exporting) ...[
              const SizedBox(height: 8),
              const LinearProgressIndicator(),
            ],
          ],
          const SizedBox(height: 16),
          if (_result != null && _result!.isNotEmpty)
            Expanded(
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: SingleChildScrollView(
                    child: SelectableText(
                      _result!,
                      style: textTheme.bodyMedium,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
