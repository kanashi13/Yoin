import 'package:flutter_test/flutter_test.dart';
import 'package:drift/native.dart';
import 'package:yoin/data/database/yoin_database.dart';
import 'package:yoin/data/repositories/project_repository.dart';
import 'package:yoin/models/transcript_segment.dart';

void main() {
  late YoinDatabase database;
  late ProjectRepository repository;

  setUp(() {
    database = YoinDatabase.forTesting(
      NativeDatabase.memory(),
    );

    repository = ProjectRepository(database);
  });

  tearDown(() async {
    await database.close();
  });

  group('ProjectRepository', () {
    test('creates and retrieves a project', () async {
      final id = await repository.createProject(
        title: 'Test Project',
        audioPath: '/audio/test.wav',
      );

      final project = await repository.getProject(id);

      expect(project, isNotNull);
      expect(project!.title, 'Test Project');
      expect(project.audioPath, '/audio/test.wav');
      expect(project.status, 'processing');
    });

    test('saves and retrieves transcript segments in order', () async {
      final id = await repository.createProject(
        title: 'Transcript Test',
        audioPath: '/audio/test.wav',
      );

      final transcript = [
        const TranscriptSegment(
          text: 'First segment',
          startMs: 0,
          endMs: 1200,
        ),
        const TranscriptSegment(
          text: 'Second segment',
          startMs: 1200,
          endMs: 2400,
        ),
      ];

      await repository.saveTranscript(id, transcript);

      final result = await repository.getTranscript(id);

      expect(result.length, 2);
      expect(result[0].text, 'First segment');
      expect(result[1].text, 'Second segment');
      expect(result[0].startMs, 0);
      expect(result[1].endMs, 2400);
    });

    test('creates a live project without audio path or timestamps', () async {
      const liveText = 'Hello from live transcription';

      final id = await repository.createLiveProject(
        title: 'Live Test',
        text: liveText,
      );

      final project = await repository.getProject(id);
      final text = await repository.getLiveTranscriptText(id);

      expect(project, isNotNull);
      expect(project!.title, 'Live Test');
      expect(project.audioPath, isNull);
      expect(project.status, 'completed');
      expect(text, liveText);

      final rows = await database.segmentDao.getSegmentsForProject(id);

      expect(rows.length, 1);
      expect(rows.first.startMs, isNull);
      expect(rows.first.endMs, isNull);
      expect(rows.first.content, liveText);
    });

    test('creates an empty live project without transcript segments', () async {
      final id = await repository.createLiveProject(
        title: 'Empty Live Test',
        text: '',
      );

      final project = await repository.getProject(id);
      final text = await repository.getLiveTranscriptText(id);
      final rows = await database.segmentDao.getSegmentsForProject(id);

      expect(project, isNotNull);
      expect(project!.audioPath, isNull);
      expect(text, isEmpty);
      expect(rows, isEmpty);
    });
    test('renames and pins a project', () async {
      final id = await repository.createProject(
        title: 'Old Name',
        audioPath: '/audio/test.wav',
      );

      await repository.renameProject(id, 'New Name');
      await repository.setPinned(id, true);

      final project = await repository.getProject(id);

      expect(project!.title, 'New Name');
      expect(project.pinned, true);
    });

    test('deletes project and its segments', () async {
      final id = await repository.createProject(
        title: 'Delete Test',
        audioPath: '/audio/test.wav',
      );

      await repository.saveTranscript(
        id,
        [
          const TranscriptSegment(
            text: 'Temporary text',
            startMs: 0,
            endMs: 1000,
          ),
        ],
      );

      await repository.deleteProject(id);

      final project = await repository.getProject(id);
      final segments = await repository.getTranscript(id);

      expect(project, isNull);
      expect(segments, isEmpty);
    });
  });
}
