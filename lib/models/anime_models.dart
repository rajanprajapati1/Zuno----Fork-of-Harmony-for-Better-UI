import 'dart:convert';

/// Progress callback for anime episode downloads.
typedef AnimeDownloadProgressCallback = void Function(int received, int total);

/// Status of an anime episode download task.
enum AnimeDownloadStatus {
  queued,
  downloading,
  completed,
  failed,
  cancelled,
}

/// Aggregated homepage feed containing curated anime lists.
class AnimeHomeFeed {
  final List<AnimeItem> trending;
  final List<AnimeItem> popular;
  final List<AnimeItem> topAiring;
  final List<AnimeItem> recentlyUpdated;
  final String source;

  const AnimeHomeFeed({
    this.trending = const [],
    this.popular = const [],
    this.topAiring = const [],
    this.recentlyUpdated = const [],
    this.source = 'anilist',
  });

  bool get isEmpty =>
      trending.isEmpty &&
      popular.isEmpty &&
      topAiring.isEmpty &&
      recentlyUpdated.isEmpty;

  bool get isNotEmpty => !isEmpty;

  Map<String, dynamic> toJson() => {
        'trending': trending.map((e) => e.toJson()).toList(),
        'popular': popular.map((e) => e.toJson()).toList(),
        'topAiring': topAiring.map((e) => e.toJson()).toList(),
        'recentlyUpdated': recentlyUpdated.map((e) => e.toJson()).toList(),
        'source': source,
      };

  factory AnimeHomeFeed.fromJson(Map<String, dynamic> json) {
    List<AnimeItem> parseList(dynamic raw) {
      if (raw is! List) return const [];
      return raw
          .whereType<Map>()
          .map((e) => AnimeItem.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    }

    return AnimeHomeFeed(
      trending: parseList(json['trending']),
      popular: parseList(json['popular']),
      topAiring: parseList(json['topAiring']),
      recentlyUpdated: parseList(json['recentlyUpdated']),
      source: json['source']?.toString() ?? 'anilist',
    );
  }
}

/// Lightweight anime summary used in feeds and search results.
class AnimeItem {
  final int id;
  final int? malId;
  final String title;
  final String? englishTitle;
  final String? romajiTitle;
  final String? nativeTitle;
  final String coverImage;
  final String? bannerImage;
  final String? description;
  final int? episodes;
  final double? averageScore;
  final String? status;
  final String? format;
  final int? seasonYear;
  final String? season;
  final List<String> genres;
  final String source;

  const AnimeItem({
    required this.id,
    this.malId,
    required this.title,
    this.englishTitle,
    this.romajiTitle,
    this.nativeTitle,
    this.coverImage = '',
    this.bannerImage,
    this.description,
    this.episodes,
    this.averageScore,
    this.status,
    this.format,
    this.seasonYear,
    this.season,
    this.genres = const [],
    this.source = 'anilist',
  });

  /// All non-empty title variants for provider matching.
  List<String> get titleVariants {
    final seen = <String>{};
    final result = <String>[];
    for (final t in [title, englishTitle, romajiTitle, nativeTitle]) {
      if (t != null && t.trim().isNotEmpty && seen.add(t.trim())) {
        result.add(t.trim());
      }
    }
    return result;
  }

