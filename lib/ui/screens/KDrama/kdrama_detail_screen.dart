import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:palette_generator/palette_generator.dart';
import 'package:share_plus/share_plus.dart';
import 'package:zuno/models/kdrama_models.dart';
import 'package:zuno/services/kdrama_service.dart';
import 'package:zuno/ui/screens/KDrama/kdrama_home_controller.dart';
import 'package:zuno/ui/screens/KDrama/kdrama_player_screen.dart';
import 'package:zuno/ui/widgets/series_showcase.dart';
import 'package:zuno/ui/widgets/movie_theme.dart';

class KdramaDetailScreen extends StatefulWidget {
  final KdramaItem item;

  const KdramaDetailScreen({super.key, required this.item});

  @override
  State<KdramaDetailScreen> createState() => _KdramaDetailScreenState();
}

class _KdramaDetailScreenState extends State<KdramaDetailScreen> {
  late final KdramaHomeController _controller =
      Get.isRegistered<KdramaHomeController>()
          ? Get.find<KdramaHomeController>()
          : Get.put(KdramaHomeController());

  KdramaService get _service => _controller.service;

  KdramaDetail? _detail;
  List<KdramaEpisode> _episodes = [];
  int _selectedSeason = 1;
  bool _isLoading = true;
  bool _loadingEpisodes = false;
  bool _expandSynopsis = false;
  Color _tint = const Color(0xFF14151A);

  @override
  void initState() {
    super.initState();
    _tintFromArtwork();
    _loadDetail();
  }

  Future<void> _tintFromArtwork() async {
    final art = widget.item.backdropUrl.isNotEmpty
        ? widget.item.backdropUrl
        : widget.item.posterUrl;
    if (art.isEmpty) return;
    try {
      final palette = await PaletteGenerator.fromImageProvider(
        CachedNetworkImageProvider(art),
        size: const Size(48, 72),
        maximumColorCount: 8,
      );
      final color =
          palette.darkMutedColor?.color ?? palette.dominantColor?.color;
      if (mounted && color != null) {
        setState(() {
          _tint = Color.alphaBlend(const Color(0xC8070709), color);
        });
      }
    } catch (_) {}
  }

