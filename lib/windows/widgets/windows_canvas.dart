import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../data/models/edit_project.dart';
import '../../shared/widgets/checkerboard_painter.dart';
import '../models/windows_subject_fx.dart';
import '../theme/windows_theme.dart';

enum StudioToolMode { select, compare, maskRefine, crop }

enum MaskViewMode { cutout, rubyOverlay, alphaMatte }

class WindowsCanvas extends StatefulWidget {
  final EditProject project;
  final StudioToolMode toolMode;
  final TransformationController transformController;
  final bool brushRestore;
  final double brushSize;
  final double brushSoftness;
  final MaskViewMode maskViewMode;
  final WindowsSubjectFx subjectFx;
  final double? cropAspectRatio;
  final Rect normalizedCropRect;
  final ValueChanged<Rect> onCropRectChanged;
  final Future<void> Function(Uint8List alphaBytes, int width, int height)
      onCommitMask;
  final VoidCallback? onMaskHistoryChanged;
  final int imageRevision;

  const WindowsCanvas({
    super.key,
    required this.project,
    required this.toolMode,
    required this.transformController,
    required this.brushRestore,
    required this.brushSize,
    required this.brushSoftness,
    required this.maskViewMode,
    required this.subjectFx,
    required this.cropAspectRatio,
    required this.normalizedCropRect,
    required this.onCropRectChanged,
    required this.onCommitMask,
    this.onMaskHistoryChanged,
    required this.imageRevision,
  });

  @override
  State<WindowsCanvas> createState() => WindowsCanvasState();
}

class WindowsCanvasState extends State<WindowsCanvas> {
  double _splitFraction = 0.5;

  // Mask refinement state
  Uint8List? _alphaBuffer;
  Uint8List? _initialAlphaBuffer;
  final List<Uint8List> _maskUndoStack = [];
  final List<Uint8List> _maskRedoStack = [];
  int _maskW = 0;
  int _maskH = 0;
  ui.Image? _liveCutoutImage;
  ui.Image? _liveRubyImage;
  ui.Image? _liveMatteImage;
  Uint8List? _origRgbaBytes;
  bool _maskDirty = false;
  bool _isRebuildingImage = false;
  bool _needsAnotherRebuild = false;
  Offset? _hoverCanvasPos;
  Offset? _lastStrokePos;
  bool _isPanningWithSecondary = false;
  Offset? _lastPanGlobalPos;

  bool get canUndoMask => _maskUndoStack.isNotEmpty;
  bool get canRedoMask => _maskRedoStack.isNotEmpty;

  @override
  void initState() {
    super.initState();
    if (widget.toolMode == StudioToolMode.maskRefine) {
      _loadMaskBuffers();
    }
  }

