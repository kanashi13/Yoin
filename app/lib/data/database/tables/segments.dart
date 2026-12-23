import 'package:drift/drift.dart';

import 'projects.dart';

@DataClassName('TranscriptSegmentRow')
class Segments extends Table {
  IntColumn get id => integer().autoIncrement()();

  IntColumn get projectId => integer().references(
        Projects,
        #id,
        onDelete: KeyAction.cascade,
      )();

  TextColumn get content => text().named('text')();

  IntColumn get startMs => integer().nullable()();

  IntColumn get endMs => integer().nullable()();

  IntColumn get position => integer()();
}