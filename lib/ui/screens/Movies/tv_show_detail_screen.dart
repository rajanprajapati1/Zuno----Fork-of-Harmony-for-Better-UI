import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:zuno/models/movie.dart';
import 'package:zuno/models/tv_show.dart';
import 'package:zuno/services/movie_stream_service.dart';
import 'package:zuno/services/tmdb_service.dart';
import 'package:zuno/ui/screens/Movies/video_player_screen.dart';
import 'package:zuno/ui/utils/brand.dart';
import 'package:zuno/ui/widgets/motion.dart';
import 'package:zuno/ui/widgets/tv_focus_wrapper.dart';

class TvShowDetailScreen extends StatefulWidget {
  final int tvId;
  const TvShowDetailScreen({super.key, required this.tvId});

  @override
  State<TvShowDetailScreen> createState() => _TvShowDetailScreenState();
}

class _TvShowDetailScreenState extends State<TvShowDetailScreen> {
  static const Color _bgColor = Color(0xFF0E0B0B);

  final TmdbService _tmdbService = Get.find<TmdbService>();
  late final MovieStreamService _streamService =
      Get.isRegistered<MovieStreamService>()
          ? Get.find<MovieStreamService>()
          : MovieStreamService();

  TvShowDetail? _detail;
  List<Episode> _episodes = [];
  int _selectedSeason = 1;
  int _selectedSourceIndex = 0;
  bool _isLoading = true;
  bool _isLoadingEpisodes = false;

  @override
  void initState() {
    super.initState();
    _streamService.ensureInitialized();
    _loadDetails();
  }

