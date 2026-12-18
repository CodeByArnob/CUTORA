import 'package:flutter/services.dart';

enum CutoraErrorKind {
  modelNotInstalled,
  modelDownloadFailed,
  insufficientStorage,
  unsupportedImageFormat,
  corruptedImage,
  inferenceFailed,
  outOfMemory,
  exportFailed,
  userCancelled,
  runtimeInitFailed,
  busy,
  unknown,
}

class CutoraException implements Exception {
  final CutoraErrorKind kind;
  final String message;
  final String? details;

  const CutoraException(this.kind, this.message, [this.details]);

  factory CutoraException.fromPlatformException(PlatformException e) {
    switch (e.code) {
      case 'MODEL_NOT_INSTALLED':
        return CutoraException(
          CutoraErrorKind.modelNotInstalled,
          'BEN3 model is not installed. Download it once to process images offline.',
          e.message,
        );
      case 'INSUFFICIENT_STORAGE':
        return CutoraException(
          CutoraErrorKind.insufficientStorage,
          'Not enough free storage space on this device.',
          e.message,
        );
      case 'CORRUPTED_IMAGE':
        return CutoraException(
          CutoraErrorKind.corruptedImage,
          'This image could not be decoded. It may be corrupted or an unsupported format.',
          e.message,
        );
      case 'OUT_OF_MEMORY':
        return CutoraException(
          CutoraErrorKind.outOfMemory,
          'Not enough memory to process this image. Close other apps or lower CPU threads in Settings.',
          e.message,
        );
      case 'INFERENCE_CANCELLED':
        return const CutoraException(
          CutoraErrorKind.userCancelled,
          'Background removal was cancelled.',
        );
      case 'RUNTIME_INIT_FAILED':
        return CutoraException(
          CutoraErrorKind.runtimeInitFailed,
          'Failed to initialize the local ONNX Runtime engine.',
          e.message,
        );
      case 'EXPORT_FAILED':
        return CutoraException(
          CutoraErrorKind.exportFailed,
          'Failed to export the image to your device.',
          e.message,
        );
      case 'BUSY':
        return CutoraException(
          CutoraErrorKind.busy,
          e.message ?? 'Another processing task is already running.',
        );
      default:
        return CutoraException(
          CutoraErrorKind.inferenceFailed,
          e.message ?? 'Background removal failed.',
          e.code,
        );
    }
  }

  @override
  String toString() => message;
}
