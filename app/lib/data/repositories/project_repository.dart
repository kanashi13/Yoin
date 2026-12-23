import 'package:drift/drift.dart';

import '../../models/transcript_segment.dart';
import '../database/yoin_database.dart';

class ProjectRepository {
  ProjectRepository(this._database);

  final YoinDatabase _database;

  Stream<List<Project>> watchAllProjects() {
    return _database.projectDao.watchAllProjects();
  }

  Future<List<Project>> getAllProjects() {
    return _database.projectDao.getAllProjects();
  }

  Future<Project?> getProject(int projectId) {
    return _database.projectDao.getProjectById(projectId);
  }

  Future<int> createProject({
    required String title,
    required String audioPath,
    String status = 'processing',
  }) {
    final now = DateTime.now();

    return _database.projectDao.createProject(
      ProjectsCompanion.insert(
        title: title,
        audioPath: Value(audioPath),
        createdAt: now,
        updatedAt: now,
        status: Value(status),
      ),
    );
  }

  Future<void> renameProject(int projectId, String title) async {
    await _database.projectDao.renameProject(projectId, title);
  }

  Future<void> setPinned(int projectId, bool pinned) async {
    await _database.projectDao.setPinned(projectId, pinned);
  }

  Future<void> updateStatus(int projectId, String status) async {
    await _database.projectDao.updateStatus(projectId, status);
  }

  Future<void> touchProject(int projectId) async {
    await _database.projectDao.touchProject(projectId);
  }

  Future<void> deleteProject(int projectId) async {
    await _database.projectDao.deleteProject(projectId);
  }

  Future<void> deleteAllProjects() async {
    await _database.projectDao.deleteAllProjects();
  }

  Stream<List<TranscriptSegment>> watchTranscript(int projectId) {
    return _database.segmentDao.watchSegmentsForProject(projectId).map(
          (rows) => rows.map(_toTimedSegment).toList(),
        );
  }

  Future<List<TranscriptSegment>> getTranscript(int projectId) async {
    final rows = await _database.segmentDao.getSegmentsForProject(projectId);

    return rows.map(_toTimedSegment).toList();
  }

  /// Returns transcript text without requiring timestamps.
  Future<String> getTranscriptText(int projectId) async {
    final rows = await _database.segmentDao.getSegmentsForProject(projectId);

    return rows.map((row) => row.content).join('\n');
  }

  TranscriptSegment _toTimedSegment(TranscriptSegmentRow row) {
    if (row.startMs == null || row.endMs == null) {
      throw StateError(
        'This transcript contains segments without timestamps.',
      );
    }

    return TranscriptSegment(
      text: row.content,
      startMs: row.startMs!,
      endMs: row.endMs!,
    );
  }

  Future<void> saveTranscript(
    int projectId,
    List<TranscriptSegment> transcript,
  ) async {
    await _database.transaction(() async {
      await _database.segmentDao.deleteSegmentsForProject(projectId);

      final companions = <SegmentsCompanion>[];

      for (var i = 0; i < transcript.length; i++) {
        final segment = transcript[i];

        companions.add(
          SegmentsCompanion.insert(
            projectId: projectId,
            content: segment.text,
            startMs: Value(segment.startMs),
            endMs: Value(segment.endMs),
            position: i,
          ),
        );
      }

      await _database.segmentDao.insertSegments(companions);

      await _database.projectDao.touchProject(projectId);
    });
  }

  Future<int> createProjectWithTranscript({
    required String title,
    required String audioPath,
    required List<TranscriptSegment> transcript,
    String status = 'completed',
  }) async {
    return _database.transaction(() async {
      final now = DateTime.now();

      final projectId = await _database.projectDao.createProject(
        ProjectsCompanion.insert(
          title: title,
          audioPath: Value(audioPath),
          createdAt: now,
          updatedAt: now,
          status: Value(status),
        ),
      );

      final companions = <SegmentsCompanion>[];

      for (var i = 0; i < transcript.length; i++) {
        final segment = transcript[i];

        companions.add(
          SegmentsCompanion.insert(
            projectId: projectId,
            content: segment.text,
            startMs: Value(segment.startMs),
            endMs: Value(segment.endMs),
            position: i,
          ),
        );
      }

      await _database.segmentDao.insertSegments(companions);

      return projectId;
    });
  }

  /// Saves live transcription as one text segment without fabricated timing.
  Future<int> createLiveProject({
    required String title,
    required String text,
    String status = 'completed',
  }) async {
    return _database.transaction(() async {
      final now = DateTime.now();

      final projectId = await _database.projectDao.createProject(
        ProjectsCompanion.insert(
          title: title,
          audioPath: const Value(null),
          createdAt: now,
          updatedAt: now,
          status: Value(status),
        ),
      );

      if (text.isNotEmpty) {
        await _database.segmentDao.insertSegment(
          SegmentsCompanion.insert(
            projectId: projectId,
            content: text,
            startMs: const Value(null),
            endMs: const Value(null),
            position: 0,
          ),
        );
      }

      return projectId;
    });
  }

  /// Returns the original text of a live transcription.
  Future<String> getLiveTranscriptText(int projectId) async {
    return getTranscriptText(projectId);
  }
}
