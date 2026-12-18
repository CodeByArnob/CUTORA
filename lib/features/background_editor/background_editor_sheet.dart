import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../../data/models/edit_project.dart';
import '../../shared/widgets/liquid_glass.dart';

class BackgroundEditorPanel extends StatelessWidget {
  final BackgroundConfig config;
  final ValueChanged<BackgroundConfig> onChanged;

  const BackgroundEditorPanel({
    super.key,
    required this.config,
    required this.onChanged,
  });

  static const List<int> _solidPresets = [
    0xFFFFFFFF,
    0xFF000000,
    0xFF14161B,
    0xFFF4F6F9,
    0xFFE53935,
    0xFF4F7DF3,
    0xFF2E7D32,
    0xFFF9A825,
    0xFF8E24AA,
  ];

  static const List<List<int>> _gradientPresets = [
    [0xFF1A1F36, 0xFF3A5BA0],
    [0xFF0F2027, 0xFF2C5364],
    [0xFF232526, 0xFF414345],
    [0xFF4A154B, 0xFFE01E5A],
    [0xFF134E5E, 0xFF71B280],
    [0xFFFF5F6D, 0xFFFFC371],
  ];

  Future<void> _pickBackgroundImage(BuildContext context) async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(source: ImageSource.gallery);
    if (picked == null) return;
    onChanged(
      config.copyWith(
        type: BackgroundType.image,
        bgImagePath: picked.path,
        offsetX: 0,
        offsetY: 0,
        scale: 1.0,
      ),
    );
  }

  Future<void> _openCustomColorPicker(BuildContext context) async {
    var hsv = HSVColor.fromColor(Color(config.solidColor));
    final picked = await showDialog<Color>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) {
          final color = hsv.toColor();
          return AlertDialog(
            title: const Text('Custom Color'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  height: 48,
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: Theme.of(ctx).colorScheme.outline,
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                _LabeledSlider(
                  label: 'Hue',
                  value: hsv.hue,
                  max: 360,
                  onChanged: (v) => setState(() => hsv = hsv.withHue(v)),
                ),
                _LabeledSlider(
                  label: 'Saturation',
                  value: hsv.saturation,
                  max: 1,
                  onChanged: (v) => setState(() => hsv = hsv.withSaturation(v)),
                ),
                _LabeledSlider(
                  label: 'Brightness',
                  value: hsv.value,
                  max: 1,
                  onChanged: (v) => setState(() => hsv = hsv.withValue(v)),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, color),
                child: const Text('Apply'),
              ),
            ],
          );
        },
      ),
    );
    if (picked != null) {
      onChanged(
        config.copyWith(
          type: BackgroundType.solid,
          solidColor: picked.toARGB32(),
        ),
      );
    }
  }

  Future<void> _openCustomGradientPicker(BuildContext context) async {
    var hsv1 = HSVColor.fromColor(Color(config.gradientColors[0]));
    var hsv2 = HSVColor.fromColor(Color(config.gradientColors.last));
    var editingFirst = true;

    final result = await showDialog<List<int>>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) {
          final c1 = hsv1.toColor();
          final c2 = hsv2.toColor();
          final active = editingFirst ? hsv1 : hsv2;
          return AlertDialog(
            title: const Text('Custom Gradient'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  height: 52,
                  width: double.infinity,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    gradient: LinearGradient(colors: [c1, c2]),
                    border: Border.all(color: Theme.of(ctx).colorScheme.outline),
                  ),
                ),
                const SizedBox(height: 12),
                SegmentedButton<bool>(
                  segments: [
                    ButtonSegment(
                      value: true,
                      label: const Text('Start Color'),
                      icon: Icon(Icons.circle, color: c1, size: 16),
                    ),
                    ButtonSegment(
                      value: false,
                      label: const Text('End Color'),
                      icon: Icon(Icons.circle, color: c2, size: 16),
                    ),
                  ],
                  selected: {editingFirst},
                  onSelectionChanged: (s) =>
                      setState(() => editingFirst = s.first),
                ),
                const SizedBox(height: 12),
                _LabeledSlider(
                  label: 'Hue',
                  value: active.hue,
                  max: 360,
                  onChanged: (v) => setState(() {
                    if (editingFirst) {
                      hsv1 = hsv1.withHue(v);
                    } else {
                      hsv2 = hsv2.withHue(v);
                    }
                  }),
                ),
                _LabeledSlider(
                  label: 'Saturation',
                  value: active.saturation,
                  max: 1,
                  onChanged: (v) => setState(() {
                    if (editingFirst) {
                      hsv1 = hsv1.withSaturation(v);
                    } else {
                      hsv2 = hsv2.withSaturation(v);
                    }
                  }),
                ),
                _LabeledSlider(
                  label: 'Brightness',
                  value: active.value,
                  max: 1,
                  onChanged: (v) => setState(() {
                    if (editingFirst) {
                      hsv1 = hsv1.withValue(v);
                    } else {
                      hsv2 = hsv2.withValue(v);
                    }
                  }),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () =>
                    Navigator.pop(ctx, [c1.toARGB32(), c2.toARGB32()]),
                child: const Text('Apply'),
              ),
            ],
          );
        },
      ),
    );

    if (result != null) {
      onChanged(
        config.copyWith(
          type: BackgroundType.gradient,
          gradientColors: result,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return LiquidGlassSurface(
      borderRadius: 24,
      blurSigma: 18,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Mode tabs
          SegmentedButton<BackgroundType>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(
                value: BackgroundType.transparent,
                label: Text('None'),
                icon: Icon(Icons.grid_on_rounded, size: 16),
              ),
              ButtonSegment(
                value: BackgroundType.solid,
                label: Text('Color'),
                icon: Icon(Icons.circle, size: 16),
              ),
              ButtonSegment(
                value: BackgroundType.gradient,
                label: Text('Gradient'),
                icon: Icon(Icons.gradient_rounded, size: 16),
              ),
              ButtonSegment(
                value: BackgroundType.image,
                label: Text('Image'),
                icon: Icon(Icons.image_outlined, size: 16),
              ),
            ],
            selected: {config.type},
            onSelectionChanged: (set) {
              HapticFeedback.selectionClick();
              final next = set.first;
              if (next == BackgroundType.image && config.bgImagePath == null) {
                _pickBackgroundImage(context);
              } else {
                onChanged(config.copyWith(type: next));
              }
            },
          ),
          const SizedBox(height: 12),

          if (config.type == BackgroundType.solid) ...[
            SizedBox(
              height: 44,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(right: 10),
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 40),
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                      ),
                      onPressed: () => _openCustomColorPicker(context),
                      icon: const Icon(Icons.colorize_rounded, size: 16),
                      label: const Text('Custom'),
                    ),
                  ),
                  for (final argb in _solidPresets)
                    GestureDetector(
                      onTap: () => onChanged(
                        config.copyWith(
                          type: BackgroundType.solid,
                          solidColor: argb,
                        ),
                      ),
                      child: Container(
                        width: 40,
                        height: 40,
                        margin: const EdgeInsets.only(right: 10),
                        decoration: BoxDecoration(
                          color: Color(argb),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: config.solidColor == argb
                                ? scheme.primary
                                : scheme.outline,
                            width: config.solidColor == argb ? 3 : 1,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ] else if (config.type == BackgroundType.gradient) ...[
            Row(
              children: [
                Expanded(
                  child: SizedBox(
                    height: 44,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(right: 10),
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(0, 40),
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 12),
                            ),
                            onPressed: () => _openCustomGradientPicker(context),
                            icon: const Icon(Icons.tune_rounded, size: 16),
                            label: const Text('Custom'),
                          ),
                        ),
                        for (final grad in _gradientPresets)
                          GestureDetector(
                            onTap: () => onChanged(
                              config.copyWith(
                                type: BackgroundType.gradient,
                                gradientColors: grad,
                              ),
                            ),
                            child: Container(
                              width: 48,
                              height: 40,
                              margin: const EdgeInsets.only(right: 10),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(10),
                                gradient: LinearGradient(
                                  colors: [Color(grad[0]), Color(grad[1])],
                                ),
                                border: Border.all(
                                  color: config.gradientColors[0] == grad[0] &&
                                          config.gradientColors[1] == grad[1]
                                      ? scheme.primary
                                      : scheme.outline,
                                  width: 2,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: const Text('Radial'),
                  selected: config.gradientRadial,
                  onSelected: (v) =>
                      onChanged(config.copyWith(gradientRadial: v)),
                ),
              ],
            ),
          ] else if (config.type == BackgroundType.image) ...[
            Row(
              children: [
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 38),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                  ),
                  onPressed: () => _pickBackgroundImage(context),
                  icon: const Icon(Icons.photo_library_outlined, size: 16),
                  label: const Text('Change'),
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: const Text('Fill'),
                  selected: config.fitMode == BackgroundFitMode.fill,
                  onSelected: (_) => onChanged(
                    config.copyWith(fitMode: BackgroundFitMode.fill),
                  ),
                ),
                const SizedBox(width: 6),
                ChoiceChip(
                  label: const Text('Fit'),
                  selected: config.fitMode == BackgroundFitMode.fit,
                  onSelected: (_) => onChanged(
                    config.copyWith(fitMode: BackgroundFitMode.fit),
                  ),
                ),
                const Spacer(),
                Text(
                  'Blur ${config.blurRadius.round()}',
                  style: Theme.of(context).textTheme.labelSmall,
                ),
              ],
            ),
            Row(
              children: [
                const Icon(Icons.blur_on_rounded, size: 16),
                Expanded(
                  child: Slider(
                    value: config.blurRadius,
                    min: 0,
                    max: 24,
                    onChanged: (v) => onChanged(config.copyWith(blurRadius: v)),
                  ),
                ),
                const Icon(Icons.zoom_in_rounded, size: 16),
                Expanded(
                  child: Slider(
                    value: config.scale,
                    min: 0.5,
                    max: 2.5,
                    onChanged: (v) => onChanged(config.copyWith(scale: v)),
                  ),
                ),
              ],
            ),
          ] else ...[
            Text(
              'Transparent alpha channel preserved for PNG export.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: scheme.onSurface.withValues(alpha: 0.65),
                  ),
            ),
          ],
        ],
      ),
    );
  }
}

class _LabeledSlider extends StatelessWidget {
  final String label;
  final double value;
  final double max;
  final ValueChanged<double> onChanged;

  const _LabeledSlider({
    required this.label,
    required this.value,
    required this.max,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        SizedBox(width: 74, child: Text(label)),
        Expanded(
          child: Slider(value: value.clamp(0, max), max: max, onChanged: onChanged),
        ),
      ],
    );
  }
}
