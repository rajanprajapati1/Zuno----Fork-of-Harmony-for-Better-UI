import 'package:flutter/material.dart';
import 'package:zuno/ui/utils/brand.dart';
import 'package:zuno/ui/widgets/bottom_nav_bar.dart';

const podcastBackground = BoxDecoration(
  gradient: LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xfff2f6d9), Color(0xfffafafc), Colors.white],
    stops: [0, .36, 1],
  ),
);

class PodcastGlassButton extends StatelessWidget {
  const PodcastGlassButton(this.icon, this.tooltip, this.onPressed,
      {super.key});
  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => SizedBox.square(
      dimension: 44,
      child: DockGlass(
        child: Material(
            type: MaterialType.transparency,
            child: IconButton(
                tooltip: tooltip,
                onPressed: onPressed,
                icon: Icon(icon, color: kInk, size: 23))),
      ));
}
