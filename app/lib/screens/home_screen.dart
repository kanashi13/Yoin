import 'dart:async';

import 'package:flutter/material.dart';

import '../core/yoin_core.dart';
import '../history.dart';
import '../theme.dart';
import '../widgets/yoin_brand.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.core,
    required this.history,
  });

  final YoinCore core;
  final HistoryStore history;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  StreamSubscription<CoreEvent>? _sub;

  bool _recording = false;
  bool _stopping = false;

  String _partial = '';
  String? _error;

  final List<String> _finals = [];

  Future<void> _toggle() async {
    if (_stopping) return;

    if (_recording) {
      await _stopRecording();
    } else {
      await _startRecording();
    }
  }

  Future<void> _startRecording() async {
    if (_recording || _stopping) return;

    setState(() {
      _recording = true;
      _partial = '';
      _finals.clear();
      _error = null;
    });

    try {
      final stream = widget.core.startLive();

      _sub = stream.listen(
        _handleEvent,
        onError: (Object error) {
          _handleRecordingError('خطا در ضبط زنده: $error');
        },
        onDone: () {
          if (!mounted) return;

          setState(() {
            _recording = false;
          });
        },
      );
    } catch (error) {
      await _handleRecordingError(
        'خطا در شروع ضبط: $error',
      );
    }
  }

  void _handleEvent(CoreEvent event) {
    if (!mounted) return;

    switch (event) {
      case Replace(:final segments):
        setState(() {
          _finals
            ..clear()
            ..addAll(segments.map((segment) => segment.text));
          _partial = '';
        });

      case Partial(:final text):
        setState(() {
          _partial = text;
        });

      case Final(:final text):
        setState(() {
          _finals.add(text);
          _partial = '';
        });

      case CoreError(:final message):
        _handleRecordingError(message);

      case Progress():
      case Completed():
      case Cancelled():
        break;
    }
  }

  Future<void> _handleRecordingError(String message) async {
    if (!mounted || _stopping) return;

    setState(() {
      _error = message;
      _stopping = true;
      _recording = false;
    });

    try {
      await widget.core.stopLive();
    } catch (_) {
      // The original recording error is more useful here.
    }

    await _sub?.cancel();
    _sub = null;

    if (!mounted) return;

    setState(() {
      _stopping = false;
    });
  }

  Future<void> _stopRecording() async {
    if (!_recording || _stopping) return;

    setState(() {
      _stopping = true;
    });

    try {
      await widget.core.stopLive();
      await _sub?.cancel();
      _sub = null;

      final transcript = _finals.join('\n');

      if (transcript.trim().isNotEmpty) {
        try {
          await widget.history.addLive(
            title: 'ضبط زنده',
            text: transcript,
          );
        } catch (error) {
          if (mounted) {
            setState(() {
              _error = 'خطا در ذخیره تاریخچه: $error';
            });
          }
        }
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = 'خطا هنگام توقف ضبط: $error';
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _recording = false;
          _stopping = false;
          _partial = '';
        });
      }
    }
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final colors = Theme.of(context).colorScheme;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          const YoinBrandHeader(),
          const SizedBox(height: 20),
          Row(
            children: [
              Icon(
                Icons.graphic_eq,
                color: colors.primary,
              ),
              const SizedBox(width: 8),
              Text(
                'رونویسی زنده',
                style: t.titleLarge,
              ),
              const Spacer(),
              if (_recording)
                Row(
                  children: [
                    const Icon(
                      Icons.circle,
                      size: 9,
                      color: YoinColors.recording,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'در حال ضبط',
                      style: t.bodySmall?.copyWith(
                        color: YoinColors.recording,
                      ),
                    ),
                  ],
                ),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 240,
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: SingleChildScrollView(
                  child: SelectableText.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: _finals.join('\n'),
                          style: t.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (_finals.isNotEmpty && _partial.isNotEmpty)
                          const TextSpan(text: '\n'),
                        TextSpan(
                          text: _partial,
                          style: t.bodyMedium?.copyWith(
                            color: YoinColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                _error!,
                style: const TextStyle(
                  color: YoinColors.warning,
                ),
              ),
            ),
          const SizedBox(height: 16),
          Semantics(
            button: true,
            label: _recording ? 'توقف ضبط' : 'شروع ضبط',
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor:
                    _recording ? YoinColors.recording : colors.primary,
              ),
              onPressed: _stopping ? null : _toggle,
              icon: _stopping
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                      ),
                    )
                  : Icon(
                      _recording ? Icons.stop : Icons.mic,
                    ),
              label: Text(
                _stopping
                    ? 'لطفاً صبر کنید'
                    : _recording
                        ? 'توقف ضبط'
                        : 'شروع ضبط',
              ),
            ),
          ),
        ],
      ),
    );
  }
}
