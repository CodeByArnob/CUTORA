import 'dart:io';

import 'package:flutter/material.dart';

import '../theme/windows_theme.dart';
import 'windows_liquid_glass.dart';

/// Cinematic AI background removal overlay with scanning light sweep and
/// real stage feedback from the native BEN3 ONNX Runtime engine.
class WindowsProcessingOverlay extends StatefulWidget {
  final String imagePath;
  final String currentStage;
  final int elapsedSeconds;
  final VoidCallback onCancel;

  const WindowsProcessingOverlay({
    super.key,
    required this.imagePath,
    required this.currentStage,
    required this.elapsedSeconds,
    required this.onCancel,
  });

  @override
  State<WindowsProcessingOverlay> createState() =>
      _WindowsProcessingOverlayState();
}

class _WindowsProcessingOverlayState extends State<WindowsProcessingOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _scanController;

  static const _stages = [
    ('decoding_image', 'Decoding & EXIF'),
    ('loading_model', 'Loading BEN3'),
    ('preprocessing', '1024px Tensor'),
    ('running_ben3', 'BEN3 Inference'),
    ('postprocessing', 'Alpha Matting'),
    ('saving_results', 'Finalizing'),
  ];

  @override
  void initState() {
    super.initState();
    _scanController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    )..repeat();
  }

  @override
  void dispose() {
    _scanController.dispose();
    super.dispose();
  }

  int get _activeIndex {
    final idx = _stages.indexWhere((s) => s.$1 == widget.currentStage);
    return idx < 0 ? 0 : idx;
  }

  @override
  Widget build(BuildContext context) {
    final activeIdx = _activeIndex;
    final stageLabel = _stages[activeIdx].$2;

    return Container(
      color: Colors.black.withValues(alpha: 0.62),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: WindowsLiquidGlassSurface(
            borderRadius: 26,
            blurSigma: 28,
            elevated: true,
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Animated image preview with scanning light sweep
                ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: SizedBox(
                    height: 260,
                    width: double.infinity,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        Container(color: WindowsTheme.bgDeep),
                        Image.file(
                          File(widget.imagePath),
                          fit: BoxFit.contain,
                          errorBuilder: (_, _, _) => const Center(
                            child: Icon(Icons.image_outlined, size: 42),
                          ),
                        ),
                        AnimatedBuilder(
                          animation: _scanController,
                          builder: (context, _) {
                            final y = _scanController.value * 2.0 - 0.5;
                            return FractionalTranslation(
                              translation: Offset(0, y),
                              child: Container(
                                height: 90,
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.topCenter,
                                    end: Alignment.bottomCenter,
                                    colors: [
                                      Colors.transparent,
                                      WindowsTheme.accentBright
                                          .withValues(alpha: 0.24),
                                      WindowsTheme.accent
                                          .withValues(alpha: 0.42),
                                      WindowsTheme.accentBright
                                          .withValues(alpha: 0.24),
                                      Colors.transparent,
                                    ],
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                        Positioned(
                          top: 12,
                          right: 12,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(999),
                              color: Colors.black.withValues(alpha: 0.65),
                              border: Border.all(
                                color: WindowsTheme.accentBright
                                    .withValues(alpha: 0.45),
                              ),
                            ),
                            child: Text(
                              '${widget.elapsedSeconds}s',
                              style: const TextStyle(
                                color: WindowsTheme.inkPrimary,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.2,
                        color: WindowsTheme.accentBright,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'Removing Background — $stageLabel',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                    OutlinedButton(
                      onPressed: widget.onCancel,
                      child: const Text('Cancel'),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: List.generate(_stages.length, (i) {
                    final done = i < activeIdx;
                    final current = i == activeIdx;
                    final color = done
                        ? WindowsTheme.success
                        : current
                            ? WindowsTheme.accentBright
                            : WindowsTheme.inkMuted;
                    return AnimatedContainer(
                      duration: const Duration(milliseconds: 220),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(999),
                        color: color.withValues(
                          alpha: done || current ? 0.14 : 0.05,
                        ),
                        border: Border.all(
                          color: color.withValues(
                            alpha: done || current ? 0.48 : 0.16,
                          ),
                        ),
                      ),
                      child: Text(
                        _stages[i].$2,
                        style: TextStyle(
                          color: color,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    );
                  }),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