  /// Parses an AniList GraphQL `Media` object.
  factory AnimeItem.fromAniListJson(Map<String, dynamic> json) {
    final titleMap = json['title'] is Map
        ? Map<String, dynamic>.from(json['title'] as Map)
        : const <String, dynamic>{};
    final coverMap = json['coverImage'] is Map
        ? Map<String, dynamic>.from(json['coverImage'] as Map)
        : const <String, dynamic>{};

    final english = _nonEmptyOrNull(titleMap['english']?.toString());
    final romaji = _nonEmptyOrNull(titleMap['romaji']?.toString());
    final native = _nonEmptyOrNull(titleMap['native']?.toString());
    final preferred = _nonEmptyOrNull(titleMap['userPreferred']?.toString());

    final resolvedTitle = english ?? preferred ?? romaji ?? native ?? 'Unknown';
    final cover = _nonEmptyOrNull(coverMap['extraLarge']?.toString()) ??
        _nonEmptyOrNull(coverMap['large']?.toString()) ??
        _nonEmptyOrNull(coverMap['medium']?.toString()) ??
        '';

    return AnimeItem(
      id: (json['id'] as num?)?.toInt() ?? 0,
      malId: (json['idMal'] as num?)?.toInt(),
      title: resolvedTitle,
      englishTitle: english,
      romajiTitle: romaji,
      nativeTitle: native,
      coverImage: cover,
      bannerImage: _nonEmptyOrNull(json['bannerImage']?.toString()),
      description: _stripHtml(json['description']?.toString()),
      episodes: (json['episodes'] as num?)?.toInt(),
      averageScore: (json['averageScore'] as num?)?.toDouble(),
      status: _nonEmptyOrNull(json['status']?.toString()),
      format: _nonEmptyOrNull(json['format']?.toString()),
      seasonYear: (json['seasonYear'] as num?)?.toInt(),
      season: _nonEmptyOrNull(json['season']?.toString()),
      genres: (json['genres'] as List?)
              ?.map((e) => e.toString())
              .where((e) => e.isNotEmpty)
              .toList() ??
          const [],
      source: 'anilist',
    );
  }

