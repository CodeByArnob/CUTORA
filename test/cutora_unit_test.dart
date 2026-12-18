import 'package:cutora/core/errors/cutora_error.dart';
import 'package:cutora/data/models/edit_project.dart';
import 'package:cutora/data/repositories/settings_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('BackgroundConfig & EditProject', () {
    test('serializes and deserializes BackgroundConfig round-trip', () {
      const cfg = BackgroundConfig(
        type: BackgroundType.gradient,
        solidColor: 0xFF112233,
        gradientColors: [0xFF000000, 0xFF4F7DF3],
        gradientRadial: true,
        fitMode: BackgroundFitMode.fit,
        offsetX: 0.15,
        offsetY: -0.2,
        scale: 1.4,
        blurRadius: 8.0,
      );
      final restored = BackgroundConfig.fromJson(cfg.toJson());
      expect(restored, equals(cfg));
    });

    test('serializes and deserializes EditProject round-trip', () {
      final project = EditProject(
        id: '12345',
        originalPath: '/tmp/orig.png',
        foregroundPath: '/tmp/fg.png',
        maskPath: '/tmp/mask.png',
        width: 1920,
        height: 1080,
        createdAt: DateTime.utc(2026, 12, 17, 10, 0),
        inferenceMs: 3200,
      );
      final restored = EditProject.fromJson(project.toJson());
      expect(restored.id, '12345');
      expect(restored.width, 1920);
      expect(restored.height, 1080);
      expect(restored.inferenceMs, 3200);
    });
  });

  group('CutoraException mapping', () {
    test('maps all native error codes to human-readable kinds', () {
      expect(
        CutoraException.fromPlatformException(
          PlatformException(code: 'MODEL_NOT_INSTALLED'),
        ).kind,
        CutoraErrorKind.modelNotInstalled,
      );
      expect(
        CutoraException.fromPlatformException(
          PlatformException(code: 'OUT_OF_MEMORY'),
        ).kind,
        CutoraErrorKind.outOfMemory,
      );
      expect(
        CutoraException.fromPlatformException(
          PlatformException(code: 'CORRUPTED_IMAGE'),
        ).kind,
        CutoraErrorKind.corruptedImage,
      );
      expect(
        CutoraException.fromPlatformException(
          PlatformException(code: 'INFERENCE_CANCELLED'),
        ).kind,
        CutoraErrorKind.userCancelled,
      );
      expect(
        CutoraException.fromPlatformException(
          PlatformException(code: 'EXPORT_FAILED'),
        ).kind,
        CutoraErrorKind.exportFailed,
      );
    });
  });

  group('SettingsRepository', () {
    test('saves and loads AppSettings', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final repo = SettingsRepository(prefs);

      const updated = AppSettings(
        themeMode: ThemeMode.light,
        defaultFormat: 'jpg',
        defaultQuality: 85,
        cpuThreads: 6,
      );
      await repo.save(updated);

      final loaded = repo.load();
      expect(loaded.themeMode, ThemeMode.dark);
      expect(loaded.defaultFormat, 'jpg');
      expect(loaded.defaultQuality, 85);
      expect(loaded.cpuThreads, 6);
    });
  });
}
