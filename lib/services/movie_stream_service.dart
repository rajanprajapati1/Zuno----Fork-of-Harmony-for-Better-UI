import 'dart:convert';

import 'package:get/get.dart';
import 'package:hive/hive.dart';

class StreamSource {
  final String id;
  final String name;
  final String url;
  final String quality;
  final bool isDirectStream;

  const StreamSource({
    required this.id,
    required this.name,
    required this.url,
    this.quality = 'HD',
    this.isDirectStream = false,
  });
}

class WatchHistoryItem {
  final int id;
  final String title;
  final String posterPath;
  final String backdropPath;
  final bool isTv;
  final int? season;
  final int? episode;
  final String? episodeTitle;
  final int updatedAtMs;

  WatchHistoryItem({
    required this.id,
    required this.title,
    this.posterPath = '',
    this.backdropPath = '',
    this.isTv = false,
    this.season,
    this.episode,
    this.episodeTitle,
    int? updatedAtMs,
  }) : updatedAtMs = updatedAtMs ?? DateTime.now().millisecondsSinceEpoch;

  String get posterUrl =>
      posterPath.isNotEmpty ? 'https://image.tmdb.org/t/p/w500$posterPath' : '';

  String get backdropUrl => backdropPath.isNotEmpty
      ? 'https://image.tmdb.org/t/p/w780$backdropPath'
      : '';

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'posterPath': posterPath,
        'backdropPath': backdropPath,
        'isTv': isTv,
        'season': season,
        'episode': episode,
        'episodeTitle': episodeTitle,
        'updatedAtMs': updatedAtMs,
      };

  factory WatchHistoryItem.fromJson(Map<String, dynamic> json) {
    return WatchHistoryItem(
      id: (json['id'] as num?)?.toInt() ?? 0,
      title: json['title']?.toString() ?? '',
      posterPath: json['posterPath']?.toString() ?? '',
      backdropPath: json['backdropPath']?.toString() ?? '',
      isTv: json['isTv'] == true,
      season: (json['season'] as num?)?.toInt(),
      episode: (json['episode'] as num?)?.toInt(),
      episodeTitle: json['episodeTitle']?.toString(),
      updatedAtMs: (json['updatedAtMs'] as num?)?.toInt() ?? 0,
    );
  }
}

class MovieStreamService extends GetxService {
  static const String _boxName = 'MoviePrefs';
  static const String _watchlistKey = 'watchlist';
  static const String _continueWatchingKey = 'continueWatching';
  static const int _maxContinueWatching = 30;

  final watchlist = <WatchHistoryItem>[].obs;
  final continueWatching = <WatchHistoryItem>[].obs;

  Box? _box;
  Future<void>? _initFuture;

  @override
  void onInit() {
    super.onInit();
    ensureInitialized();
  }

  Future<void> init() => ensureInitialized();

  Future<void> ensureInitialized() {
    return _initFuture ??= _initInternal();
  }

  Future<void> _initInternal() async {
    try {
      _box = Hive.isBoxOpen(_boxName)
          ? Hive.box(_boxName)
          : await Hive.openBox(_boxName);
      watchlist.assignAll(_readList(_watchlistKey));
      continueWatching.assignAll(_readList(_continueWatchingKey));
    } catch (e) {
      _initFuture = null;
      printError(info: 'Error initializing MovieStreamService: $e');
    }
  }

  List<WatchHistoryItem> _readList(String key) {
    final raw = _box?.get(key);
    if (raw == null) return const [];
    try {
      final dynamic decoded = raw is String ? jsonDecode(raw) : raw;
      if (decoded is! List) return const [];
      return decoded
          .whereType<Map>()
          .map((item) => WatchHistoryItem.fromJson(
                Map<String, dynamic>.from(item),
              ))
          .toList();
    } catch (e) {
      printError(info: 'Error decoding $key from Hive: $e');
      return const [];
    }
  }

  Future<void> _writeList(String key, List<WatchHistoryItem> items) async {
    final box = _box;
    if (box == null) return;
    final encoded = jsonEncode(items.map((e) => e.toJson()).toList());
    await box.put(key, encoded);
  }

