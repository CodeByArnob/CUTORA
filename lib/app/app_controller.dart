import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/models/edit_project.dart';
import '../data/repositories/history_repository.dart';
import '../data/repositories/settings_repository.dart';
import '../data/services/model_manager.dart';
import '../data/services/native_bridge.dart';

class AppController extends ChangeNotifier {
  final NativeBridge bridge;
  final ModelManager modelManager;
  final HistoryRepository historyRepository;
  final SettingsRepository settingsRepository;

  AppSettings settings;
  List<EditProject> recentProjects = [];
  String projectsDir = '';
  int deviceCpuCount = 4;

  AppController._({
    required this.bridge,
    required this.modelManager,
    required this.historyRepository,
    required this.settingsRepository,
    required this.settings,
  });

  static Future<AppController> create() async {
    final prefs = await SharedPreferences.getInstance();
    final bridge = NativeBridge();
    final modelManager = ModelManager(bridge, prefs);
    final historyRepo = HistoryRepository(prefs);
    final settingsRepo = SettingsRepository(prefs);
    final settings = settingsRepo.load();

    final controller = AppController._(
      bridge: bridge,
      modelManager: modelManager,
      historyRepository: historyRepo,
      settingsRepository: settingsRepo,
      settings: settings,
    );

    modelManager.addListener(controller.notifyListeners);
    await controller._init();
    return controller;
  }

  Future<void> _init() async {
    recentProjects = historyRepository.loadProjects();
    try {
      final info = await bridge.getStorageInfo();
      projectsDir = info.projectsDir;
      deviceCpuCount = info.cpuCount;
    } catch (_) {}
    await modelManager.initialize();
    notifyListeners();
  }

  Future<void> updateSettings(AppSettings updated) async {
    settings = updated;
    await settingsRepository.save(updated);
    notifyListeners();
  }

  Future<void> saveProject(EditProject project) async {
    await historyRepository.saveProject(project);
    recentProjects = historyRepository.loadProjects();
    notifyListeners();
  }

  Future<void> deleteProject(String id) async {
    await historyRepository.deleteProject(id);
    recentProjects = historyRepository.loadProjects();
    notifyListeners();
  }

  Future<void> clearHistory() async {
    await historyRepository.clearAll();
    recentProjects = [];
    notifyListeners();
  }

  @override
  void dispose() {
    modelManager.removeListener(notifyListeners);
    modelManager.dispose();
    super.dispose();
  }
}
