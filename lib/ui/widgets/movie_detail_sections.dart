import 'package:google_fonts/google_fonts.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:zuno/models/movie.dart';
import 'package:zuno/models/title_extras.dart';
import 'package:zuno/services/movie_stream_service.dart';
import 'movie_detail_actions.dart';
import 'movie_theme.dart';
import 'tv_focus_wrapper.dart';

const _panel = Color(0xff1c1c1e);
const _muted = TextStyle(color: Colors.white60, fontSize: 13, height: 1.3);
final _heading = GoogleFonts.figtree(
    color: Colors.white,
    fontSize: 20,
    fontWeight: FontWeight.w700,
    letterSpacing: -.45);
const _inset = EdgeInsets.symmetric(horizontal: movieGutter);

Widget _image(String url, {IconData fallback = Icons.movie_outlined}) {
  final blank = ColoredBox(
      color: _panel,
      child: Center(child: Icon(fallback, color: Colors.white38, size: 32)));
  return url.isEmpty
      ? blank
      : CachedNetworkImage(
          imageUrl: url,
          fit: BoxFit.cover,
          placeholder: (_, __) => blank,
          errorWidget: (_, __, ___) => blank);
}

class DetailRail extends StatelessWidget {
  const DetailRail(
      {super.key,
      required this.title,
      required this.width,
      required this.height,
      required this.count,
      required this.item,
      this.onTitle});
  final String title;
  final double width, height;
  final int count;
  final Widget Function(int) item;
  final VoidCallback? onTitle;

  @override
  Widget build(BuildContext context) =>
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
            padding: _inset,
            child: InkWell(
                onTap: onTitle ??
                    () => showModalBottomSheet<void>(
                          context: context,
                          backgroundColor: Colors.black,
                          isScrollControlled: true,
                          useSafeArea: true,
                          showDragHandle: true,
                          builder: (_) => FractionallySizedBox(
                              heightFactor: .8,
                              child: SafeArea(
                                  child: Column(children: [
                                Text(title, style: _heading),
                                Expanded(
                                    child: GridView.builder(
                                  padding: const EdgeInsets.all(movieGutter),
                                  itemCount: count,
                                  gridDelegate:
                                      SliverGridDelegateWithMaxCrossAxisExtent(
                                          maxCrossAxisExtent: width * 1.55,
                                          mainAxisExtent: height,
                                          crossAxisSpacing: 12,
                                          mainAxisSpacing: 16),
                                  itemBuilder: (_, index) => Center(
                                      child: SizedBox(
                                          width: width,
                                          height: height,
                                          child: item(index))),
                                )),
                              ]))),
                        ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Text(title, style: _heading),
                  Icon(
                      onTitle == null
                          ? Icons.chevron_right_rounded
                          : Icons.unfold_more_rounded,
                      size: 21,
                      color: Colors.white54)
                ]))),
        const SizedBox(height: 12),
        SizedBox(
            height: height,
            child: ListView.separated(
                padding: _inset,
                scrollDirection: Axis.horizontal,
                itemCount: count,
                separatorBuilder: (_, __) => const SizedBox(width: 12),
                itemBuilder: (_, i) => SizedBox(width: width, child: item(i)))),
      ]);
}

class DetailTile extends StatelessWidget {
  const DetailTile(
      {super.key,
      required this.url,
      required this.onTap,
      required this.title,
      this.subtitle,
      this.poster = false});
  final String url, title;
  final String? subtitle;
  final VoidCallback onTap;
  final bool poster;
  @override
  Widget build(BuildContext context) => Semantics(
      button: true,
      label: title,
      child: TVFocusWrapper(
          onTap: onTap,
          borderRadius: BorderRadius.circular(13),
          focusColor: movieAccent,
          child: ClipRRect(
              borderRadius: BorderRadius.circular(13),
              child: Stack(fit: StackFit.expand, children: [
                _image(url),
                if (!poster || url.isEmpty)
                  DecoratedBox(
                      decoration: const BoxDecoration(
                          gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [Colors.transparent, Colors.black87],
                              stops: [.32, 1])),
                      child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                              mainAxisAlignment: MainAxisAlignment.end,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(title,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.w600,
                                        fontSize: 15)),
                                if (subtitle != null)
                                  Row(children: [
                                    const Icon(Icons.play_arrow_rounded,
                                        color: Colors.white, size: 16),
                                    Expanded(
                                        child: Text(subtitle!,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: _muted))
                                  ]),
                              ]))),
              ]))));
}

class MovieDetailSections extends StatelessWidget {
  const MovieDetailSections(
      {super.key,
      required this.title,
      required this.description,
      required this.genres,
      required this.extras,
      required this.info,
      required this.videos,
      required this.cast,
      required this.sources,
      required this.selected,
      required this.onSelect,
      required this.related,
      this.episodes});
  final String title, description, genres;
  final TitleExtras extras;
  final Map<String, String> info;
  final List<MovieTrailer> videos;
  final List<CastMember> cast;
  final List<StreamSource> sources;
  final int selected;
  final ValueChanged<int> onSelect;
  final Widget? related, episodes;

