import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/app_controller.dart';
import '../../core/constants/app_constants.dart';
import '../../data/models/edit_project.dart';
import '../models/windows_subject_fx.dart';
import '../services/windows_native_bridge.dart';
import '../theme/windows_theme.dart';
import '../widgets/windows_canvas.dart';
import '../widgets/windows_download_experience.dart';
import '../widgets/windows_liquid_glass.dart';
import '../widgets/windows_processing_overlay.dart';

class WindowsStudioShell extends StatefulWidget {
  final AppController controller;

  const WindowsStudioShell({super.key, required this.controller});

  @override
  State<WindowsStudioShell> createState() => _WindowsStudioShellState();
}

class _WindowsStudioShellState extends State<WindowsStudioShell> {
  final WindowsNativeBridge _winBridge = WindowsNativeBridge();
  final GlobalKey<WindowsCanvasState> _canvasKey = GlobalKey();
  final TransformationController _transformController =
      TransformationController();

  StreamSubscription<List<String>>? _dropSub;
  StreamSubscription<dynamic>? _stageSub;
  Timer? _elapsedTimer;

  EditProject? _activeProject;
  final List<BackgroundConfig> _undoStack = [];
  final List<BackgroundConfig> _redoStack = [];
  int _imageRevision = 0;

  // Multi-image queue
  final List<String> _importQueue = [];
  bool _isProcessing = false;
  String? _processingPath;
  String _currentStage = 'decoding_image';
  int _elapsedSeconds = 0;

  // Tool state
  StudioToolMode _toolMode = StudioToolMode.compare;
  bool _brushRestore = false; // Default to Erase so users can immediately clean leftovers
  double _brushSize = 36;
  double _brushSoftness = 0.35;
  MaskViewMode _maskViewMode = MaskViewMode.rubyOverlay;
  WindowsSubjectFx _subjectFx = const WindowsSubjectFx();
  double? _cropAspectRatio;
  Rect _cropRect = const Rect.fromLTWH(0.08, 0.08, 0.84, 0.84);

  // Export state
  String _exportFormat = 'png';
  int _exportQuality = 95;
  bool _isExporting = false;

  static const _solidSwatches = [
    0xFFFFFFFF,
    0xFF0A0D14,
    0xFF1E293B,
    0xFF0A84FF,
    0xFF10B981,
    0xFFF43F5E,
    0xFFF59E0B,
    0xFF8B5CF6,
  ];

  static const _gradientPresets = [
    [0xFF0F172A, 0xFF1D4ED8],
    [0xFF1A1F36, 0xFF3A5BA0],
    [0xFF090D16, 0xFF0EA5E9],
    [0xFF2E1065, 0xFFDB2777],
    [0xFF064E3B, 0xFF10B981],
    [0xFF450A0A, 0xFFEA580C],
  ];

