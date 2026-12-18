import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/app_controller.dart';
import '../../data/models/edit_project.dart';
import '../../shared/widgets/before_after_slider.dart';
import '../../shared/widgets/checkerboard_painter.dart';
import '../../shared/widgets/liquid_glass.dart';
import '../background_editor/background_editor_sheet.dart';
import '../export/export_screen.dart';

class EditorScreen extends StatefulWidget {
  final AppController controller;
  final EditProject project;

  const EditorScreen({
    super.key,
    required this.controller,
    required this.project,
  });

  @override
  State<EditorScreen> createState() => _EditorScreenState();
}

class _EditorScreenState extends State<EditorScreen> {
  final TransformationController _transformController =
      TransformationController();

  late EditProject _project;
  late List<BackgroundConfig> _undoStack;
  late List<BackgroundConfig> _redoStack;
  bool _showComparison = true;

  @override
  void initState() {
    super.initState();
    _project = widget.project;
    _undoStack = [_project.background];
    _redoStack = [];
  }

  @override
  void dispose() {
    _transformController.dispose();
    super.dispose();
  }

  void _applyBackground(BackgroundConfig next) {
    if (next == _project.background) return;
    setState(() {
      _undoStack.add(next);
      _redoStack.clear();
      _project = _project.copyWith(background: next);
    });
    widget.controller.saveProject(_project);
  }

  void _undo() {
    if (_undoStack.length <= 1) return;
    HapticFeedback.selectionClick();
    setState(() {
      final popped = _undoStack.removeLast();
      _redoStack.add(popped);
      _project = _project.copyWith(background: _undoStack.last);
    });
    widget.controller.saveProject(_project);
  }

  void _redo() {
    if (_redoStack.isEmpty) return;
    HapticFeedback.selectionClick();
    setState(() {
      final restored = _redoStack.removeLast();
      _undoStack.add(restored);
      _project = _project.copyWith(background: restored);
    });
    widget.controller.saveProject(_project);
  }

  void _resetEdits() {
    HapticFeedback.mediumImpact();
    _transformController.value = Matrix4.identity();
    _applyBackground(const BackgroundConfig());
  }

