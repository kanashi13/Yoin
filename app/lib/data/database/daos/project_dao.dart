import 'package:drift/drift.dart';

import '../tables/projects.dart';
import '../yoin_database.dart';

part 'project_dao.g.dart';

@DriftAccessor(tables: [Projects])
class ProjectDao extends DatabaseAccessor<YoinDatabase> with _$ProjectDaoMixin {
  ProjectDao(super.db);

  Stream<List<Project>> watchAllProjects() {
    return (select(projects)
          ..orderBy([
            (p) => OrderingTerm.desc(p.pinned),
            (p) => OrderingTerm.desc(p.updatedAt),
          ]))
        .watch();
  }

  Future<List<Project>> getAllProjects() {
    return (select(projects)
          ..orderBy([
            (p) => OrderingTerm.desc(p.pinned),
            (p) => OrderingTerm.desc(p.updatedAt),
          ]))
        .get();
  }

  Future<Project?> getProjectById(int id) {
    return (select(projects)..where((p) => p.id.equals(id))).getSingleOrNull();
  }

  Future<int> createProject(ProjectsCompanion project) {
    return into(projects).insert(project);
  }

  Future<bool> updateProject(ProjectsCompanion project) {
    return update(projects).replace(project);
  }

  Future<int> renameProject(int id, String title) {
    return (update(projects)..where((p) => p.id.equals(id))).write(
      ProjectsCompanion(
        title: Value(title),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  Future<int> setPinned(int id, bool pinned) {
    return (update(projects)..where((p) => p.id.equals(id))).write(
      ProjectsCompanion(
        pinned: Value(pinned),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  Future<int> updateStatus(int id, String status) {
    return (update(projects)..where((p) => p.id.equals(id))).write(
      ProjectsCompanion(
        status: Value(status),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  Future<int> touchProject(int id) {
    return (update(projects)..where((p) => p.id.equals(id))).write(
      ProjectsCompanion(
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  Future<int> deleteProject(int id) {
    return (delete(projects)..where((p) => p.id.equals(id))).go();
  }

  Future<int> deleteAllProjects() {
    return delete(projects).go();
  }
}