  @override
  void initState() {
    super.initState();
    _exportFormat = widget.controller.settings.defaultFormat;
    _exportQuality = widget.controller.settings.defaultQuality;
    widget.controller.addListener(_onControllerChanged);

    if (widget.controller.recentProjects.isNotEmpty) {
      _selectProject(widget.controller.recentProjects.first);
    }

    _dropSub = _winBridge.droppedFilesStream.listen(_handleIncomingFiles);
    _stageSub = widget.controller.bridge.stageStream.listen((stage) {
      if (mounted && _isProcessing) {
        setState(() => _currentStage = stage.toString());
      }
    });
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerChanged);
    _dropSub?.cancel();
    _stageSub?.cancel();
    _elapsedTimer?.cancel();
    _transformController.dispose();
    super.dispose();
  }

  void _onControllerChanged() {
    if (mounted) setState(() {});
  }

  void _selectProject(EditProject project) {
    setState(() {
      _activeProject = project;
      _undoStack
        ..clear()
        ..add(project.background);
      _redoStack.clear();
      _toolMode = StudioToolMode.compare;
      _transformController.value = Matrix4.identity();
      _cropRect = const Rect.fromLTWH(0.08, 0.08, 0.84, 0.84);
      _imageRevision++;
    });
  }

  void _applyBackground(BackgroundConfig next) {
    final active = _activeProject;
    if (active == null || next == active.background) return;
    setState(() {
      _undoStack.add(next);
      _redoStack.clear();
      _activeProject = active.copyWith(background: next);
    });
    widget.controller.saveProject(_activeProject!);
  }

  void _undo() {
    final active = _activeProject;
    if (active == null || _undoStack.length <= 1) return;
    setState(() {
      final popped = _undoStack.removeLast();
      _redoStack.add(popped);
      _activeProject = active.copyWith(background: _undoStack.last);
    });
    widget.controller.saveProject(_activeProject!);
  }

  void _redo() {
    final active = _activeProject;
    if (active == null || _redoStack.isEmpty) return;
    setState(() {
      final restored = _redoStack.removeLast();
      _undoStack.add(restored);
      _activeProject = active.copyWith(background: restored);
    });
    widget.controller.saveProject(_activeProject!);
  }

  Future<void> _importImages() async {
    if (!widget.controller.modelManager.isInstalled) {
      _showToast('Download the BEN3 AI Engine first.', isError: true);
      return;
    }
    try {
      final files = await _winBridge.pickImageFiles(allowMultiple: true);
      if (files.isNotEmpty) {
        _handleIncomingFiles(files);
      }
    } catch (e) {
      _showToast('Failed to open file dialog: $e', isError: true);
    }
  }

  Future<void> _pasteFromClipboard() async {
    if (!widget.controller.modelManager.isInstalled) {
      _showToast('Download the BEN3 AI Engine first.', isError: true);
      return;
    }
    try {
      final path = await _winBridge.pasteImageFromClipboard();
      if (path == null || path.isEmpty) {
        _showToast('No image found on clipboard.', isError: true);
        return;
      }
      _handleIncomingFiles([path]);
    } catch (e) {
      _showToast('Clipboard paste failed: $e', isError: true);
    }
  }

  void _handleIncomingFiles(List<String> paths) {
    final valid = paths.where((p) {
      final lower = p.toLowerCase();
      return lower.endsWith('.png') ||
          lower.endsWith('.jpg') ||
          lower.endsWith('.jpeg') ||
          lower.endsWith('.webp') ||
          lower.endsWith('.bmp');
    }).toList();
    if (valid.isEmpty) return;

    if (!widget.controller.modelManager.isInstalled) {
      _showToast('Please install the BEN3 AI Engine before importing images.',
          isError: true);
      return;
    }

    setState(() {
      _importQueue.addAll(valid);
    });
    if (!_isProcessing) {
      _processNextInQueue();
    }
  }

  Future<void> _processNextInQueue() async {
    if (_importQueue.isEmpty || !mounted) return;
    final nextPath = _importQueue.removeAt(0);
    final modelPath = widget.controller.modelManager.modelPath;
    if (modelPath == null) return;

    setState(() {
      _isProcessing = true;
      _processingPath = nextPath;
      _currentStage = 'decoding_image';
      _elapsedSeconds = 0;
    });

    _elapsedTimer?.cancel();
    _elapsedTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _elapsedSeconds++);
    });

    try {
      final projectId =
          'win_${DateTime.now().millisecondsSinceEpoch}_${_importQueue.length}';
      final res = await widget.controller.bridge.removeBackground(
        imagePath: nextPath,
        modelPath: modelPath,
        outputDir: widget.controller.projectsDir,
        projectId: projectId,
        numThreads: widget.controller.settings.cpuThreads,
      );

      final project = EditProject(
        id: projectId,
        originalPath: res.originalPath,
        foregroundPath: res.foregroundPath,
        maskPath: res.maskPath,
        width: res.width,
        height: res.height,
        createdAt: DateTime.now(),
        inferenceMs: res.totalMs,
      );
      await widget.controller.saveProject(project);
      if (mounted) {
        _selectProject(project);
        _showToast(
          'Cutout ready (${res.width}×${res.height}) in ${(res.totalMs / 1000).toStringAsFixed(1)}s',
        );
      }
    } catch (e) {
      if (mounted) {
        _showToast('Background removal failed: $e', isError: true);
      }
    } finally {
      _elapsedTimer?.cancel();
      if (mounted) {
        setState(() {
          _isProcessing = false;
          _processingPath = null;
        });
        if (_importQueue.isNotEmpty) {
          _processNextInQueue();
        }
      }
    }
  }

  Future<void> _copyCutoutToClipboard() async {
    final active = _activeProject;
    if (active == null) return;
    try {
      final tempDir = Directory.systemTemp.createTempSync('cutora_clip_');
      final tempPng = '${tempDir.path}\\clip.png';
      await _winBridge.exportToPath(
        foregroundPath: active.foregroundPath,
        destinationPath: tempPng,
        bgType: active.background.type.name,
        solidColor: active.background.solidColor,
        gradientColors: active.background.gradientColors,
        gradientRadial: active.background.gradientRadial,
        bgImagePath: active.background.bgImagePath,
        bgFitMode: active.background.fitMode.name,
        bgOffsetX: active.background.offsetX,
        bgOffsetY: active.background.offsetY,
        bgScale: active.background.scale,
        bgBlurRadius: active.background.blurRadius,
        format: 'png',
        quality: 100,
        fx: _subjectFx,
      );
      final ok = await _winBridge.copyImageToClipboard(tempPng);
      if (ok) {
        _showToast('Copied cutout to clipboard (Ctrl+C)');
      } else {
        _showToast('Could not copy image to clipboard.', isError: true);
      }
    } catch (e) {
      _showToast('Copy failed: $e', isError: true);
    }
  }

  Future<void> _exportProject() async {
    final active = _activeProject;
    if (active == null || _isExporting) return;

    setState(() => _isExporting = true);
    try {
      final destPath = await _winBridge.saveExportDialog(
        defaultName: 'cutora_${active.id}',
        format: _exportFormat,
      );
      if (destPath == null || destPath.isEmpty) return;

      final bytes = await _winBridge.exportToPath(
        foregroundPath: active.foregroundPath,
        destinationPath: destPath,
        bgType: active.background.type.name,
        solidColor: active.background.solidColor,
        gradientColors: active.background.gradientColors,
        gradientRadial: active.background.gradientRadial,
        bgImagePath: active.background.bgImagePath,
        bgFitMode: active.background.fitMode.name,
        bgOffsetX: active.background.offsetX,
        bgOffsetY: active.background.offsetY,
        bgScale: active.background.scale,
        bgBlurRadius: active.background.blurRadius,
        format: _exportFormat,
        quality: _exportQuality,
        fx: _subjectFx,
      );

      final kb = (bytes / 1024).round();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Exported $kb KB to $destPath'),
            action: SnackBarAction(
              label: 'Show in Explorer',
              onPressed: () => _winBridge.revealInExplorer(destPath),
            ),
          ),
        );
      }
    } catch (e) {
      _showToast('Export failed: $e', isError: true);
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  Future<void> _commitMask(Uint8List alphaBytes, int w, int h) async {
    final active = _activeProject;
    if (active == null) return;
    await _winBridge.updateMaskAndForeground(
      originalPath: active.originalPath,
      maskPath: active.maskPath,
      foregroundPath: active.foregroundPath,
      alphaBytes: alphaBytes,
      width: w,
      height: h,
    );
    if (mounted) {
      setState(() => _imageRevision++);
      _showToast('Mask refinement applied');
    }
  }

  Future<void> _applyCrop() async {
    final active = _activeProject;
    if (active == null) return;
    try {
      final size = await _winBridge.cropProject(
        originalPath: active.originalPath,
        foregroundPath: active.foregroundPath,
        maskPath: active.maskPath,
        left: _cropRect.left,
        top: _cropRect.top,
        width: _cropRect.width,
        height: _cropRect.height,
      );
      if (size.width > 0 && size.height > 0) {
        final updated = EditProject(
          id: active.id,
          originalPath: active.originalPath,
          foregroundPath: active.foregroundPath,
          maskPath: active.maskPath,
          width: size.width,
          height: size.height,
          createdAt: active.createdAt,
          inferenceMs: active.inferenceMs,
          background: active.background,
        );
        await widget.controller.saveProject(updated);
        if (mounted) {
          setState(() {
            _activeProject = updated;
            _toolMode = StudioToolMode.compare;
            _cropRect = const Rect.fromLTWH(0.08, 0.08, 0.84, 0.84);
            _imageRevision++;
          });
          _showToast('Cropped to ${size.width}×${size.height}');
        }
      }
    } catch (e) {
      _showToast('Crop failed: $e', isError: true);
    }
  }

  void _zoomBy(double factor) {
    final cur = _transformController.value.getMaxScaleOnAxis();
    final next = (cur * factor).clamp(0.25, 6.0);
    _transformController.value = Matrix4.identity()..scaleByDouble(next, next, 1, 1);
  }

  void _resetZoom() {
    _transformController.value = Matrix4.identity();
  }

  void _showSettingsDialog() {
    showDialog<void>(
      context: context,
      builder: (ctx) => _WindowsSettingsDialog(
        controller: widget.controller,
        onToast: _showToast,
      ),
    );
  }

  void _showToast(String msg, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: isError ? WindowsTheme.error : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final modelMgr = widget.controller.modelManager;
    final projects = widget.controller.recentProjects;
    final active = _activeProject;

    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.keyO, control: true):
            _importImages,
        const SingleActivator(LogicalKeyboardKey.keyV, control: true):
            _pasteFromClipboard,
        const SingleActivator(LogicalKeyboardKey.keyC, control: true):
            _copyCutoutToClipboard,
        const SingleActivator(LogicalKeyboardKey.keyS, control: true):
            _exportProject,
        const SingleActivator(LogicalKeyboardKey.keyE, control: true):
            _exportProject,
        const SingleActivator(LogicalKeyboardKey.keyZ, control: true): () {
          if (_toolMode == StudioToolMode.maskRefine) {
            _canvasKey.currentState?.undoMaskStroke();
          } else {
            _undo();
          }
        },
        const SingleActivator(LogicalKeyboardKey.keyY, control: true): () {
          if (_toolMode == StudioToolMode.maskRefine) {
            _canvasKey.currentState?.redoMaskStroke();
          } else {
            _redo();
          }
        },
        const SingleActivator(LogicalKeyboardKey.keyZ,
            control: true, shift: true): () {
          if (_toolMode == StudioToolMode.maskRefine) {
            _canvasKey.currentState?.redoMaskStroke();
          } else {
            _redo();
          }
        },
        const SingleActivator(LogicalKeyboardKey.bracketLeft): () {
          if (_toolMode == StudioToolMode.maskRefine) {
            setState(() => _brushSize = (_brushSize - 6).clamp(8, 140));
          }
        },
        const SingleActivator(LogicalKeyboardKey.bracketRight): () {
          if (_toolMode == StudioToolMode.maskRefine) {
            setState(() => _brushSize = (_brushSize + 6).clamp(8, 140));
          }
        },
        const SingleActivator(LogicalKeyboardKey.digit0, control: true):
            _resetZoom,
        const SingleActivator(LogicalKeyboardKey.equal, control: true): () =>
            _zoomBy(1.2),
        const SingleActivator(LogicalKeyboardKey.minus, control: true): () =>
            _zoomBy(0.83),
        const SingleActivator(LogicalKeyboardKey.escape): () {
          if (_isProcessing) {
            widget.controller.bridge.cancelInference();
          } else if (_toolMode != StudioToolMode.select) {
            setState(() => _toolMode = StudioToolMode.select);
          }
        },
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          backgroundColor: WindowsTheme.bgDeep,
          body: WindowsLiquidBackdrop(
            child: Stack(
              children: [
                Column(
                  children: [
                    // 1. Native-integrated Liquid Glass TitleBar
                    WindowsTitleBar(
                      winBridge: _winBridge,
                      centerStatus: active != null
                          ? '${active.width}×${active.height} px • ${(active.inferenceMs / 1000).toStringAsFixed(1)}s BEN3'
                          : (modelMgr.isInstalled
                              ? 'BEN3 Offline Engine Ready'
                              : 'Setup Required'),
                      centerActions: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (_importQueue.isNotEmpty)
                            Container(
                              margin: const EdgeInsets.only(right: 8),
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(999),
                                color:
                                    WindowsTheme.accent.withValues(alpha: 0.2),
                              ),
                              child: Text(
                                '${_importQueue.length} queued',
                                style: const TextStyle(
                                  color: WindowsTheme.accentBright,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          WindowsGlassIconButton(
                            icon: Icons.content_paste_rounded,
                            tooltip: 'Paste Image (Ctrl+V)',
                            onPressed: _pasteFromClipboard,
                            size: 30,
                          ),
                          const SizedBox(width: 6),
                          WindowsGlassIconButton(
                            icon: Icons.settings_outlined,
                            tooltip: 'Engine & Studio Settings',
                            onPressed: _showSettingsDialog,
                            size: 30,
                          ),
                        ],
                      ),
                    ),

                    // 2. Main 3-Zone Studio Workspace
                    Expanded(
                      child: Row(
                        children: [
                          // Left Multi-Image Filmstrip & Import Rail
                          _LeftQueueRail(
                            projects: projects,
                            activeProject: active,
                            modelReady: modelMgr.isInstalled,
                            onImport: _importImages,
                            onSelect: _selectProject,
                            onDelete: (p) async {
                              await widget.controller.deleteProject(p.id);
                              if (_activeProject?.id == p.id) {
                                final remaining =
                                    widget.controller.recentProjects;
                                if (remaining.isNotEmpty) {
                                  _selectProject(remaining.first);
                                } else {
                                  setState(() => _activeProject = null);
                                }
                              }
                            },
                          ),

                          // Center Pro Canvas + Bottom Floating Dock
                          Expanded(
                            child: !modelMgr.isInstalled
                                ? Center(
                                    child: ConstrainedBox(
                                      constraints:
                                          const BoxConstraints(maxWidth: 560),
                                      child: Padding(
                                        padding: const EdgeInsets.all(24),
                                        child: WindowsDownloadExperience(
                                          modelManager: modelMgr,
                                        ),
                                      ),
                                    ),
                                  )
                                : active == null
                                    ? _EmptyStudioCanvas(
                                        onImport: _importImages,
                                        onPaste: _pasteFromClipboard,
                                      )
                                    : Stack(
                                        children: [
                                          Positioned.fill(
                                            child: WindowsCanvas(
                                              key: _canvasKey,
                                              project: active,
                                              toolMode: _toolMode,
                                              transformController:
                                                  _transformController,
                                              brushRestore: _brushRestore,
                                              brushSize: _brushSize,
                                              brushSoftness: _brushSoftness,
                                              maskViewMode: _maskViewMode,
                                              subjectFx: _subjectFx,
                                              cropAspectRatio: _cropAspectRatio,
                                              normalizedCropRect: _cropRect,
                                              onCropRectChanged: (r) =>
                                                  setState(() => _cropRect = r),
                                              onCommitMask: _commitMask,
                                              onMaskHistoryChanged: () =>
                                                  setState(() {}),
                                              imageRevision: _imageRevision,
                                            ),
                                          ),
                                          Positioned(
                                            left: 0,
                                            right: 0,
                                            bottom: 18,
                                            child: Center(
                                              child: _FloatingCanvasDock(
                                                toolMode: _toolMode,
                                                canUndo: _undoStack.length > 1,
                                                canRedo: _redoStack.isNotEmpty,
                                                onSelectTool: (mode) =>
                                                    setState(() =>
                                                        _toolMode = mode),
                                                onUndo: _undo,
                                                onRedo: _redo,
                                                onZoomOut: () => _zoomBy(0.83),
                                                onZoomReset: _resetZoom,
                                                onZoomIn: () => _zoomBy(1.2),
                                                onCopy: _copyCutoutToClipboard,
                                                onExport: _exportProject,
                                                isExporting: _isExporting,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                          ),

                          // Right Inspector Panel
                          if (modelMgr.isInstalled && active != null)
                            _RightInspectorPanel(
                              project: active,
                              toolMode: _toolMode,
                              brushRestore: _brushRestore,
                              brushSize: _brushSize,
                              brushSoftness: _brushSoftness,
                              maskViewMode: _maskViewMode,
                              canUndoMask:
                                  _canvasKey.currentState?.canUndoMask ?? false,
                              canRedoMask:
                                  _canvasKey.currentState?.canRedoMask ?? false,
                              subjectFx: _subjectFx,
                              cropAspectRatio: _cropAspectRatio,
                              exportFormat: _exportFormat,
                              exportQuality: _exportQuality,
                              isExporting: _isExporting,
                              onBackgroundChanged: _applyBackground,
                              onSubjectFxChanged: (fx) =>
                                  setState(() => _subjectFx = fx),
                              onPickBgImage: () async {
                                final picked = await _winBridge.pickImageFiles(
                                  allowMultiple: false,
                                );
                                if (picked.isNotEmpty) {
                                  _applyBackground(
                                    active.background.copyWith(
                                      type: BackgroundType.image,
                                      bgImagePath: picked.first,
                                    ),
                                  );
                                }
                              },
                              onBrushRestoreChanged: (v) =>
                                  setState(() => _brushRestore = v),
                              onBrushSizeChanged: (v) =>
                                  setState(() => _brushSize = v),
                              onBrushSoftnessChanged: (v) =>
                                  setState(() => _brushSoftness = v),
                              onMaskViewModeChanged: (m) =>
                                  setState(() => _maskViewMode = m),
                              onUndoMask: () =>
                                  _canvasKey.currentState?.undoMaskStroke(),
                              onRedoMask: () =>
                                  _canvasKey.currentState?.redoMaskStroke(),
                              onResetMask: () =>
                                  _canvasKey.currentState?.resetMaskToInitial(),
                              onFeatherMask: () =>
                                  _canvasKey.currentState?.featherMaskEdges(2),
                              onCommitMask: () async {
                                await _canvasKey.currentState
                                    ?.commitPendingMask();
                                if (mounted) {
                                  setState(
                                      () => _toolMode = StudioToolMode.compare);
                                }
                              },
                              onCancelMask: () => setState(
                                  () => _toolMode = StudioToolMode.compare),
                              onCropAspectChanged: (ratio) {
                                setState(() {
                                  _cropAspectRatio = ratio;
                                  if (ratio != null) {
                                    final canvasAspect =
                                        active.width / active.height;
                                    var nw = 0.8;
                                    var nh = nw * canvasAspect / ratio;
                                    if (nh > 0.85) {
                                      nh = 0.85;
                                      nw = nh * ratio / canvasAspect;
                                    }
                                    _cropRect = Rect.fromLTWH(
                                      (1 - nw) / 2,
                                      (1 - nh) / 2,
                                      nw,
                                      nh,
                                    );
                                  }
                                });
                              },
                              onApplyCrop: _applyCrop,
                              onCancelCrop: () => setState(
                                  () => _toolMode = StudioToolMode.compare),
                              onExportFormatChanged: (f) =>
                                  setState(() => _exportFormat = f),
                              onExportQualityChanged: (q) =>
                                  setState(() => _exportQuality = q),
                              onExport: _exportProject,
                            ),
                        ],
                      ),
                    ),
                  ],
                ),

                // 3. Cinematic AI Processing Overlay
                if (_isProcessing && _processingPath != null)
                  Positioned.fill(
                    child: WindowsProcessingOverlay(
                      imagePath: _processingPath!,
                      currentStage: _currentStage,
                      elapsedSeconds: _elapsedSeconds,
                      onCancel: () =>
                          widget.controller.bridge.cancelInference(),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _LeftQueueRail extends StatelessWidget {
  final List<EditProject> projects;
  final EditProject? activeProject;
  final bool modelReady;
  final VoidCallback onImport;
  final ValueChanged<EditProject> onSelect;
  final ValueChanged<EditProject> onDelete;

  const _LeftQueueRail({
    required this.projects,
    required this.activeProject,
    required this.modelReady,
    required this.onImport,
    required this.onSelect,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 224,
      decoration: const BoxDecoration(
        color: Color(0xAA0C1019),
        border: Border(
          right: BorderSide(color: WindowsTheme.glassRimSubtle, width: 1),
        ),
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(14),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: modelReady ? onImport : null,
                icon: const Icon(Icons.add_photo_alternate_rounded, size: 17),
                label: const Text('Import Images'),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Row(
              children: [
                Text(
                  'PROJECTS (${projects.length})',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        letterSpacing: 0.8,
                        fontWeight: FontWeight.w700,
                      ),
                ),
                const Spacer(),
                const Text(
                  'Drop files',
                  style: TextStyle(color: WindowsTheme.inkMuted, fontSize: 10.5),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: projects.isEmpty
                ? const Center(
                    child: Padding(
                      padding: EdgeInsets.all(20),
                      child: Text(
                        'Imported cutouts appear here for quick switching.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: WindowsTheme.inkMuted,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(12, 4, 12, 16),
                    itemCount: projects.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, i) {
                      final p = projects[i];
                      final selected = activeProject?.id == p.id;
                      return InkWell(
                        onTap: () => onSelect(p),
                        borderRadius: BorderRadius.circular(14),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 160),
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(14),
                            color: selected
                                ? WindowsTheme.accent.withValues(alpha: 0.16)
                                : Colors.white.withValues(alpha: 0.03),
                            border: Border.all(
                              color: selected
                                  ? WindowsTheme.accent.withValues(alpha: 0.65)
                                  : WindowsTheme.glassRimSubtle,
                            ),
                          ),
                          child: Row(
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(9),
                                child: SizedBox(
                                  width: 44,
                                  height: 44,
                                  child: File(p.foregroundPath).existsSync()
                                      ? Image.file(
                                          File(p.foregroundPath),
                                          fit: BoxFit.cover,
                                        )
                                      : const Icon(Icons.image_outlined),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '${p.width}×${p.height}',
                                      style: const TextStyle(
                                        color: WindowsTheme.inkPrimary,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      '${(p.inferenceMs / 1000).toStringAsFixed(1)}s • ${p.background.type.name}',
                                      style: const TextStyle(
                                        color: WindowsTheme.inkMuted,
                                        fontSize: 11,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                icon: const Icon(Icons.close_rounded, size: 15),
                                color: WindowsTheme.inkMuted,
                                visualDensity: VisualDensity.compact,
                                tooltip: 'Remove project',
                                onPressed: () => onDelete(p),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _EmptyStudioCanvas extends StatelessWidget {
  final VoidCallback onImport;
  final VoidCallback onPaste;

  const _EmptyStudioCanvas({
    required this.onImport,
    required this.onPaste,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: WindowsLiquidGlassSurface(
          borderRadius: 28,
          blurSigma: 24,
          elevated: true,
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: WindowsTheme.accent.withValues(alpha: 0.16),
                  border: Border.all(
                    color: WindowsTheme.accent.withValues(alpha: 0.45),
                  ),
                ),
                child: const Icon(
                  Icons.auto_fix_high_rounded,
                  size: 30,
                  color: WindowsTheme.accentBright,
                ),
              ),
              const SizedBox(height: 18),
              Text(
                'Drop Images Anywhere',
                style: Theme.of(context).textTheme.headlineMedium,
              ),
              const SizedBox(height: 8),
              Text(
                'Remove backgrounds locally with the BEN3 neural engine. Supports PNG, JPG, WebP, and BMP with transparent PNG export.',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 22),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  FilledButton.icon(
                    onPressed: onImport,
                    icon: const Icon(Icons.folder_open_rounded, size: 17),
                    label: const Text('Browse Files (Ctrl+O)'),
                  ),
                  const SizedBox(width: 10),
                  OutlinedButton.icon(
                    onPressed: onPaste,
                    icon: const Icon(Icons.content_paste_rounded, size: 16),
                    label: const Text('Paste (Ctrl+V)'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FloatingCanvasDock extends StatelessWidget {
  final StudioToolMode toolMode;
  final bool canUndo;
  final bool canRedo;
  final ValueChanged<StudioToolMode> onSelectTool;
  final VoidCallback onUndo;
  final VoidCallback onRedo;
  final VoidCallback onZoomOut;
  final VoidCallback onZoomReset;
  final VoidCallback onZoomIn;
  final VoidCallback onCopy;
  final VoidCallback onExport;
  final bool isExporting;

  const _FloatingCanvasDock({
    required this.toolMode,
    required this.canUndo,
    required this.canRedo,
    required this.onSelectTool,
    required this.onUndo,
    required this.onRedo,
    required this.onZoomOut,
    required this.onZoomReset,
    required this.onZoomIn,
    required this.onCopy,
    required this.onExport,
    required this.isExporting,
  });

  @override
  Widget build(BuildContext context) {
    return WindowsLiquidGlassSurface(
      borderRadius: 18,
      blurSigma: 24,
      elevated: true,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          WindowsGlassIconButton(
            icon: Icons.pan_tool_alt_rounded,
            tooltip: 'Pan & Preview',
            active: toolMode == StudioToolMode.select,
            onPressed: () => onSelectTool(StudioToolMode.select),
          ),
          const SizedBox(width: 6),
          WindowsGlassIconButton(
            icon: Icons.compare_rounded,
            tooltip: 'Before / After Split',
            active: toolMode == StudioToolMode.compare,
            onPressed: () => onSelectTool(StudioToolMode.compare),
          ),
          const SizedBox(width: 6),
          WindowsGlassIconButton(
            icon: Icons.brush_rounded,
            tooltip: 'Refine Mask Brush',
            active: toolMode == StudioToolMode.maskRefine,
            onPressed: () => onSelectTool(StudioToolMode.maskRefine),
          ),
          const SizedBox(width: 6),
          WindowsGlassIconButton(
            icon: Icons.crop_rounded,
            tooltip: 'Crop Canvas',
            active: toolMode == StudioToolMode.crop,
            onPressed: () => onSelectTool(StudioToolMode.crop),
          ),
          const SizedBox(width: 10),
          Container(width: 1, height: 22, color: WindowsTheme.glassRimSubtle),
          const SizedBox(width: 10),
          WindowsGlassIconButton(
            icon: Icons.undo_rounded,
            tooltip: 'Undo (Ctrl+Z)',
            onPressed: canUndo ? onUndo : null,
          ),
          const SizedBox(width: 6),
          WindowsGlassIconButton(
            icon: Icons.redo_rounded,
            tooltip: 'Redo (Ctrl+Y)',
            onPressed: canRedo ? onRedo : null,
          ),
          const SizedBox(width: 10),
          Container(width: 1, height: 22, color: WindowsTheme.glassRimSubtle),
          const SizedBox(width: 10),
          WindowsGlassIconButton(
            icon: Icons.zoom_out_rounded,
            tooltip: 'Zoom Out (Ctrl+-)',
            onPressed: onZoomOut,
          ),
          const SizedBox(width: 4),
          WindowsGlassIconButton(
            icon: Icons.fit_screen_rounded,
            tooltip: 'Fit to Canvas (Ctrl+0)',
            onPressed: onZoomReset,
          ),
          const SizedBox(width: 4),
          WindowsGlassIconButton(
            icon: Icons.zoom_in_rounded,
            tooltip: 'Zoom In (Ctrl++)',
            onPressed: onZoomIn,
          ),
          const SizedBox(width: 10),
          Container(width: 1, height: 22, color: WindowsTheme.glassRimSubtle),
          const SizedBox(width: 10),
          WindowsGlassIconButton(
            icon: Icons.copy_rounded,
            tooltip: 'Copy Transparent PNG (Ctrl+C)',
            onPressed: onCopy,
          ),
          const SizedBox(width: 8),
          FilledButton.icon(
            onPressed: isExporting ? null : onExport,
            icon: isExporting
                ? const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.save_alt_rounded, size: 16),
            label: const Text('Export'),
          ),
        ],
      ),
    );
  }
}

class _RightInspectorPanel extends StatelessWidget {
  final EditProject project;
  final StudioToolMode toolMode;
  final bool brushRestore;
  final double brushSize;
  final double brushSoftness;
  final MaskViewMode maskViewMode;
  final bool canUndoMask;
  final bool canRedoMask;
  final WindowsSubjectFx subjectFx;
  final double? cropAspectRatio;
  final String exportFormat;
  final int exportQuality;
  final bool isExporting;
  final ValueChanged<BackgroundConfig> onBackgroundChanged;
  final ValueChanged<WindowsSubjectFx> onSubjectFxChanged;
  final VoidCallback onPickBgImage;
  final ValueChanged<bool> onBrushRestoreChanged;
  final ValueChanged<double> onBrushSizeChanged;
  final ValueChanged<double> onBrushSoftnessChanged;
  final ValueChanged<MaskViewMode> onMaskViewModeChanged;
  final VoidCallback onUndoMask;
  final VoidCallback onRedoMask;
  final VoidCallback onResetMask;
  final VoidCallback onFeatherMask;
  final VoidCallback onCommitMask;
  final VoidCallback onCancelMask;
  final ValueChanged<double?> onCropAspectChanged;
  final VoidCallback onApplyCrop;
  final VoidCallback onCancelCrop;
  final ValueChanged<String> onExportFormatChanged;
  final ValueChanged<int> onExportQualityChanged;
  final VoidCallback onExport;

  const _RightInspectorPanel({
    required this.project,
    required this.toolMode,
    required this.brushRestore,
    required this.brushSize,
    required this.brushSoftness,
    required this.maskViewMode,
    required this.canUndoMask,
    required this.canRedoMask,
    required this.subjectFx,
    required this.cropAspectRatio,
    required this.exportFormat,
    required this.exportQuality,
    required this.isExporting,
    required this.onBackgroundChanged,
    required this.onSubjectFxChanged,
    required this.onPickBgImage,
    required this.onBrushRestoreChanged,
    required this.onBrushSizeChanged,
    required this.onBrushSoftnessChanged,
    required this.onMaskViewModeChanged,
    required this.onUndoMask,
    required this.onRedoMask,
    required this.onResetMask,
    required this.onFeatherMask,
    required this.onCommitMask,
    required this.onCancelMask,
    required this.onCropAspectChanged,
    required this.onApplyCrop,
    required this.onCancelCrop,
    required this.onExportFormatChanged,
    required this.onExportQualityChanged,
    required this.onExport,
  });

  static const _outlineColors = [
    0xFFFFFFFF,
    0xFF0A0D14,
    0xFF0A84FF,
    0xFFF59E0B,
    0xFFF43F5E,
  ];

  @override
  Widget build(BuildContext context) {
    final bg = project.background;
    return Container(
      width: 332,
      decoration: const BoxDecoration(
        color: Color(0xAA0C1019),
        border: Border(
          left: BorderSide(color: WindowsTheme.glassRimSubtle, width: 1),
        ),
      ),
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (toolMode == StudioToolMode.maskRefine) ...[
            Row(
              children: [
                Text('MASK & EDGE STUDIO',
                    style: Theme.of(context).textTheme.labelMedium),
                const Spacer(),
                WindowsGlassIconButton(
                  icon: Icons.undo_rounded,
                  tooltip: 'Undo Stroke (Ctrl+Z)',
                  onPressed: canUndoMask ? onUndoMask : null,
                  size: 28,
                ),
                const SizedBox(width: 4),
                WindowsGlassIconButton(
                  icon: Icons.redo_rounded,
                  tooltip: 'Redo Stroke (Ctrl+Y)',
                  onPressed: canRedoMask ? onRedoMask : null,
                  size: 28,
                ),
              ],
            ),
            const SizedBox(height: 10),
            WindowsLiquidGlassSurface(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: _SegmentChip(
                          label: 'Erase',
                          selected: !brushRestore,
                          onTap: () => onBrushRestoreChanged(false),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _SegmentChip(
                          label: 'Restore',
                          selected: brushRestore,
                          onTap: () => onBrushRestoreChanged(true),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text('Preview Mode',
                      style: Theme.of(context).textTheme.bodySmall),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(
                        child: _SegmentChip(
                          label: 'Ruby',
                          selected: maskViewMode == MaskViewMode.rubyOverlay,
                          onTap: () =>
                              onMaskViewModeChanged(MaskViewMode.rubyOverlay),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: _SegmentChip(
                          label: 'Cutout',
                          selected: maskViewMode == MaskViewMode.cutout,
                          onTap: () =>
                              onMaskViewModeChanged(MaskViewMode.cutout),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: _SegmentChip(
                          label: 'Matte',
                          selected: maskViewMode == MaskViewMode.alphaMatte,
                          onTap: () =>
                              onMaskViewModeChanged(MaskViewMode.alphaMatte),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text('Brush Size ([ / ]): ${brushSize.round()} px',
                      style: Theme.of(context).textTheme.bodySmall),
                  Slider(
                    value: brushSize.clamp(8, 140),
                    min: 8,
                    max: 140,
                    onChanged: onBrushSizeChanged,
                  ),
                  Text('Softness: ${(brushSoftness * 100).round()}%',
                      style: Theme.of(context).textTheme.bodySmall),
                  Slider(
                    value: brushSoftness,
                    min: 0,
                    max: 0.9,
                    onChanged: onBrushSoftnessChanged,
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: onFeatherMask,
                          icon: const Icon(Icons.blur_on_rounded, size: 15),
                          label: const Text('Feather'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: onResetMask,
                          icon: const Icon(Icons.restart_alt_rounded, size: 15),
                          label: const Text('Reset'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: onCancelMask,
                          child: const Text('Cancel'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: FilledButton(
                          onPressed: onCommitMask,
                          child: const Text('Apply Mask'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
          ] else if (toolMode == StudioToolMode.crop) ...[
            Text('CROP & FRAMING',
                style: Theme.of(context).textTheme.labelMedium),
            const SizedBox(height: 10),
            WindowsLiquidGlassSurface(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _AspectChip(
                        label: 'Free',
                        selected: cropAspectRatio == null,
                        onTap: () => onCropAspectChanged(null),
                      ),
                      _AspectChip(
                        label: '1:1',
                        selected: cropAspectRatio == 1.0,
                        onTap: () => onCropAspectChanged(1.0),
                      ),
                      _AspectChip(
                        label: '4:5',
                        selected: cropAspectRatio == 0.8,
                        onTap: () => onCropAspectChanged(0.8),
                      ),
                      _AspectChip(
                        label: '16:9',
                        selected: cropAspectRatio == 16 / 9,
                        onTap: () => onCropAspectChanged(16 / 9),
                      ),
                      _AspectChip(
                        label: '9:16',
                        selected: cropAspectRatio == 9 / 16,
                        onTap: () => onCropAspectChanged(9 / 16),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: onCancelCrop,
                          child: const Text('Cancel'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: FilledButton(
                          onPressed: onApplyCrop,
                          child: const Text('Apply Crop'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
          ],

          // Background Replacement Section
          Text('BACKGROUND', style: Theme.of(context).textTheme.labelMedium),
          const SizedBox(height: 10),
          WindowsLiquidGlassSurface(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    _SegmentChip(
                      label: 'None',
                      selected: bg.type == BackgroundType.transparent,
                      onTap: () => onBackgroundChanged(
                        bg.copyWith(type: BackgroundType.transparent),
                      ),
                    ),
                    _SegmentChip(
                      label: 'Solid',
                      selected: bg.type == BackgroundType.solid,
                      onTap: () => onBackgroundChanged(
                        bg.copyWith(type: BackgroundType.solid),
                      ),
                    ),
                    _SegmentChip(
                      label: 'Gradient',
                      selected: bg.type == BackgroundType.gradient,
                      onTap: () => onBackgroundChanged(
                        bg.copyWith(type: BackgroundType.gradient),
                      ),
                    ),
                    _SegmentChip(
                      label: 'Image',
                      selected: bg.type == BackgroundType.image,
                      onTap: () {
                        if (bg.bgImagePath == null) {
                          onPickBgImage();
                        } else {
                          onBackgroundChanged(
                            bg.copyWith(type: BackgroundType.image),
                          );
                        }
                      },
                    ),
                  ],
                ),
                if (bg.type == BackgroundType.solid) ...[
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: _WindowsStudioShellState._solidSwatches.map((c) {
                      final active = bg.solidColor == c;
                      return GestureDetector(
                        onTap: () =>
                            onBackgroundChanged(bg.copyWith(solidColor: c)),
                        child: Container(
                          width: 30,
                          height: 30,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: Color(c),
                            border: Border.all(
                              color: active
                                  ? WindowsTheme.accentBright
                                  : WindowsTheme.glassRimTop,
                              width: active ? 2.5 : 1,
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ] else if (bg.type == BackgroundType.gradient) ...[
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children:
                        _WindowsStudioShellState._gradientPresets.map((pair) {
                      final active = bg.gradientColors.length >= 2 &&
                          bg.gradientColors[0] == pair[0] &&
                          bg.gradientColors[1] == pair[1];
                      return GestureDetector(
                        onTap: () => onBackgroundChanged(
                          bg.copyWith(gradientColors: pair),
                        ),
                        child: Container(
                          width: 44,
                          height: 30,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(8),
                            gradient: LinearGradient(
                              colors: pair.map(Color.new).toList(),
                            ),
                            border: Border.all(
                              color: active
                                  ? WindowsTheme.accentBright
                                  : WindowsTheme.glassRimTop,
                              width: active ? 2 : 1,
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 10),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: const Text('Radial Gradient',
                        style: TextStyle(fontSize: 12.5)),
                    value: bg.gradientRadial,
                    onChanged: (v) =>
                        onBackgroundChanged(bg.copyWith(gradientRadial: v)),
                  ),
                ] else if (bg.type == BackgroundType.image) ...[
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: onPickBgImage,
                      icon: const Icon(Icons.image_search_rounded, size: 16),
                      label: const Text('Choose Background Image'),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: _SegmentChip(
                          label: 'Fill',
                          selected: bg.fitMode == BackgroundFitMode.fill,
                          onTap: () => onBackgroundChanged(
                            bg.copyWith(fitMode: BackgroundFitMode.fill),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _SegmentChip(
                          label: 'Fit',
                          selected: bg.fitMode == BackgroundFitMode.fit,
                          onTap: () => onBackgroundChanged(
                            bg.copyWith(fitMode: BackgroundFitMode.fit),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text('Scale: ${bg.scale.toStringAsFixed(2)}×',
                      style: Theme.of(context).textTheme.bodySmall),
                  Slider(
                    value: bg.scale.clamp(0.5, 3.0),
                    min: 0.5,
                    max: 3.0,
                    onChanged: (v) =>
                        onBackgroundChanged(bg.copyWith(scale: v)),
                  ),
                  Text('Backdrop Blur: ${bg.blurRadius.round()} px',
                      style: Theme.of(context).textTheme.bodySmall),
                  Slider(
                    value: bg.blurRadius.clamp(0.0, 24.0),
                    min: 0,
                    max: 24,
                    onChanged: (v) =>
                        onBackgroundChanged(bg.copyWith(blurRadius: v)),
                  ),
                ],
              ],
            ),
          ),

          const SizedBox(height: 18),
          Row(
            children: [
              Text('SUBJECT FX', style: Theme.of(context).textTheme.labelMedium),
              const Spacer(),
              if (!subjectFx.isDefault)
                TextButton(
                  onPressed: () =>
                      onSubjectFxChanged(const WindowsSubjectFx()),
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  child: const Text('Reset', style: TextStyle(fontSize: 11.5)),
                ),
            ],
          ),
          const SizedBox(height: 8),
          WindowsLiquidGlassSurface(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: _SegmentChip(
                        label: subjectFx.flipHorizontal ? 'Flipped' : 'Flip H',
                        selected: subjectFx.flipHorizontal,
                        onTap: () => onSubjectFxChanged(
                          subjectFx.copyWith(
                            flipHorizontal: !subjectFx.flipHorizontal,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _SegmentChip(
                        label: 'Shadow',
                        selected: subjectFx.shadowEnabled,
                        onTap: () => onSubjectFxChanged(
                          subjectFx.copyWith(
                            shadowEnabled: !subjectFx.shadowEnabled,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  'Subject Scale: ${(subjectFx.subjectScale * 100).round()}%',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                Slider(
                  value: subjectFx.subjectScale.clamp(0.5, 1.35),
                  min: 0.5,
                  max: 1.35,
                  onChanged: (v) =>
                      onSubjectFxChanged(subjectFx.copyWith(subjectScale: v)),
                ),
                Text(
                  'Brightness: ${(subjectFx.brightness * 100).round()}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                Slider(
                  value: subjectFx.brightness.clamp(-0.5, 0.5),
                  min: -0.5,
                  max: 0.5,
                  onChanged: (v) =>
                      onSubjectFxChanged(subjectFx.copyWith(brightness: v)),
                ),
                Text(
                  'Contrast: ${subjectFx.contrast.toStringAsFixed(2)}×',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                Slider(
                  value: subjectFx.contrast.clamp(0.5, 1.8),
                  min: 0.5,
                  max: 1.8,
                  onChanged: (v) =>
                      onSubjectFxChanged(subjectFx.copyWith(contrast: v)),
                ),
                Text(
                  'Saturation: ${subjectFx.saturation.toStringAsFixed(2)}×',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                Slider(
                  value: subjectFx.saturation.clamp(0.0, 2.0),
                  min: 0.0,
                  max: 2.0,
                  onChanged: (v) =>
                      onSubjectFxChanged(subjectFx.copyWith(saturation: v)),
                ),
                Text(
                  'Sticker Outline: ${subjectFx.outlineWidth.round()} px',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                Slider(
                  value: subjectFx.outlineWidth.clamp(0.0, 24.0),
                  min: 0,
                  max: 24,
                  onChanged: (v) =>
                      onSubjectFxChanged(subjectFx.copyWith(outlineWidth: v)),
                ),
                if (subjectFx.outlineWidth >= 1.0) ...[
                  Wrap(
                    spacing: 8,
                    children: _outlineColors.map((c) {
                      final active = subjectFx.outlineColor == c;
                      return GestureDetector(
                        onTap: () => onSubjectFxChanged(
                          subjectFx.copyWith(outlineColor: c),
                        ),
                        child: Container(
                          width: 24,
                          height: 24,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: Color(c),
                            border: Border.all(
                              color: active
                                  ? WindowsTheme.accentBright
                                  : WindowsTheme.glassRimTop,
                              width: active ? 2.2 : 1,
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 8),
                ],
                if (subjectFx.shadowEnabled) ...[
                  Text(
                    'Shadow Blur: ${subjectFx.shadowBlur.round()} px',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  Slider(
                    value: subjectFx.shadowBlur.clamp(0.0, 35.0),
                    min: 0,
                    max: 35,
                    onChanged: (v) =>
                        onSubjectFxChanged(subjectFx.copyWith(shadowBlur: v)),
                  ),
                  Text(
                    'Shadow Opacity: ${(subjectFx.shadowOpacity * 100).round()}%',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  Slider(
                    value: subjectFx.shadowOpacity.clamp(0.0, 1.0),
                    min: 0,
                    max: 1,
                    onChanged: (v) => onSubjectFxChanged(
                      subjectFx.copyWith(shadowOpacity: v),
                    ),
                  ),
                ],
              ],
            ),
          ),

          const SizedBox(height: 18),
          Text('EXPORT', style: Theme.of(context).textTheme.labelMedium),
          const SizedBox(height: 10),
          WindowsLiquidGlassSurface(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: _SegmentChip(
                        label: 'PNG (Alpha)',
                        selected: exportFormat == 'png',
                        onTap: () => onExportFormatChanged('png'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _SegmentChip(
                        label: 'JPG',
                        selected: exportFormat == 'jpg',
                        onTap: () => onExportFormatChanged('jpg'),
                      ),
                    ),
                  ],
                ),
                if (exportFormat == 'jpg') ...[
                  const SizedBox(height: 12),
                  Text('JPEG Quality: $exportQuality%',
                      style: Theme.of(context).textTheme.bodySmall),
                  Slider(
                    value: exportQuality.toDouble(),
                    min: 50,
                    max: 100,
                    divisions: 50,
                    onChanged: (v) => onExportQualityChanged(v.round()),
                  ),
                ],
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: isExporting ? null : onExport,
                    icon: const Icon(Icons.save_alt_rounded, size: 17),
                    label: Text(
                      isExporting ? 'Exporting...' : 'Save As (Ctrl+S)',
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SegmentChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _SegmentChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          color: selected
              ? WindowsTheme.accent.withValues(alpha: 0.24)
              : Colors.white.withValues(alpha: 0.04),
          border: Border.all(
            color: selected
                ? WindowsTheme.accent.withValues(alpha: 0.7)
                : WindowsTheme.glassRimSubtle,
          ),
        ),
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: selected ? WindowsTheme.inkPrimary : WindowsTheme.inkSecondary,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

class _AspectChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _AspectChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return _SegmentChip(label: label, selected: selected, onTap: onTap);
  }
}

class _WindowsSettingsDialog extends StatefulWidget {
  final AppController controller;
  final void Function(String msg, {bool isError}) onToast;

  const _WindowsSettingsDialog({
    required this.controller,
    required this.onToast,
  });

  @override
  State<_WindowsSettingsDialog> createState() => _WindowsSettingsDialogState();
}

class _WindowsSettingsDialogState extends State<_WindowsSettingsDialog> {
  @override
  Widget build(BuildContext context) {
    final s = widget.controller.settings;
    final maxThreads = widget.controller.deviceCpuCount.clamp(1, 8);
    final m = widget.controller.modelManager;

    return AlertDialog(
      title: const Text('CUTORA Studio Settings'),
      content: SizedBox(
        width: 440,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'BEN3 CPU Inference Threads: ${s.cpuThreads}',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            Slider(
              value: s.cpuThreads.clamp(1, maxThreads).toDouble(),
              min: 1,
              max: maxThreads.toDouble(),
              divisions: maxThreads > 1 ? maxThreads - 1 : 1,
              onChanged: (v) {
                widget.controller.updateSettings(
                  s.copyWith(cpuThreads: v.round()),
                );
                setState(() {});
              },
            ),
            const SizedBox(height: 10),
            const Divider(),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        AppConstants.modelName,
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                      Text(
                        m.isInstalled
                            ? 'Installed locally (411.7 MB)'
                            : 'Not installed',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                if (m.isInstalled)
                  OutlinedButton(
                    onPressed: () async {
                      await m.removeModel();
                      if (context.mounted) Navigator.pop(context);
                    },
                    child: const Text('Remove Model'),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                OutlinedButton(
                  onPressed: () async {
                    final freed =
                        await widget.controller.bridge.clearTempFiles();
                    widget.onToast(
                      'Cleared ${(freed / (1024 * 1024)).toStringAsFixed(1)} MB temp cache',
                    );
                  },
                  child: const Text('Clear Temp Cache'),
                ),
                const SizedBox(width: 10),
                OutlinedButton(
                  onPressed: () async {
                    await widget.controller.clearHistory();
                    if (context.mounted) setState(() {});
                  },
                  child: const Text('Clear Project History'),
                ),
              ],
            ),
          ],
        ),
      ),
      actions: [
        FilledButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Done'),
        ),
      ],
    );
  }
}