  Future<void> _loadDetails() async {
    try {
      final detail = await _tmdbService.getTvShowDetails(widget.tvId);
      if (!mounted) return;
      setState(() {
        _detail = detail;
        _isLoading = false;
        if (detail.seasons.isNotEmpty) {
          _selectedSeason = detail.seasons.first.seasonNumber;
        }
      });
      _loadEpisodes(_selectedSeason);
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _loadEpisodes(int seasonNumber) async {
    setState(() => _isLoadingEpisodes = true);
    try {
      final episodes =
          await _tmdbService.getSeasonEpisodes(widget.tvId, seasonNumber);
      if (!mounted) return;
      setState(() {
        _episodes = episodes;
        _isLoadingEpisodes = false;
      });
    } catch (e) {
      if (mounted) setState(() => _isLoadingEpisodes = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bgColor,
      body: _isLoading
          ? const Center(
              child: CircularProgressIndicator(color: kAccent),
            )
          : _detail == null
              ? const Center(
                  child: Text(
                    'Failed to load',
                    style: TextStyle(color: Colors.white),
                  ),
                )
              : _buildContent(context),
    );
  }

  Widget _buildContent(BuildContext context) {
    final detail = _detail!;
    final show = detail.show;
    final previewEp = _episodes.isNotEmpty ? _episodes.first : null;
    final sources = _streamService.getTvSources(
      widget.tvId,
      previewEp?.seasonNumber ?? _selectedSeason,
      previewEp?.episodeNumber ?? 1,
      imdbId: detail.imdbId,
    );

    return CustomScrollView(
      slivers: [
        // Backdrop
        SliverAppBar(
          expandedHeight: 280,
          pinned: true,
          backgroundColor: _bgColor,
          leading: TVFocusWrapper(
            onTap: () => Navigator.pop(context),
            borderRadius: BorderRadius.circular(20),
            focusColor: kAccent,
            child: Container(
              margin: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.black54,
                borderRadius: BorderRadius.circular(20),
              ),
              child: const Icon(Icons.arrow_back, color: Colors.white),
            ),
          ),
          flexibleSpace: FlexibleSpaceBar(
            background: Stack(
              fit: StackFit.expand,
              children: [
                if (show.backdropUrl.isNotEmpty)
                  CachedNetworkImage(
                    imageUrl: show.backdropUrl,
                    fit: BoxFit.cover,
                  ),
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.transparent,
                        _bgColor.withValues(alpha: 0.82),
                        _bgColor,
                      ],
                      stops: const [0.3, 0.78, 1.0],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),

        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Title
                Text(
                  show.name,
                  style: headerFont(size: 30, color: Colors.white),
                ).appear(index: 0),
                const SizedBox(height: 8),

                // Tagline
                if (detail.tagline != null && detail.tagline!.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      detail.tagline!,
                      style: TextStyle(
                        color: Colors.grey[400],
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                  ).appear(index: 1),

                // Meta
                Wrap(
                  spacing: 12,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (show.voteAverage > 0)
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: const Color(0xFF21D07A),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.star,
                                color: Colors.white, size: 14),
                            const SizedBox(width: 3),
                            Text(
                              show.ratingText,
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                      ),
                    if (show.year.isNotEmpty)
                      Text(
                        show.year,
                        style: TextStyle(color: Colors.grey[400], fontSize: 14),
                      ),
                    if (detail.numberOfSeasons != null)
                      Text(
                        '${detail.numberOfSeasons} Season${detail.numberOfSeasons! > 1 ? 's' : ''}',
                        style: TextStyle(color: Colors.grey[400], fontSize: 14),
                      ),
                  ],
                ).appear(index: 2),
                const SizedBox(height: 12),

                // Genres
                if (detail.genres.isNotEmpty)
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: detail.genres.map((g) {
                      final genre = g as Genre;
                      return Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          color: kSheetSurface,
                          border: Border.all(
                              color: Colors.white.withValues(alpha: 0.12)),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          genre.name,
                          style: const TextStyle(
                              color: Colors.white, fontSize: 12),
                        ),
                      );
                    }).toList(),
                  ).appear(index: 3),
                const SizedBox(height: 18),

                // Play + Watchlist Row
                Row(
                  children: [
                    if (_episodes.isNotEmpty) ...[
                      Expanded(
                        child: PressScale(
                          child: TVFocusWrapper(
                            onTap: () => _playEpisode(_episodes.first),
                            borderRadius: BorderRadius.circular(12),
                            focusColor: kAccent,
                            child: Container(
                              padding:
                                  const EdgeInsets.symmetric(vertical: 14),
                              decoration: BoxDecoration(
                                gradient: const LinearGradient(
                                  colors: [kAccent, kAccentDeep],
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                ),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: const Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(Icons.play_arrow_rounded,
                                      color: Colors.white, size: 26),
                                  SizedBox(width: 8),
                                  Text(
                                    'Play',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 16,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                    ],
                    Obx(() {
                      final inWatchlist =
                          _streamService.isInWatchlist(show.id, isTv: true);
                      return PressScale(
                        child: TVFocusWrapper(
                          onTap: () => _toggleWatchlist(show),
                          borderRadius: BorderRadius.circular(12),
                          focusColor: kAccent,
                          child: Container(
                            width: _episodes.isEmpty ? null : 52,
                            height: 52,
                            padding: _episodes.isEmpty
                                ? const EdgeInsets.symmetric(horizontal: 18)
                                : EdgeInsets.zero,
                            decoration: BoxDecoration(
                              color: inWatchlist
                                  ? kAccent.withValues(alpha: 0.18)
                                  : kSheetSurface,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: inWatchlist
                                    ? kAccent
                                    : Colors.white.withValues(alpha: 0.12),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                PopSwitcher(
                                  child: Icon(
                                    inWatchlist
                                        ? Icons.bookmark_rounded
                                        : Icons.bookmark_border_rounded,
                                    key: ValueKey(inWatchlist),
                                    color: inWatchlist ? kAccent : Colors.white,
                                    size: 24,
                                  ),
                                ),
                                if (_episodes.isEmpty) ...[
                                  const SizedBox(width: 8),
                                  Text(
                                    inWatchlist
                                        ? 'In Watchlist'
                                        : 'Add to Watchlist',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      );
                    }),
                  ],
                ).appear(index: 4),
                const SizedBox(height: 18),

                // Servers / Sources Selector
                if (sources.isNotEmpty) ...[
                  Text(
                    'Servers / Sources',
                    style: sectionFont(size: 16, color: Colors.white),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    height: 38,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: sources.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 8),
                      itemBuilder: (context, index) {
                        final src = sources[index];
                        final selected = index == _selectedSourceIndex;
                        return TVFocusWrapper(
                          onTap: () =>
                              setState(() => _selectedSourceIndex = index),
                          borderRadius: BorderRadius.circular(20),
                          focusColor: kAccent,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 14, vertical: 8),
                            decoration: BoxDecoration(
                              color: selected ? kAccent : kSheetSurface,
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: selected
                                    ? kAccent
                                    : Colors.white.withValues(alpha: 0.12),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  src.name,
                                  style: TextStyle(
                                    color: selected
                                        ? Colors.white
                                        : Colors.white70,
                                    fontSize: 12.5,
                                    fontWeight: selected
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  src.quality,
                                  style: TextStyle(
                                    color: selected
                                        ? Colors.white.withValues(alpha: 0.9)
                                        : Colors.grey[500],
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 20),
                ],

                // Overview
                if (show.overview != null && show.overview!.isNotEmpty) ...[
                  Text(
                    show.overview!,
                    style: TextStyle(
                      color: Colors.grey[300],
                      fontSize: 14,
                      height: 1.5,
                    ),
                  ),
                  const SizedBox(height: 20),
                ],

                // Season selector
                if (detail.seasons.length > 1) ...[
                  Text(
                    'Seasons',
                    style: sectionFont(size: 19, color: Colors.white),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    height: 40,
                    child: ListView.builder(
                      scrollDirection: Axis.horizontal,
                      itemCount: detail.seasons.length,
                      itemBuilder: (context, index) {
                        final season = detail.seasons[index];
                        final isSelected =
                            season.seasonNumber == _selectedSeason;
                        return Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: TVFocusWrapper(
                            onTap: () {
                              setState(
                                  () => _selectedSeason = season.seasonNumber);
                              _loadEpisodes(season.seasonNumber);
                            },
                            borderRadius: BorderRadius.circular(20),
                            focusColor: kAccent,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 16, vertical: 8),
                              decoration: BoxDecoration(
                                color: isSelected ? kAccent : kSheetSurface,
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(
                                  color: isSelected
                                      ? kAccent
                                      : Colors.white.withValues(alpha: 0.1),
                                ),
                              ),
                              child: Text(
                                'S${season.seasonNumber}',
                                style: TextStyle(
                                  color: isSelected
                                      ? Colors.white
                                      : Colors.grey[400],
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 16),
                ],

                // Episodes list
                Text(
                  'Episodes',
                  style: sectionFont(size: 19, color: Colors.white),
                ),
                const SizedBox(height: 8),
                if (_isLoadingEpisodes)
                  const Center(
                    child: Padding(
                      padding: EdgeInsets.all(20),
                      child: CircularProgressIndicator(color: kAccent),
                    ),
                  )
                else
                  ..._episodes.map((ep) => _buildEpisodeCard(ep)),

                // Cast
                if (detail.cast.isNotEmpty) ...[
                  const SizedBox(height: 20),
                  Text(
                    'Cast',
                    style: sectionFont(size: 19, color: Colors.white),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    height: 120,
                    child: ListView.builder(
                      scrollDirection: Axis.horizontal,
                      itemCount: detail.cast.length,
                      itemBuilder: (context, index) {
                        final actor = detail.cast[index] as CastMember;
                        return Padding(
                          padding: const EdgeInsets.only(right: 12),
                          child: SizedBox(
                            width: 80,
                            child: Column(
                              children: [
                                CircleAvatar(
                                  radius: 30,
                                  backgroundColor: kSheetSurface,
                                  backgroundImage: actor.profileUrl.isNotEmpty
                                      ? CachedNetworkImageProvider(
                                          actor.profileUrl)
                                      : null,
                                  child: actor.profileUrl.isEmpty
                                      ? const Icon(Icons.person,
                                          color: Colors.white54)
                                      : null,
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  actor.name,
                                  textAlign: TextAlign.center,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      color: Colors.white, fontSize: 10),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],

                // Trailers
                if (detail.trailers.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Text(
                    'Trailers',
                    style: sectionFont(size: 19, color: Colors.white),
                  ),
                  const SizedBox(height: 8),
                  ...detail.trailers
                      .where((t) => (t as MovieTrailer).site == 'YouTube')
                      .take(3)
                      .map((t) {
                    final trailer = t as MovieTrailer;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: PressScale(
                        child: TVFocusWrapper(
                          onTap: () async {
                            final uri = Uri.parse(trailer.youtubeUrl);
                            if (await canLaunchUrl(uri)) {
                              await launchUrl(uri,
                                  mode: LaunchMode.externalApplication);
                            }
                          },
                          borderRadius: BorderRadius.circular(10),
                          focusColor: kAccent,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 10),
                            decoration: BoxDecoration(
                              color: kSheetSurface,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Row(
                              children: [
                                const Icon(Icons.play_circle_outline,
                                    color: kAccent, size: 24),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    trailer.name,
                                    style: const TextStyle(
                                        color: Colors.white, fontSize: 13),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  }),
                ],

                const SizedBox(height: 40),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildEpisodeCard(Episode episode) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: PressScale(
        child: TVFocusWrapper(
          onTap: () => _playEpisode(episode),
          borderRadius: BorderRadius.circular(10),
          focusColor: kAccent,
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: kSheetSurface,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Episode thumbnail
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: SizedBox(
                    width: 130,
                    height: 75,
                    child: episode.stillUrl.isNotEmpty
                        ? CachedNetworkImage(
                            imageUrl: episode.stillUrl,
                            fit: BoxFit.cover,
                          )
                        : Container(
                            color: Colors.grey[850],
                            child:
                                const Icon(Icons.movie, color: Colors.white38),
                          ),
                  ),
                ),
                const SizedBox(width: 12),
                // Episode info
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'E${episode.episodeNumber}. ${episode.name ?? ''}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w600,
                          fontSize: 14,
                        ),
                      ),
                      if (episode.runtimeText.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(
                            episode.runtimeText,
                            style: TextStyle(
                                color: Colors.grey[500], fontSize: 12),
                          ),
                        ),
                      if (episode.overview != null &&
                          episode.overview!.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(
                            episode.overview!,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: Colors.grey[400],
                              fontSize: 12,
                              height: 1.3,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                // Play icon
                const Padding(
                  padding: EdgeInsets.only(left: 8, top: 20),
                  child: Icon(Icons.play_circle, color: kAccent, size: 28),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _toggleWatchlist(TvShow show) {
    _streamService.toggleWatchlist(
      WatchHistoryItem(
        id: show.id,
        title: show.name,
        posterPath: show.posterPath ?? '',
        backdropPath: show.backdropPath ?? '',
        isTv: true,
      ),
    );
  }

  void _playEpisode(Episode episode) {
    final detail = _detail!;
    final show = detail.show;
    _streamService.recordWatch(
      WatchHistoryItem(
        id: show.id,
        title: show.name,
        posterPath: show.posterPath ?? '',
        backdropPath: show.backdropPath ?? '',
        isTv: true,
        season: episode.seasonNumber,
        episode: episode.episodeNumber,
        episodeTitle: episode.name,
      ),
    );
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => VideoPlayerScreen.tvEpisode(
          title:
              '${show.name} - S${episode.seasonNumber}E${episode.episodeNumber}',
          tmdbId: widget.tvId,
          season: episode.seasonNumber,
          episode: episode.episodeNumber,
          imdbId: detail.imdbId,
          initialSourceIndex: _selectedSourceIndex,
        ),
      ),
    );
  }
}
