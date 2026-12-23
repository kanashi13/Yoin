import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';
import 'package:record/record.dart';

import 'yoin_core.dart';

typedef _StartNative = Int32 Function(
  Pointer<Utf8>,
  Pointer<Utf8>,
  Pointer<Utf8>,
  Pointer<Utf8>,
  Uint64,
  Pointer<NativeFunction<_EventCallbackNative>>,
);
typedef _StartDart = int Function(
  Pointer<Utf8>,
  Pointer<Utf8>,
  Pointer<Utf8>,
  Pointer<Utf8>,
  int,
  Pointer<NativeFunction<_EventCallbackNative>>,
);

typedef _CancelNative = Int32 Function(Uint64);
typedef _CancelDart = int Function(int);

typedef _EventCallbackNative = Void Function(
  Int32,
  Pointer<Utf8>,
  Uint64,
);

typedef _LiveStartNative = Int32 Function(
  Pointer<Utf8>,
  Pointer<Utf8>,
  Pointer<Utf8>,
  Uint32,
  Uint16,
  Uint64,
);
typedef _LiveStartDart = int Function(
  Pointer<Utf8>,
  Pointer<Utf8>,
  Pointer<Utf8>,
  int,
  int,
  int,
);

typedef _LivePushNative = Int32 Function(
  Uint64,
  Pointer<Float>,
  IntPtr,
);
typedef _LivePushDart = int Function(
  int,
  Pointer<Float>,
  int,
);

typedef _LivePollNative = Pointer<Utf8> Function(Uint64);
typedef _LivePollDart = Pointer<Utf8> Function(int);

typedef _LiveStopNative = Pointer<Utf8> Function(Uint64);
typedef _LiveStopDart = Pointer<Utf8> Function(int);

typedef _FreeStringNative = Void Function(Pointer<Utf8>);
typedef _FreeStringDart = void Function(Pointer<Utf8>);

class _TranscriptionJob {
  _TranscriptionJob({
    required this.controller,
    required this.callable,
  });

  final StreamController<CoreEvent> controller;
  final NativeCallable<_EventCallbackNative> callable;
}

class RustCore implements YoinCore {
  RustCore({
    required this.modelDir,
    this.model = 'fa',
    this.lang = 'fa',
  });

  final String modelDir;
  String model;
  String lang;

  @override
  String get selectedModel => model;

  @override
  void selectModel(String value) {
    if (value != 'fa' && value != 'en-fa') {
      throw ArgumentError.value(value, 'model', 'Unsupported model');
    }

    model = value;
    lang = value == 'fa' ? 'fa' : 'fa,en';
  }

  static DynamicLibrary? _lib;

  static _StartDart? _start;
  static _CancelDart? _cancel;

  static _LiveStartDart? _liveStart;
  static _LivePushDart? _livePush;
  static _LivePollDart? _livePoll;
  static _LiveStopDart? _liveStop;

  static _FreeStringDart? _freeString;

  static int _nextJobId = 1;
  static int _nextLiveSessionId = 1;

  final Map<int, _TranscriptionJob> _jobs = {};
  int? _activeJobId;

  // Live recording state.
  StreamController<CoreEvent>? _liveController;
  Future<void>? _liveStartFuture;

  AudioRecorder? _recorder;
  StreamSubscription<Uint8List>? _audioSubscription;
  Completer<void>? _audioStreamDone;

  Timer? _livePollTimer;

  int? _liveSessionId;
  bool _liveNativeStarted = false;

  int? _pendingPcmByte;

  static void _ensureLoaded() {
    if (_lib != null) return;

    _lib = DynamicLibrary.open(_libName());

    _start = _lib!.lookupFunction<_StartNative, _StartDart>(
      'yoin_transcribe_file_start',
    );

    _cancel = _lib!.lookupFunction<_CancelNative, _CancelDart>(
      'yoin_cancel',
    );

    _liveStart = _lib!.lookupFunction<_LiveStartNative, _LiveStartDart>(
      'yoin_live_start',
    );

    _livePush = _lib!.lookupFunction<_LivePushNative, _LivePushDart>(
      'yoin_live_push',
    );

    _livePoll = _lib!.lookupFunction<_LivePollNative, _LivePollDart>(
      'yoin_live_poll',
    );

    _liveStop = _lib!.lookupFunction<_LiveStopNative, _LiveStopDart>(
      'yoin_live_stop',
    );

    _freeString = _lib!.lookupFunction<_FreeStringNative, _FreeStringDart>(
      'yoin_free_string',
    );
  }

  static String _libName() {
    if (Platform.isWindows) return 'yoin_bridge.dll';
    if (Platform.isLinux || Platform.isAndroid) {
      return 'libyoin_bridge.so';
    }
    if (Platform.isMacOS) return 'libyoin_bridge.dylib';

    throw UnsupportedError(
      'Platform ${Platform.operatingSystem} not supported',
    );
  }

