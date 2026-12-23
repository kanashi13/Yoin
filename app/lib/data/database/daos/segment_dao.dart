import 'package:drift/drift.dart';

import '../tables/segments.dart';
import '../yoin_database.dart';

part 'segment_dao.g.dart';

@DriftAccessor(tables: [Segments])
class SegmentDao extends DatabaseAccessor<YoinDatabase>
    with _$SegmentDaoMixin {
  SegmentDao(super.db);

  Stream<List<TranscriptSegmentRow>> watchSegmentsForProject(
    int projectId,
  ) {
    return (select(segments)
          ..where((s) => s.projectId.equals(projectId))
          ..orderBy([(s) => OrderingTerm.asc(s.position)]))
        .watch();
  }

  Future<List<TranscriptSegmentRow>> getSegmentsForProject(
    int projectId,
  ) {
    return (select(segments)
          ..where((s) => s.projectId.equals(projectId))
          ..orderBy([(s) => OrderingTerm.asc(s.position)]))
        .get();
  }

  Future<int> insertSegment(SegmentsCompanion segment) {
    return into(segments).insert(segment);
  }

  Future<void> insertSegments(
    List<SegmentsCompanion> items,
  ) async {
    if (items.isEmpty) return;

    await batch((batch) {
      batch.insertAll(segments, items);
    });
  }

  Future<int> updateSegment(
    int id,
    SegmentsCompanion segment,
  ) {
    return (update(segments)..where((s) => s.id.equals(id)))
        .write(segment);
  }

  Future<int> deleteSegment(int id) {
    return (delete(segments)..where((s) => s.id.equals(id))).go();
  }

  Future<int> deleteSegmentsForProject(int projectId) {
    return (delete(segments)
          ..where((s) => s.projectId.equals(projectId)))
        .go();
  }
}
