import 'dart:ui' show ImageFilter, TileMode;
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

import 'motion.dart';

/// The cover and backdrop share the same cached, downsampled image.
class FeaturedHeader extends StatelessWidget {
  const FeaturedHeader({
    super.key, required this.title, required this.imageUrl, required this.meta,
    this.detail = '', this.actions = const [], this.play, this.shuffle,
  });

  final String title, imageUrl, meta, detail;
  final List<Widget> actions;
  final VoidCallback? play, shuffle;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final side = (media.size.width * .47).clamp(120.0, media.orientation == Orientation.landscape ? 132.0 : 210.0);
    final scale = media.textScaler;
    final height = 56 + side + 54 + scale.scale(34) * 2.16 +
        (detail.isEmpty ? 0 : scale.scale(14) * 2.6 + 6) + scale.scale(12) * 1.3;
    const fallback = ColoredBox(color: Color(0xff304758),
      child: Center(child: Icon(Icons.music_note_rounded, size: 56, color: Colors.white70)));
    final image = imageUrl.isEmpty ? fallback : CachedNetworkImage(
      imageUrl: imageUrl, memCacheWidth: 560, fit: BoxFit.cover,
      fadeInDuration: media.disableAnimations ? Duration.zero : Motion.fast,
      errorWidget: (_, __, ___) => fallback,
    );
    return SliverAppBar(
      pinned: true, elevation: 0, scrolledUnderElevation: 0,
      toolbarHeight: 56,
      expandedHeight: height,
      backgroundColor: const Color(0xff19202a),
      foregroundColor: Colors.white,
      systemOverlayStyle: SystemUiOverlayStyle.light.copyWith(statusBarColor: Colors.transparent),
      iconTheme: const IconThemeData(color: Colors.white),
      actionsIconTheme: const IconThemeData(color: Colors.white),
      leading: IconButton(
        tooltip: MaterialLocalizations.of(context).backButtonTooltip,
        onPressed: () => Navigator.maybePop(context),
        icon: const Icon(Icons.arrow_back_rounded, size: 23),
      ),
      actions: actions,
      title: Builder(builder: (context) {
        final bar = context.dependOnInheritedWidgetOfExactType<FlexibleSpaceBarSettings>()!;
        return AnimatedOpacity(
          opacity: bar.currentExtent < bar.minExtent + 24 ? 1 : 0,
          duration: media.disableAnimations ? Duration.zero : Motion.fast,
          child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w500)),
        );
      }),
      flexibleSpace: FlexibleSpaceBar(
        collapseMode: media.disableAnimations ? CollapseMode.none : CollapseMode.parallax,
        background: Stack(fit: StackFit.expand, children: [
          RepaintBoundary(child: ClipRect(child: ImageFiltered(
            imageFilter: ImageFilter.blur(sigmaX: 32, sigmaY: 32, tileMode: TileMode.clamp),
            child: image))),
          const DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(
            begin: Alignment.topCenter, end: Alignment.bottomCenter,
            colors: [Color(0x99081119), Color(0x55091018), Color(0xDE111015)],
            stops: [0, .45, 1],
          ))),
          Padding(padding: EdgeInsets.fromLTRB(18, media.padding.top + 64, 18, 16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                ClipRRect(borderRadius: BorderRadius.circular(6),
                  child: SizedBox.square(dimension: side, child: image)),
                const Spacer(),
                if (shuffle != null) IconButton(
                  tooltip: 'shuffle'.tr, color: Colors.white,
                  icon: const Icon(Icons.shuffle_rounded), onPressed: shuffle),
                if (play != null) PressScale(child: IconButton.filled(
                  style: IconButton.styleFrom(backgroundColor: Colors.white, foregroundColor: Colors.black),
                  tooltip: 'play'.tr, icon: const Icon(Icons.play_arrow_rounded, size: 30), onPressed: play)),
              ]),
              const SizedBox(height: 14),
              Text(title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(
                fontSize: 34, height: 1.08, letterSpacing: -.95, color: Colors.white, fontWeight: FontWeight.w400)),
              if (detail.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(detail, maxLines: 2, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 14, height: 1.3, color: Color(0xffeeeeef))),
              ],
              const Spacer(),
              Text(meta.toUpperCase(), maxLines: 1, overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white70, fontSize: 12, height: 1.25, letterSpacing: .8)),
            ]),
          ),
        ]),
      ),
    );
  }
}
