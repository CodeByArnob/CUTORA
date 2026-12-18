import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'liquid_glass.dart';

class BeforeAfterSlider extends StatefulWidget {
  final Widget before;
  final Widget after;
  final bool showComparison;

  const BeforeAfterSlider({
    super.key,
    required this.before,
    required this.after,
    this.showComparison = true,
  });

  @override
  State<BeforeAfterSlider> createState() => _BeforeAfterSliderState();
}

class _BeforeAfterSliderState extends State<BeforeAfterSlider> {
  double _split = 0.5;

  @override
  Widget build(BuildContext context) {
    if (!widget.showComparison) {
      return widget.after;
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final dividerX = (width * _split).clamp(0.0, width);

        return GestureDetector(
          behavior: HitTestBehavior.translucent,
          onHorizontalDragUpdate: (details) {
            setState(() {
              _split = (_split + details.delta.dx / width).clamp(0.02, 0.98);
            });
          },
          onTapDown: (details) {
            HapticFeedback.selectionClick();
            setState(() {
              _split = (details.localPosition.dx / width).clamp(0.02, 0.98);
            });
          },
          child: Stack(
            fit: StackFit.expand,
            children: [
              // After (background-removed / edited) full layer
              widget.after,
              // Before (original) clipped to left of divider
              ClipRect(
                clipper: _LeftClipper(_split),
                child: widget.before,
              ),
              // Vertical divider line + handle
              Positioned(
                left: dividerX - 1.5,
                top: 0,
                bottom: 0,
                child: Container(
                  width: 3,
                  color: Colors.white.withValues(alpha: 0.9),
                ),
              ),
              Positioned(
                left: dividerX - 20,
                top: constraints.maxHeight / 2 - 20,
                child: LiquidGlassSurface(
                  borderRadius: 20,
                  blurSigma: 12,
                  padding: const EdgeInsets.all(9),
                  child: Icon(
                    Icons.compare_arrows_rounded,
                    color: Theme.of(context).colorScheme.onSurface,
                    size: 20,
                  ),
                ),
              ),
              Positioned(
                left: 12,
                top: 12,
                child: _PillLabel(text: 'Original'),
              ),
              Positioned(
                right: 12,
                top: 12,
                child: _PillLabel(text: 'Cutout'),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _PillLabel extends StatelessWidget {
  final String text;
  const _PillLabel({required this.text});

  @override
  Widget build(BuildContext context) {
    return LiquidGlassSurface(
      borderRadius: 20,
      blurSigma: 12,
      elevated: false,
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
      child: Text(
        text,
        style: TextStyle(
          color: Theme.of(context).colorScheme.onSurface,
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.1,
        ),
      ),
    );
  }
}

class _LeftClipper extends CustomClipper<Rect> {
  final double fraction;
  const _LeftClipper(this.fraction);

  @override
  Rect getClip(Size size) {
    return Rect.fromLTWH(0, 0, size.width * fraction, size.height);
  }

  @override
  bool shouldReclip(covariant _LeftClipper oldClipper) {
    return oldClipper.fraction != fraction;
  }
}
