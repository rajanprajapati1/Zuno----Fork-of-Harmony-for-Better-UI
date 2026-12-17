import 'package:flutter/material.dart';

import '../utils/brand.dart';
import 'bottom_nav_bar.dart';
import 'motion.dart';

class MediaDockItem {
  const MediaDockItem(this.icon, this.activeIcon, this.label);

  final IconData icon;
  final IconData activeIcon;
  final String label;
}

/// Floating navigation for media screens with an extended scaffold body.
class MediaDock extends StatelessWidget {
  const MediaDock({
    super.key,
    required this.items,
    required this.selected,
    required this.onSelect,
    this.dark = false,
    this.accent = kAccent,
  });

  final List<MediaDockItem> items;
  final int selected;
  final bool dark;
  final Color accent;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.viewInsetsOf(context).bottom > 0 || items.isEmpty) {
      return const SizedBox.shrink();
    }
    final instant = MediaQuery.disableAnimationsOf(context);
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
        child: Align(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: SizedBox(
              height: 62,
              child: DockGlass(
                dark: dark,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    AnimatedAlign(
                      duration: instant
                          ? Duration.zero
                          : const Duration(milliseconds: 260),
                      curve: Motion.curve,
                      alignment: AlignmentDirectional(
                        items.length == 1
                            ? 0
                            : 2 * selected / (items.length - 1) - 1,
                        0,
                      ),
                      child: FractionallySizedBox(
                        widthFactor: 1 / items.length,
                        heightFactor: 1,
                        child: Padding(
                          padding: const EdgeInsets.all(4),
                          child: DecoratedBox(
                            decoration: ShapeDecoration(
                                color: dark ? Colors.white12 : accent,
                                shape: const StadiumBorder()),
                          ),
                        ),
                      ),
                    ),
                    Material(
                      type: MaterialType.transparency,
                      child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (final (index, item) in items.indexed)
                              Expanded(child: _tab(index, item)),
                          ]),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Color _ink(int index) => !dark
      ? kInk
      : selected == index
          ? accent
          : Colors.white;

  Widget _tab(int index, MediaDockItem item) => Semantics(
        selected: selected == index,
        button: true,
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: () {
            FocusManager.instance.primaryFocus?.unfocus();
            onSelect(index);
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 5),
            child:
                Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(selected == index ? item.activeIcon : item.icon,
                  color: _ink(index), size: 24),
              SizedBox(
                  height: 17,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(item.label,
                        maxLines: 1,
                        style: TextStyle(
                          color: _ink(index),
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        )),
                  )),
            ]),
          ),
        ),
      );
}
