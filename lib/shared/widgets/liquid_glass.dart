import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Daylight/obsidian ambient studio backdrop that gives Liquid Glass surfaces
/// realistic refraction and depth while keeping foreground text razor-sharp.
class LiquidAmbientBackdrop extends StatelessWidget {
  final Widget child;

  const LiquidAmbientBackdrop({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Stack(
      fit: StackFit.expand,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: isDark
                  ? const [Color(0xFF0B0D12), Color(0xFF101521), Color(0xFF0C0F17)]
                  : const [Color(0xFFF4F7FC), Color(0xFFEAF0FA), Color(0xFFF6F8FC)],
            ),
          ),
        ),
        // Soft specular ambient light sources (subtle, never noisy)
        Positioned(
          top: -90,
          right: -60,
          child: Container(
            width: 280,
            height: 280,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                colors: isDark
                    ? [
                        const Color(0xFF0A84FF).withValues(alpha: 0.16),
                        Colors.transparent,
                      ]
                    : [
                        const Color(0xFF5AA9FF).withValues(alpha: 0.18),
                        Colors.transparent,
                      ],
              ),
            ),
          ),
        ),
        Positioned(
          bottom: -110,
          left: -70,
          child: Container(
            width: 300,
            height: 300,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                colors: isDark
                    ? [
                        const Color(0xFF3A5BA0).withValues(alpha: 0.14),
                        Colors.transparent,
                      ]
                    : [
                        const Color(0xFF8EC5FC).withValues(alpha: 0.18),
                        Colors.transparent,
                      ],
              ),
            ),
          ),
        ),
        child,
      ],
    );
  }
}

/// Adaptive iOS-27-inspired Liquid Glass container with controlled blur,
/// high-contrast tinted backing, specular rim highlight, and delicate depth shadow.
class LiquidGlassSurface extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final double borderRadius;
  final double blurSigma;
  final Color? tintColor;
  final bool elevated;

  const LiquidGlassSurface({
    super.key,
    required this.child,
    this.padding,
    this.borderRadius = 24,
    this.blurSigma = 18,
    this.tintColor,
    this.elevated = true,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fill = tintColor ??
        (isDark
            ? const Color(0xFF171B24).withValues(alpha: 0.80)
            : Colors.white.withValues(alpha: 0.80));
    final rimColor = isDark
        ? Colors.white.withValues(alpha: 0.14)
        : Colors.white.withValues(alpha: 0.92);

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(borderRadius),
        boxShadow: elevated
            ? [
                BoxShadow(
                  color: isDark
                      ? Colors.black.withValues(alpha: 0.35)
                      : const Color(0xFF0D1B3E).withValues(alpha: 0.07),
                  blurRadius: 24,
                  offset: const Offset(0, 10),
                ),
                BoxShadow(
                  color: isDark
                      ? Colors.transparent
                      : const Color(0xFF0D1B3E).withValues(alpha: 0.03),
                  blurRadius: 6,
                  offset: const Offset(0, 2),
                ),
              ]
            : null,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(borderRadius),
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: blurSigma, sigmaY: blurSigma),
          child: Container(
            padding: padding,
            decoration: BoxDecoration(
              color: fill,
              borderRadius: BorderRadius.circular(borderRadius),
              border: Border.all(color: rimColor, width: 1.25),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: isDark
                    ? [
                        Colors.white.withValues(alpha: 0.06),
                        Colors.white.withValues(alpha: 0.01),
                      ]
                    : [
                        Colors.white.withValues(alpha: 0.55),
                        Colors.white.withValues(alpha: 0.18),
                      ],
              ),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

/// Tactile spring-scale + iOS-style haptic feedback wrapper for interactive glass controls.
class LiquidSpringTap extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final BorderRadius borderRadius;

  const LiquidSpringTap({
    super.key,
    required this.child,
    required this.onTap,
    this.borderRadius = const BorderRadius.all(Radius.circular(18)),
  });

  @override
  State<LiquidSpringTap> createState() => _LiquidSpringTapState();
}

class _LiquidSpringTapState extends State<LiquidSpringTap> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: widget.onTap == null
          ? null
          : (_) {
              setState(() => _pressed = true);
              HapticFeedback.lightImpact();
            },
      onTapUp: widget.onTap == null
          ? null
          : (_) => setState(() => _pressed = false),
      onTapCancel: widget.onTap == null
          ? null
          : () => setState(() => _pressed = false),
      onTap: widget.onTap,
      child: AnimatedScale(
        scale: _pressed ? 0.965 : 1.0,
        duration: const Duration(milliseconds: 140),
        curve: Curves.easeOutCubic,
        child: widget.child,
      ),
    );
  }
}

/// Floating circular or pill-shaped Liquid Glass icon button for toolbars.
class LiquidGlassIconButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final Color? iconColor;
  final Color? tintColor;

  const LiquidGlassIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.iconColor,
    this.tintColor,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final enabled = onPressed != null;
    return Tooltip(
      message: tooltip,
      child: LiquidSpringTap(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(22),
        child: Opacity(
          opacity: enabled ? 1.0 : 0.4,
          child: LiquidGlassSurface(
            borderRadius: 22,
            blurSigma: 14,
            tintColor: tintColor,
            padding: const EdgeInsets.all(10),
            child: Icon(
              icon,
              size: 20,
              color: iconColor ?? scheme.onSurface,
            ),
          ),
        ),
      ),
    );
  }
}
