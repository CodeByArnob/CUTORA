import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../data/services/model_manager.dart';
import 'liquid_glass.dart';

class ModelDownloadMotionCard extends StatefulWidget {
  final ModelManager modelManager;

  const ModelDownloadMotionCard({super.key, required this.modelManager});

  @override
  State<ModelDownloadMotionCard> createState() =>
      _ModelDownloadMotionCardState();
}

class _ModelDownloadMotionCardState extends State<ModelDownloadMotionCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _anim;

  @override
  void initState() {
    super.initState();
    _anim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    )..repeat();
  }

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  String _formatEta(ModelManager m) {
    if (m.bytesPerSecond <= 1024) return 'Calculating...';
    final remaining = (m.totalBytes - m.downloadedBytes).clamp(0, m.totalBytes);
    final secs = (remaining / m.bytesPerSecond).round();
    if (secs < 60) return '${secs}s left';
    final mins = secs ~/ 60;
    final remSecs = secs % 60;
    return '${mins}m ${remSecs}s left';
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.modelManager;
    final state = m.state;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    final isDownloading = state == ModelInstallState.downloading;
    final isVerifying = state == ModelInstallState.verifying;
    final isInstalled = state == ModelInstallState.installed;
    final isError = state == ModelInstallState.error;

    final progress = m.progress ?? 0.0;
    final mbDone = (m.downloadedBytes / (1024 * 1024)).toStringAsFixed(1);
    final mbTotal = (m.totalBytes / (1024 * 1024)).toStringAsFixed(1);
    final speedMb = (m.bytesPerSecond / (1024 * 1024)).toStringAsFixed(1);

    return LiquidGlassSurface(
      borderRadius: 24,
      blurSigma: 18,
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              // Animated motion-graphics emblem
              SizedBox(
                width: 52,
                height: 52,
                child: AnimatedBuilder(
                  animation: _anim,
                  builder: (context, _) {
                    return CustomPaint(
                      painter: _OrbitalProgressPainter(
                        phase: _anim.value,
                        progress: isInstalled
                            ? 1.0
                            : isDownloading
                                ? progress
                                : 0.0,
                        isActive: isDownloading || isVerifying,
                        isVerifying: isVerifying,
                        isInstalled: isInstalled,
                        isError: isError,
                        accentColor: scheme.primary,
                        trackColor: scheme.outline,
                        errorColor: scheme.error,
                      ),
                      child: Center(
                        child: isDownloading
                            ? Text(
                                '${(progress * 100).round()}%',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: scheme.onSurface,
                                  fontSize: 11,
                                ),
                              )
                            : Icon(
                                isInstalled
                                    ? Icons.verified_rounded
                                    : isVerifying
                                        ? Icons.shield_outlined
                                        : isError
                                            ? Icons.error_outline_rounded
                                            : Icons.auto_awesome_rounded,
                                size: 20,
                                color: isInstalled
                                    ? const Color(0xFF34C759)
                                    : isError
                                        ? scheme.error
                                        : scheme.primary,
                              ),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      switch (state) {
                        ModelInstallState.checking => 'Checking BEN3 Engine...',
                        ModelInstallState.notInstalled =>
                          'BEN3 AI Engine Required',
                        ModelInstallState.downloading =>
                          'Downloading BEN3 Engine',
                        ModelInstallState.verifying =>
                          'Verifying SHA-256 Integrity',
                        ModelInstallState.installed =>
                          'BEN3 Engine Ready (Offline)',
                        ModelInstallState.error => 'Engine Setup Failed',
                      },
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      switch (state) {
                        ModelInstallState.checking => 'Inspecting local storage...',
                        ModelInstallState.notInstalled =>
                          'One-time ~412 MB download from Hugging Face',
                        ModelInstallState.downloading =>
                          '$mbDone / $mbTotal MB • $speedMb MB/s • ${_formatEta(m)}',
                        ModelInstallState.verifying =>
                          'Checking cryptographic hash of ben3.onnx...',
                        ModelInstallState.installed =>
                          'DINOv3 ViT-B/16 + DPT • 1024×1024 local inference',
                        ModelInstallState.error =>
                          m.errorMessage ?? 'Could not install model.',
                      },
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: isError
                            ? scheme.error
                            : scheme.onSurfaceVariant,
                        fontWeight: FontWeight.w500,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              if (state == ModelInstallState.notInstalled || isError)
                FilledButton(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 40),
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                  ),
                  onPressed: m.downloadModel,
                  child: Text(isError ? 'Retry' : 'Install'),
                )
              else if (isDownloading)
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 38),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                  ),
                  onPressed: m.cancelDownload,
                  child: const Text('Cancel'),
                ),
            ],
          ),
          if (isDownloading || isVerifying) ...[
            const SizedBox(height: 14),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: isVerifying ? null : progress,
                minHeight: 6,
                backgroundColor: scheme.surfaceContainerHighest,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _OrbitalProgressPainter extends CustomPainter {
  final double phase;
  final double progress;
  final bool isActive;
  final bool isVerifying;
  final bool isInstalled;
  final bool isError;
  final Color accentColor;
  final Color trackColor;
  final Color errorColor;

  const _OrbitalProgressPainter({
    required this.phase,
    required this.progress,
    required this.isActive,
    required this.isVerifying,
    required this.isInstalled,
    required this.isError,
    required this.accentColor,
    required this.trackColor,
    required this.errorColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - 4;

    // Base track
    final trackPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.0
      ..color = trackColor.withValues(alpha: 0.65);
    canvas.drawCircle(center, radius, trackPaint);

    if (isInstalled) {
      final okPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.0
        ..color = const Color(0xFF34C759);
      canvas.drawCircle(center, radius, okPaint);
      return;
    }

    if (isError) {
      final errPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.0
        ..color = errorColor;
      canvas.drawCircle(center, radius, errPaint);
      return;
    }

    if (isActive) {
      // Subtle breathing pulse ring
      final pulse = 0.5 + 0.5 * math.sin(phase * 2 * math.pi);
      final pulsePaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = accentColor.withValues(alpha: 0.15 + 0.25 * pulse);
      canvas.drawCircle(center, radius + 3.0 * pulse, pulsePaint);

      // Rotating orbital shimmer arc
      final startAngle = phase * 2 * math.pi - math.pi / 2;
      final orbitPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 2.2
        ..color = accentColor.withValues(alpha: 0.45);
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius - 5),
        startAngle,
        math.pi * 0.65,
        false,
        orbitPaint,
      );

      // Progress sweep arc
      final sweep = isVerifying ? math.pi * 0.75 : (2 * math.pi * progress);
      final sweepStart = isVerifying ? -startAngle : -math.pi / 2;
      final progPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 3.4
        ..color = accentColor;
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        sweepStart,
        sweep,
        false,
        progPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _OrbitalProgressPainter oldDelegate) {
    return oldDelegate.phase != phase ||
        oldDelegate.progress != progress ||
        oldDelegate.isActive != isActive ||
        oldDelegate.isVerifying != isVerifying ||
        oldDelegate.isInstalled != isInstalled ||
        oldDelegate.isError != isError;
  }
}