  @override
  Widget build(BuildContext context) {
    final bg = _project.background;
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      body: LiquidAmbientBackdrop(
        child: SafeArea(
          child: Column(
            children: [
              // Floating Liquid Glass Top Toolbar
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
                child: Row(
                  children: [
                    LiquidGlassIconButton(
                      tooltip: 'Back',
                      icon: Icons.arrow_back_ios_new_rounded,
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                    const Spacer(),
                    LiquidGlassIconButton(
                      tooltip:
                          _showComparison ? 'Hide comparison' : 'Before / After',
                      icon: _showComparison
                          ? Icons.compare_rounded
                          : Icons.compare_outlined,
                      iconColor: _showComparison ? scheme.primary : null,
                      onPressed: () {
                        HapticFeedback.selectionClick();
                        setState(() => _showComparison = !_showComparison);
                      },
                    ),
                    const SizedBox(width: 8),
                    LiquidGlassIconButton(
                      tooltip: 'Undo',
                      icon: Icons.undo_rounded,
                      onPressed: _undoStack.length > 1 ? _undo : null,
                    ),
                    const SizedBox(width: 8),
                    LiquidGlassIconButton(
                      tooltip: 'Redo',
                      icon: Icons.redo_rounded,
                      onPressed: _redoStack.isNotEmpty ? _redo : null,
                    ),
                    const SizedBox(width: 8),
                    LiquidGlassIconButton(
                      tooltip: 'Reset',
                      icon: Icons.restart_alt_rounded,
                      onPressed: _resetEdits,
                    ),
                    const SizedBox(width: 10),
                    LiquidSpringTap(
                      onTap: () {
                        HapticFeedback.mediumImpact();
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => ExportScreen(
                              controller: widget.controller,
                              project: _project,
                            ),
                          ),
                        );
                      },
                      borderRadius: BorderRadius.circular(20),
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 40),
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(20),
                          ),
                        ),
                        onPressed: () {
                          HapticFeedback.mediumImpact();
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => ExportScreen(
                                controller: widget.controller,
                                project: _project,
                              ),
                            ),
                          );
                        },
                        child: const Text('Export'),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  child: LiquidGlassSurface(
                    borderRadius: 26,
                    blurSigma: 14,
                    padding: const EdgeInsets.all(8),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(18),
                      child: InteractiveViewer(
                        transformationController: _transformController,
                        minScale: 0.8,
                        maxScale: 5.0,
                        child: Center(
                          child: AspectRatio(
                            aspectRatio: _project.width / _project.height,
                            child: BeforeAfterSlider(
                              showComparison: _showComparison,
                              before: Image.file(
                                File(_project.originalPath),
                                fit: BoxFit.contain,
                                cacheWidth: 1440,
                              ),
                              after: _EditedCompositePreview(
                                foregroundPath: _project.foregroundPath,
                                config: bg,
                                onDragBackground:
                                    bg.type == BackgroundType.image
                                        ? (delta, size) {
                                            _applyBackground(
                                              bg.copyWith(
                                                offsetX: (bg.offsetX +
                                                        delta.dx / size.width)
                                                    .clamp(-0.5, 0.5),
                                                offsetY: (bg.offsetY +
                                                        delta.dy / size.height)
                                                    .clamp(-0.5, 0.5),
                                              ),
                                            );
                                          }
                                        : null,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
                child: BackgroundEditorPanel(
                  config: bg,
                  onChanged: _applyBackground,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EditedCompositePreview extends StatelessWidget {
  final String foregroundPath;
  final BackgroundConfig config;
  final void Function(Offset delta, Size size)? onDragBackground;

  const _EditedCompositePreview({
    required this.foregroundPath,
    required this.config,
    this.onDragBackground,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        return GestureDetector(
          onPanUpdate: onDragBackground == null
              ? null
              : (d) => onDragBackground!(d.delta, constraints.biggest),
          child: ClipRect(
            child: Stack(
              fit: StackFit.expand,
              children: [
                _buildBackgroundLayer(),
                Image.file(
                  File(foregroundPath),
                  fit: BoxFit.contain,
                  cacheWidth: 1440,
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildBackgroundLayer() {
    switch (config.type) {
      case BackgroundType.transparent:
        return const CheckerboardBackground(cellSize: 14);
      case BackgroundType.solid:
        return ColoredBox(color: Color(config.solidColor));
      case BackgroundType.gradient:
        final c0 = Color(config.gradientColors[0]);
        final c1 = Color(config.gradientColors.last);
        return DecoratedBox(
          decoration: BoxDecoration(
            gradient: config.gradientRadial
                ? RadialGradient(colors: [c0, c1], radius: 0.85)
                : LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [c0, c1],
                  ),
          ),
        );
      case BackgroundType.image:
        if (config.bgImagePath == null ||
            !File(config.bgImagePath!).existsSync()) {
          return const ColoredBox(color: Colors.black);
        }
        Widget img = Transform.translate(
          offset: Offset(config.offsetX * 200, config.offsetY * 200),
          child: Transform.scale(
            scale: config.scale,
            child: Image.file(
              File(config.bgImagePath!),
              cacheWidth: 1440,
              fit: config.fitMode == BackgroundFitMode.fit
                  ? BoxFit.contain
                  : BoxFit.cover,
            ),
          ),
        );
        if (config.blurRadius > 0.5) {
          img = ImageFiltered(
            imageFilter: ui.ImageFilter.blur(
              sigmaX: config.blurRadius,
              sigmaY: config.blurRadius,
            ),
            child: img,
          );
        }
        return ColoredBox(color: Colors.black, child: img);
    }
  }
}
