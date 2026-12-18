import 'dart:ui';

import 'package:flutter/material.dart';

import '../assets/windows_assets.dart';
import '../services/windows_native_bridge.dart';
import '../theme/windows_theme.dart';

/// Deep obsidian desktop studio backdrop with subtle static ambient light fields.
class WindowsLiquidBackdrop extends StatelessWidget {
  final Widget child;

  const WindowsLiquidBackdrop({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            WindowsTheme.bgDeep,
            WindowsTheme.bgBase,
            Color(0xFF070B14),
          ],
        ),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Positioned(
            top: -160,
            left: -120,
            child: IgnorePointer(
              child: Container(
                width: 520,
                height: 520,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      WindowsTheme.accent.withValues(alpha: 0.14),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            bottom: -180,
            right: -120,
            child: IgnorePointer(
              child: Container(
                width: 560,
                height: 560,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      WindowsTheme.accentBright.withValues(alpha: 0.09),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
          ),
          child,
        ],
      ),
    );
  }
}

/// Multi-layered dark iOS 27-inspired Liquid Glass surface for Windows.
class WindowsLiquidGlassSurface extends StatelessWidget {
  final Widget child;
  final double borderRadius;
  final double blurSigma;
  final EdgeInsetsGeometry? padding;
  final Color? tintColor;
  final Border? border;
  final bool elevated;

  const WindowsLiquidGlassSurface({
    super.key,
    required this.child,
    this.borderRadius = 18,
    this.blurSigma = 20,
    this.padding,
    this.tintColor,
    this.border,
    this.elevated = false,
  });

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(borderRadius);
    final baseTint = tintColor ??
        (elevated
            ? WindowsTheme.glassFloating.withValues(alpha: 0.80)
            : WindowsTheme.glassPanel.withValues(alpha: 0.74));

    return ClipRRect(
      borderRadius: radius,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: blurSigma, sigmaY: blurSigma),
        child: Container(
          padding: padding,
          decoration: BoxDecoration(
            borderRadius: radius,
            color: baseTint,
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Colors.white.withValues(alpha: elevated ? 0.08 : 0.05),
                Colors.white.withValues(alpha: 0.01),
              ],
            ),
            border: border ??
                Border.all(
                  color: elevated
                      ? WindowsTheme.glassRimTop
                      : WindowsTheme.glassRimSubtle,
                  width: 1,
                ),
            boxShadow: elevated
                ? [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.45),
                      blurRadius: 28,
                      offset: const Offset(0, 12),
                    ),
                  ]
                : null,
          ),
          child: child,
        ),
      ),
    );
  }
}

/// Tactile desktop glass icon button with smooth hover & press feedback.
class WindowsGlassIconButton extends StatefulWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final bool active;
  final Color? activeColor;
  final double size;

  const WindowsGlassIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.active = false,
    this.activeColor,
    this.size = 34,
  });

  @override
  State<WindowsGlassIconButton> createState() => _WindowsGlassIconButtonState();
}