  @override
  ModelState get modelState {
    final modelFile = File('$modelDir/$model.tzf');
    final vadFile = File('$modelDir/silero_vad.onnx');

    if (modelFile.existsSync() && vadFile.existsSync()) {
      return ModelState.ready;
    }

    return ModelState.missing;
  }

  // ---------------------------------------------------------------------------
  // Live transcription
  // ---------------------------------------------------------------------------

  @override
  Stream<CoreEvent> startLive() {
    if (_activeJobId != null) {
      return Stream<CoreEvent>.error(
        StateError('A file transcription is already running.'),
      );
    }

    if (_liveController != null) {
      return Stream<CoreEvent>.error(
        StateError('A live transcription is already running.'),
      );
    }

    try {
      _ensureLoaded();

      if (modelState != ModelState.ready) {
        return Stream<CoreEvent>.error(
          StateError('Transcription model files are missing.'),
        );
      }

      final controller = StreamController<CoreEvent>();

      _liveController = controller;
      _liveSessionId = _nextLiveSessionId++;

      if (_nextLiveSessionId > 0x7fffffffffffffff) {
        _nextLiveSessionId = 1;
      }

      _pendingPcmByte = null;

      _liveStartFuture = _startLiveInternal(
        controller,
        _liveSessionId!,
      );

      return controller.stream;
    } catch (error) {
      return Stream<CoreEvent>.error(error);
    }
  }

  Future<void> _startLiveInternal(
    StreamController<CoreEvent> controller,
    int sessionId,
  ) async {
    try {
      final modelPointer =
          '$modelDir/$model.tzf'.toNativeUtf8(allocator: calloc);
      final vadPointer =
          '$modelDir/silero_vad.onnx'.toNativeUtf8(allocator: calloc);
      final languagePointer = lang.toNativeUtf8(allocator: calloc);

      int status;

      try {
        status = _liveStart!(
          modelPointer,
          vadPointer,
          languagePointer,
          16000,
          1,
          sessionId,
        );
      } finally {
        calloc.free(modelPointer);
        calloc.free(vadPointer);
        calloc.free(languagePointer);
      }

      if (status != 0) {
        throw StateError(
          'Could not start Rust live session (status $status).',
        );
      }

      _liveNativeStarted = true;

      final recorder = AudioRecorder();
      _recorder = recorder;

      final permission = await recorder.hasPermission();

      if (!permission) {
        throw StateError('Microphone permission was denied.');
      }

      const config = RecordConfig(
        encoder: AudioEncoder.pcm16bits,
        sampleRate: 16000,
        numChannels: 1,
        autoGain: false,
        echoCancel: false,
        noiseSuppress: false,
      );

      final audioStream = await recorder.startStream(config);

      _audioStreamDone = Completer<void>();

      _audioSubscription = audioStream.listen(
        _onAudioData,
        onError: (Object error, StackTrace stackTrace) {
          _emitLiveError('Microphone stream error: $error');
          if (!(_audioStreamDone?.isCompleted ?? true)) {
            _audioStreamDone!.complete();
          }
        },
        onDone: () {
          if (!(_audioStreamDone?.isCompleted ?? true)) {
            _audioStreamDone!.complete();
          }
        },
      );

      _livePollTimer = Timer.periodic(
        const Duration(milliseconds: 100),
        (_) => _pollLiveEvents(),
      );
    } catch (error, stackTrace) {
      _emitLiveError('$error\n$stackTrace');
      await _cleanupFailedLiveStart();
      await _closeLiveController();
    }
  }

  void _onAudioData(Uint8List bytes) {
    final sessionId = _liveSessionId;

    if (sessionId == null || !_liveNativeStarted || bytes.isEmpty) {
      return;
    }

    try {
      // PCM16 samples are 2 bytes each. Preserve a trailing byte if needed.
      Uint8List data;

      if (_pendingPcmByte != null) {
        data = Uint8List(bytes.length + 1);
        data[0] = _pendingPcmByte!;
        data.setRange(1, data.length, bytes);
        _pendingPcmByte = null;
      } else {
        data = bytes;
      }

      if (data.length.isOdd) {
        _pendingPcmByte = data.last;
        data = data.sublist(0, data.length - 1);
      }

      if (data.isEmpty) return;

      final byteData = ByteData.sublistView(data);
      final sampleCount = data.length ~/ 2;

      final samples = calloc<Float>(sampleCount);

      try {
        for (var i = 0; i < sampleCount; i++) {
          final sample = byteData.getInt16(
            i * 2,
            Endian.little,
          );

          samples[i] = sample / 32768.0;
        }

        final status = _livePush!(
          sessionId,
          samples,
          sampleCount,
        );

        if (status == 1) {
          // The Rust queue is full. This chunk was intentionally dropped.
        } else if (status != 0) {
          _emitLiveError(
            'Rust live audio push failed (status $status).',
          );
        }
      } finally {
        calloc.free(samples);
      }
    } catch (error) {
      _emitLiveError('Audio conversion error: $error');
    }
  }

