import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path_provider/path_provider.dart';

import 'daos/project_dao.dart';
import 'daos/segment_dao.dart';
import 'tables/projects.dart';
import 'tables/segments.dart';

part 'yoin_database.g.dart';

@DriftDatabase(
  tables: [
    Projects,
    Segments,
  ],
  daos: [
    ProjectDao,
    SegmentDao,
  ],
)
class YoinDatabase extends _$YoinDatabase {
  YoinDatabase() : super(_openConnection());
  YoinDatabase.forTesting(super.executor);

  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (Migrator migrator) async {
          await migrator.createAll();
        },
        beforeOpen: (details) async {
          await customStatement('PRAGMA foreign_keys = ON');
        },
      );
}

LazyDatabase _openConnection() {
  return LazyDatabase(() async {
    final directory = await getApplicationSupportDirectory();

    final file = File(
      '${directory.path}${Platform.pathSeparator}yoin.sqlite',
    );

    return NativeDatabase.createInBackground(file);
  });
}