  List<StreamSource> getMovieSources(int tmdbId, {String? imdbId}) {
    final cleanImdb = (imdbId != null && imdbId.startsWith('tt')) ? imdbId : null;
    final primaryId = tmdbId > 0 ? tmdbId.toString() : (cleanImdb ?? '');
    if (primaryId.isEmpty) return const [];

    final sources = <StreamSource>[];

    if (tmdbId > 0) {
      sources.addAll([
        StreamSource(
          id: 'vidlink',
          name: 'VidLink Pro',
          url: 'https://vidlink.pro/movie/$tmdbId?primaryColor=FF6F61&autoplay=true',
          quality: '4K / HD',
        ),
        StreamSource(
          id: 'vidsrc_cc',
          name: 'VidSrc CC',
          url: 'https://vidsrc.cc/v2/embed/movie/$tmdbId',
          quality: 'HD',
        ),
        StreamSource(
          id: 'vidsrc_icu',
          name: 'VidSrc ICU',
          url: 'https://vidsrc.icu/embed/movie/$tmdbId',
          quality: 'HD',
        ),
        StreamSource(
          id: 'vidsrc_xyz',
          name: 'VidSrc XYZ',
          url: 'https://vidsrc.xyz/embed/movie/$tmdbId',
          quality: 'HD',
        ),
        StreamSource(
          id: 'vidsrc_to',
          name: 'VidSrc TO',
          url: 'https://vidsrc.to/embed/movie/$tmdbId',
          quality: 'HD',
        ),
        StreamSource(
          id: 'vidsrc_me',
          name: 'VidSrc ME',
          url: 'https://vidsrc.me/embed/movie?tmdb=$tmdbId',
          quality: 'HD',
        ),
        StreamSource(
          id: 'vidsrc_pm',
          name: 'VidSrc PM',
          url: 'https://vidsrc.pm/embed/movie/$tmdbId',
          quality: 'HD',
        ),
        StreamSource(
          id: 'smashystream',
          name: 'SmashyStream',
          url: 'https://player.smashy.stream/movie/$tmdbId',
          quality: 'Multi',
        ),
        StreamSource(
          id: 'autoembed',
          name: 'AutoEmbed',
          url: 'https://player.autoembed.cc/embed/movie/$tmdbId',
          quality: 'Multi',
        ),
        StreamSource(
          id: 'multiembed',
          name: 'MultiEmbed',
          url: 'https://multiembed.mov/?video_id=$tmdbId&tmdb=1',
          quality: 'HD',
        ),
        StreamSource(
          id: 'moviesapi',
          name: 'MoviesAPI',
          url: 'https://moviesapi.club/movie/$tmdbId',
          quality: 'HD',
        ),
        StreamSource(
          id: 'embedsu',
          name: 'Embed.su',
          url: 'https://embed.su/embed/movie/$tmdbId',
          quality: 'HD',
        ),
        StreamSource(
          id: 'twoembed',
          name: '2Embed',
          url: 'https://www.2embed.cc/embed/$tmdbId',
          quality: 'HD',
        ),
        StreamSource(
          id: 'vidcore',
          name: 'VidCore',
          url: 'https://vidcore.org/embed/movie/$tmdbId',
          quality: 'HD',
        ),
        StreamSource(
          id: 'nontongo',
          name: 'NontonGo',
          url: 'https://www.nontongo.win/embed/movie/$tmdbId',
          quality: 'HD',
        ),
        StreamSource(
          id: '111movies',
          name: '111Movies',
          url: 'https://111movies.com/movie/$tmdbId',
          quality: 'HD',
        ),
        StreamSource(
          id: 'rivestream',
          name: 'RiveStream',
          url: 'https://rivestream.org/embed?type=movie&id=$tmdbId',
          quality: 'HD',
        ),
        StreamSource(
          id: 'vidbinge',
          name: 'VidBinge',
          url: 'https://vidbinge.dev/embed/movie/$tmdbId',
          quality: 'HD',
        ),
      ]);
    }

    if (cleanImdb != null) {
      sources.addAll([
        StreamSource(
          id: 'vidsrc_to_imdb',
          name: 'VidSrc TO (IMDb)',
          url: 'https://vidsrc.to/embed/movie/$cleanImdb',
          quality: 'HD',
        ),
        StreamSource(
          id: 'vidsrc_me_imdb',
          name: 'VidSrc ME (IMDb)',
          url: 'https://vidsrc.me/embed/movie?imdb=$cleanImdb',
          quality: 'HD',
        ),
        StreamSource(
          id: 'multiembed_imdb',
          name: 'MultiEmbed (IMDb)',
          url: 'https://multiembed.mov/?video_id=$cleanImdb',
          quality: 'HD',
        ),
        StreamSource(
          id: 'smashystream_imdb',
          name: 'SmashyStream (IMDb)',
          url: 'https://player.smashy.stream/movie/$cleanImdb',
          quality: 'Multi',
        ),
        StreamSource(
          id: 'twoembed_imdb',
          name: '2Embed (IMDb)',
          url: 'https://www.2embed.cc/embed/$cleanImdb',
          quality: 'HD',
        ),
      ]);
    }

    return sources;
  }

