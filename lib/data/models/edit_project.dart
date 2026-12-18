import 'package:flutter/material.dart';

enum BackgroundType { transparent, solid, gradient, image }

enum BackgroundFitMode { fill, fit }

class BackgroundConfig {
  final BackgroundType type;
  final int solidColor;
  final List<int> gradientColors;
  final bool gradientRadial;
  final String? bgImagePath;
  final BackgroundFitMode fitMode;
  final double offsetX;
  final double offsetY;
  final double scale;
  final double blurRadius;

  const BackgroundConfig({
    this.type = BackgroundType.transparent,
    this.solidColor = 0xFFFFFFFF,
    this.gradientColors = const [0xFF1A1F36, 0xFF3A5BA0],
    this.gradientRadial = false,
    this.bgImagePath,
    this.fitMode = BackgroundFitMode.fill,
    this.offsetX = 0.0,
    this.offsetY = 0.0,
    this.scale = 1.0,
    this.blurRadius = 0.0,
  });

  BackgroundConfig copyWith({
    BackgroundType? type,
    int? solidColor,
    List<int>? gradientColors,
    bool? gradientRadial,
    String? bgImagePath,
    bool clearBgImage = false,
    BackgroundFitMode? fitMode,
    double? offsetX,
    double? offsetY,
    double? scale,
    double? blurRadius,
  }) {
    return BackgroundConfig(
      type: type ?? this.type,
      solidColor: solidColor ?? this.solidColor,
      gradientColors: gradientColors ?? this.gradientColors,
      gradientRadial: gradientRadial ?? this.gradientRadial,
      bgImagePath: clearBgImage ? null : (bgImagePath ?? this.bgImagePath),
      fitMode: fitMode ?? this.fitMode,
      offsetX: offsetX ?? this.offsetX,
      offsetY: offsetY ?? this.offsetY,
      scale: scale ?? this.scale,
      blurRadius: blurRadius ?? this.blurRadius,
    );
  }

  Map<String, dynamic> toJson() => {
        'type': type.name,
        'solidColor': solidColor,
        'gradientColors': gradientColors,
        'gradientRadial': gradientRadial,
        'bgImagePath': bgImagePath,
        'fitMode': fitMode.name,
        'offsetX': offsetX,
        'offsetY': offsetY,
        'scale': scale,
        'blurRadius': blurRadius,
      };

  factory BackgroundConfig.fromJson(Map<String, dynamic> json) {
    return BackgroundConfig(
      type: BackgroundType.values.firstWhere(
        (e) => e.name == json['type'],
        orElse: () => BackgroundType.transparent,
      ),
      solidColor: (json['solidColor'] as num?)?.toInt() ?? 0xFFFFFFFF,
      gradientColors: (json['gradientColors'] as List<dynamic>?)
              ?.map((e) => (e as num).toInt())
              .toList() ??
          const [0xFF1A1F36, 0xFF3A5BA0],
      gradientRadial: json['gradientRadial'] as bool? ?? false,
      bgImagePath: json['bgImagePath'] as String?,
      fitMode: BackgroundFitMode.values.firstWhere(
        (e) => e.name == json['fitMode'],
        orElse: () => BackgroundFitMode.fill,
      ),
      offsetX: (json['offsetX'] as num?)?.toDouble() ?? 0.0,
      offsetY: (json['offsetY'] as num?)?.toDouble() ?? 0.0,
      scale: (json['scale'] as num?)?.toDouble() ?? 1.0,
      blurRadius: (json['blurRadius'] as num?)?.toDouble() ?? 0.0,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is BackgroundConfig &&
        other.type == type &&
        other.solidColor == solidColor &&
        other.gradientColors.length == gradientColors.length &&
        (gradientColors.isEmpty ||
            (other.gradientColors[0] == gradientColors[0] &&
                other.gradientColors.last == gradientColors.last)) &&
        other.gradientRadial == gradientRadial &&
        other.bgImagePath == bgImagePath &&
        other.fitMode == fitMode &&
        other.offsetX == offsetX &&
        other.offsetY == offsetY &&
        other.scale == scale &&
        other.blurRadius == blurRadius;
  }

  @override
  int get hashCode => Object.hash(
        type,
        solidColor,
        Object.hashAll(gradientColors),
        gradientRadial,
        bgImagePath,
        fitMode,
        offsetX,
        offsetY,
        scale,
        blurRadius,
      );
}

class EditProject {
  final String id;
  final String originalPath;
  final String foregroundPath;
  final String maskPath;
  final int width;
  final int height;
  final DateTime createdAt;
  final int inferenceMs;
  final BackgroundConfig background;

  const EditProject({
    required this.id,
    required this.originalPath,
    required this.foregroundPath,
    required this.maskPath,
    required this.width,
    required this.height,
    required this.createdAt,
    required this.inferenceMs,
    this.background = const BackgroundConfig(),
  });

  EditProject copyWith({
    BackgroundConfig? background,
  }) {
    return EditProject(
      id: id,
      originalPath: originalPath,
      foregroundPath: foregroundPath,
      maskPath: maskPath,
      width: width,
      height: height,
      createdAt: createdAt,
      inferenceMs: inferenceMs,
      background: background ?? this.background,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'originalPath': originalPath,
        'foregroundPath': foregroundPath,
        'maskPath': maskPath,
        'width': width,
        'height': height,
        'createdAt': createdAt.toIso8601String(),
        'inferenceMs': inferenceMs,
        'background': background.toJson(),
      };

  factory EditProject.fromJson(Map<String, dynamic> json) {
    return EditProject(
      id: json['id'] as String,
      originalPath: json['originalPath'] as String,
      foregroundPath: json['foregroundPath'] as String,
      maskPath: json['maskPath'] as String,
      width: (json['width'] as num).toInt(),
      height: (json['height'] as num).toInt(),
      createdAt: DateTime.parse(json['createdAt'] as String),
      inferenceMs: (json['inferenceMs'] as num?)?.toInt() ?? 0,
      background: json['background'] is Map<String, dynamic>
          ? BackgroundConfig.fromJson(json['background'] as Map<String, dynamic>)
          : const BackgroundConfig(),
    );
  }
}

class AppSettings {
  final ThemeMode themeMode;
  final String defaultFormat; // 'png' | 'jpg'
  final int defaultQuality; // 50..100
  final int cpuThreads; // 1..8

  const AppSettings({
    this.themeMode = ThemeMode.dark,
    this.defaultFormat = 'png',
    this.defaultQuality = 95,
    this.cpuThreads = 4,
  });

  AppSettings copyWith({
    ThemeMode? themeMode,
    String? defaultFormat,
    int? defaultQuality,
    int? cpuThreads,
  }) {
    return AppSettings(
      themeMode: themeMode ?? this.themeMode,
      defaultFormat: defaultFormat ?? this.defaultFormat,
      defaultQuality: defaultQuality ?? this.defaultQuality,
      cpuThreads: cpuThreads ?? this.cpuThreads,
    );
  }
}
