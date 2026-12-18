import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/edit_project.dart';

class SettingsRepository {
  static const _themeKey = 'cutora_theme_mode';
  static const _formatKey = 'cutora_default_format';
  static const _qualityKey = 'cutora_default_quality';
  static const _threadsKey = 'cutora_cpu_threads';

  final SharedPreferences _prefs;

  SettingsRepository(this._prefs);

  AppSettings load() {
    return AppSettings(
      themeMode: ThemeMode.dark,
      defaultFormat: _prefs.getString(_formatKey) ?? 'png',
      defaultQuality: _prefs.getInt(_qualityKey) ?? 95,
      cpuThreads: _prefs.getInt(_threadsKey) ?? 4,
    );
  }

  Future<void> save(AppSettings settings) async {
    await _prefs.setString(_themeKey, 'dark');
    await _prefs.setString(_formatKey, settings.defaultFormat);
    await _prefs.setInt(_qualityKey, settings.defaultQuality);
    await _prefs.setInt(_threadsKey, settings.cpuThreads);
  }
}
