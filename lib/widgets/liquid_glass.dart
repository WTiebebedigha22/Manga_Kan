import 'dart:ui';

import 'package:flutter/material.dart';

/// A translucent, softly blurred surface inspired by modern liquid-glass UI.
/// Keeps content readable with a tinted gradient, hairline highlight and depth.
class LiquidGlass extends StatelessWidget {
  const LiquidGlass({
    super.key,
    required this.child,
    this.padding,
    this.margin,
    this.radius = 22,
    this.blur = 18,
    this.opacity = .58,
    this.borderOpacity = .18,
    this.tint,
  });

  final Widget child;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final double radius;
  final double blur;
  final double opacity;
  final double borderOpacity;
  final Color? tint;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final base = tint ?? scheme.surface;
    final highlight = Theme.of(context).brightness == Brightness.dark
        ? Colors.white
        : scheme.primary;
    return Container(
      margin: margin,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(
              Theme.of(context).brightness == Brightness.dark ? .16 : .055,
            ),
            blurRadius: 24,
            offset: const Offset(0, 9),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
          child: Container(
            padding: padding,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color.lerp(base, highlight, .10)!.withOpacity(opacity + .12),
                  base.withOpacity(opacity),
                  Color.lerp(base, scheme.primary, .08)!.withOpacity(opacity + .04),
                ],
              ),
              border: Border.all(
                color: highlight.withOpacity(borderOpacity),
                width: 1,
              ),
              borderRadius: BorderRadius.circular(radius),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}
