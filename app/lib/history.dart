import 'package:flutter/foundation.dart';

import 'data/repositories/project_repository.dart';
import 'models/transcript_segment.dart';

class TranscriptEntry {
  const TranscriptEntry({
    required this.id,
    required this.title,
    required this.text,
    required this.createdAt,
    required this.audioPath,
    required this.status,
    required this.pinned,
  });

  final int id;
  final String title;
  final String text;
  final DateTime createdAt;
  final String? audioPath;
  final String status;
  final bool pinned;
}

class HistoryStore extends ChangeNotifier {
  HistoryStore(this._repository);

  final ProjectRepository _repository;

  final List<TranscriptEntry> _items = [];

  List<TranscriptEntry> get items => List.unmodifiable(_items);

  bool _isLoaded = false;

  bool get isLoaded => _isLoaded;

  /// Loads saved projects and their transcript text from SQLite.
  Future<void> load() async {
    final projects = await _repository.getAllProjects();

    final entries = <TranscriptEntry>[];

    for (final project in projects) {
      final transcript = await _repository.getTranscriptText(project.id);

      entries.add(
        TranscriptEntry(
          id: project.id,
          title: project.title,
          text: transcript,
          createdAt: project.createdAt,
          audioPath: project.audioPath,
          status: project.status,
          pinned: project.pinned,
        ),
      );
    }

    _items
      ..clear()
      ..addAll(entries);

    _isLoaded = true;
    notifyListeners();
  }

  /// Saves a completed file transcription.
  Future<int> addFile({
    required String title,
    required String audioPath,
    required List<TranscriptSegment> transcript,
  }) async {
    final id = await _repository.createProjectWithTranscript(
      title: title,
      audioPath: audioPath,
      transcript: transcript,
    );

    final entry = TranscriptEntry(
      id: id,
      title: title,
      text: transcript.map((segment) => segment.text).join('\n'),
      createdAt: DateTime.now(),
      audioPath: audioPath,
      status: 'completed',
      pinned: false,
    );

    _items.insert(0, entry);
    notifyListeners();

    return id;
  }

  /// Saves live transcription without fabricated timestamps.
  Future<int> addLive({
    required String title,
    required String text,
  }) async {
    final id = await _repository.createLiveProject(
      title: title,
      text: text,
    );

    final entry = TranscriptEntry(
      id: id,
      title: title,
      text: text,
      createdAt: DateTime.now(),
      audioPath: null,
      status: 'completed',
      pinned: false,
    );

    _items.insert(0, entry);
    notifyListeners();

    return id;
  }

  Future<void> rename(int id, String title) async {
    await _repository.renameProject(id, title);

    final index = _items.indexWhere((item) => item.id == id);

    if (index == -1) return;

    final old = _items[index];

    _items[index] = TranscriptEntry(
      id: old.id,
      title: title,
      text: old.text,
      createdAt: old.createdAt,
      audioPath: old.audioPath,
      status: old.status,
      pinned: old.pinned,
    );

    notifyListeners();
  }

  Future<void> setPinned(int id, bool pinned) async {
    await _repository.setPinned(id, pinned);

    final index = _items.indexWhere((item) => item.id == id);

    if (index == -1) return;

    final old = _items[index];

    _items[index] = TranscriptEntry(
      id: old.id,
      title: old.title,
      text: old.text,
      createdAt: old.createdAt,
      audioPath: old.audioPath,
      status: old.status,
      pinned: pinned,
    );

    _items.sort((a, b) {
      final pinComparison = (b.pinned ? 1 : 0).compareTo(a.pinned ? 1 : 0);

      if (pinComparison != 0) return pinComparison;

      return b.createdAt.compareTo(a.createdAt);
    });

    notifyListeners();
  }

  Future<void> delete(int id) async {
    await _repository.deleteProject(id);

    _items.removeWhere((item) => item.id == id);

    notifyListeners();
  }

  Future<void> clear() async {
    await _repository.deleteAllProjects();

    _items.clear();

    notifyListeners();
  }
}
