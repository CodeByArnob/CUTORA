import 'dart:async';
import 'package:flutter/services.dart';
import '../../core/errors/cutora_error.dart';

class InferenceResult {
  final String originalPath;
  final String foregroundPath;
  final String maskPath;
  final int width;
  final int height;
  final int selectedHypothesis;
  final List<double> scores;
  final int preprocessMs;
  final int inferenceMs;
  final int postprocessMs;
  final int peakHeapMb;

  const InferenceResult({
    required this.originalPath,
    required this.foregroundPath,
    required this.maskPath,
    required this.width,
    required this.height,
    required this.selectedHypothesis,
    required this.scores,
    required this.preprocessMs,
    required this.inferenceMs,
    required this.postprocessMs,
    required this.peakHeapMb,
  });

  int get totalMs => preprocessMs + inferenceMs + postprocessMs;
}

class ExportResult {
  final String filePath;
  final String? galleryUri;
  final int width;
  final int height;
  final int fileSizeBytes;

  const ExportResult({
    required this.filePath,
    required this.galleryUri,
    required this.width,
    required this.height,
    required this.fileSizeBytes,
  });
}

class StorageBreakdown {
  final int modelsBytes;
  final int projectsBytes;
  final int tempBytes;
  final int availableBytes;
  final String modelsDir;
  final String projectsDir;
  final int cpuCount;

  const StorageBreakdown({
    required this.modelsBytes,
    required this.projectsBytes,
    required this.tempBytes,
    required this.availableBytes,
    required this.modelsDir,
    required this.projectsDir,
    required this.cpuCount,
  });
}

class NativeBridge {
  static const MethodChannel _channel =
      MethodChannel('com.arnobrazz.cutora/native');
  static const EventChannel _stageChannel =
      EventChannel('com.arnobrazz.cutora/stages');

  Stream<String> get stageStream =>
      _stageChannel.receiveBroadcastStream().map((e) => e.toString());

  Future<StorageBreakdown> getStorageInfo() async {
    try {
      final res =
          await _channel.invokeMapMethod<String, dynamic>('getStorageInfo') ??
              {};
      return StorageBreakdown(
        modelsBytes: (res['modelsBytes'] as num?)?.toInt() ?? 0,
        projectsBytes: (res['projectsBytes'] as num?)?.toInt() ?? 0,
        tempBytes: (res['tempBytes'] as num?)?.toInt() ?? 0,
        availableBytes: (res['availableBytes'] as num?)?.toInt() ?? 0,
        modelsDir: res['modelsDir'] as String? ?? '',
        projectsDir: res['projectsDir'] as String? ?? '',
        cpuCount: (res['cpuCount'] as num?)?.toInt() ?? 4,
      );
    } on PlatformException catch (e) {
      throw CutoraException.fromPlatformException(e);
    }
  }

  Future<bool> verifySha256(String filePath, String expectedSha256) async {
    try {
      final res = await _channel.invokeMapMethod<String, dynamic>(
        'verifySha256',
        {'filePath': filePath, 'expectedSha256': expectedSha256},
      );
      return res?['valid'] == true;
    } on PlatformException catch (e) {
      throw CutoraException.fromPlatformException(e);
    }
  }

  Future<int> clearTempFiles() async {
    try {
      final res =
          await _channel.invokeMapMethod<String, dynamic>('clearTempFiles');
      return (res?['freedBytes'] as num?)?.toInt() ?? 0;
    } on PlatformException catch (e) {
      throw CutoraException.fromPlatformException(e);
    }
  }

  Future<void> cancelInference() async {
    try {
      await _channel.invokeMethod('cancelInference');
    } on PlatformException {
      // Ignore cancellation errors
    }
  }

  Future<InferenceResult> removeBackground({
    required String imagePath,
    required String modelPath,
    required String outputDir,
    required String projectId,
    required int numThreads,
  }) async {
    try {
      final res = await _channel.invokeMapMethod<String, dynamic>(
        'removeBackground',
        {
          'imagePath': imagePath,
          'modelPath': modelPath,
          'outputDir': outputDir,
          'projectId': projectId,
          'numThreads': numThreads,
        },
      );
      if (res == null) {
        throw const CutoraException(
          CutoraErrorKind.inferenceFailed,
          'Empty response from native inference engine.',
        );
      }
      return InferenceResult(
        originalPath: res['originalPath'] as String,
        foregroundPath: res['foregroundPath'] as String,
        maskPath: res['maskPath'] as String,
        width: (res['width'] as num).toInt(),
        height: (res['height'] as num).toInt(),
        selectedHypothesis: (res['selectedHypothesis'] as num).toInt(),
        scores: (res['scores'] as List<dynamic>)
            .map((e) => (e as num).toDouble())
            .toList(),
        preprocessMs: (res['preprocessMs'] as num).toInt(),
        inferenceMs: (res['inferenceMs'] as num).toInt(),
        postprocessMs: (res['postprocessMs'] as num).toInt(),
        peakHeapMb: (res['peakHeapMb'] as num).toInt(),
      );
    } on PlatformException catch (e) {
      throw CutoraException.fromPlatformException(e);
    }
  }

  Future<ExportResult> composeAndExport({
    required String foregroundPath,
    required String bgType,
    required int solidColor,
    required List<int> gradientColors,
    required bool gradientRadial,
    String? bgImagePath,
    required String bgFitMode,
    required double bgOffsetX,
    required double bgOffsetY,
    required double bgScale,
    required double bgBlurRadius,
    required String format,
    required int quality,
    required bool saveToGallery,
    required String fileName,
  }) async {
    try {
      final res = await _channel.invokeMapMethod<String, dynamic>(
        'composeAndExport',
        {
          'foregroundPath': foregroundPath,
          'bgType': bgType,
          'solidColor': solidColor,
          'gradientColors': gradientColors,
          'gradientRadial': gradientRadial,
          'bgImagePath': bgImagePath,
          'bgFitMode': bgFitMode,
          'bgOffsetX': bgOffsetX,
          'bgOffsetY': bgOffsetY,
          'bgScale': bgScale,
          'bgBlurRadius': bgBlurRadius,
          'format': format,
          'quality': quality,
          'saveToGallery': saveToGallery,
          'fileName': fileName,
        },
      );
      if (res == null) {
        throw const CutoraException(
          CutoraErrorKind.exportFailed,
          'Empty response from export service.',
        );
      }
      return ExportResult(
        filePath: res['filePath'] as String,
        galleryUri: res['galleryUri'] as String?,
        width: (res['width'] as num).toInt(),
        height: (res['height'] as num).toInt(),
        fileSizeBytes: (res['fileSizeBytes'] as num).toInt(),
      );
    } on PlatformException catch (e) {
      throw CutoraException.fromPlatformException(e);
    }
  }
}
