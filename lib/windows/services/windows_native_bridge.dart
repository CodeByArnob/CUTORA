import 'dart:async';
import 'package:flutter/services.dart';

import '../models/windows_subject_fx.dart';

class WindowsNativeBridge {
  static const MethodChannel _channel =
      MethodChannel('com.arnobrazz.cutora/windows');
  static const EventChannel _dropChannel =
      EventChannel('com.arnobrazz.cutora/windows_drop');

  Stream<List<String>> get droppedFilesStream =>
      _dropChannel.receiveBroadcastStream().map((event) {
        if (event is List) {
          return event.map((e) => e.toString()).toList();
        }
        return const <String>[];
      });

  Future<List<String>> pickImageFiles({bool allowMultiple = true}) async {
    final res = await _channel.invokeListMethod<String>(
      'pickImageFiles',
      {'allowMultiple': allowMultiple},
    );
    return res ?? const [];
  }

  Future<String?> saveExportDialog({
    required String defaultName,
    required String format,
  }) async {
    return _channel.invokeMethod<String>(
      'saveExportDialog',
      {'defaultName': defaultName, 'format': format},
    );
  }

  Future<bool> copyImageToClipboard(String pngPath) async {
    final ok = await _channel.invokeMethod<bool>(
      'copyImageToClipboard',
      {'pngPath': pngPath},
    );
    return ok == true;
  }

  Future<String?> pasteImageFromClipboard() async {
    return _channel.invokeMethod<String>('pasteImageFromClipboard');
  }

  Future<void> revealInExplorer(String filePath) async {
    await _channel.invokeMethod('revealInExplorer', {'filePath': filePath});
  }

  Future<void> showNotification({
    required String title,
    required String body,
  }) async {
    await _channel.invokeMethod('showNotification', {
      'title': title,
      'body': body,
    });
  }

  Future<void> windowStartDrag() async {
    await _channel.invokeMethod('windowStartDrag');
  }

  Future<void> windowMinimize() async {
    await _channel.invokeMethod('windowMinimize');
  }

  Future<bool> windowToggleMaximize() async {
    final maxed = await _channel.invokeMethod<bool>('windowToggleMaximize');
    return maxed == true;
  }

  Future<bool> windowIsMaximized() async {
    final maxed = await _channel.invokeMethod<bool>('windowIsMaximized');
    return maxed == true;
  }

  Future<void> windowClose() async {
    await _channel.invokeMethod('windowClose');
  }

  /// Applies a refined alpha mask (raw 8-bit grayscale bytes, width x height)
  /// to [originalPath], writing updated [maskPath] and [foregroundPath] on disk.
  Future<void> updateMaskAndForeground({
    required String originalPath,
    required String maskPath,
    required String foregroundPath,
    required Uint8List alphaBytes,
    required int width,
    required int height,
  }) async {
    await _channel.invokeMethod('updateMaskAndForeground', {
      'originalPath': originalPath,
      'maskPath': maskPath,
      'foregroundPath': foregroundPath,
      'alphaBytes': alphaBytes,
      'width': width,
      'height': height,
    });
  }

  /// Crops original, foreground, and mask PNGs in place (normalized 0..1 rect)
  /// and returns the new {width, height}.
  Future<({int width, int height})> cropProject({
    required String originalPath,
    required String foregroundPath,
    required String maskPath,
    required double left,
    required double top,
    required double width,
    required double height,
  }) async {
    final res = await _channel.invokeMapMethod<String, dynamic>('cropProject', {
      'originalPath': originalPath,
      'foregroundPath': foregroundPath,
      'maskPath': maskPath,
      'left': left,
      'top': top,
      'width': width,
      'height': height,
    });
    return (
      width: (res?['width'] as num?)?.toInt() ?? 0,
      height: (res?['height'] as num?)?.toInt() ?? 0,
    );
  }

  /// Exports a composed image directly to a user-chosen [destinationPath].
  Future<int> exportToPath({
    required String foregroundPath,
    required String destinationPath,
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
    WindowsSubjectFx fx = const WindowsSubjectFx(),
  }) async {
    final bytes = await _channel.invokeMethod<int>('exportToPath', {
      'foregroundPath': foregroundPath,
      'destinationPath': destinationPath,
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
      'fxBrightness': fx.brightness,
      'fxContrast': fx.contrast,
      'fxSaturation': fx.saturation,
      'fxFlipHorizontal': fx.flipHorizontal,
      'fxSubjectScale': fx.subjectScale,
      'fxShadowEnabled': fx.shadowEnabled,
      'fxShadowBlur': fx.shadowBlur,
      'fxShadowOffsetX': fx.shadowOffsetX,
      'fxShadowOffsetY': fx.shadowOffsetY,
      'fxShadowOpacity': fx.shadowOpacity,
      'fxShadowColor': fx.shadowColor,
      'fxOutlineWidth': fx.outlineWidth,
      'fxOutlineColor': fx.outlineColor,
    });
    return bytes ?? 0;
  }
}
