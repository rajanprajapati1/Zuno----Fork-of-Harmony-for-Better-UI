import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../utils/brand.dart';
import 'frosted_surface.dart';
import 'motion.dart';

/// One persistent title for a music detail page. Scrolling content can pass
/// behind the bar without a second title or a scroll-position listener.
class CollectionBar extends StatelessWidget {
  const CollectionBar(this.title,
      {super.key, this.art, this.subtitle, this.trailing});
  final String title;
  final Widget? art;
  final String? subtitle;
  final Widget? trailing;

  static double inset(BuildContext context) =>
      MediaQuery.paddingOf(context).top + 80;

  @override
  Widget build(BuildContext context) {
    final ink = Theme.of(context).colorScheme.onSurface;
    final surface = Theme.of(context).scaffoldBackgroundColor;
    final statusHeight = MediaQuery.paddingOf(context).top;
    return DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [surface, surface.withValues(alpha: 0)],
            stops: [(statusHeight + 6) / inset(context), 1],
          ),
        ),
        child: SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 8),
            child: FrostedSurface(
              radius: 26,
              opacity: .88,
              child: SizedBox(
                height: 62,
                child: Row(children: [
                  IconButton(
                    tooltip:
                        MaterialLocalizations.of(context).backButtonTooltip,
                    onPressed: () => Navigator.of(context).maybePop(),
                    icon:
                        const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
                  ),
                  if (art != null) ...[art!, const SizedBox(width: 10)],
                  Expanded(
                      child: Semantics(
                          header: true,
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Flexible(
                                  child: Text(title,
                                      maxLines:
                                          subtitle?.isNotEmpty == true ? 1 : 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: headerFont(
                                          size: art == null ? 21 : 18,
                                          color: ink))),
                              if (subtitle?.isNotEmpty == true) ...[
                                const SizedBox(height: 3),
                                Flexible(
                                    child: Text(subtitle!,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                            color: ink.withValues(alpha: .65),
                                            fontSize: 13))),
                              ],
                            ],
                          ))),
                  if (trailing != null)
                    trailing!
                  else
                    const SizedBox(width: 16),
                ]),
              ),
            ),
          ),
        ));
  }
}

class CollectionPlayback extends StatelessWidget {
  const CollectionPlayback(
      {super.key, required this.play, required this.shuffle});
  final VoidCallback play;
  final VoidCallback shuffle;

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).brightness == Brightness.dark
        ? const Color(0xFFFF8299)
        : kAccent;
    Widget button(IconData icon, String label, VoidCallback action) => Expanded(
          child: PressScale(
              child: FrostedSurface(
            radius: 17,
            blur: 0,
            child: TextButton.icon(
              onPressed: action,
              style: TextButton.styleFrom(
                foregroundColor: accent,
                minimumSize: const Size(0, 48),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(17)),
                textStyle:
                    const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
              ),
              icon: Icon(icon, size: 23),
              label: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
          )),
        );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(children: [
        button(Icons.play_arrow_rounded, 'play'.tr.capitalizeFirst!, play),
        const SizedBox(width: 10),
        button(Icons.shuffle_rounded, 'shuffle'.tr.capitalizeFirst!, shuffle),
      ]),
    );
  }
}

class CollectionAction {
  const CollectionAction(this.icon, this.label, this.run) : primary = false;
  const CollectionAction.primary(this.icon, this.label, this.run)
      : primary = true;
  final bool primary;
  final IconData icon;
  final String label;
  final VoidCallback run;
}

class CollectionMenu extends StatelessWidget {
  const CollectionMenu(this.actions, {super.key});
  final List<CollectionAction> actions;

  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: MaterialLocalizations.of(context).moreButtonTooltip,
        icon: const Icon(Icons.more_horiz_rounded),
        onPressed: () async {
          final action = await showModalBottomSheet<CollectionAction>(
            context: context,
            useRootNavigator: true,
            backgroundColor: Colors.transparent,
            constraints: const BoxConstraints(maxWidth: 520),
            builder: (sheet) => SafeArea(
              minimum: const EdgeInsets.all(12),
              child: FrostedSurface(
                radius: 28,
                opacity: .92,
                child: ListView(
                  shrinkWrap: true,
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  children: [
                    for (final item in actions)
                      ListTile(
                        leading: Icon(item.icon,
                            color: Theme.of(sheet).colorScheme.onSurface),
                        title: Text(item.label),
                        onTap: () => Navigator.pop(sheet, item),
                      ),
                  ],
                ),
              ),
            ),
          );
          if (context.mounted) action?.run();
        },
      );
}