  List<StreamSource> getTvSources(
    int tmdbId,
    int season,
    int episode, {
    String? imdbId,
  }) {
    final cleanImdb = (imdbId != null && imdbId.startsWith('tt')) ? imdbId : null;
    if (tmdbId <= 0 && cleanImdb == null) return const [];

    final sources = <StreamSource>[];

    if (tmdbId > 0) {
      sources.addAll([
        StreamSource(
          id: 'vidlink',
          name: 'VidLink Pro',
          url:
              'https://vidlink.pro/tv/$tmdbId/$season/$episode?primaryColor=FF6F61&autoplay=true',
          quality: '4K / HD',
        ),
        StreamSource(
          id: 'vidsrc_cc',
          name: 'VidSrc CC',
          url: 'https://vidsrc.cc/v2/embed/tv/$tmdbId/$season/$episode',
          quality: 'HD',
        ),
        StreamSource(
          id: 'vidsrc_icu',
          name: 'VidSrc ICU',
          url: 'https://vidsrc.icu/embed/tv/$tmdbId/$season/$episode',
          quality: 'HD',
        ),
        StreamSource(
          id: 'vidsrc_xyz',
          name: 'VidSrc XYZ',
          url: 'https://vidsrc.xyz/embed/tv/$tmdbId/$season-$episode',
          quality: 'HD',
        ),
        StreamSource(
          id: 'vidsrc_to',
          name: 'VidSrc TO',
          url: 'https://vidsrc.to/embed/tv/$tmdbId/$season/$episode',
          quality: 'HD',
        ),
        StreamSource(
          id: 'vidsrc_me',
          name: 'VidSrc ME',
          url: 'https://vidsrc.me/embed/tv?tmdb=$tmdbId&season=$season&episode=$episode',
          quality: 'HD',
        ),
        StreamSource(
          id: 'vidsrc_pm',
          name: 'VidSrc PM',
          url: 'https://vidsrc.pm/embed/tv/$tmdbId/$season/$episode',
          quality: 'HD',
        ),
        StreamSource(
          id: 'smashystream',
          name: 'SmashyStream',
          url: 'https://player.smashy.stream/tv/$tmdbId?s=$season&e=$episode',
          quality: 'Multi',
        ),
        StreamSource(
          id: 'autoembed',
          name: 'AutoEmbed',
          url: 'https://player.autoembed.cc/embed/tv/$tmdbId/$season/$episode',
          quality: 'Multi',
        ),
        StreamSource(
          id: 'multiembed',
          name: 'MultiEmbed',
          url: 'https://multiembed.mov/?video_id=$tmdbId&tmdb=1&s=$season&e=$episode',
          quality: 'HD',
        ),
        StreamSource(
          id: 'moviesapi',
          name: 'MoviesAPI',
          url: 'https://moviesapi.club/tv/$tmdbId-$season-$episode',
          quality: 'HD',
        ),
        StreamSource(
          id: 'embedsu',
          name: 'Embed.su',
          url: 'https://embed.su/embed/tv/$tmdbId/$season/$episode',
          quality: 'HD',
        ),
        StreamSource(
          id: 'twoembed',
          name: '2Embed',
          url: 'https://www.2embed.cc/embedtv/$tmdbId&s=$season&e=$episode',
          quality: 'HD',
        ),
        StreamSource(
          id: 'vidcore',
          name: 'VidCore',
          url: 'https://vidcore.org/embed/tv/$tmdbId/$season/$episode',
          quality: 'HD',
        ),
        StreamSource(
          id: 'nontongo',
          name: 'NontonGo',
          url: 'https://www.nontongo.win/embed/tv/$tmdbId/$season/$episode',
          quality: 'HD',
        ),
        StreamSource(
          id: '111movies',
          name: '111Movies',
          url: 'https://111movies.com/tv/$tmdbId/$season/$episode',
          quality: 'HD',
        ),
        StreamSource(
          id: 'rivestream',
          name: 'RiveStream',
          url: 'https://rivestream.org/embed?type=tv&id=$tmdbId&season=$season&episode=$episode',
          quality: 'HD',
        ),
        StreamSource(
          id: 'vidbinge',
          name: 'VidBinge',
          url: 'https://vidbinge.dev/embed/tv/$tmdbId/$season/$episode',
          quality: 'HD',
        ),
      ]);
    }

    if (cleanImdb != null) {
      sources.addAll([
        StreamSource(
          id: 'vidsrc_to_imdb',
          name: 'VidSrc TO (IMDb)',
          url: 'https://vidsrc.to/embed/tv/$cleanImdb/$season/$episode',
          quality: 'HD',
        ),
        StreamSource(
          id: 'vidsrc_me_imdb',
          name: 'VidSrc ME (IMDb)',
          url: 'https://vidsrc.me/embed/tv?imdb=$cleanImdb&season=$season&episode=$episode',
          quality: 'HD',
        ),
        StreamSource(
          id: 'multiembed_imdb',
          name: 'MultiEmbed (IMDb)',
          url: 'https://multiembed.mov/?video_id=$cleanImdb&s=$season&e=$episode',
          quality: 'HD',
        ),
        StreamSource(
          id: 'twoembed_imdb',
          name: '2Embed (IMDb)',
          url: 'https://www.2embed.cc/embedtv/$cleanImdb&s=$season&e=$episode',
          quality: 'HD',
        ),
      ]);
    }

    return sources;
  }

