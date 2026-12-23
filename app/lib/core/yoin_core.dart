import 'dart:async';

/// Events from the native core.
sealed class CoreEvent {}

class Partial extends CoreEvent {
  Partial(this.text);
  final String text;
}

/// A committed segment. The UI appends this to the current transcript.
class Final extends CoreEvent {
  Final(this.text, this.startMs, this.endMs);
  final String text;
  final int startMs;
  final int endMs;
}

/// Replaces the committed segments with corrected segments from the engine.
class Replace extends CoreEvent {
  Replace(this.segments);

  final List<Final> segments;
}

class Progress extends CoreEvent {
  Progress(this.doneMs, this.totalMs);
  final int doneMs;
  final int totalMs;
}

class CoreError extends CoreEvent {
  CoreError(this.message);
  final String message;
}

/// The whole file job completed successfully. History should be written once here.
class Completed extends CoreEvent {}

/// The user or application cancelled the active job.
class Cancelled extends CoreEvent {}

enum ModelState { missing, downloading, ready }

/// The UI talks only to this interface.
abstract class YoinCore {
  ModelState get modelState;
  String get selectedModel;
  void selectModel(String model);
  Stream<CoreEvent> startLive();
  Future<void> stopLive();
  Stream<CoreEvent> transcribeFile(String path);
  void cancel();
}

/// Deterministic fake core for UI development and tests.
class MockCore implements YoinCore {
  String _selectedModel = 'fa';

  @override
  String get selectedModel => _selectedModel;

  @override
  void selectModel(String model) {
    _selectedModel = model;
  }

  StreamController<CoreEvent>? _live;
  Timer? _timer;
  bool _cancelled = false;

  @override
  ModelState get modelState => ModelState.ready;

  @override
  Stream<CoreEvent> startLive() {
    _live = StreamController<CoreEvent>();
    var i = 0;
    const words = ['سلام', 'این', 'یک', 'آزمایش', 'است'];
    _timer = Timer.periodic(const Duration(milliseconds: 500), (_) {
      i++;
      _live?.add(Partial(words.take(i % 5 + 1).join(' ')));
      if (i % 5 == 0) {
        _live?.add(Final(words.join(' '), (i - 5) * 500, i * 500));
      }
    });
    return _live!.stream;
  }

  @override
  Future<void> stopLive() async {
    _timer?.cancel();
    await _live?.close();
  }

  @override
  Stream<CoreEvent> transcribeFile(String path) async* {
    _cancelled = false;
    for (var i = 1; i <= 10; i++) {
      if (_cancelled) break;
      await Future<void>.delayed(const Duration(milliseconds: 200));
      if (_cancelled) break;
      yield Progress(i * 1000, 10000);
    }

    if (_cancelled) {
      yield Cancelled();
      return;
    }

    yield Final('متن آزمایشی برای $path', 0, 10000);
    yield Completed();
  }

  @override
  void cancel() => _cancelled = true;
}