  /// Parses a Jikan REST v4 `anime` object.
  factory AnimeItem.fromJikanJson(Map<String, dynamic> json) {
    final images = json['images'] is Map
        ? Map<String, dynamic>.from(json['images'] as Map)
        : const <String, dynamic>{};
    final jpg = images['jpg'] is Map
        ? Map<String, dynamic>.from(images['jpg'] as Map)
        : const <String, dynamic>{};
    final webp = images['webp'] is Map
        ? Map<String, dynamic>.from(images['webp'] as Map)
        : const <String, dynamic>{};

    final cover = _nonEmptyOrNull(jpg['large_image_url']?.toString()) ??
        _nonEmptyOrNull(webp['large_image_url']?.toString()) ??
        _nonEmptyOrNull(jpg['image_url']?.toString()) ??
        '';

    final english = _nonEmptyOrNull(json['title_english']?.toString());
    final defaultTitle = _nonEmptyOrNull(json['title']?.toString());
    final native = _nonEmptyOrNull(json['title_japanese']?.toString());
    final score = (json['score'] as num?)?.toDouble();

    final genres = <String>[];
    if (json['genres'] is List) {
      for (final g in json['genres'] as List) {
        if (g is Map && g['name'] != null) {
          final name = g['name'].toString().trim();
          if (name.isNotEmpty) genres.add(name);
        }
      }
    }

    final malId = (json['mal_id'] as num?)?.toInt() ?? 0;

    return AnimeItem(
      id: malId,
      malId: malId > 0 ? malId : null,
      title: english ?? defaultTitle ?? native ?? 'Unknown',
      englishTitle: english,
      romajiTitle: defaultTitle,
      nativeTitle: native,
      coverImage: cover,
      bannerImage: null,
      description: _nonEmptyOrNull(json['synopsis']?.toString()),
      episodes: (json['episodes'] as num?)?.toInt(),
      averageScore: score != null ? score * 10.0 : null,
      status: _nonEmptyOrNull(json['status']?.toString()),
      format: _nonEmptyOrNull(json['type']?.toString()),
      seasonYear: (json['year'] as num?)?.toInt(),
      season: _nonEmptyOrNull(json['season']?.toString()),
      genres: genres,
      source: 'jikan',
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'malId': malId,
        'title': title,
        'englishTitle': englishTitle,
        'romajiTitle': romajiTitle,
        'nativeTitle': nativeTitle,
        'coverImage': coverImage,
        'bannerImage': bannerImage,
        'description': description,
        'episodes': episodes,
        'averageScore': averageScore,
        'status': status,
        'format': format,
        'seasonYear': seasonYear,
        'season': season,
        'genres': genres,
        'source': source,
      };

  factory AnimeItem.fromJson(Map<String, dynamic> json) {
    return AnimeItem(
      id: (json['id'] as num?)?.toInt() ?? 0,
      malId: (json['malId'] as num?)?.toInt(),
      title: json['title']?.toString() ?? '',
      englishTitle: _nonEmptyOrNull(json['englishTitle']?.toString()),
      romajiTitle: _nonEmptyOrNull(json['romajiTitle']?.toString()),
      nativeTitle: _nonEmptyOrNull(json['nativeTitle']?.toString()),
      coverImage: json['coverImage']?.toString() ?? '',
      bannerImage: _nonEmptyOrNull(json['bannerImage']?.toString()),
      description: _nonEmptyOrNull(json['description']?.toString()),
      episodes: (json['episodes'] as num?)?.toInt(),
      averageScore: (json['averageScore'] as num?)?.toDouble(),
      status: _nonEmptyOrNull(json['status']?.toString()),
      format: _nonEmptyOrNull(json['format']?.toString()),
      seasonYear: (json['seasonYear'] as num?)?.toInt(),
      season: _nonEmptyOrNull(json['season']?.toString()),
      genres: (json['genres'] as List?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      source: json['source']?.toString() ?? 'anilist',
    );
  }
}

/// Next airing episode metadata.
class AnimeAiringSchedule {
  final int episode;
  final int airingAt;
  final int timeUntilAiring;

  const AnimeAiringSchedule({
    required this.episode,
    required this.airingAt,
    required this.timeUntilAiring,
  });

  Map<String, dynamic> toJson() => {
        'episode': episode,
        'airingAt': airingAt,
        'timeUntilAiring': timeUntilAiring,
      };

  factory AnimeAiringSchedule.fromJson(Map<String, dynamic> json) {
    return AnimeAiringSchedule(
      episode: (json['episode'] as num?)?.toInt() ?? 0,
      airingAt: (json['airingAt'] as num?)?.toInt() ?? 0,
      timeUntilAiring: (json['timeUntilAiring'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Full anime details including studio info, trailer, and episode list.
class AnimeDetail {
  final AnimeItem item;
  final List<String> studios;
  final List<String> synonyms;
  final String? trailerUrl;
  final int? durationMinutes;
  final AnimeAiringSchedule? nextAiringEpisode;
  final List<AnimeEpisode> episodeList;

  const AnimeDetail({
    required this.item,
    this.studios = const [],
    this.synonyms = const [],
    this.trailerUrl,
    this.durationMinutes,
    this.nextAiringEpisode,
    this.episodeList = const [],
  });

  int get id => item.id;
  int? get malId => item.malId;
  String get title => item.title;
  String get coverImage => item.coverImage;
  String? get bannerImage => item.bannerImage;
  String? get description => item.description;
  List<String> get genres => item.genres;
  int? get episodes => item.episodes;
  double? get averageScore => item.averageScore;
  String? get status => item.status;
  String? get format => item.format;

  AnimeDetail copyWith({
    AnimeItem? item,
    List<String>? studios,
    List<String>? synonyms,
    String? trailerUrl,
    int? durationMinutes,
    AnimeAiringSchedule? nextAiringEpisode,
    List<AnimeEpisode>? episodeList,
  }) {
    return AnimeDetail(
      item: item ?? this.item,
      studios: studios ?? this.studios,
      synonyms: synonyms ?? this.synonyms,
      trailerUrl: trailerUrl ?? this.trailerUrl,
      durationMinutes: durationMinutes ?? this.durationMinutes,
      nextAiringEpisode: nextAiringEpisode ?? this.nextAiringEpisode,
      episodeList: episodeList ?? this.episodeList,
    );
  }

  factory AnimeDetail.fromAniListJson(
    Map<String, dynamic> json, {
    List<AnimeEpisode> episodeList = const [],
  }) {
    final item = AnimeItem.fromAniListJson(json);

    final studios = <String>[];
    final studiosObj = json['studios'];
    if (studiosObj is Map && studiosObj['nodes'] is List) {
      for (final node in studiosObj['nodes'] as List) {
        if (node is Map && node['name'] != null) {
          final name = node['name'].toString().trim();
          if (name.isNotEmpty) studios.add(name);
        }
      }
    }

    final synonyms = (json['synonyms'] as List?)
            ?.map((e) => e.toString().trim())
            .where((e) => e.isNotEmpty)
            .toList() ??
        const <String>[];

    String? trailerUrl;
    if (json['trailer'] is Map) {
      final trailer = Map<String, dynamic>.from(json['trailer'] as Map);
      final site = trailer['site']?.toString().toLowerCase();
      final id = trailer['id']?.toString();
      if (site == 'youtube' && id != null && id.isNotEmpty) {
        trailerUrl = 'https://www.youtube.com/watch?v=$id';
      }
    }

    AnimeAiringSchedule? nextAiring;
    if (json['nextAiringEpisode'] is Map) {
      nextAiring = AnimeAiringSchedule.fromJson(
        Map<String, dynamic>.from(json['nextAiringEpisode'] as Map),
      );
    }

    return AnimeDetail(
      item: item,
      studios: studios,
      synonyms: synonyms,
      trailerUrl: trailerUrl,
      durationMinutes: (json['duration'] as num?)?.toInt(),
      nextAiringEpisode: nextAiring,
      episodeList: episodeList,
    );
  }

  factory AnimeDetail.fromJikanJson(
    Map<String, dynamic> json, {
    List<AnimeEpisode> episodeList = const [],
  }) {
    final item = AnimeItem.fromJikanJson(json);

    final studios = <String>[];
    if (json['studios'] is List) {
      for (final s in json['studios'] as List) {
        if (s is Map && s['name'] != null) {
          final name = s['name'].toString().trim();
          if (name.isNotEmpty) studios.add(name);
        }
      }
    }

    final synonyms = (json['title_synonyms'] as List?)
            ?.map((e) => e.toString().trim())
            .where((e) => e.isNotEmpty)
            .toList() ??
        const <String>[];

    String? trailerUrl;
    if (json['trailer'] is Map) {
      final trailer = Map<String, dynamic>.from(json['trailer'] as Map);
      trailerUrl = _nonEmptyOrNull(trailer['url']?.toString());
    }

    int? durationMinutes;
    final durationStr = json['duration']?.toString() ?? '';
    final minMatch = RegExp(r'(\d+)\s*min').firstMatch(durationStr);
    if (minMatch != null) {
      durationMinutes = int.tryParse(minMatch.group(1)!);
    }

    return AnimeDetail(
      item: item,
      studios: studios,
      synonyms: synonyms,
      trailerUrl: trailerUrl,
      durationMinutes: durationMinutes,
      episodeList: episodeList,
    );
  }

  Map<String, dynamic> toJson() => {
        'item': item.toJson(),
        'studios': studios,
        'synonyms': synonyms,
        'trailerUrl': trailerUrl,
        'durationMinutes': durationMinutes,
        'nextAiringEpisode': nextAiringEpisode?.toJson(),
        'episodeList': episodeList.map((e) => e.toJson()).toList(),
      };

  factory AnimeDetail.fromJson(Map<String, dynamic> json) {
    return AnimeDetail(
      item: json['item'] is Map
          ? AnimeItem.fromJson(Map<String, dynamic>.from(json['item'] as Map))
          : AnimeItem.fromJson(json),
      studios: (json['studios'] as List?)?.map((e) => e.toString()).toList() ??
          const [],
      synonyms:
          (json['synonyms'] as List?)?.map((e) => e.toString()).toList() ??
              const [],
      trailerUrl: _nonEmptyOrNull(json['trailerUrl']?.toString()),
      durationMinutes: (json['durationMinutes'] as num?)?.toInt(),
      nextAiringEpisode: json['nextAiringEpisode'] is Map
          ? AnimeAiringSchedule.fromJson(
              Map<String, dynamic>.from(json['nextAiringEpisode'] as Map),
            )
          : null,
      episodeList: (json['episodeList'] as List?)
              ?.whereType<Map>()
              .map((e) => AnimeEpisode.fromJson(Map<String, dynamic>.from(e)))
              .toList() ??
          const [],
    );
  }
}

/// Single anime episode entry.
class AnimeEpisode {
  final String id;
  final int number;
  final String title;
  final String? description;
  final String? thumbnail;
  final bool isFiller;
  final bool hasSub;
  final bool hasDub;
  final String? providerId;

  const AnimeEpisode({
    required this.id,
    required this.number,
    required this.title,
    this.description,
    this.thumbnail,
    this.isFiller = false,
    this.hasSub = true,
    this.hasDub = false,
    this.providerId,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'number': number,
        'title': title,
        'description': description,
        'thumbnail': thumbnail,
        'isFiller': isFiller,
        'hasSub': hasSub,
        'hasDub': hasDub,
        'providerId': providerId,
      };

  factory AnimeEpisode.fromJson(Map<String, dynamic> json) {
    return AnimeEpisode(
      id: json['id']?.toString() ?? '',
      number: (json['number'] as num?)?.toInt() ?? 1,
      title: json['title']?.toString() ?? '',
      description: _nonEmptyOrNull(json['description']?.toString()),
      thumbnail: _nonEmptyOrNull(json['thumbnail']?.toString()),
      isFiller: json['isFiller'] == true,
      hasSub: json['hasSub'] != false,
      hasDub: json['hasDub'] == true,
      providerId: _nonEmptyOrNull(json['providerId']?.toString()),
    );
  }
}

/// Subtitle track associated with a stream source.
class AnimeSubtitle {
  final String url;
  final String language;
  final String label;
  final String format;

  const AnimeSubtitle({
    required this.url,
    required this.language,
    required this.label,
    this.format = 'vtt',
  });

  Map<String, dynamic> toJson() => {
        'url': url,
        'language': language,
        'label': label,
        'format': format,
      };

  factory AnimeSubtitle.fromJson(Map<String, dynamic> json) {
    final url = json['url']?.toString() ?? '';
    final lang = json['language']?.toString() ??
        json['label']?.toString() ??
        'Unknown';
    final label = json['label']?.toString() ?? lang;
    final inferredFormat = url.toLowerCase().contains('.srt')
        ? 'srt'
        : url.toLowerCase().contains('.ass')
            ? 'ass'
            : 'vtt';
    return AnimeSubtitle(
      url: url,
      language: lang,
      label: label,
      format: json['format']?.toString() ?? inferredFormat,
    );
  }
}

/// Playable or downloadable video stream source with required CDN headers.
class AnimeStreamSource {
  final String url;
  final String quality;
  final String serverName;
  final Map<String, String> headers;
  final bool isM3u8;
  final List<AnimeSubtitle> subtitles;
  final int? introStart;
  final int? introEnd;

  const AnimeStreamSource({
    required this.url,
    required this.quality,
    required this.serverName,
    this.headers = const {},
    this.isM3u8 = true,
    this.subtitles = const [],
    this.introStart,
    this.introEnd,
  });

  Map<String, dynamic> toJson() => {
        'url': url,
        'quality': quality,
        'serverName': serverName,
        'headers': headers,
        'isM3u8': isM3u8,
        'subtitles': subtitles.map((e) => e.toJson()).toList(),
        'introStart': introStart,
        'introEnd': introEnd,
      };

  factory AnimeStreamSource.fromJson(Map<String, dynamic> json) {
    final rawHeaders = json['headers'];
    final headers = <String, String>{};
    if (rawHeaders is Map) {
      rawHeaders.forEach((key, value) {
        headers[key.toString()] = value.toString();
      });
    }

    return AnimeStreamSource(
      url: json['url']?.toString() ?? '',
      quality: json['quality']?.toString() ?? 'Auto',
      serverName: json['serverName']?.toString() ?? 'Default',
      headers: headers,
      isM3u8: json['isM3u8'] != false,
      subtitles: (json['subtitles'] as List?)
              ?.whereType<Map>()
              .map((e) => AnimeSubtitle.fromJson(Map<String, dynamic>.from(e)))
              .toList() ??
          const [],
      introStart: (json['introStart'] as num?)?.toInt(),
      introEnd: (json['introEnd'] as num?)?.toInt(),
    );
  }

  @override
  String toString() => jsonEncode(toJson());
}

/// Represents an episode download task and its current progress/state.
class AnimeDownloadTask {
  final String id;
  final String animeTitle;
  final int episodeNumber;
  final String savePath;
  final AnimeStreamSource source;
  final AnimeDownloadStatus status;
  final int receivedBytes;
  final int totalBytes;
  final String? error;

  const AnimeDownloadTask({
    required this.id,
    required this.animeTitle,
    required this.episodeNumber,
    required this.savePath,
    required this.source,
    this.status = AnimeDownloadStatus.queued,
    this.receivedBytes = 0,
    this.totalBytes = 0,
    this.error,
  });

  double get progress =>
      totalBytes > 0 ? (receivedBytes / totalBytes).clamp(0.0, 1.0) : 0.0;

  AnimeDownloadTask copyWith({
    AnimeDownloadStatus? status,
    int? receivedBytes,
    int? totalBytes,
    String? error,
  }) {
    return AnimeDownloadTask(
      id: id,
      animeTitle: animeTitle,
      episodeNumber: episodeNumber,
      savePath: savePath,
      source: source,
      status: status ?? this.status,
      receivedBytes: receivedBytes ?? this.receivedBytes,
      totalBytes: totalBytes ?? this.totalBytes,
      error: error,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'animeTitle': animeTitle,
        'episodeNumber': episodeNumber,
        'savePath': savePath,
        'source': source.toJson(),
        'status': status.name,
        'receivedBytes': receivedBytes,
        'totalBytes': totalBytes,
        'error': error,
      };

  factory AnimeDownloadTask.fromJson(Map<String, dynamic> json) {
    final statusName = json['status']?.toString() ?? 'queued';
    final status = AnimeDownloadStatus.values.firstWhere(
      (s) => s.name == statusName,
      orElse: () => AnimeDownloadStatus.queued,
    );
    return AnimeDownloadTask(
      id: json['id']?.toString() ?? '',
      animeTitle: json['animeTitle']?.toString() ?? '',
      episodeNumber: (json['episodeNumber'] as num?)?.toInt() ?? 1,
      savePath: json['savePath']?.toString() ?? '',
      source: AnimeStreamSource.fromJson(
        json['source'] is Map
            ? Map<String, dynamic>.from(json['source'] as Map)
            : const <String, dynamic>{},
      ),
      status: status,
      receivedBytes: (json['receivedBytes'] as num?)?.toInt() ?? 0,
      totalBytes: (json['totalBytes'] as num?)?.toInt() ?? 0,
      error: _nonEmptyOrNull(json['error']?.toString()),
    );
  }
}

String? _nonEmptyOrNull(String? value) {
  if (value == null) return null;
  final trimmed = value.trim();
  return trimmed.isEmpty ? null : trimmed;
}

String? _stripHtml(String? raw) {
  if (raw == null) return null;
  final cleaned = raw
      .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
      .replaceAll(RegExp(r'<[^>]*>'), '')
      .replaceAll('&amp;', '&')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&#039;', "'")
      .trim();
  return cleaned.isEmpty ? null : cleaned;
}