  Future<void> _loadDetail() async {
    setState(() => _isLoading = true);
    try {
      final detail = await _service.getDramaDetail(
        widget.item.id,
        tmdbId: widget.item.tmdbId,
        season: _selectedSeason,
      );
      if (!mounted) return;
      setState(() {
        _detail = detail;
        _episodes = detail.episodes;
        _isLoading = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _selectSeason(int season) async {
    if (_selectedSeason == season) return;
    final tmdbId = _detail?.item.tmdbId ?? widget.item.tmdbId;
    setState(() {
      _selectedSeason = season;
      _loadingEpisodes = true;
    });
    if (tmdbId != null && tmdbId > 0) {
      try {
        final eps = await _service.getSeasonEpisodes(tmdbId, season);
        if (!mounted) return;
        setState(() {
          _episodes = eps;
          _loadingEpisodes = false;
        });
      } catch (_) {
        if (mounted) {
          setState(() => _loadingEpisodes = false);
        }
      }
    } else {
      setState(() => _loadingEpisodes = false);
    }
  }

  void _playEpisode(KdramaEpisode episode, {String? localFilePath}) {
    final item = _detail?.item ?? widget.item;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => KdramaPlayerScreen(
          drama: item,
          episode: episode,
          detail: _detail,
          episodes: _episodes,
          localFilePath: localFilePath,
        ),
      ),
    );
  }

  Future<void> _handleDownload(KdramaEpisode episode) async {
    final item = _detail?.item ?? widget.item;
    final key = _controller.downloadKey(
      item.id,
      episode.seasonNumber,
      episode.episodeNumber,
    );

    if (_controller.isDownloading(
        item.id, episode.seasonNumber, episode.episodeNumber)) {
      _controller.cancelDownload(
        item.id,
        episode.seasonNumber,
        episode.episodeNumber,
      );
      return;
    }

    final existingPath = _controller.getDownloadedPath(
      item.id,
      episode.seasonNumber,
      episode.episodeNumber,
    );
    if (existingPath != null) {
      _playEpisode(episode, localFilePath: existingPath);
      return;
    }

    try {
      final savedPath = await _controller.downloadEpisode(
        item,
        episode,
        imdbId: _detail?.imdbId,
      );
      if (savedPath != null && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: moviePanel,
            content: Text(
              'Downloaded Episode ${episode.episodeNumber}',
              style: const TextStyle(color: movieInk),
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted && !_controller.downloadProgress.containsKey(key)) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: moviePanel,
            content: Text(
              'Download failed: $e',
              style: const TextStyle(color: movieInk),
            ),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final item = _detail?.item ?? widget.item;
    final backdrop =
        item.backdropUrl.isNotEmpty ? item.backdropUrl : item.posterUrl;
    final overview = item.overview ?? '';
    final seasonCount = _detail?.numberOfSeasons ?? 1;

    return Theme(
      data: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: movieBackground,
        colorScheme: const ColorScheme.dark(
          primary: dramaAccent,
          secondary: Color(0xff683b49),
          surface: movieSurface,
        ),
      ),
      child: Scaffold(
        backgroundColor: movieBackground,
        body: CustomScrollView(
          physics: const BouncingScrollPhysics(),
          slivers: [
            SliverToBoxAdapter(
              child: _buildHero(context, item, backdrop),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding:
                    const EdgeInsets.fromLTRB(movieGutter, 16, movieGutter, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildActionRow(item),
                    if (overview.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      GestureDetector(
                        onTap: () =>
                            setState(() => _expandSynopsis = !_expandSynopsis),
                        child: Text(
                          overview,
                          maxLines: _expandSynopsis ? null : 4,
                          overflow: _expandSynopsis
                              ? TextOverflow.visible
                              : TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: movieMuted,
                            fontSize: 13.5,
                            height: 1.48,
                          ),
                        ),
                      ),
                    ],
                    if ((_detail?.genres ?? const []).isNotEmpty) ...[
                      const SizedBox(height: 14),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final g in _detail!.genres)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: movieSurface,
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(color: movieOutline),
                              ),
                              child: Text(
                                g,
                                style: const TextStyle(
                                  color: movieInk,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 22),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('Episodes', style: movieSectionTitle(size: 20)),
                        if (_episodes.isNotEmpty)
                          Text(
                            '${_episodes.length} eps',
                            style: const TextStyle(
                              color: movieMuted,
                              fontSize: 13,
                            ),
                          ),
                      ],
                    ),
                    if (seasonCount > 1) ...[
                      const SizedBox(height: 10),
                      SizedBox(
                        height: 36,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: seasonCount,
                          separatorBuilder: (_, __) => const SizedBox(width: 8),
                          itemBuilder: (_, i) {
                            final season = i + 1;
                            final selected = _selectedSeason == season;
                            return ChoiceChip(
                              label: Text('Season $season'),
                              selected: selected,
                              selectedColor: dramaAccent,
                              backgroundColor: movieSurface,
                              side: const BorderSide(color: movieOutline),
                              labelStyle: TextStyle(
                                color: selected ? Colors.black : movieInk,
                                fontWeight: FontWeight.w600,
                                fontSize: 12,
                              ),
                              onSelected: (_) => _selectSeason(season),
                            );
                          },
                        ),
                      ),
                    ],
                    const SizedBox(height: 12),
                  ],
                ),
              ),
            ),
            if (_isLoading || _loadingEpisodes)
              const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.symmetric(vertical: 36),
                  child: Center(
                    child: CircularProgressIndicator(color: dramaAccent),
                  ),
                ),
              )
            else if (_episodes.isEmpty)
              const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.symmetric(
                      horizontal: movieGutter, vertical: 24),
                  child: Text(
                    'No episodes available for this season.',
                    style: TextStyle(color: movieMuted, fontSize: 14),
                  ),
                ),
              )
            else
              SliverList(
                delegate: SliverChildBuilderDelegate(
                  (context, index) => _buildEpisodeTile(
                    item,
                    _episodes[index],
                    backdrop,
                  ),
                  childCount: _episodes.length,
                ),
              ),
            if ((_detail?.similar ?? const []).isNotEmpty)
              SliverToBoxAdapter(
                child: _buildSimilarRail(_detail!.similar),
              ),
            SliverToBoxAdapter(
              child:
                  SizedBox(height: 28 + MediaQuery.paddingOf(context).bottom),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHero(BuildContext context, KdramaItem item, String backdrop) {
    final poster = item.posterUrl;
    final facts = [
      if (item.year.isNotEmpty) item.year,
      if (item.voteAverage > 0) '★ ${item.ratingText}',
      if (_detail?.status?.isNotEmpty == true) _detail!.status!,
      if (item.originalLanguage.isNotEmpty) item.originalLanguage.toUpperCase(),
    ].join('  ·  ');
    final subtitle =
        item.originalTitle == item.title ? '' : item.originalTitle ?? '';
    return SeriesDetailArtwork(
        style: SeriesStyle.drama,
        tint: _tint,
        poster: poster,
        banner: backdrop,
        title: item.title,
        subtitle: subtitle,
        facts: facts,
        action: SeriesButton(Icons.ios_share_rounded, 'Share', () {
          final url = item.tmdbId != null
              ? 'https://www.themoviedb.org/tv/${item.tmdbId}'
              : item.detailUrl ?? item.title;
          Share.share('${item.title} — $url');
        }));
  }

  Widget _buildActionRow(KdramaItem item) {
    return Row(
      children: [
        Expanded(
          child: Obx(() {
            final historyEntry = _controller.getHistoryFor(item.id);
            KdramaEpisode? targetEp;
            if (_episodes.isNotEmpty) {
              if (historyEntry != null &&
                  historyEntry.season == _selectedSeason) {
                targetEp = _episodes.firstWhere(
                  (e) => e.episodeNumber == historyEntry.episode,
                  orElse: () => _episodes.first,
                );
              } else {
                targetEp = _episodes.first;
              }
            }
            return SizedBox(
              height: 46,
              child: ElevatedButton.icon(
                onPressed:
                    targetEp == null ? null : () => _playEpisode(targetEp!),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: Colors.black,
                  disabledBackgroundColor: moviePanel,
                  shape: const StadiumBorder(),
                ),
                icon: const Icon(Icons.play_arrow_rounded, size: 24),
                label: Text(
                  targetEp == null
                      ? 'No episodes'
                      : (historyEntry != null
                          ? 'Resume E${targetEp.episodeNumber}'
                          : 'Play E${targetEp.episodeNumber}'),
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                  ),
                ),
              ),
            );
          }),
        ),
        const SizedBox(width: 12),
        Obx(() {
          final saved = _controller.isInWatchlist(item.id);
          return SizedBox(
            height: 46,
            child: OutlinedButton.icon(
              onPressed: () => _controller.toggleWatchlist(item),
              style: OutlinedButton.styleFrom(
                foregroundColor: saved ? dramaAccent : movieInk,
                side: BorderSide(
                  color: saved ? dramaAccent : movieOutline,
                ),
                shape: const StadiumBorder(),
              ),
              icon: Icon(
                saved ? Icons.bookmark_rounded : Icons.bookmark_border_rounded,
              ),
              label: Text(saved ? 'Saved' : 'My List'),
            ),
          );
        }),
      ],
    );
  }

  Widget _buildEpisodeTile(
    KdramaItem drama,
    KdramaEpisode ep,
    String fallbackBackdrop,
  ) {
    final thumb = ep.stillUrl.isNotEmpty ? ep.stillUrl : fallbackBackdrop;
    final key = _controller.downloadKey(
      drama.id,
      ep.seasonNumber,
      ep.episodeNumber,
    );

    return InkWell(
      onTap: () => _playEpisode(ep),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: movieGutter,
          vertical: 8,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: SizedBox(
                width: 122,
                height: 70,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (thumb.isNotEmpty)
                      CachedNetworkImage(
                        imageUrl: thumb,
                        fit: BoxFit.cover,
                        errorWidget: (_, __, ___) =>
                            Container(color: movieSurface),
                      )
                    else
                      Container(color: movieSurface),
                    const Center(
                      child: CircleAvatar(
                        radius: 16,
                        backgroundColor: Colors.black54,
                        child: Icon(
                          Icons.play_arrow_rounded,
                          color: Colors.white,
                          size: 20,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'E${ep.episodeNumber} · ${ep.title}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: movieInk,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (ep.airDate != null && ep.airDate!.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      ep.airDate!,
                      style: const TextStyle(
                        color: movieMuted,
                        fontSize: 11.5,
                      ),
                    ),
                  ],
                  if (ep.overview != null && ep.overview!.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Text(
                      ep.overview!,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: movieMuted,
                        fontSize: 12,
                        height: 1.3,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 6),
            Obx(() {
              final progress = _controller.downloadProgress[key];
              final downloaded = _controller.isDownloaded(
                drama.id,
                ep.seasonNumber,
                ep.episodeNumber,
              );

              if (progress != null) {
                return IconButton(
                  tooltip: 'Cancel download',
                  onPressed: () => _handleDownload(ep),
                  icon: SizedBox(
                    width: 26,
                    height: 26,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        CircularProgressIndicator(
                          value: progress > 0 ? progress : null,
                          strokeWidth: 2.4,
                          color: dramaAccent,
                        ),
                        Text(
                          progress > 0 ? '${(progress * 100).round()}' : '',
                          style: const TextStyle(
                            color: movieInk,
                            fontSize: 8.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }

              return IconButton(
                tooltip: downloaded ? 'Play offline' : 'Download episode',
                onPressed: () => _handleDownload(ep),
                icon: Icon(
                  downloaded
                      ? Icons.download_done_rounded
                      : Icons.download_rounded,
                  color: downloaded ? dramaAccent : movieMuted,
                ),
              );
            }),
          ],
        ),
      ),
    );
  }

  Widget _buildSimilarRail(List<KdramaItem> similar) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(movieGutter, 20, movieGutter, 10),
          child: Text('More Like This', style: movieSectionTitle(size: 20)),
        ),
        SizedBox(
          height: 196,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: movieGutter),
            itemCount: similar.length,
            separatorBuilder: (_, __) => const SizedBox(width: 10),
            itemBuilder: (_, i) {
              final other = similar[i];
              return GestureDetector(
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => KdramaDetailScreen(item: other),
                  ),
                ),
                child: SizedBox(
                  width: 110,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(movieTileRadius),
                        child: AspectRatio(
                          aspectRatio: 2 / 3,
                          child: other.posterUrl.isNotEmpty
                              ? CachedNetworkImage(
                                  imageUrl: other.posterUrl,
                                  fit: BoxFit.cover,
                                  errorWidget: (_, __, ___) =>
                                      Container(color: movieSurface),
                                )
                              : Container(color: movieSurface),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        other.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: movieInk,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}
