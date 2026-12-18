/// Official BEN3 model metadata and application constants.
class AppConstants {
  AppConstants._();

  static const String appName = 'CUTORA';
  static const String appTagline = 'Precision local AI background removal';
  static const String creatorCredit = 'Created by Arnobrazz';

  static const String modelName = 'BEN3 (Open Hypothesis Generator)';
  static const String modelVersion = 'ben3-onnx-opset17-v1';
  static const String modelFileName = 'ben3.onnx';
  static const String modelDownloadUrl =
      'https://huggingface.co/PramaLLC/BEN3/resolve/main/ben3.onnx';
  static const int modelExpectedBytes = 431727379;
  static const String modelSha256 =
      'a8aee342cb7742e95cf1a3251201608e0978701c6ddc39598ca1b6fce7ccd4f3';

  static const int minRequiredFreeBytes = 600 * 1024 * 1024; // ~600 MB buffer

  static const String repoUrl = 'https://github.com/PramaLLC/BEN3';
  static const String modelCardUrl = 'https://huggingface.co/PramaLLC/BEN3';
}
