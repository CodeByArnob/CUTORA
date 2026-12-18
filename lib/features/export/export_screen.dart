import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../../app/app_controller.dart';
import '../../data/models/edit_project.dart';
import '../../data/services/native_bridge.dart';
import '../../shared/widgets/liquid_glass.dart';

class ExportScreen extends StatefulWidget {
  final AppController controller;
  final EditProject project;

  const ExportScreen({
    super.key,
    required this.controller,
    required this.project,
  });

  @override
  State<ExportScreen> createState() => _ExportScreenState();
}

class _ExportScreenState extends State<ExportScreen> {
  late String _format;
  late int _quality;
  bool _isExporting = false;
  ExportResult? _lastResult;
  String? _error;

  @override
  void initState() {
    super.initState();
    _format = widget.project.background.type == BackgroundType.transparent
        ? 'png'
        : widget.controller.settings.defaultFormat;
    _quality = widget.controller.settings.defaultQuality;
  }

  Future<ExportResult?> _runExport({required bool saveToGallery}) async {
    setState(() {
      _isExporting = true;
      _error = null;
    });
    try {
      final bg = widget.project.background;
      final fileName = 'CUTORA_${DateTime.now().millisecondsSinceEpoch}';
      final res = await widget.controller.bridge.composeAndExport(
        foregroundPath: widget.project.foregroundPath,
        bgType: bg.type.name,
        solidColor: bg.solidColor,
        gradientColors: bg.gradientColors,
        gradientRadial: bg.gradientRadial,
        bgImagePath: bg.bgImagePath,
        bgFitMode: bg.fitMode.name,
        bgOffsetX: bg.offsetX,
        bgOffsetY: bg.offsetY,
        bgScale: bg.scale,
        bgBlurRadius: bg.blurRadius,
        format: _format,
        quality: _quality,
        saveToGallery: saveToGallery,
        fileName: fileName,
      );
      if (mounted) {
        HapticFeedback.mediumImpact();
        setState(() => _lastResult = res);
      }
      return res;
    } catch (e) {
      if (mounted) {
        setState(() => _error = e.toString());
      }
      return null;
    } finally {
      if (mounted) {
        setState(() => _isExporting = false);
      }
    }
  }

  Future<void> _saveToGallery() async {
    HapticFeedback.lightImpact();
    final res = await _runExport(saveToGallery: true);
    if (res != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Saved to Pictures/CUTORA')),
      );
    }
  }

  Future<void> _share() async {
    HapticFeedback.lightImpact();
    final res = _lastResult ?? await _runExport(saveToGallery: false);
    if (res == null || !mounted) return;
    await Share.shareXFiles([XFile(res.filePath)]);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final hasTransparency =
        widget.project.background.type == BackgroundType.transparent;

    return Scaffold(
      body: LiquidAmbientBackdrop(
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: Row(
                  children: [
                    LiquidGlassIconButton(
                      tooltip: 'Back',
                      icon: Icons.arrow_back_ios_new_rounded,
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                    const SizedBox(width: 14),
                    Text(
                      'Export Image',
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.3,
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.all(20),
                  physics: const BouncingScrollPhysics(),
                  children: [
                    LiquidGlassSurface(
                      borderRadius: 24,
                      blurSigma: 18,
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Output Format',
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 12),
                          SizedBox(
                            width: double.infinity,
                            child: SegmentedButton<String>(
                              segments: const [
                                ButtonSegment(
                                  value: 'png',
                                  label: Text('PNG (Alpha)'),
                                ),
                                ButtonSegment(
                                  value: 'jpg',
                                  label: Text('JPG'),
                                ),
                              ],
                              selected: {_format},
                              onSelectionChanged: (set) {
                                HapticFeedback.selectionClick();
                                setState(() => _format = set.first);
                              },
                            ),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            _format == 'png'
                                ? (hasTransparency
                                    ? 'Preserves full 8-bit transparent alpha channel at ${widget.project.width} × ${widget.project.height}.'
                                    : 'Lossless PNG at ${widget.project.width} × ${widget.project.height}.')
                                : 'Compressed JPEG at ${widget.project.width} × ${widget.project.height} (transparency flattened to white if no background is set).',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                              fontWeight: FontWeight.w500,
                              height: 1.4,
                            ),
                          ),
                          if (_format == 'jpg') ...[
                            const SizedBox(height: 18),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Text(
                                  'JPEG Quality',
                                  style: TextStyle(fontWeight: FontWeight.w600),
                                ),
                                Text(
                                  '$_quality%',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                            Slider(
                              value: _quality.toDouble(),
                              min: 50,
                              max: 100,
                              divisions: 10,
                              onChanged: (v) =>
                                  setState(() => _quality = v.round()),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),
                    if (_error != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 16),
                        child: LiquidGlassSurface(
                          borderRadius: 18,
                          tintColor: scheme.error.withValues(alpha: 0.14),
                          padding: const EdgeInsets.all(14),
                          child: Text(
                            _error!,
                            style: TextStyle(
                              color: scheme.error,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    if (_lastResult != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 16),
                        child: LiquidGlassSurface(
                          borderRadius: 18,
                          tintColor:
                              const Color(0xFF34C759).withValues(alpha: 0.16),
                          padding: const EdgeInsets.all(16),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.check_circle_rounded,
                                color: Color(0xFF248A3D),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  'Exported ${_lastResult!.width} × ${_lastResult!.height} (${(_lastResult!.fileSizeBytes / 1024).round()} KB)',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    LiquidSpringTap(
                      onTap: _isExporting ? null : _saveToGallery,
                      child: SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          onPressed: _isExporting ? null : _saveToGallery,
                          icon: _isExporting
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(Icons.save_alt_rounded),
                          label: const Text('Save to Gallery'),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    LiquidSpringTap(
                      onTap: _isExporting ? null : _share,
                      child: SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          onPressed: _isExporting ? null : _share,
                          icon: const Icon(Icons.ios_share_rounded),
                          label: const Text('Share Image'),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