  void _pollLiveEvents() {
    final sessionId = _liveSessionId;

    if (sessionId == null || !_liveNativeStarted) return;

    try {
      final pointer = _livePoll!(sessionId);
      _consumeLiveJson(pointer);
    } catch (error) {
      _emitLiveError('Could not poll live transcription: $error');
    }
  }

  void _consumeLiveJson(Pointer<Utf8> pointer) {
    if (pointer == nullptr) return;

    try {
      final raw = pointer.toDartString();
      if (raw.isEmpty) return;

      final decoded = jsonDecode(raw);

      if (decoded is List) {
        for (final item in decoded) {
          if (item is Map) {
            _handleLiveEvent(Map<String, dynamic>.from(item));
          }
        }
        return;
      }

      if (decoded is Map) {
        final data = Map<String, dynamic>.from(decoded);

        if (data['type'] == 'error' || data.containsKey('error')) {
          _emitLiveError(
            data['message']?.toString() ??
                data['error']?.toString() ??
                'Unknown Rust live error',
          );
        }
      }
    } catch (error) {
      _emitLiveError('Invalid Rust live response: $error');
    } finally {
      _freeString!(pointer);
    }
  }

  void _handleLiveEvent(Map<String, dynamic> data) {
    final controller = _liveController;

    if (controller == null || controller.isClosed) return;

    switch (data['type']) {
      case 'partial':
        controller.add(
          Partial(data['text']?.toString() ?? ''),
        );
        break;

      case 'final':
        final segment = Map<String, dynamic>.from(
          data['segment'] as Map,
        );

        controller.add(
          Final(
            segment['text']?.toString() ?? '',
            (segment['start_ms'] as num).toInt(),
            (segment['end_ms'] as num).toInt(),
          ),
        );
        break;

      case 'replace':
        final segments = (data['segments'] as List).map((item) {
          final segment = Map<String, dynamic>.from(item as Map);

          return Final(
            segment['text']?.toString() ?? '',
            (segment['start_ms'] as num).toInt(),
            (segment['end_ms'] as num).toInt(),
          );
        }).toList();

        controller.add(Replace(segments));
        break;

      case 'progress':
        controller.add(
          Progress(
            (data['done_ms'] as num).toInt(),
            (data['total_ms'] as num).toInt(),
          ),
        );
        break;

      case 'error':
        _emitLiveError(
          data['message']?.toString() ?? 'Unknown Rust live error',
        );
        break;

      case 'language':
        // Language metadata is currently not displayed in the UI.
        break;
    }
  }

  void _emitLiveError(String message) {
    final controller = _liveController;

    if (controller != null && !controller.isClosed) {
      controller.add(CoreError(message));
    }
  }

  @override
  Future<void> stopLive() async {
    final startFuture = _liveStartFuture;

    if (startFuture != null) {
      await startFuture;
    }

    final controller = _liveController;

    if (controller == null) return;

    _livePollTimer?.cancel();
    _livePollTimer = null;

    // Stop microphone capture first, then wait for its stream to finish.
    final recorder = _recorder;

    if (recorder != null) {
      try {
        await recorder.stop();
      } catch (error) {
        _emitLiveError('Could not stop microphone: $error');
      }
    }

    final done = _audioStreamDone;

    if (done != null && !done.isCompleted) {
      try {
        await done.future.timeout(
          const Duration(seconds: 2),
        );
      } on TimeoutException {
        // The native recorder may not close stdout immediately.
      }
    }

    await _audioSubscription?.cancel();
    _audioSubscription = null;

    // Any incomplete trailing PCM byte is discarded.
    _pendingPcmByte = null;

    // Stop Rust only after all available microphone data has been pushed.
    final sessionId = _liveSessionId;

    if (sessionId != null && _liveNativeStarted) {
      try {
        final pointer = _liveStop!(sessionId);
        _liveNativeStarted = false;

        // yoin_live_stop flushes the resampler and engine.
        _consumeLiveJson(pointer);
      } catch (error) {
        _emitLiveError('Could not stop Rust live session: $error');
      }
    }

    if (recorder != null) {
      try {
        await recorder.dispose();
      } catch (_) {
        // Cleanup is best-effort.
      }
    }

    _recorder = null;
    _audioStreamDone = null;

    await _closeLiveController();
  }