  @override
  void didUpdateWidget(covariant WindowsCanvas oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.toolMode == StudioToolMode.maskRefine &&
        (oldWidget.toolMode != StudioToolMode.maskRefine ||
            oldWidget.project.id != widget.project.id ||
            oldWidget.imageRevision != widget.imageRevision)) {
      _loadMaskBuffers();
    } else if (oldWidget.toolMode == StudioToolMode.maskRefine &&
        widget.toolMode != StudioToolMode.maskRefine) {
      _disposeMaskBuffers();
    } else if (widget.toolMode == StudioToolMode.maskRefine &&
        oldWidget.maskViewMode != widget.maskViewMode) {
      _rebuildLivePreview();
    }
  }

  @override
  void dispose() {
    _disposeMaskBuffers();
    super.dispose();
  }

  void _disposeMaskBuffers() {
    _liveCutoutImage?.dispose();
    _liveCutoutImage = null;
    _liveRubyImage?.dispose();
    _liveRubyImage = null;
    _liveMatteImage?.dispose();
    _liveMatteImage = null;
    _alphaBuffer = null;
    _initialAlphaBuffer = null;
    _maskUndoStack.clear();
    _maskRedoStack.clear();
    _origRgbaBytes = null;
    _maskDirty = false;
  }

  Future<void> _loadMaskBuffers() async {
    try {
      final origBytes = await File(widget.project.originalPath).readAsBytes();
      final maskBytes = await File(widget.project.maskPath).readAsBytes();

      final origCodec = await ui.instantiateImageCodec(origBytes);
      final origFrame = await origCodec.getNextFrame();
      final origImg = origFrame.image;

      final maskCodec = await ui.instantiateImageCodec(maskBytes);
      final maskFrame = await maskCodec.getNextFrame();
      final maskImg = maskFrame.image;

      final origData =
          await origImg.toByteData(format: ui.ImageByteFormat.rawRgba);
      final maskData =
          await maskImg.toByteData(format: ui.ImageByteFormat.rawRgba);

      final w = origImg.width;
      final h = origImg.height;
      origImg.dispose();
      maskImg.dispose();

      if (origData == null || maskData == null) return;
      final origRgba = origData.buffer.asUint8List();
      final maskRgba = maskData.buffer.asUint8List();
      final count = w * h;
      final alpha = Uint8List(count);
      for (int i = 0; i < count; i++) {
        alpha[i] = maskRgba[i * 4];
      }

      if (!mounted) return;
      _origRgbaBytes = origRgba;
      _alphaBuffer = alpha;
      _initialAlphaBuffer = Uint8List.fromList(alpha);
      _maskUndoStack.clear();
      _maskRedoStack.clear();
      _maskW = w;
      _maskH = h;
      _maskDirty = false;
      widget.onMaskHistoryChanged?.call();
      await _rebuildLivePreview();
    } catch (_) {}
  }

  Future<void> _rebuildLivePreview() async {
    if (_isRebuildingImage) {
      _needsAnotherRebuild = true;
      return;
    }
    final orig = _origRgbaBytes;
    final alpha = _alphaBuffer;
    if (orig == null || alpha == null) return;

    _isRebuildingImage = true;
    final w = _maskW;
    final h = _maskH;
    final count = w * h;
    final out = Uint8List(count * 4);

    if (widget.maskViewMode == MaskViewMode.cutout) {
      out.setAll(0, orig);
      for (int i = 0; i < count; i++) {
        out[i * 4 + 3] = alpha[i];
      }
    } else if (widget.maskViewMode == MaskViewMode.rubyOverlay) {
      for (int i = 0; i < count; i++) {
        final a = alpha[i] / 255.0;
        final eraseStrength = (1.0 - a) * 0.68;
        final r = orig[i * 4 + 0];
        final g = orig[i * 4 + 1];
        final b = orig[i * 4 + 2];
        out[i * 4 + 0] = (r + (255 - r) * eraseStrength).round().clamp(0, 255);
        out[i * 4 + 1] = (g * (1.0 - eraseStrength)).round().clamp(0, 255);
        out[i * 4 + 2] = (b * (1.0 - eraseStrength * 0.85)).round().clamp(0, 255);
        out[i * 4 + 3] = 255;
      }
    } else {
      for (int i = 0; i < count; i++) {
        final a = alpha[i];
        out[i * 4 + 0] = a;
        out[i * 4 + 1] = a;
        out[i * 4 + 2] = a;
        out[i * 4 + 3] = 255;
      }
    }

    ui.decodeImageFromPixels(
      out,
      w,
      h,
      ui.PixelFormat.rgba8888,
      (img) {
        _isRebuildingImage = false;
        if (!mounted) {
          img.dispose();
          return;
        }
        setState(() {
          if (widget.maskViewMode == MaskViewMode.cutout) {
            _liveCutoutImage?.dispose();
            _liveCutoutImage = img;
          } else if (widget.maskViewMode == MaskViewMode.rubyOverlay) {
            _liveRubyImage?.dispose();
            _liveRubyImage = img;
          } else {
            _liveMatteImage?.dispose();
            _liveMatteImage = img;
          }
        });
        if (_needsAnotherRebuild) {
          _needsAnotherRebuild = false;
          _rebuildLivePreview();
        }
      },
    );
  }

  void _pushMaskSnapshot() {
    final alpha = _alphaBuffer;
    if (alpha == null) return;
    _maskUndoStack.add(Uint8List.fromList(alpha));
    if (_maskUndoStack.length > 25) {
      _maskUndoStack.removeAt(0);
    }
    _maskRedoStack.clear();
    widget.onMaskHistoryChanged?.call();
  }

  void undoMaskStroke() {
    if (_maskUndoStack.isEmpty || _alphaBuffer == null) return;
    _maskRedoStack.add(Uint8List.fromList(_alphaBuffer!));
    _alphaBuffer = _maskUndoStack.removeLast();
    _maskDirty = true;
    widget.onMaskHistoryChanged?.call();
    _rebuildLivePreview();
  }

  void redoMaskStroke() {
    if (_maskRedoStack.isEmpty || _alphaBuffer == null) return;
    _maskUndoStack.add(Uint8List.fromList(_alphaBuffer!));
    _alphaBuffer = _maskRedoStack.removeLast();
    _maskDirty = true;
    widget.onMaskHistoryChanged?.call();
    _rebuildLivePreview();
  }

  void resetMaskToInitial() {
    if (_initialAlphaBuffer == null) return;
    _pushMaskSnapshot();
    _alphaBuffer = Uint8List.fromList(_initialAlphaBuffer!);
    _maskDirty = true;
    widget.onMaskHistoryChanged?.call();
    _rebuildLivePreview();
  }

  void featherMaskEdges(int radius) {
    final alpha = _alphaBuffer;
    if (alpha == null || radius < 1) return;
    _pushMaskSnapshot();
    final w = _maskW;
    final h = _maskH;
    final temp = Uint8List(w * h);
    final out = Uint8List(w * h);
    final div = radius * 2 + 1;

    for (int y = 0; y < h; y++) {
      final rowOff = y * w;
      for (int x = 0; x < w; x++) {
        int sum = 0;
        for (int k = -radius; k <= radius; k++) {
          sum += alpha[rowOff + (x + k).clamp(0, w - 1)];
        }
        temp[rowOff + x] = (sum ~/ div).clamp(0, 255);
      }
    }
    for (int x = 0; x < w; x++) {
      for (int y = 0; y < h; y++) {
        int sum = 0;
        for (int k = -radius; k <= radius; k++) {
          sum += temp[(y + k).clamp(0, h - 1) * w + x];
        }
        out[y * w + x] = (sum ~/ div).clamp(0, 255);
      }
    }

    _alphaBuffer = out;
    _maskDirty = true;
    _rebuildLivePreview();
  }

  void _stampBrushAt(Offset localPos, Size boxSize) {
    final alpha = _alphaBuffer;
    if (alpha == null || _maskW <= 0 || _maskH <= 0) return;

    final nx = (localPos.dx / boxSize.width).clamp(0.0, 1.0);
    final ny = (localPos.dy / boxSize.height).clamp(0.0, 1.0);
    final cx = nx * _maskW;
    final cy = ny * _maskH;
    final radiusPx = (widget.brushSize / boxSize.width) * _maskW * 0.5;
    if (radiusPx < 1) return;

    final minX = math.max(0, (cx - radiusPx).floor());
    final maxX = math.min(_maskW - 1, (cx + radiusPx).ceil());
    final minY = math.max(0, (cy - radiusPx).floor());
    final maxY = math.min(_maskH - 1, (cy + radiusPx).ceil());
    final r2 = radiusPx * radiusPx;
    final targetVal = widget.brushRestore ? 255 : 0;
    final softness = widget.brushSoftness.clamp(0.0, 0.95);

    for (int y = minY; y <= maxY; y++) {
      final dy = y - cy;
      for (int x = minX; x <= maxX; x++) {
        final dx = x - cx;
        final d2 = dx * dx + dy * dy;
        if (d2 <= r2) {
          final dist = math.sqrt(d2) / radiusPx;
          double strength = 1.0;
          if (softness > 0.01 && dist > (1.0 - softness)) {
            strength = ((1.0 - dist) / softness).clamp(0.0, 1.0);
          }
          final idx = y * _maskW + x;
          final cur = alpha[idx];
          alpha[idx] =
              (cur + (targetVal - cur) * strength).round().clamp(0, 255);
        }
      }
    }
  }

  void _paintStrokeSegment(Offset from, Offset to, Size boxSize) {
    final dist = (to - from).distance;
    final step = math.max(1.5, widget.brushSize * 0.16);
    final steps = math.max(1, (dist / step).ceil());
    for (int i = 0; i <= steps; i++) {
      final t = i / steps;
      final pt = Offset.lerp(from, to, t)!;
      _stampBrushAt(pt, boxSize);
    }
    _maskDirty = true;
    _rebuildLivePreview();
  }

  Future<void> commitPendingMask() async {
    if (_alphaBuffer != null && _maskDirty) {
      await widget.onCommitMask(_alphaBuffer!, _maskW, _maskH);
      _maskDirty = false;
    }
  }

  void _handleScrollZoom(PointerScrollEvent event) {
    final factor = event.scrollDelta.dy < 0 ? 1.12 : 0.89;
    final cur = widget.transformController.value.getMaxScaleOnAxis();
    final next = (cur * factor).clamp(0.25, 8.0);
    final ratio = next / cur;
    final m = widget.transformController.value.clone();
    m.scaleByDouble(ratio, ratio, 1, 1);
    widget.transformController.value = m;
  }

  ui.Image? get _activeMaskPreviewImage => switch (widget.maskViewMode) {
        MaskViewMode.cutout => _liveCutoutImage,
        MaskViewMode.rubyOverlay => _liveRubyImage,
        MaskViewMode.alphaMatte => _liveMatteImage,
      };

  @override
  Widget build(BuildContext context) {
    final p = widget.project;
    final aspect = p.width > 0 && p.height > 0 ? p.width / p.height : 1.0;
    final isMaskMode = widget.toolMode == StudioToolMode.maskRefine;
    final isCompare = widget.toolMode == StudioToolMode.compare;
    final isCrop = widget.toolMode == StudioToolMode.crop;

    return Listener(
      onPointerSignal: (event) {
        if (event is PointerScrollEvent && isMaskMode) {
          _handleScrollZoom(event);
        }
      },
      onPointerDown: (event) {
        if (isMaskMode &&
            (event.buttons == kSecondaryMouseButton ||
                event.buttons == kMiddleMouseButton)) {
          _isPanningWithSecondary = true;
          _lastPanGlobalPos = event.position;
        }
      },
      onPointerMove: (event) {
        if (_isPanningWithSecondary && _lastPanGlobalPos != null) {
          final delta = event.position - _lastPanGlobalPos!;
          _lastPanGlobalPos = event.position;
          final m = widget.transformController.value.clone();
          m.translateByDouble(delta.dx, delta.dy, 0, 1);
          widget.transformController.value = m;
        }
      },
      onPointerUp: (_) {
        _isPanningWithSecondary = false;
        _lastPanGlobalPos = null;
      },
      child: InteractiveViewer(
        transformationController: widget.transformController,
        panEnabled: !isMaskMode && !isCrop,
        scaleEnabled: !isMaskMode && !isCrop,
        minScale: 0.25,
        maxScale: 8.0,
        boundaryMargin: const EdgeInsets.all(400),
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: AspectRatio(
              aspectRatio: aspect,
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: WindowsTheme.glassRimTop,
                    width: 1,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.55),
                      blurRadius: 36,
                      offset: const Offset(0, 16),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(13),
                  child: LayoutBuilder(
                    builder: (context, box) {
                      final boxSize = Size(box.maxWidth, box.maxHeight);
                      return Stack(
                        fit: StackFit.expand,
                        children: [
                          const CheckerboardBackground(cellSize: 14),
                          if (isMaskMode && _activeMaskPreviewImage != null) ...[
                            if (widget.maskViewMode == MaskViewMode.cutout)
                              _BackgroundLayer(background: p.background),
                            RawImage(
                              image: _activeMaskPreviewImage,
                              fit: BoxFit.cover,
                            ),
                          ] else
                            _ComposedCutoutView(
                              key: ValueKey('${p.id}_${widget.imageRevision}'),
                              project: p,
                              fx: widget.subjectFx,
                            ),
                          if (isCompare)
                            _SplitComparisonOverlay(
                              originalPath: p.originalPath,
                              imageRevision: widget.imageRevision,
                              fraction: _splitFraction,
                              boxSize: boxSize,
                              onChanged: (v) =>
                                  setState(() => _splitFraction = v),
                            ),
                          if (isMaskMode)
                            MouseRegion(
                              cursor: SystemMouseCursors.none,
                              onHover: (e) => setState(
                                  () => _hoverCanvasPos = e.localPosition),
                              onExit: (_) =>
                                  setState(() => _hoverCanvasPos = null),
                              child: GestureDetector(
                                onPanStart: (d) {
                                  _pushMaskSnapshot();
                                  _lastStrokePos = d.localPosition;
                                  _paintStrokeSegment(
                                    d.localPosition,
                                    d.localPosition,
                                    boxSize,
                                  );
                                },
                                onPanUpdate: (d) {
                                  setState(
                                      () => _hoverCanvasPos = d.localPosition);
                                  final prev =
                                      _lastStrokePos ?? d.localPosition;
                                  _lastStrokePos = d.localPosition;
                                  _paintStrokeSegment(
                                    prev,
                                    d.localPosition,
                                    boxSize,
                                  );
                                },
                                onPanEnd: (_) => _lastStrokePos = null,
                                onTapDown: (d) {
                                  _pushMaskSnapshot();
                                  _paintStrokeSegment(
                                    d.localPosition,
                                    d.localPosition,
                                    boxSize,
                                  );
                                },
                                child: CustomPaint(
                                  painter: _BrushCursorPainter(
                                    pos: _hoverCanvasPos,
                                    radius: widget.brushSize / 2,
                                    isRestore: widget.brushRestore,
                                  ),
                                ),
                              ),
                            ),
                          if (isCrop)
                            _CropOverlay(
                              boxSize: boxSize,
                              rect: widget.normalizedCropRect,
                              aspectRatio: widget.cropAspectRatio,
                              canvasAspect: aspect,
                              onChanged: widget.onCropRectChanged,
                            ),
                        ],
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ComposedCutoutView extends StatelessWidget {
  final EditProject project;
  final WindowsSubjectFx fx;

  const _ComposedCutoutView({
    super.key,
    required this.project,
    required this.fx,
  });

  List<double> _buildColorMatrix() {
    final c = fx.contrast;
    final b = fx.brightness * 255.0;
    final t = (1.0 - c) * 127.5 + b;
    final s = fx.saturation;
    final sr = (1.0 - s) * 0.2126;
    final sg = (1.0 - s) * 0.7152;
    final sb = (1.0 - s) * 0.0722;

    return [
      c * (sr + s), c * sg, c * sb, 0, t,
      c * sr, c * (sg + s), c * sb, 0, t,
      c * sr, c * sg, c * (sb + s), 0, t,
      0, 0, 0, 1, 0,
    ];
  }

  @override
  Widget build(BuildContext context) {
    final fgImage = Image.file(
      File(project.foregroundPath),
      key: ValueKey(
        'fg_${project.foregroundPath}_${File(project.foregroundPath).lastModifiedSync().millisecondsSinceEpoch}',
      ),
      fit: BoxFit.cover,
      gaplessPlayback: true,
    );

    Widget subject = ColorFiltered(
      colorFilter: ColorFilter.matrix(_buildColorMatrix()),
      child: fgImage,
    );

    if (fx.flipHorizontal) {
      subject = Transform.scale(scaleX: -1, scaleY: 1, child: subject);
    }

    Widget layered = Stack(
      fit: StackFit.expand,
      children: [
        if (fx.shadowEnabled && fx.shadowOpacity > 0.01)
          Transform.translate(
            offset: Offset(fx.shadowOffsetX * 0.5, fx.shadowOffsetY * 0.5),
            child: ImageFiltered(
              imageFilter: ui.ImageFilter.blur(
                sigmaX: (fx.shadowBlur * 0.45).clamp(0.1, 20.0),
                sigmaY: (fx.shadowBlur * 0.45).clamp(0.1, 20.0),
              ),
              child: ColorFiltered(
                colorFilter: ColorFilter.mode(
                  Color(fx.shadowColor).withValues(alpha: fx.shadowOpacity),
                  BlendMode.srcIn,
                ),
                child: fx.flipHorizontal
                    ? Transform.scale(scaleX: -1, scaleY: 1, child: fgImage)
                    : fgImage,
              ),
            ),
          ),
        if (fx.outlineWidth >= 1.0)
          for (int i = 0; i < 8; i++)
            Transform.translate(
              offset: Offset(
                math.cos(i * math.pi / 4) * (fx.outlineWidth * 0.42),
                math.sin(i * math.pi / 4) * (fx.outlineWidth * 0.42),
              ),
              child: ColorFiltered(
                colorFilter: ColorFilter.mode(
                  Color(fx.outlineColor),
                  BlendMode.srcIn,
                ),
                child: fx.flipHorizontal
                    ? Transform.scale(scaleX: -1, scaleY: 1, child: fgImage)
                    : fgImage,
              ),
            ),
        subject,
      ],
    );

    if ((fx.subjectScale - 1.0).abs() > 0.005) {
      layered = Transform.scale(scale: fx.subjectScale, child: layered);
    }

    return Stack(
      fit: StackFit.expand,
      children: [
        _BackgroundLayer(background: project.background),
        layered,
      ],
    );
  }
}

class _BackgroundLayer extends StatelessWidget {
  final BackgroundConfig background;

  const _BackgroundLayer({required this.background});

  @override
  Widget build(BuildContext context) {
    switch (background.type) {
      case BackgroundType.transparent:
        return const SizedBox.shrink();
      case BackgroundType.solid:
        return ColoredBox(color: Color(background.solidColor));
      case BackgroundType.gradient:
        final colors = background.gradientColors.length >= 2
            ? background.gradientColors.map(Color.new).toList()
            : [const Color(0xFF1A1F36), const Color(0xFF3A5BA0)];
        return Container(
          decoration: BoxDecoration(
            gradient: background.gradientRadial
                ? RadialGradient(colors: colors, radius: 0.85)
                : LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: colors,
                  ),
          ),
        );
      case BackgroundType.image:
        final path = background.bgImagePath;
        if (path == null || !File(path).existsSync()) {
          return const ColoredBox(color: Colors.black);
        }
        return ClipRect(
          child: Stack(
            fit: StackFit.expand,
            children: [
              const ColoredBox(color: Colors.black),
              Transform.translate(
                offset: Offset(
                  background.offsetX * 180,
                  background.offsetY * 180,
                ),
                child: Transform.scale(
                  scale: background.scale,
                  child: Image.file(
                    File(path),
                    fit: background.fitMode == BackgroundFitMode.fit
                        ? BoxFit.contain
                        : BoxFit.cover,
                  ),
                ),
              ),
              if (background.blurRadius > 0.5)
                BackdropFilter(
                  filter: ui.ImageFilter.blur(
                    sigmaX: background.blurRadius,
                    sigmaY: background.blurRadius,
                  ),
                  child: const SizedBox.expand(),
                ),
            ],
          ),
        );
    }
  }
}

class _SplitComparisonOverlay extends StatelessWidget {
  final String originalPath;
  final int imageRevision;
  final double fraction;
  final Size boxSize;
  final ValueChanged<double> onChanged;

  const _SplitComparisonOverlay({
    required this.originalPath,
    required this.imageRevision,
    required this.fraction,
    required this.boxSize,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final splitX = boxSize.width * fraction;
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onHorizontalDragUpdate: (d) {
        onChanged(((splitX + d.delta.dx) / boxSize.width).clamp(0.02, 0.98));
      },
      onTapDown: (d) {
        onChanged((d.localPosition.dx / boxSize.width).clamp(0.02, 0.98));
      },
      child: Stack(
        fit: StackFit.expand,
        children: [
          ClipRect(
            clipper: _LeftClipper(splitX),
            child: Image.file(
              File(originalPath),
              key: ValueKey('orig_${originalPath}_$imageRevision'),
              fit: BoxFit.cover,
              gaplessPlayback: true,
            ),
          ),
          Positioned(
            left: splitX - 1,
            top: 0,
            bottom: 0,
            child: Container(
              width: 2,
              color: Colors.white.withValues(alpha: 0.92),
            ),
          ),
          Positioned(
            left: splitX - 16,
            top: boxSize.height / 2 - 16,
            child: Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: WindowsTheme.glassFloating.withValues(alpha: 0.92),
                border: Border.all(color: Colors.white, width: 1.5),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.5),
                    blurRadius: 10,
                  ),
                ],
              ),
              child: const Icon(
                Icons.compare_arrows_rounded,
                size: 16,
                color: Colors.white,
              ),
            ),
          ),
          const Positioned(
            left: 12,
            top: 12,
            child: _PillTag(label: 'Original'),
          ),
          const Positioned(
            right: 12,
            top: 12,
            child: _PillTag(label: 'Cutout'),
          ),
        ],
      ),
    );
  }
}

