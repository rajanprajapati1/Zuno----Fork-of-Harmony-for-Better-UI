import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:zuno/models/movie.dart';
import 'package:zuno/models/tv_show.dart';
import 'package:zuno/services/movie_stream_service.dart';
import 'package:zuno/services/tmdb_service.dart';
import 'package:zuno/ui/screens/Movies/video_player_screen.dart';
import 'package:zuno/ui/widgets/motion.dart';
import 'package:zuno/ui/widgets/movie_card.dart';
import 'package:zuno/ui/widgets/movie_detail_actions.dart';
import 'package:zuno/ui/widgets/movie_detail_backdrop.dart';
import 'package:zuno/ui/widgets/movie_detail_sections.dart';
import 'package:zuno/ui/widgets/movie_theme.dart';
import 'package:zuno/ui/widgets/movie_shelf.dart';
import 'package:zuno/ui/widgets/tv_focus_wrapper.dart';

class TvShowDetailScreen extends StatefulWidget {
  final int tvId;
  const TvShowDetailScreen({super.key, required this.tvId});

  @override
  State<TvShowDetailScreen> createState() => _TvShowDetailScreenState();
}

class _TvShowDetailScreenState extends State<TvShowDetailScreen> {
  static const Color _bgColor = movieBackground;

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
              child: CircularProgressIndicator(color: movieAccent),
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

    final trailers = detail.trailers
        .whereType<MovieTrailer>()
        .where((trailer) => trailer.site == 'YouTube')
        .take(3)
        .toList();

    return CustomScrollView(
      slivers: [
        MovieDetailBackdrop(
          backdropUrl: show.backdropUrl,
          posterUrl: show.posterUrl,
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 8),
                Semantics(
                  header: true,
                  child: Text(show.name, style: movieTitle(size: 28)),
                ),
                const SizedBox(height: 8),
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
                          color: moviePanel,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.star_rounded,
                                color: movieAccent, size: 14),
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
                          color: movieSurface,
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

                Obx(() => MovieDetailActions(
                      saved: _streamService.isInWatchlist(show.id, isTv: true),
                      tagline: detail.tagline,
                      overview: show.overview,
                      onSave: () => _toggleWatchlist(show),
                      onPlay: _episodes.isEmpty
                          ? null
                          : () => _playEpisode(_episodes.first),
                    )).appear(index: 4),
                const SizedBox(height: 20),
                MovieDetailSections(
                  sections: {
                    'Episodes': Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (detail.seasons.length > 1) ...[
                          DecoratedBox(
                            decoration: BoxDecoration(
                              color: movieSurface,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: movieOutline),
                            ),
                            child: Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 14),
                              child: DropdownButtonHideUnderline(
                                child: DropdownButton<int>(
                                  isExpanded: true,
                                  value: _selectedSeason,
                                  dropdownColor: moviePanel,
                                  iconEnabledColor: movieAccent,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600,
                                  ),
                                  items: [
                                    for (final season in detail.seasons)
                                      DropdownMenuItem(
                                        value: season.seasonNumber,
                                        child: Text(
                                          'Season ${season.seasonNumber}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                  ],
                                  onChanged: (season) {
                                    if (season == null ||
                                        season == _selectedSeason) return;
                                    setState(() => _selectedSeason = season);
                                    _loadEpisodes(season);
                                  },
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                        ],
                        if (_isLoadingEpisodes)
                          const Center(
                            child: Padding(
                              padding: EdgeInsets.all(20),
                              child:
                                  CircularProgressIndicator(color: movieAccent),
                            ),
                          )
                        else if (_episodes.isEmpty)
                          const Text('No episodes available',
                              style: TextStyle(color: movieMuted))
                        else
                          ..._episodes.map((ep) => _buildEpisodeCard(ep)),
                      ],
                    ),
                    if (detail.similar.isNotEmpty)
                      'Related': MovieShelf(
                        title: 'Similar Series',
                        format: MovieShelfFormat.compactPoster,
                        itemCount: detail.similar.length,
                        itemBuilder: (context, index) => MovieCard.series(
                          show: detail.similar[index],
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => TvShowDetailScreen(
                                  tvId: detail.similar[index].id),
                            ),
                          ),
                        ),
                      ),
                    if (trailers.isNotEmpty)
                      'Trailers': Column(
                        children: [
                          for (final trailer in trailers)
                            ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: const Icon(Icons.smart_display_outlined,
                                  color: movieAccent),
                              title: Text(trailer.name,
                                  style: const TextStyle(color: Colors.white)),
                              onTap: () async {
                                final uri = Uri.parse(trailer.youtubeUrl);
                                if (await canLaunchUrl(uri)) {
                                  await launchUrl(uri,
                                      mode: LaunchMode.externalApplication);
                                }
                              },
                            ),
                        ],
                      ),
                    if (detail.cast.isNotEmpty)
                      'Cast': SizedBox(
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
                                      backgroundColor: movieSurface,
                                      backgroundImage:
                                          actor.profileUrl.isNotEmpty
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
                    if (sources.isNotEmpty)
                      'Sources': MovieSourcePicker(
                        sources: sources,
                        selectedIndex: _selectedSourceIndex,
                        onSelected: (index) =>
                            setState(() => _selectedSourceIndex = index),
                      ),
                  },
                ),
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
          focusColor: movieAccent,
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: movieOutline)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Episode thumbnail
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: SizedBox(
                    width: 112,
                    child: AspectRatio(
                      aspectRatio: 16 / 9,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          const ColoredBox(color: movieSurface),
                          if (episode.stillUrl.isNotEmpty)
                            CachedNetworkImage(
                              imageUrl: episode.stillUrl,
                              fit: BoxFit.cover,
                              errorWidget: (_, __, ___) =>
                                  const ColoredBox(color: movieSurface),
                            ),
                          const Align(
                            alignment: AlignmentDirectional.bottomStart,
                            child: Padding(
                              padding: EdgeInsets.all(6),
                              child: CircleAvatar(
                                radius: 12,
                                backgroundColor: Colors.black54,
                                foregroundColor: Colors.white,
                                child: Icon(Icons.play_arrow_rounded, size: 16),
                              ),
                            ),
                          ),
                        ],
                      ),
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
                  child: Icon(Icons.play_circle, color: movieAccent, size: 28),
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
