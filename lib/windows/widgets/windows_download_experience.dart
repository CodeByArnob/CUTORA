import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../data/services/model_manager.dart';
import '../theme/windows_theme.dart';
import 'windows_liquid_glass.dart';

/// Premium animated BEN3 model download & SHA-256 verification card for Windows.
///
/// All statistics (bytes downloaded, remaining size, speed, ETA) are driven
/// directly by [ModelManager] without any simulated or fabricated progress.
class WindowsDownloadExperience extends StatefulWidget {
  final ModelManager modelManager;

  const WindowsDownloadExperience({super.key, required this.modelManager});

  @override
  State<WindowsDownloadExperience> createState() =>
      _WindowsDownloadExperienceState();
}

class _WindowsDownloadExperienceState extends State<WindowsDownloadExperience>
    with SingleTickerProviderStateMixin {
  late final AnimationController _orbitController;

  @override
  void initState() {
    super.initState();
    _orbitController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2600),
    )..repeat();
  }

  @override
  void dispose() {
    _orbitController.dispose();
    super.dispose();
  }

  String _formatEta(ModelManager m) {
    if (m.bytesPerSecond <= 1024) return 'Calculating ETA...';
    final remaining = (m.totalBytes - m.downloadedBytes).clamp(0, m.totalBytes);
    final secs = (remaining / m.bytesPerSecond).round();
    if (secs < 60) return '${secs}s remaining';
    final mins = secs ~/ 60;
    final rem = secs % 60;
    return '${mins}m ${rem}s remaining';
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.modelManager;
    final state = m.state;
    final isDownloading = state == ModelInstallState.downloading;
    final isVerifying = state == ModelInstallState.verifying;
    final isInstalled = state == ModelInstallState.installed;
    final isError = state == ModelInstallState.error;

    final progress = m.progress ?? 0.0;
    final mbDone = m.downloadedBytes / (1024 * 1024);
    final mbTotal = m.totalBytes / (1024 * 1024);
    final mbRemaining = (mbTotal - mbDone).clamp(0.0, mbTotal);
    final speedMb = m.bytesPerSecond / (1024 * 1024);

    return WindowsLiquidGlassSurface(
      borderRadius: 24,
      blurSigma: 26,
      elevated: true,
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SizedBox(
                width: 68,
                height: 68,
                child: AnimatedBuilder(
                  animation: _orbitController,
                  builder: (context, _) {
                    return CustomPaint(
                      painter: _WindowsOrbitalRingPainter(
                        phase: _orbitController.value,
                        progress: isInstalled
                            ? 1.0
                            : isDownloading
                                ? progress
                                : 0.0,
                        isDownloading: isDownloading,
                        isVerifying: isVerifying,
                        isInstalled: isInstalled,
                        isError: isError,
                      ),
                      child: Center(
                        child: isDownloading
                            ? Text(
                                '${(progress * 100).round()}%',
                                style: const TextStyle(
                                  color: WindowsTheme.inkPrimary,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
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
                                size: 24,
                                color: isInstalled
                                    ? WindowsTheme.success
                                    : isError
                                        ? WindowsTheme.error
                                        : WindowsTheme.accentBright,
                              ),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(width: 18),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      switch (state) {
                        ModelInstallState.checking => 'Checking BEN3 AI Engine...',
                        ModelInstallState.notInstalled =>
                          'Download BEN3 AI Engine',
                        ModelInstallState.downloading =>
                          'Downloading BEN3 Model',
                        ModelInstallState.verifying =>
                          'Verifying SHA-256 Integrity',
                        ModelInstallState.installed =>
                          'BEN3 Engine Ready (Offline)',
                        ModelInstallState.error => 'Model Setup Failed',
                      },
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      switch (state) {
                        ModelInstallState.checking =>
                          'Inspecting %LOCALAPPDATA%\\CUTORA\\models...',
                        ModelInstallState.notInstalled =>
                          'One-time 411.7 MB download from Hugging Face for 100% offline local inference.',
                        ModelInstallState.downloading =>
                          '${mbDone.toStringAsFixed(1)} MB / ${mbTotal.toStringAsFixed(1)} MB • ${speedMb.toStringAsFixed(2)} MB/s',
                        ModelInstallState.verifying =>
                          'Running hardware-accelerated CNG SHA-256 verification on ben3.onnx...',
                        ModelInstallState.installed =>
                          'DINOv3 ViT-B/16 + DPT • 1024×1024 local ONNX Runtime',
                        ModelInstallState.error =>
                          m.errorMessage ?? 'Unable to install BEN3 model.',
                      },
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: isError
                                ? WindowsTheme.error
                                : WindowsTheme.inkSecondary,
                          ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (isDownloading || isVerifying) ...[
            const SizedBox(height: 20),
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: Container(
                height: 7,
                width: double.infinity,
                color: Colors.white.withValues(alpha: 0.08),
                child: isVerifying
                    ? const LinearProgressIndicator(
                        backgroundColor: Colors.transparent,
                        color: WindowsTheme.accentBright,
                      )
                    : TweenAnimationBuilder<double>(
                        tween: Tween<double>(begin: 0, end: progress),
                        duration: const Duration(milliseconds: 220),
                        curve: Curves.easeOutCubic,
                        builder: (context, val, _) {
                          return FractionallySizedBox(
                            alignment: Alignment.centerLeft,
                            widthFactor: val.clamp(0.0, 1.0),
                            child: Container(
                              decoration: const BoxDecoration(
                                gradient: LinearGradient(
                                  colors: [
                                    WindowsTheme.accent,
                                    WindowsTheme.accentBright,
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                if (isDownloading) ...[
                  _StatChip(
                    icon: Icons.speed_rounded,
                    label: '${speedMb.toStringAsFixed(2)} MB/s',
                  ),
                  const SizedBox(width: 8),
                  _StatChip(
                    icon: Icons.downloading_rounded,
                    label: '${mbRemaining.toStringAsFixed(1)} MB left',
                  ),
                  const SizedBox(width: 8),
                  _StatChip(
                    icon: Icons.schedule_rounded,
                    label: _formatEta(m),
                  ),
                ] else
                  const _StatChip(
                    icon: Icons.verified_user_rounded,
                    label: 'Verifying cryptographic digest...',
                  ),
              ],
            ),
            const SizedBox(height: 16),
            _InstallStagesRow(
              downloadingDone: isVerifying || isInstalled,
              verifyingActive: isVerifying,
              installedDone: isInstalled,
            ),
          ],
          const SizedBox(height: 18),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              if (isDownloading)
                OutlinedButton.icon(
                  onPressed: m.cancelDownload,
                  icon: const Icon(Icons.close_rounded, size: 16),
                  label: const Text('Cancel Download'),
                )
              else if (!isInstalled && !isVerifying)
                FilledButton.icon(
                  onPressed: state == ModelInstallState.checking
                      ? null
                      : m.downloadModel,
                  icon: const Icon(Icons.download_rounded, size: 17),
                  label: Text(
                    isError ? 'Retry Download' : 'Download BEN3 Engine (412 MB)',
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _StatChip extends StatelessWidget {
  final IconData icon;
  final String label;

  const _StatChip({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        color: Colors.white.withValues(alpha: 0.05),
        border: Border.all(color: WindowsTheme.glassRimSubtle),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: WindowsTheme.accentBright),
          const SizedBox(width: 6),
          Text(
            label,
            style: const TextStyle(
              color: WindowsTheme.inkSecondary,
              fontSize: 11.5,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

class _InstallStagesRow extends StatelessWidget {
  final bool downloadingDone;
  final bool verifyingActive;
  final bool installedDone;

  const _InstallStagesRow({
    required this.downloadingDone,
    required this.verifyingActive,
    required this.installedDone,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        _StageBadge(
          label: '1. Download',
          done: downloadingDone,
          active: !downloadingDone,
        ),
        const SizedBox(width: 8),
        _StageBadge(
          label: '2. Verify SHA-256',
          done: installedDone,
          active: verifyingActive,
        ),
        const SizedBox(width: 8),
        _StageBadge(
          label: '3. Install',
          done: installedDone,
          active: false,
        ),
      ],
    );
  }
}

class _StageBadge extends StatelessWidget {
  final String label;
  final bool done;
  final bool active;

  const _StageBadge({
    required this.label,
    required this.done,
    required this.active,
  });

  @override
  Widget build(BuildContext context) {
    final color = done
        ? WindowsTheme.success
        : active
            ? WindowsTheme.accentBright
            : WindowsTheme.inkMuted;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        color: color.withValues(alpha: done || active ? 0.14 : 0.05),
        border: Border.all(
          color: color.withValues(alpha: done || active ? 0.45 : 0.18),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            done
                ? Icons.check_circle_rounded
                : active
                    ? Icons.radio_button_checked_rounded
                    : Icons.circle_outlined,
            size: 12,
            color: color,
          ),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _WindowsOrbitalRingPainter extends CustomPainter {
  final double phase;
  final double progress;
  final bool isDownloading;
  final bool isVerifying;
  final bool isInstalled;
  final bool isError;

  _WindowsOrbitalRingPainter({
    required this.phase,
    required this.progress,
    required this.isDownloading,
    required this.isVerifying,
    required this.isInstalled,
    required this.isError,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - 4;

    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = WindowsTheme.glassRimSubtle
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.5,
    );

    if (isDownloading) {
      final sweep = (progress * 2 * math.pi).clamp(0.08, 2 * math.pi);
      final rect = Rect.fromCircle(center: center, radius: radius);
      canvas.drawArc(
        rect,
        -math.pi / 2,
        sweep,
        false,
        Paint()
          ..shader = const SweepGradient(
            colors: [WindowsTheme.accent, WindowsTheme.accentBright],
          ).createShader(rect)
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = 4.2,
      );

      final angle = -math.pi / 2 + sweep;
      final dot = Offset(
        center.dx + radius * math.cos(angle),
        center.dy + radius * math.sin(angle),
      );
      canvas.drawCircle(
        dot,
        4.5,
        Paint()
          ..color = WindowsTheme.accentBright
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
      );
    } else if (isVerifying) {
      final start = phase * 2 * math.pi;
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        start,
        math.pi * 0.75,
        false,
        Paint()
          ..color = WindowsTheme.accentBright
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = 4.0,
      );
    } else if (isInstalled) {
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..color = WindowsTheme.success
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.5,
      );
    } else if (isError) {
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..color = WindowsTheme.error
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.5,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _WindowsOrbitalRingPainter oldDelegate) => true;
}
