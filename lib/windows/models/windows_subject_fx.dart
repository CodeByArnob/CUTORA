/// Post-removal creative adjustments & effects for CUTORA Windows Studio.
class WindowsSubjectFx {
  final double brightness; // -0.5 .. 0.5
  final double contrast; // 0.5 .. 1.8
  final double saturation; // 0.0 .. 2.0
  final bool flipHorizontal;
  final double subjectScale; // 0.5 .. 1.35

  final bool shadowEnabled;
  final double shadowBlur; // 0 .. 40
  final double shadowOffsetX; // -40 .. 40
  final double shadowOffsetY; // -40 .. 40
  final double shadowOpacity; // 0 .. 1
  final int shadowColor;

  final double outlineWidth; // 0 .. 24
  final int outlineColor;

  const WindowsSubjectFx({
    this.brightness = 0.0,
    this.contrast = 1.0,
    this.saturation = 1.0,
    this.flipHorizontal = false,
    this.subjectScale = 1.0,
    this.shadowEnabled = false,
    this.shadowBlur = 18.0,
    this.shadowOffsetX = 0.0,
    this.shadowOffsetY = 12.0,
    this.shadowOpacity = 0.55,
    this.shadowColor = 0xFF000000,
    this.outlineWidth = 0.0,
    this.outlineColor = 0xFFFFFFFF,
  });

  bool get isDefault =>
      brightness == 0.0 &&
      contrast == 1.0 &&
      saturation == 1.0 &&
      !flipHorizontal &&
      subjectScale == 1.0 &&
      !shadowEnabled &&
      outlineWidth <= 0.0;

  WindowsSubjectFx copyWith({
    double? brightness,
    double? contrast,
    double? saturation,
    bool? flipHorizontal,
    double? subjectScale,
    bool? shadowEnabled,
    double? shadowBlur,
    double? shadowOffsetX,
    double? shadowOffsetY,
    double? shadowOpacity,
    int? shadowColor,
    double? outlineWidth,
    int? outlineColor,
  }) {
    return WindowsSubjectFx(
      brightness: brightness ?? this.brightness,
      contrast: contrast ?? this.contrast,
      saturation: saturation ?? this.saturation,
      flipHorizontal: flipHorizontal ?? this.flipHorizontal,
      subjectScale: subjectScale ?? this.subjectScale,
      shadowEnabled: shadowEnabled ?? this.shadowEnabled,
      shadowBlur: shadowBlur ?? this.shadowBlur,
      shadowOffsetX: shadowOffsetX ?? this.shadowOffsetX,
      shadowOffsetY: shadowOffsetY ?? this.shadowOffsetY,
      shadowOpacity: shadowOpacity ?? this.shadowOpacity,
      shadowColor: shadowColor ?? this.shadowColor,
      outlineWidth: outlineWidth ?? this.outlineWidth,
      outlineColor: outlineColor ?? this.outlineColor,
    );
  }
}
