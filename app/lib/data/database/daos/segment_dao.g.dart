// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'segment_dao.dart';

// ignore_for_file: type=lint
mixin _$SegmentDaoMixin on DatabaseAccessor<YoinDatabase> {
  $ProjectsTable get projects => attachedDatabase.projects;
  $SegmentsTable get segments => attachedDatabase.segments;
  SegmentDaoManager get managers => SegmentDaoManager(this);
}

class SegmentDaoManager {
  final _$SegmentDaoMixin _db;
  SegmentDaoManager(this._db);
  $$ProjectsTableTableManager get projects =>
      $$ProjectsTableTableManager(_db.attachedDatabase, _db.projects);
  $$SegmentsTableTableManager get segments =>
      $$SegmentsTableTableManager(_db.attachedDatabase, _db.segments);
}