class _WindowsGlassIconButtonState extends State<WindowsGlassIconButton> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onPressed != null;
    final accent = widget.activeColor ?? WindowsTheme.accent;

    return Tooltip(
      message: widget.tooltip,
      child: MouseRegion(
        cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() {
          _hovered = false;
          _pressed = false;
        }),
        child: GestureDetector(
          onTapDown: enabled ? (_) => setState(() => _pressed = true) : null,
          onTapUp: enabled ? (_) => setState(() => _pressed = false) : null,
          onTapCancel: () => setState(() => _pressed = false),
          onTap: widget.onPressed,
          child: AnimatedScale(
            scale: _pressed ? 0.92 : 1.0,
            duration: const Duration(milliseconds: 110),
            curve: Curves.easeOutCubic,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              width: widget.size,
              height: widget.size,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                color: widget.active
                    ? accent.withValues(alpha: 0.22)
                    : _hovered && enabled
                        ? Colors.white.withValues(alpha: 0.10)
                        : Colors.white.withValues(alpha: 0.04),
                border: Border.all(
                  color: widget.active
                      ? accent.withValues(alpha: 0.65)
                      : _hovered && enabled
                          ? WindowsTheme.glassRimTop
                          : WindowsTheme.glassRimSubtle,
                ),
              ),
              child: Icon(
                widget.icon,
                size: 17,
                color: !enabled
                    ? WindowsTheme.inkMuted.withValues(alpha: 0.45)
                    : widget.active
                        ? accent
                        : WindowsTheme.inkPrimary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Native-integrated Windows Liquid Glass titlebar with drag, snap, and controls.
class WindowsTitleBar extends StatefulWidget {
  final WindowsNativeBridge winBridge;
  final String? centerStatus;
  final Widget? centerActions;

  const WindowsTitleBar({
    super.key,
    required this.winBridge,
    this.centerStatus,
    this.centerActions,
  });

  @override
  State<WindowsTitleBar> createState() => _WindowsTitleBarState();
}

class _WindowsTitleBarState extends State<WindowsTitleBar> {
  bool _isMaximized = false;

  @override
  void initState() {
    super.initState();
    _syncMaximized();
  }

  Future<void> _syncMaximized() async {
    try {
      final maxed = await widget.winBridge.windowIsMaximized();
      if (mounted) setState(() => _isMaximized = maxed);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 46,
      padding: const EdgeInsets.only(left: 14, right: 6),
      decoration: BoxDecoration(
        color: WindowsTheme.bgBase.withValues(alpha: 0.88),
        border: const Border(
          bottom: BorderSide(color: WindowsTheme.glassRimSubtle, width: 1),
        ),
      ),
      child: Row(
        children: [
          // Draggable brand area
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onPanStart: (_) => widget.winBridge.windowStartDrag(),
              onDoubleTap: () async {
                final maxed = await widget.winBridge.windowToggleMaximize();
                if (mounted) setState(() => _isMaximized = maxed);
              },
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: Image.asset(
                      WindowsAssets.appIconPng,
                      width: 24,
                      height: 24,
                      fit: BoxFit.contain,
                    ),
                  ),
                  const SizedBox(width: 10),
                  const Text(
                    WindowsAssets.studioTitle,
                    style: TextStyle(
                      color: WindowsTheme.inkPrimary,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.4,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(999),
                      color: WindowsTheme.accent.withValues(alpha: 0.16),
                      border: Border.all(
                        color: WindowsTheme.accent.withValues(alpha: 0.4),
                      ),
                    ),
                    child: const Text(
                      'STUDIO',
                      style: TextStyle(
                        color: WindowsTheme.accentBright,
                        fontSize: 9.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.9,
                      ),
                    ),
                  ),
                  if (widget.centerStatus != null) ...[
                    const SizedBox(width: 16),
                    Flexible(
                      child: Text(
                        widget.centerStatus!,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: WindowsTheme.inkSecondary,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ],
                  const Spacer(),
                ],
              ),
            ),
          ),
          if (widget.centerActions != null) ...[
            widget.centerActions!,
            const SizedBox(width: 10),
          ],
          _WindowControlButton(
            icon: Icons.remove_rounded,
            tooltip: 'Minimize',
            onTap: widget.winBridge.windowMinimize,
          ),
          _WindowControlButton(
            icon: _isMaximized
                ? Icons.filter_none_rounded
                : Icons.crop_square_rounded,
            iconSize: _isMaximized ? 13 : 15,
            tooltip: _isMaximized ? 'Restore' : 'Maximize',
            onTap: () async {
              final maxed = await widget.winBridge.windowToggleMaximize();
              if (mounted) setState(() => _isMaximized = maxed);
            },
          ),
          _WindowControlButton(
            icon: Icons.close_rounded,
            tooltip: 'Close',
            isClose: true,
            onTap: widget.winBridge.windowClose,
          ),
        ],
      ),
    );
  }
}

class _WindowControlButton extends StatefulWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool isClose;
  final double iconSize;

  const _WindowControlButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.isClose = false,
    this.iconSize = 16,
  });

  @override
  State<_WindowControlButton> createState() => _WindowControlButtonState();
}

class _WindowControlButtonState extends State<_WindowControlButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: widget.tooltip,
      child: MouseRegion(
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            width: 38,
            height: 32,
            margin: const EdgeInsets.symmetric(horizontal: 2),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              color: _hovered
                  ? (widget.isClose
                      ? WindowsTheme.error.withValues(alpha: 0.85)
                      : Colors.white.withValues(alpha: 0.10))
                  : Colors.transparent,
            ),
            child: Icon(
              widget.icon,
              size: widget.iconSize,
              color: _hovered && widget.isClose
                  ? Colors.white
                  : WindowsTheme.inkSecondary,
            ),
          ),
        ),
      ),
    );
  }
}