  Future<void> _cleanupFailedLiveStart() async {
    _livePollTimer?.cancel();
    _livePollTimer = null;

    try {
      await _audioSubscription?.cancel();
    } catch (_) {}

    _audioSubscription = null;

    final recorder = _recorder;

    if (recorder != null) {
      try {
        await recorder.stop();
      } catch (_) {}

      try {
        await recorder.dispose();
      } catch (_) {}
    }

    _recorder = null;

    final sessionId = _liveSessionId;

    if (sessionId != null && _liveNativeStarted) {
      try {
        final pointer = _liveStop!(sessionId);
        _liveNativeStarted = false;

        if (pointer != nullptr) {
          _freeString!(pointer);
        }
      } catch (_) {}
    }

    _audioStreamDone = null;
  }

  Future<void> _closeLiveController() async {
    final controller = _liveController;

    _liveController = null;
    _liveSessionId = null;
    _liveStartFuture = null;

    if (controller != null && !controller.isClosed) {
      await controller.close();
    }
  }

  // ---------------------------------------------------------------------------
  // File transcription
  // ---------------------------------------------------------------------------

  @override
  void cancel() {
    final jobId = _activeJobId;

    if (jobId == null) return;

    _cancel?.call(jobId);
  }

  @override
  Stream<CoreEvent> transcribeFile(String path) {
    _ensureLoaded();

    if (_liveController != null) {
      return Stream<CoreEvent>.error(
        StateError('A live transcription is already running.'),
      );
    }

    if (_activeJobId != null) {
      return Stream<CoreEvent>.error(
        StateError('A file transcription is already running.'),
      );
    }

    final jobId = _nextJobId++;

    if (_nextJobId > 0x7fffffffffffffff) {
      _nextJobId = 1;
    }

    final controller = StreamController<CoreEvent>();

    late NativeCallable<_EventCallbackNative> callable;

    void finishJob() {
      if (!controller.isClosed) {
        controller.close();
      }

      _jobs.remove(jobId);

      if (_activeJobId == jobId) {
        _activeJobId = null;
      }

      callable.close();
    }

    callable = NativeCallable<_EventCallbackNative>.listener(
      (int kind, Pointer<Utf8> jsonPointer, int callbackJobId) {
        if (callbackJobId != jobId) {
          if (jsonPointer != nullptr) {
            _freeString!(jsonPointer);
          }
          return;
        }

        try {
          Map<String, dynamic> data = <String, dynamic>{};

          if (jsonPointer != nullptr) {
            final json = jsonPointer.toDartString();
            data = jsonDecode(json) as Map<String, dynamic>;
          }

          switch (kind) {
            case 1:
              controller.add(
                Progress(
                  (data['done_ms'] as num).toInt(),
                  (data['total_ms'] as num).toInt(),
                ),
              );
              break;

            case 2:
              controller.add(
                Final(
                  data['text'] as String,
                  (data['start_ms'] as num).toInt(),
                  (data['end_ms'] as num).toInt(),
                ),
              );
              break;

            case 3:
              controller.add(
                CoreError(
                  data['message'] as String? ?? 'Unknown native error',
                ),
              );
              break;

            case 4:
              controller.add(Completed());
              break;

            case 5:
              controller.add(Cancelled());
              break;

            case 6:
              finishJob();
              break;
          }
        } catch (error, stackTrace) {
          if (!controller.isClosed) {
            controller.add(
              CoreError('Bridge error: $error\n$stackTrace'),
            );
          }

          if (kind == 6) {
            finishJob();
          }
        } finally {
          if (jsonPointer != nullptr) {
            _freeString!(jsonPointer);
          }
        }
      },
    );

    final job = _TranscriptionJob(
      controller: controller,
      callable: callable,
    );

    _jobs[jobId] = job;
    _activeJobId = jobId;

    final audioPointer = path.toNativeUtf8(allocator: calloc);
    final modelPointer = '$modelDir/$model.tzf'.toNativeUtf8(allocator: calloc);
    final vadPointer =
        '$modelDir/silero_vad.onnx'.toNativeUtf8(allocator: calloc);
    final languagePointer = lang.toNativeUtf8(allocator: calloc);

    int status;

    try {
      status = _start!(
        audioPointer,
        modelPointer,
        vadPointer,
        languagePointer,
        jobId,
        callable.nativeFunction,
      );
    } finally {
      calloc.free(audioPointer);
      calloc.free(modelPointer);
      calloc.free(vadPointer);
      calloc.free(languagePointer);
    }

    if (status != 0) {
      _jobs.remove(jobId);

      if (_activeJobId == jobId) {
        _activeJobId = null;
      }

      controller.add(
        CoreError(
          'Could not start transcription (native status $status).',
        ),
      );

      controller.close();
      callable.close();
    }

    return controller.stream;
  }
}
