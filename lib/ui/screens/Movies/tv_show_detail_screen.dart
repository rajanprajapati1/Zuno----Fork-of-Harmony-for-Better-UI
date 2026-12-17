import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:zuno/models/movie.dart';
import 'package:zuno/models/tv_show.dart';
import 'package:zuno/services/movie_stream_service.dart';
import 'package:zuno/services/tmdb_service.dart';
import 'package:zuno/ui/screens/Movies/video_player_screen.dart';
import 'package:zuno/ui/widgets/movie_detail_actions.dart';
import 'package:zuno/ui/widgets/movie_detail_backdrop.dart';
import 'package:zuno/ui/widgets/movie_detail_sections.dart';
import 'package:zuno/ui/widgets/movie_theme.dart';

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
    setState(() {
      _isLoadingEpisodes = true;
      _episodes = [];
    });
    try {
      final episodes =
          await _tmdbService.getSeasonEpisodes(widget.tvId, seasonNumber);
      if (!mounted || seasonNumber != _selectedSeason) return;
      setState(() {
        _episodes = episodes;
        _isLoadingEpisodes = false;
      });
    } catch (e) {
      if (mounted && seasonNumber == _selectedSeason)
        setState(() => _isLoadingEpisodes = false);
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
                    style: TextStyle(color: movieInk),
                  ),
                )
              : _buildContent(context),
    );
  }

  Widget _buildContent(BuildContext context) {
    final detail = _detail!;
    final previewEp = _episodes.isNotEmpty ? _episodes.first : null;
    final sources = _streamService.getTvSources(
      widget.tvId,
      previewEp?.seasonNumber ?? _selectedSeason,
      previewEp?.episodeNumber ?? 1,
      imdbId: detail.imdbId,
    );

    final item = detail.show;
    final title = item.name;
    final genres =
        detail.genres.whereType<Genre>().map((genre) => genre.name).toList();
    final id = detail.imdbId;
    final description = item.overview ?? detail.tagline ?? '';
    return MovieDetailPage(
      title: title,
      extras: detail.extras,
      poster: item.posterUrl,
      backdrop: item.backdropUrl,
      shareUrl: id != null && id.startsWith('tt')
          ? 'https://www.imdb.com/title/$id/'
          : 'https://www.themoviedb.org/tv/${item.id}',
      subtitle: ['TV Show', ...genres.take(2)].join(' · '),
      summary: previewEp == null
          ? description
          : 'S${previewEp.seasonNumber}, E${previewEp.episodeNumber} · ${previewEp.name ?? ""}  ${previewEp.overview ?? description}',
      facts: [
        if (item.year.isNotEmpty) item.year,
        if (previewEp != null && previewEp.runtimeText.isNotEmpty)
          previewEp.runtimeText,
        if (item.voteAverage > 0) '★ ${item.ratingText}',
        if (detail.extras.rating?.isNotEmpty == true) detail.extras.rating!
      ].join(' · '),
      actions: Obx(() => MovieDetailActions(
          saved: _streamService.isInWatchlist(item.id, isTv: true),
          onSave: () => _toggleWatchlist(item),
          onPlay: previewEp == null ? null : () => _playEpisode(previewEp))),
      sections: MovieDetailSections(
        title: title,
        description: description,
        genres: genres.join(', '),
        extras: detail.extras,
        info: {
          'Released': item.year,
          if (detail.numberOfSeasons != null)
            'Seasons': '${detail.numberOfSeasons}',
          if (detail.numberOfEpisodes != null)
            'Episodes': '${detail.numberOfEpisodes}'
        },
        videos: detail.trailers.whereType<MovieTrailer>().toList(),
        cast: detail.cast.whereType<CastMember>().toList(),
        sources: sources,
        selected: _selectedSourceIndex,
        onSelect: (index) => setState(() => _selectedSourceIndex = index),
        episodes: _isLoadingEpisodes
            ? const Center(child: CircularProgressIndicator())
            : detail.seasons.isEmpty && _episodes.isEmpty
                ? null
                : DetailRail(
                    title: 'Season $_selectedSeason',
                    width:
                        MediaQuery.sizeOf(context).width.clamp(300, 540) * .62,
                    height:
                        MediaQuery.sizeOf(context).width.clamp(300, 540) * .43,
                    onTitle: detail.seasons.length < 2
                        ? null
                        : () async {
                            final next = await showModalBottomSheet<int>(
                                context: context,
                                backgroundColor: movieSurface,
                                builder: (sheet) => SafeArea(
                                        child: ListView(
                                            shrinkWrap: true,
                                            children: [
                                          for (final season in detail.seasons)
                                            ListTile(
                                                title: Text(
                                                    season.name ??
                                                        'Season ${season.seasonNumber}',
                                                    style: const TextStyle(
                                                        color: Colors.white)),
                                                trailing: season.seasonNumber ==
                                                        _selectedSeason
                                                    ? const Icon(Icons.check,
                                                        color: movieAccent)
                                                    : null,
                                                onTap: () => Navigator.pop(
                                                    sheet,
                                                    season.seasonNumber)),
                                        ])));
                            if (!mounted ||
                                next == null ||
                                next == _selectedSeason) return;
                            _selectedSeason = next;
                            _loadEpisodes(next);
                          },
                    count: _episodes.isEmpty ? 1 : _episodes.length,
                    item: (i) {
                      if (_episodes.isEmpty)
                        return TextButton(
                            onPressed: () => _loadEpisodes(_selectedSeason),
                            child: const Text('Retry loading episodes'));
                      final ep = _episodes[i];
                      return DetailTile(
                          url: ep.stillUrl.isEmpty
                              ? item.backdropUrl
                              : ep.stillUrl,
                          title: '${ep.episodeNumber}. ${ep.name ?? "Episode"}',
                          subtitle:
                              ep.runtimeText.isEmpty ? 'Play' : ep.runtimeText,
                          onTap: () => _playEpisode(ep));
                    }),
        related: detail.similar.isEmpty
            ? null
            : DetailRail(
                title: 'Related',
                width: 100,
                height: 150,
                count: detail.similar.length,
                item: (i) {
                  final other = detail.similar[i];
                  return DetailTile(
                      url: other.posterUrl,
                      title: other.name,
                      poster: true,
                      onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) =>
                                  TvShowDetailScreen(tvId: other.id))));
                }),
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
          overview: episode.overview ?? show.overview,
          cast: detail.cast.whereType<CastMember>().toList(),
          initialSourceIndex: _selectedSourceIndex,
        ),
      ),
    );
  }
}