  Widget _block(String label, Widget content) => Padding(
      padding: _inset,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(label, style: _heading),
        const SizedBox(height: 12),
        content
      ]));

  Widget _info(Map<String, String?> data) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 14,
          children: [
            for (final entry in data.entries)
              if (entry.value?.isNotEmpty == true)
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(entry.key,
                      style: const TextStyle(
                          fontSize: 13, fontWeight: FontWeight.w500)),
                  const SizedBox(height: 3),
                  Text(entry.value!, style: _muted)
                ]),
          ]);

  Widget _videos(BuildContext context, String name, List<MovieTrailer> items) =>
      DetailRail(
          title: name,
          width: MediaQuery.sizeOf(context).width.clamp(300, 540) * .62,
          height: MediaQuery.sizeOf(context).width.clamp(300, 540) * .43,
          count: items.length,
          item: (i) {
            final clip = items[i];
            return DetailTile(
                url: 'https://i.ytimg.com/vi/${clip.key}/hqdefault.jpg',
                title: clip.name,
                subtitle: clip.type,
                onTap: () async {
                  final opened = await launchUrl(Uri.parse(clip.youtubeUrl),
                      mode: LaunchMode.externalApplication);
                  if (!opened && context.mounted)
                    ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Could not open video')));
                });
          });

  @override
  Widget build(BuildContext context) {
    final people = <TitleCredit>[
      for (final actor in cast)
        (
          name: actor.name,
          role: actor.character ?? '',
          photo: actor.profileUrl
        ),
      ...extras.crew,
    ];
    final clips = videos.where((v) => v.site == 'YouTube' && v.key.isNotEmpty);
    bool trailer(MovieTrailer v) =>
        ['trailer', 'teaser'].contains(v.type.toLowerCase());
    final trailers = clips.where(trailer).toList();
    final bonus = clips.where((v) => !trailer(v)).toList();
    final visibleSources = <int>{0, 1, selected < 3 ? 2 : selected}
        .where((index) => index < sources.length);
    return Padding(
        padding: const EdgeInsets.only(top: 16, bottom: 20),
        child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 30,
            children: [
              if (episodes != null) episodes!,
              if (trailers.isNotEmpty) _videos(context, 'Trailers', trailers),
              if (bonus.isNotEmpty) _videos(context, 'Bonus Content', bonus),
              if (related != null) related!,
              if (sources.isNotEmpty)
                _block(
                    'How to Watch',
                    Column(spacing: 9, children: [
                      for (final index in visibleSources)
                        Material(
                            color: _panel,
                            borderRadius: BorderRadius.circular(14),
                            clipBehavior: Clip.antiAlias,
                            child: ListTile(
                              onTap: () => onSelect(index),
                              leading: const DecoratedBox(
                                  decoration: BoxDecoration(
                                      color: Colors.black,
                                      borderRadius: BorderRadius.all(
                                          Radius.circular(10))),
                                  child: SizedBox.square(
                                      dimension: 46,
                                      child: Icon(Icons.ondemand_video_rounded,
                                          color: Colors.white))),
                              title: Text(sources[index].name,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                      color: Colors.white)),
                              subtitle:
                                  Text(sources[index].quality, style: _muted),
                              trailing: index == selected
                                  ? const Icon(Icons.check_rounded,
                                      color: movieAccent)
                                  : null,
                            )),
                      if (sources.length > 3)
                        TextButton(
                            onPressed: () async {
                              final next = await showModalBottomSheet<int>(
                                  context: context,
                                  backgroundColor: _panel,
                                  showDragHandle: true,
                                  builder: (sheet) => SafeArea(
                                          child: ListView.builder(
                                        itemCount: sources.length,
                                        itemBuilder: (_, i) => ListTile(
                                          title: Text(sources[i].name,
                                              style: const TextStyle(
                                                  color: Colors.white)),
                                          subtitle: Text(sources[i].quality,
                                              style: _muted),
                                          trailing: i == selected
                                              ? const Icon(Icons.check,
                                                  color: movieAccent)
                                              : null,
                                          onTap: () => Navigator.pop(sheet, i),
                                        ),
                                      )));
                              if (next != null && context.mounted)
                                onSelect(next);
                            },
                            child: const Text('All sources',
                                style: TextStyle(color: movieAccent))),
                    ])),
              if (people.isNotEmpty)
                DetailRail(
                    title: 'Cast & Crew',
                    width: 98,
                    height: 100 + MediaQuery.textScalerOf(context).scale(58),
                    count: people.length,
                    item: (i) {
                      final actor = people[i];
                      return Column(children: [
                        ClipOval(
                            child: SizedBox.square(
                                dimension: 96,
                                child: _image(actor.photo,
                                    fallback: Icons.person_rounded))),
                        const SizedBox(height: 7),
                        Text(actor.name,
                            textAlign: TextAlign.center,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 13, height: 1.2)),
                        if (actor.role.isNotEmpty)
                          Text(actor.role,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: _muted),
                      ]);
                    }),
              _block(
                  'About',
                  Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                          color: _panel,
                          borderRadius: BorderRadius.circular(14)),
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(title, style: _heading),
                            if (genres.isNotEmpty)
                              Text(genres.toUpperCase(), style: _muted),
                            if (description.isNotEmpty) ...[
                              const SizedBox(height: 18),
                              DetailSummary(description, lines: 4)
                            ],
                          ]))),
              _block(
                  'Information',
                  _info({
                    ...info,
                    'Rated (US)': extras.rating,
                    'Region of Origin': extras.country
                  })),
              if (extras.language?.isNotEmpty == true ||
                  extras.spoken?.isNotEmpty == true)
                _block(
                    'Languages',
                    _info({
                      'Original Language': extras.language,
                      'Spoken Languages': extras.spoken
                    })),
            ]));
  }
}