  bool isInWatchlist(int id, {bool isTv = false}) {
    return watchlist.any((item) => item.id == id && item.isTv == isTv);
  }

  Future<void> toggleWatchlist(WatchHistoryItem item) async {
    await ensureInitialized();
    final updated = watchlist.toList();
    final exists = updated.any((e) => e.id == item.id && e.isTv == item.isTv);
    if (exists) {
      updated.removeWhere((e) => e.id == item.id && e.isTv == item.isTv);
    } else {
      updated.insert(0, item);
    }
    watchlist.assignAll(updated);
    await _writeList(_watchlistKey, updated);
  }

  Future<void> recordWatch(WatchHistoryItem item) async {
    await ensureInitialized();
    final updated = continueWatching.toList()
      ..removeWhere((e) => e.id == item.id && e.isTv == item.isTv)
      ..insert(0, item);
    if (updated.length > _maxContinueWatching) {
      updated.removeRange(_maxContinueWatching, updated.length);
    }
    continueWatching.assignAll(updated);
    await _writeList(_continueWatchingKey, updated);
  }

  Future<void> removeFromContinueWatching(int id, {bool isTv = false}) async {
    await ensureInitialized();
    final updated = continueWatching.toList()
      ..removeWhere((e) => e.id == id && e.isTv == isTv);
    continueWatching.assignAll(updated);
    await _writeList(_continueWatchingKey, updated);
  }
}
