import 'dart:ui' show ImageFilter;
import 'package:flutter/material.dart';

/// Clip the filter to one shared surface, never to individual list items.
class FrostedSurface extends StatelessWidget {
  const FrostedSurface(
      {super.key,
      required this.child,
      this.radius = 24,
      this.blur = 12,
      this.opacity = .78});
  final Widget child;
  final double radius;
  final double blur;
  final double opacity;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final base = dark ? const Color(0xFF25252B) : Colors.white;
    final corners = BorderRadius.circular(radius);
    final solid = MediaQuery.highContrastOf(context);
    final surface = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: corners,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            base.withValues(alpha: solid ? 1 : opacity),
            (dark ? const Color(0xFF19191F) : const Color(0xFFF1F1F7))
                .withValues(alpha: solid ? 1 : opacity),
          ],
        ),
        border:
            Border.all(color: dark ? Colors.white12 : const Color(0x11000020)),
      ),
      child: Material(type: MaterialType.transparency, child: child),
    );
    return ClipRRect(
      borderRadius: corners,
      child: solid || blur == 0
          ? surface
          : BackdropFilter(
              filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
              child: surface),
    );
  }
}
