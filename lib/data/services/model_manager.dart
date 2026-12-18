import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/constants/app_constants.dart';
import '../../core/errors/cutora_error.dart';
import 'native_bridge.dart';

enum ModelInstallState {
  checking,
  notInstalled,
  downloading,
  verifying,
  installed,
  error,
}

class ModelManager extends ChangeNotifier {
  static const _versionPrefKey = 'ben3_installed_version';
  static const _pathPrefKey = 'ben3_installed_path';

  final NativeBridge _bridge;
  final SharedPreferences _prefs;

  ModelInstallState state = ModelInstallState.checking;
  int downloadedBytes = 0;
  int totalBytes = AppConstants.modelExpectedBytes;
  double bytesPerSecond = 0;
  String? errorMessage;
  String? modelPath;
  String? installedVersion;

  http.Client? _activeClient;
  bool _cancelRequested = false;

  ModelManager(this._bridge, this._prefs);

  double? get progress =>
      totalBytes > 0 ? (downloadedBytes / totalBytes).clamp(0.0, 1.0) : null;

  bool get isInstalled =>
      state == ModelInstallState.installed &&
      modelPath != null &&
      File(modelPath!).existsSync();

  Future<void> initialize() async {
    state = ModelInstallState.checking;
    errorMessage = null;
    notifyListeners();

    try {
      final storage = await _bridge.getStorageInfo();
      final candidate = File('${storage.modelsDir}/${AppConstants.modelFileName}');
      final savedVersion = _prefs.getString(_versionPrefKey);

      if (candidate.existsSync() &&
          candidate.lengthSync() == AppConstants.modelExpectedBytes &&
          savedVersion == AppConstants.modelVersion) {
        modelPath = candidate.path;
        installedVersion = savedVersion;
        state = ModelInstallState.installed;
      } else {
        state = ModelInstallState.notInstalled;
      }
    } catch (e) {
      state = ModelInstallState.notInstalled;
      errorMessage = e.toString();
    }
    notifyListeners();
  }

  Future<void> downloadModel() async {
    if (state == ModelInstallState.downloading ||
        state == ModelInstallState.verifying) {
      return;
    }

    _cancelRequested = false;
    downloadedBytes = 0;
    bytesPerSecond = 0;
    totalBytes = AppConstants.modelExpectedBytes;
    errorMessage = null;
    state = ModelInstallState.downloading;
    notifyListeners();

    File? partFile;
    try {
      final storage = await _bridge.getStorageInfo();
      if (storage.availableBytes < AppConstants.minRequiredFreeBytes) {
        final availMb = (storage.availableBytes / (1024 * 1024)).round();
        throw CutoraException(
          CutoraErrorKind.insufficientStorage,
          'Insufficient storage: $availMb MB free, need at least 600 MB free for BEN3 (~412 MB).',
        );
      }

      final targetFile = File('${storage.modelsDir}/${AppConstants.modelFileName}');
      partFile = File('${targetFile.path}.part');
      if (partFile.existsSync()) {
        partFile.deleteSync();
      }

      final client = http.Client();
      _activeClient = client;

      final request = http.Request('GET', Uri.parse(AppConstants.modelDownloadUrl));
      final response = await client.send(request);
      if (response.statusCode != 200) {
        throw CutoraException(
          CutoraErrorKind.modelDownloadFailed,
          'Download failed with HTTP ${response.statusCode}. Check your internet connection and retry.',
        );
      }

      if (response.contentLength != null && response.contentLength! > 0) {
        totalBytes = response.contentLength!;
      }

      final sink = partFile.openWrite();
      final stopwatch = Stopwatch()..start();
      var lastSampleMs = 0;
      var lastSampleBytes = 0;
      try {
        await for (final chunk in response.stream) {
          if (_cancelRequested) {
            throw const CutoraException(
              CutoraErrorKind.userCancelled,
              'Model download cancelled.',
            );
          }
          sink.add(chunk);
          downloadedBytes += chunk.length;
          final elapsedMs = stopwatch.elapsedMilliseconds;
          if (elapsedMs - lastSampleMs >= 400) {
            final dt = (elapsedMs - lastSampleMs) / 1000.0;
            final db = downloadedBytes - lastSampleBytes;
            if (dt > 0) {
              bytesPerSecond = db / dt;
            }
            lastSampleMs = elapsedMs;
            lastSampleBytes = downloadedBytes;
          }
          notifyListeners();
        }
        await sink.flush();
      } finally {
        await sink.close();
      }

      if (_cancelRequested) {
        throw const CutoraException(
          CutoraErrorKind.userCancelled,
          'Model download cancelled.',
        );
      }

      state = ModelInstallState.verifying;
      notifyListeners();

      final valid = await _bridge.verifySha256(
        partFile.path,
        AppConstants.modelSha256,
      );
      if (!valid) {
        throw const CutoraException(
          CutoraErrorKind.modelDownloadFailed,
          'SHA-256 verification failed. The downloaded file may be corrupted. Please retry.',
        );
      }

      if (targetFile.existsSync()) {
        targetFile.deleteSync();
      }
      partFile.renameSync(targetFile.path);

      await _prefs.setString(_versionPrefKey, AppConstants.modelVersion);
      await _prefs.setString(_pathPrefKey, targetFile.path);

      modelPath = targetFile.path;
      installedVersion = AppConstants.modelVersion;
      state = ModelInstallState.installed;
      errorMessage = null;
    } on CutoraException catch (e) {
      _cleanupPart(partFile);
      if (e.kind == CutoraErrorKind.userCancelled) {
        state = ModelInstallState.notInstalled;
        errorMessage = null;
      } else {
        state = ModelInstallState.error;
        errorMessage = e.message;
      }
    } catch (e) {
      _cleanupPart(partFile);
      if (_cancelRequested) {
        state = ModelInstallState.notInstalled;
        errorMessage = null;
      } else {
        state = ModelInstallState.error;
        errorMessage = 'Download failed: $e';
      }
    } finally {
      _activeClient?.close();
      _activeClient = null;
      notifyListeners();
    }
  }

  void cancelDownload() {
    _cancelRequested = true;
    _activeClient?.close();
    _activeClient = null;
  }

  Future<void> removeModel() async {
    if (modelPath != null) {
      final f = File(modelPath!);
      if (f.existsSync()) f.deleteSync();
    }
    await _prefs.remove(_versionPrefKey);
    await _prefs.remove(_pathPrefKey);
    modelPath = null;
    installedVersion = null;
    state = ModelInstallState.notInstalled;
    notifyListeners();
  }

  void _cleanupPart(File? partFile) {
    try {
      if (partFile != null && partFile.existsSync()) {
        partFile.deleteSync();
      }
    } catch (_) {}
  }
}
