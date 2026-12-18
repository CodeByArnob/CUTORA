import 'dart:convert';
import 'dart:io';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/edit_project.dart';

class HistoryRepository {
  static const _historyKey = 'cutora_edit_history_v1';

  final SharedPreferences _prefs;

  HistoryRepository(this._prefs);

  List<EditProject> loadProjects() {
    final raw = _prefs.getString(_historyKey);
    if (raw == null || raw.isEmpty) return [];
    try {
      final decoded = jsonDecode(raw) as List<dynamic>;
      final projects = decoded
          .whereType<Map<String, dynamic>>()
          .map(EditProject.fromJson)
          .where((p) =>
              File(p.originalPath).existsSync() &&
              File(p.foregroundPath).existsSync())
          .toList();
      projects.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return projects;
    } catch (_) {
      return [];
    }
  }

  Future<void> saveProject(EditProject project) async {
    final projects = loadProjects().where((p) => p.id != project.id).toList();
    projects.insert(0, project);
    await _persist(projects);
  }

  Future<void> deleteProject(String id) async {
    final projects = loadProjects();
    final target = projects.where((p) => p.id == id).toList();
    for (final p in target) {
      final dir = File(p.foregroundPath).parent;
      if (dir.existsSync()) {
        dir.deleteSync(recursive: true);
      }
    }
    final remaining = projects.where((p) => p.id != id).toList();
    await _persist(remaining);
  }

  Future<void> clearAll() async {
    final projects = loadProjects();
    for (final p in projects) {
      final dir = File(p.foregroundPath).parent;
      if (dir.existsSync()) {
        dir.deleteSync(recursive: true);
      }
    }
    await _prefs.remove(_historyKey);
  }

  Future<void> _persist(List<EditProject> projects) async {
    final encoded = jsonEncode(projects.map((p) => p.toJson()).toList());
    await _prefs.setString(_historyKey, encoded);
  }
}