class _PillTag extends StatelessWidget {
  final String label;

  const _PillTag({required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        color: Colors.black.withValues(alpha: 0.62),
        border: Border.all(color: WindowsTheme.glassRimSubtle),
      ),
      child: Text(
        label,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 11,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _LeftClipper extends CustomClipper<Rect> {
  final double width;
  _LeftClipper(this.width);

  @override
  Rect getClip(Size size) => Rect.fromLTWH(0, 0, width, size.height);

  @override
  bool shouldReclip(_LeftClipper oldClipper) => oldClipper.width != width;
}

class _BrushCursorPainter extends CustomPainter {
  final Offset? pos;
  final double radius;
  final bool isRestore;

  _BrushCursorPainter({
    required this.pos,
    required this.radius,
    required this.isRestore,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (pos == null) return;
    final color = isRestore ? WindowsTheme.success : WindowsTheme.error;
    canvas.drawCircle(
      pos!,
      radius,
      Paint()
        ..color = color.withValues(alpha: 0.16)
        ..style = PaintingStyle.fill,
    );
    canvas.drawCircle(
      pos!,
      radius,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6,
    );
    canvas.drawCircle(
      pos!,
      1.8,
      Paint()..color = Colors.white.withValues(alpha: 0.9),
    );
  }

  @override
  bool shouldRepaint(covariant _BrushCursorPainter old) =>
      old.pos != pos || old.radius != radius || old.isRestore != isRestore;
}

class _CropOverlay extends StatelessWidget {
  final Size boxSize;
  final Rect rect;
  final double? aspectRatio;
  final double canvasAspect;
  final ValueChanged<Rect> onChanged;

  const _CropOverlay({
    required this.boxSize,
    required this.rect,
    required this.aspectRatio,
    required this.canvasAspect,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final pxRect = Rect.fromLTWH(
      rect.left * boxSize.width,
      rect.top * boxSize.height,
      rect.width * boxSize.width,
      rect.height * boxSize.height,
    );

    return GestureDetector(
      onPanUpdate: (d) {
        final dx = d.delta.dx / boxSize.width;
        final dy = d.delta.dy / boxSize.height;
        final nextLeft = (rect.left + dx).clamp(0.0, 1.0 - rect.width);
        final nextTop = (rect.top + dy).clamp(0.0, 1.0 - rect.height);
        onChanged(Rect.fromLTWH(nextLeft, nextTop, rect.width, rect.height));
      },
      child: Stack(
        fit: StackFit.expand,
        children: [
          CustomPaint(painter: _CropMaskPainter(pxRect)),
          Positioned(
            left: pxRect.right - 12,
            top: pxRect.bottom - 12,
            child: GestureDetector(
              onPanUpdate: (d) {
                var nw = (rect.width + d.delta.dx / boxSize.width)
                    .clamp(0.1, 1.0 - rect.left);
                var nh = (rect.height + d.delta.dy / boxSize.height)
                    .clamp(0.1, 1.0 - rect.top);
                if (aspectRatio != null) {
                  nh = (nw * canvasAspect / aspectRatio!)
                      .clamp(0.1, 1.0 - rect.top);
                  nw = (nh * aspectRatio! / canvasAspect)
                      .clamp(0.1, 1.0 - rect.left);
                }
                onChanged(Rect.fromLTWH(rect.left, rect.top, nw, nh));
              },
              child: Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: WindowsTheme.accent,
                  border: Border.all(color: Colors.white, width: 2),
                ),
                child: const Icon(
                  Icons.open_in_full_rounded,
                  size: 12,
                  color: Colors.white,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CropMaskPainter extends CustomPainter {
  final Rect cropRect;
  _CropMaskPainter(this.cropRect);

  @override
  void paint(Canvas canvas, Size size) {
    final full = Offset.zero & size;
    final path = Path()
      ..addRect(full)
      ..addRect(cropRect)
      ..fillType = PathFillType.evenOdd;
    canvas.drawPath(
      path,
      Paint()..color = Colors.black.withValues(alpha: 0.58),
    );
    canvas.drawRect(
      cropRect,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6,
    );
    final thirdPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.30)
      ..strokeWidth = 0.8;
    for (int i = 1; i <= 2; i++) {
      final x = cropRect.left + cropRect.width * (i / 3.0);
      final y = cropRect.top + cropRect.height * (i / 3.0);
      canvas.drawLine(
          Offset(x, cropRect.top), Offset(x, cropRect.bottom), thirdPaint);
      canvas.drawLine(
          Offset(cropRect.left, y), Offset(cropRect.right, y), thirdPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _CropMaskPainter old) => old.cropRect != cropRect;
}
