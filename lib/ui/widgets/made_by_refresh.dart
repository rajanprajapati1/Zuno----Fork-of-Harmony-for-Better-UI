import 'dart:async';

import 'package:custom_refresh_indicator/custom_refresh_indicator.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// Reveals the app switcher when the home feed is pulled down from the top.
class MadeByRefresh extends StatefulWidget {
  const MadeByRefresh({
    super.key,
    required this.child,
    required this.isMovies,
    required this.onSwitch,
    required this.onSettings,
  });

  final Widget child;
  final bool isMovies;
  final VoidCallback onSwitch;
  final VoidCallback onSettings;

  @override
  State<MadeByRefresh> createState() => _MadeByRefreshState();
}

class _MadeByRefreshState extends State<MadeByRefresh> {
  Completer<void>? _panelResult;

  void _close() {
    final result = _panelResult;
    if (result != null && !result.isCompleted) {
      setState(() => result.complete());
    }
  }

  void _selectMode({required bool isMovies}) {
    _close();
    if (isMovies != widget.isMovies) widget.onSwitch();
  }

  @override
  void dispose() {
    final result = _panelResult;
    if (result != null && !result.isCompleted) result.complete();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.paddingOf(context).top;
    final panelHeight = topInset + 68;
    return CustomRefreshIndicator(
      offsetToArmed: 96,
      autoRebuild: false,
      notificationPredicate: (notification) =>
          notification.depth == 0 && notification.metrics.axis == Axis.vertical,
      onRefresh: () => (_panelResult = Completer<void>()).future,
      builder: (context, child, indicator) {
        return AnimatedBuilder(
          animation: indicator,
          child: child,
          builder: (context, child) {
            final height = panelHeight * indicator.value.clamp(0.0, 1.0);
            final isOpen =
                indicator.isLoading && _panelResult?.isCompleted == false;
            return Stack(
              clipBehavior: Clip.none,
              children: [
                Transform.translate(
                  offset: Offset(0, height),
                  child: child,
                ),
                if (isOpen)
                  Positioned.fill(
                    top: height,
                    child: ModalBarrier(
                      onDismiss: _close,
                      semanticsLabel: 'Close app switcher',
                    ),
                  ),
                if (height > 0)
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    height: height,
                    child: IgnorePointer(
                      ignoring: !isOpen,
                      child: ExcludeSemantics(
                        excluding: !isOpen,
                        child: ClipRect(
                          child: OverflowBox(
                            alignment: Alignment.topCenter,
                            minHeight: panelHeight,
                            maxHeight: panelHeight,
                            child: _buildPanel(topInset),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        );
      },
      child: widget.child,
    );
  }

  Widget _buildPanel(double topInset) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Colors.white, Color(0xFFF3F3F7)],
        ),
        border: Border(bottom: BorderSide(color: Colors.black12)),
      ),
      child: Padding(
        padding: EdgeInsets.only(top: topInset),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: _PanelTile(
                label: 'Music',
                asset: 'assets/icons/nav_music.svg',
                selected: !widget.isMovies,
                onPressed: () => _selectMode(isMovies: false),
              ),
            ),
            const VerticalDivider(width: 1, color: Colors.black12),
            Expanded(
              child: _PanelTile(
                label: 'Movies',
                asset: 'assets/icons/nav_movies.svg',
                selected: widget.isMovies,
                onPressed: () => _selectMode(isMovies: true),
              ),
            ),
            const VerticalDivider(width: 1, color: Colors.black12),
            Expanded(
              child: _PanelTile(
                label: 'Settings',
                asset: 'assets/icons/nav_settings.svg',
                onPressed: () {
                  _close();
                  widget.onSettings();
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PanelTile extends StatelessWidget {
  const _PanelTile({
    required this.label,
    required this.asset,
    required this.onPressed,
    this.selected,
  });

  final String label;
  final String asset;
  final VoidCallback onPressed;
  final bool? selected;

  @override
  Widget build(BuildContext context) {
    final isActive = selected == true;
    final foreground = isActive ? Theme.of(context).colorScheme.primary : Colors.black87;
    return Semantics(
      selected: selected,
      child: TextButton(
        onPressed: onPressed,
        style: TextButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          shape: const RoundedRectangleBorder(),
          foregroundColor: foreground,
          backgroundColor:
              isActive ? const Color(0x10D91E49) : Colors.transparent,
          textStyle: TextStyle(
            fontWeight: isActive ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SvgPicture.asset(
                asset,
                width: 22,
                height: 22,
                colorFilter: ColorFilter.mode(foreground, BlendMode.srcIn),
              ),
              const SizedBox(height: 6),
              Text(label),
            ],
          ),
        ),
      ),
    );
  }
}
