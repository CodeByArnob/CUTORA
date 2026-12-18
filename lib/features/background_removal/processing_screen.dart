import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/app_controller.dart';
import '../../core/errors/cutora_error.dart';
import '../../data/models/edit_project.dart';
import '../../shared/widgets/liquid_glass.dart';

class ProcessingScreen extends StatefulWidget {
  final AppController controller;
  final String imagePath;

  const ProcessingScreen({
    super.key,
    required this.controller,
    required this.imagePath,
  });

  @override
  State<ProcessingScreen> createState() => _ProcessingScreenState();
}

class _ProcessingScreenState extends State<ProcessingScreen> {
  StreamSubscription<String>? _stageSub;
  String _stageLabel = 'Preparing image...';
  String? _errorMessage;
  bool _isRunning = true;

  @override
  void initState() {
    super.initState();
    _stageSub = widget.controller.bridge.stageStream.listen((stage) {
      if (!mounted) return;
      setState(() {
        _stageLabel = switch (stage) {
          'decoding_image' => 'Decoding & orienting image...',
          'loading_model' => 'Loading BEN3 ONNX engine...',
          'preprocessing' => 'Preparing 1024×1024 RGB tensor...',
          'running_ben3' => 'Running BEN3 AI segmentation...',
          'postprocessing' => 'Refining alpha matte & RGBA...',
          'saving_results' => 'Saving workspace cutout...',
          _ => 'Processing...',
        };
      });
    });
    _startInference();
  }

  @override
  void dispose() {
    _stageSub?.cancel();
    super.dispose();
  }

  Future<void> _startInference() async {
    setState(() {
      _isRunning = true;
      _errorMessage = null;
      _stageLabel = 'Starting BEN3 pipeline...';
    });

    try {
      final modelPath = widget.controller.modelManager.modelPath;
      if (modelPath == null) {
        throw const CutoraException(
          CutoraErrorKind.modelNotInstalled,
          'BEN3 model is not installed.',
        );
      }

      final projectId = DateTime.now().millisecondsSinceEpoch.toString();
      final result = await widget.controller.bridge.removeBackground(
        imagePath: widget.imagePath,
        modelPath: modelPath,
        outputDir: widget.controller.projectsDir,
        projectId: projectId,
        numThreads: widget.controller.settings.cpuThreads,
      );

      final project = EditProject(
        id: projectId,
        originalPath: result.originalPath,
        foregroundPath: result.foregroundPath,
        maskPath: result.maskPath,
        width: result.width,
        height: result.height,
        createdAt: DateTime.now(),
        inferenceMs: result.totalMs,
      );

      await widget.controller.saveProject(project);
      if (mounted) {
        HapticFeedback.mediumImpact();
        Navigator.of(context).pop(project);
      }
    } on CutoraException catch (e) {
      if (e.kind == CutoraErrorKind.userCancelled) {
        if (mounted) Navigator.of(context).pop();
        return;
      }
      if (mounted) {
        setState(() {
          _isRunning = false;
          _errorMessage = e.message;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isRunning = false;
          _errorMessage = 'Unexpected error: $e';
        });
      }
    }
  }

  Future<void> _cancel() async {
    HapticFeedback.lightImpact();
    await widget.controller.bridge.cancelInference();
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return PopScope(
      canPop: !_isRunning,
      child: Scaffold(
        body: LiquidAmbientBackdrop(
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                children: [
                  Row(
                    children: [
                      if (!_isRunning)
                        LiquidGlassIconButton(
                          tooltip: 'Back',
                          icon: Icons.arrow_back_ios_new_rounded,
                          onPressed: () => Navigator.of(context).pop(),
                        ),
                      if (!_isRunning) const SizedBox(width: 12),
                      Text(
                        'AI Cutout Studio',
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.3,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Expanded(
                    child: LiquidGlassSurface(
                      borderRadius: 26,
                      blurSigma: 16,
                      padding: const EdgeInsets.all(10),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(18),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            Image.file(
                              File(widget.imagePath),
                              fit: BoxFit.contain,
                              cacheWidth: 1080,
                              errorBuilder: (_, _, _) => const Center(
                                child:
                                    Icon(Icons.broken_image_outlined, size: 48),
                              ),
                            ),
                            if (_isRunning)
                              Container(
                                color: Colors.black.withValues(alpha: 0.28),
                                child: Center(
                                  child: LiquidGlassSurface(
                                    borderRadius: 28,
                                    blurSigma: 18,
                                    padding: const EdgeInsets.all(18),
                                    child: const SizedBox(
                                      width: 42,
                                      height: 42,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 3.5,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  LiquidGlassSurface(
                    borderRadius: 24,
                    blurSigma: 18,
                    padding: const EdgeInsets.all(20),
                    child: _isRunning
                        ? Column(
                            children: [
                              Text(
                                _stageLabel,
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 14),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(6),
                                child: const LinearProgressIndicator(
                                  minHeight: 6,
                                ),
                              ),
                              const SizedBox(height: 16),
                              SizedBox(
                                width: double.infinity,
                                child: OutlinedButton(
                                  onPressed: _cancel,
                                  child: const Text('Cancel'),
                                ),
                              ),
                            ],
                          )
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                children: [
                                  Icon(Icons.error_outline, color: scheme.error),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      _errorMessage ?? 'Processing failed.',
                                      style:
                                          theme.textTheme.bodyMedium?.copyWith(
                                        color: scheme.error,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 16),
                              FilledButton(
                                onPressed: _startInference,
                                child: const Text('Retry'),
                              ),
                            ],
                          ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
