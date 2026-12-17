/// Models for K-Drama and Asian Drama discovery, details, streaming, and downloads.

class KdramaSubtitle {
  final String url;
  final String lang;
  final String label;

  const KdramaSubtitle({
    required this.url,
    required this.lang,
    String? label,
  }) : label = label ?? lang;

  factory KdramaSubtitle.fromJson(Map<String, dynamic> json) {
    final lang = (json['lang'] ?? json['language'] ?? 'Unknown').toString();
    return KdramaSubtitle(
      url: (json['url'] ?? json['file'] ?? '').toString(),
      lang: lang,
      label: json['label']?.toString() ?? lang,
    );
  }

  Map<String, dynamic> toJson() => {
        'url': url,
        'lang': lang,
        'label': label,
      };
}

class KdramaStreamSource {
  final String url;
  final String quality;
  final String serverName;
  final Map<String, String> headers;
  final bool isM3u8;
  final List<KdramaSubtitle> subtitles;

  const KdramaStreamSource({
    required this.url,
    this.quality = 'auto',
    required this.serverName,
    this.headers = const {},
    this.isM3u8 = false,
    this.subtitles = const [],
  });

  factory KdramaStreamSource.fromJson(
    Map<String, dynamic> json, {
    String defaultServer = 'Unknown',
  }) {
    final rawHeaders = json['headers'];
    final parsedHeaders = <String, String>{};
    if (rawHeaders is Map) {
      rawHeaders.forEach((key, value) {
        if (key != null && value != null) {
          parsedHeaders[key.toString()] = value.toString();
        }
      });
    }

    final rawSubs = json['subtitles'];
    final parsedSubs = rawSubs is List
        ? rawSubs
            .whereType<Map>()
            .map((e) => KdramaSubtitle.fromJson(Map<String, dynamic>.from(e)))
            .where((s) => s.url.isNotEmpty)
            .toList()
        : <KdramaSubtitle>[];

    final url = (json['url'] ?? '').toString();
    final rawIsM3u8 = json['isM3U8'] ?? json['isM3u8'];
    final bool isM3u8 = rawIsM3u8 == true ||
        rawIsM3u8?.toString().toLowerCase() == 'true' ||
        url.contains('.m3u8');

    return KdramaStreamSource(
      url: url,
      quality: (json['quality'] ?? 'auto').toString(),
      serverName: (json['serverName'] ?? json['server'] ?? defaultServer).toString(),
      headers: parsedHeaders,
      isM3u8: isM3u8,
      subtitles: parsedSubs,
    );
  }

  KdramaStreamSource copyWith({
    String? url,
    String? quality,
    String? serverName,
    Map<String, String>? headers,
    bool? isM3u8,
    List<KdramaSubtitle>? subtitles,
  }) {
    return KdramaStreamSource(
      url: url ?? this.url,
      quality: quality ?? this.quality,
      serverName: serverName ?? this.serverName,
      headers: headers ?? this.headers,
      isM3u8: isM3u8 ?? this.isM3u8,
      subtitles: subtitles ?? this.subtitles,
    );
  }

  Map<String, dynamic> toJson() => {
        'url': url,
        'quality': quality,
        'serverName': serverName,
        'headers': headers,
        'isM3u8': isM3u8,
        'subtitles': subtitles.map((s) => s.toJson()).toList(),
      };
}

class KdramaEpisode {
  final String id;
  final int episodeNumber;
  final int seasonNumber;
  final String title;
  final String? overview;
  final String? stillPath;
  final String? airDate;
  final String? url;

  const KdramaEpisode({
    required this.id,
    required this.episodeNumber,
    this.seasonNumber = 1,
    required this.title,
    this.overview,
    this.stillPath,
    this.airDate,
    this.url,
  });

  factory KdramaEpisode.fromTmdbJson(
    Map<String, dynamic> json, {
    int? tvId,
  }) {
    final epNum = (json['episode_number'] as num?)?.toInt() ?? 0;
    final seasonNum = (json['season_number'] as num?)?.toInt() ?? 1;
    final rawId = json['id']?.toString() ??
        (tvId != null ? '$tvId:s$seasonNum:e$epNum' : 's${seasonNum}e$epNum');
    return KdramaEpisode(
      id: rawId,
      episodeNumber: epNum,
      seasonNumber: seasonNum,
      title: (json['name'] ?? 'Episode $epNum').toString(),
      overview: json['overview']?.toString(),
      stillPath: json['still_path']?.toString(),
      airDate: json['air_date']?.toString(),
    );
  }

  factory KdramaEpisode.fromJson(Map<String, dynamic> json) {
    final epNum =
        (json['episodeNumber'] ?? json['episode_number'] ?? json['episode'] as num?)
                ?.toInt() ??
            int.tryParse(json['episode']?.toString() ?? '') ??
            0;
    return KdramaEpisode(
      id: (json['id'] ?? '').toString(),
      episodeNumber: epNum,
      seasonNumber:
          (json['seasonNumber'] ?? json['season_number'] as num?)?.toInt() ?? 1,
      title: (json['title'] ?? json['name'] ?? 'Episode $epNum').toString(),
      overview: json['overview']?.toString(),
      stillPath: (json['stillPath'] ?? json['still_path'])?.toString(),
      airDate: (json['airDate'] ?? json['air_date'] ?? json['releaseDate'])
          ?.toString(),
      url: json['url']?.toString(),
    );
  }

  String get stillUrl {
    if (stillPath == null || stillPath!.isEmpty) return '';
    if (stillPath!.startsWith('http')) return stillPath!;
    return 'https://image.tmdb.org/t/p/w300$stillPath';
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'episodeNumber': episodeNumber,
        'seasonNumber': seasonNumber,
        'title': title,
        'overview': overview,
        'stillPath': stillPath,
        'airDate': airDate,
        'url': url,
      };
}

class KdramaItem {
  final String id;
  final int? tmdbId;
  final String title;
  final String? originalTitle;
  final String? overview;
  final String? posterPath;
  final String? backdropPath;
  final String? firstAirDate;
  final double voteAverage;
  final int voteCount;
  final String originalLanguage;
  final List<String> originCountry;
  final List<int> genreIds;
  final String? sourceProvider;
  final String? detailUrl;

  const KdramaItem({
    required this.id,
    this.tmdbId,
    required this.title,
    this.originalTitle,
    this.overview,
    this.posterPath,
    this.backdropPath,
    this.firstAirDate,
    this.voteAverage = 0.0,
    this.voteCount = 0,
    this.originalLanguage = 'ko',
    this.originCountry = const [],
    this.genreIds = const [],
    this.sourceProvider,
    this.detailUrl,
  });

  factory KdramaItem.fromTmdbJson(Map<String, dynamic> json) {
    final rawId = (json['id'] as num?)?.toInt() ?? 0;
    return KdramaItem(
      id: rawId.toString(),
      tmdbId: rawId > 0 ? rawId : null,
      title: (json['name'] ?? json['title'] ?? json['original_name'] ?? '')
          .toString(),
      originalTitle:
          (json['original_name'] ?? json['original_title'])?.toString(),
      overview: json['overview']?.toString(),
      posterPath: json['poster_path']?.toString(),
      backdropPath: json['backdrop_path']?.toString(),
      firstAirDate:
          (json['first_air_date'] ?? json['release_date'])?.toString(),
      voteAverage: (json['vote_average'] as num?)?.toDouble() ?? 0.0,
      voteCount: (json['vote_count'] as num?)?.toInt() ?? 0,
      originalLanguage: (json['original_language'] ?? 'ko').toString(),
      originCountry: (json['origin_country'] as List?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      genreIds: (json['genre_ids'] as List?)
              ?.map((e) => (e as num).toInt())
              .toList() ??
          const [],
      sourceProvider: 'tmdb',
    );
  }

  factory KdramaItem.fromJson(Map<String, dynamic> json) {
    return KdramaItem(
      id: (json['id'] ?? '').toString(),
      tmdbId: (json['tmdbId'] as num?)?.toInt(),
      title: (json['title'] ?? json['name'] ?? '').toString(),
      originalTitle: json['originalTitle']?.toString(),
      overview: json['overview']?.toString(),
      posterPath: (json['posterPath'] ?? json['image'] ?? json['poster_path'])
          ?.toString(),
      backdropPath:
          (json['backdropPath'] ?? json['backdrop_path'])?.toString(),
      firstAirDate:
          (json['firstAirDate'] ?? json['first_air_date'] ?? json['releaseDate'])
              ?.toString(),
      voteAverage: (json['voteAverage'] as num?)?.toDouble() ?? 0.0,
      voteCount: (json['voteCount'] as num?)?.toInt() ?? 0,
      originalLanguage: (json['originalLanguage'] ?? 'ko').toString(),
      originCountry: (json['originCountry'] as List?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      genreIds: (json['genreIds'] as List?)
              ?.map((e) => (e as num).toInt())
              .toList() ??
          const [],
      sourceProvider: json['sourceProvider']?.toString(),
      detailUrl: (json['detailUrl'] ?? json['url'])?.toString(),
    );
  }

  String get posterUrl {
    if (posterPath == null || posterPath!.isEmpty) return '';
    if (posterPath!.startsWith('http')) return posterPath!;
    return 'https://image.tmdb.org/t/p/w500$posterPath';
  }

  String get backdropUrl {
    if (backdropPath == null || backdropPath!.isEmpty) return '';
    if (backdropPath!.startsWith('http')) return backdropPath!;
    return 'https://image.tmdb.org/t/p/w1280$backdropPath';
  }

  String get year => (firstAirDate != null && firstAirDate!.length >= 4)
      ? firstAirDate!.substring(0, 4)
      : '';

  String get ratingText =>
      voteAverage > 0 ? voteAverage.toStringAsFixed(1) : 'N/A';

  Map<String, dynamic> toJson() => {
        'id': id,
        'tmdbId': tmdbId,
        'title': title,
        'originalTitle': originalTitle,
        'overview': overview,
        'posterPath': posterPath,
        'backdropPath': backdropPath,
        'firstAirDate': firstAirDate,
        'voteAverage': voteAverage,
        'voteCount': voteCount,
        'originalLanguage': originalLanguage,
        'originCountry': originCountry,
        'genreIds': genreIds,
        'sourceProvider': sourceProvider,
        'detailUrl': detailUrl,
      };
}

class KdramaDetail {
  final KdramaItem item;
  final int? numberOfSeasons;
  final int? numberOfEpisodes;
  final List<String> genres;
  final List<KdramaEpisode> episodes;
  final List<KdramaItem> similar;
  final String? status;
  final String? imdbId;
  final String? dramaSlug;

  const KdramaDetail({
    required this.item,
    this.numberOfSeasons,
    this.numberOfEpisodes,
    this.genres = const [],
    this.episodes = const [],
    this.similar = const [],
    this.status,
    this.imdbId,
    this.dramaSlug,
  });

  factory KdramaDetail.fromJson(Map<String, dynamic> json) {
    return KdramaDetail(
      item: KdramaItem.fromJson(
        Map<String, dynamic>.from(json['item'] as Map? ?? const {}),
      ),
      numberOfSeasons: (json['numberOfSeasons'] as num?)?.toInt(),
      numberOfEpisodes: (json['numberOfEpisodes'] as num?)?.toInt(),
      genres:
          (json['genres'] as List?)?.map((e) => e.toString()).toList() ?? const [],
      episodes: (json['episodes'] as List?)
              ?.whereType<Map>()
              .map((e) => KdramaEpisode.fromJson(Map<String, dynamic>.from(e)))
              .toList() ??
          const [],
      similar: (json['similar'] as List?)
              ?.whereType<Map>()
              .map((e) => KdramaItem.fromJson(Map<String, dynamic>.from(e)))
              .toList() ??
          const [],
      status: json['status']?.toString(),
      imdbId: json['imdbId']?.toString(),
      dramaSlug: json['dramaSlug']?.toString(),
    );
  }

  Map<String, dynamic> toJson() => {
        'item': item.toJson(),
        'numberOfSeasons': numberOfSeasons,
        'numberOfEpisodes': numberOfEpisodes,
        'genres': genres,
        'episodes': episodes.map((e) => e.toJson()).toList(),
        'similar': similar.map((s) => s.toJson()).toList(),
        'status': status,
        'imdbId': imdbId,
        'dramaSlug': dramaSlug,
      };
}

class KdramaHomeFeed {
  final List<KdramaItem> trending;
  final List<KdramaItem> popular;
  final List<KdramaItem> currentlyAiring;
  final List<KdramaItem> topRated;
  final DateTime fetchedAt;

  KdramaHomeFeed({
    this.trending = const [],
    this.popular = const [],
    this.currentlyAiring = const [],
    this.topRated = const [],
    DateTime? fetchedAt,
  }) : fetchedAt = fetchedAt ?? DateTime.now();

  bool get isEmpty =>
      trending.isEmpty &&
      popular.isEmpty &&
      currentlyAiring.isEmpty &&
      topRated.isEmpty;

  factory KdramaHomeFeed.fromJson(Map<String, dynamic> json) {
    List<KdramaItem> parseList(dynamic raw) {
      if (raw is! List) return const [];
      return raw
          .whereType<Map>()
          .map((e) => KdramaItem.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    }

    return KdramaHomeFeed(
      trending: parseList(json['trending']),
      popular: parseList(json['popular']),
      currentlyAiring: parseList(json['currentlyAiring']),
      topRated: parseList(json['topRated']),
      fetchedAt: json['fetchedAt'] != null
          ? DateTime.tryParse(json['fetchedAt'].toString()) ?? DateTime.now()
          : DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() => {
        'trending': trending.map((e) => e.toJson()).toList(),
        'popular': popular.map((e) => e.toJson()).toList(),
        'currentlyAiring': currentlyAiring.map((e) => e.toJson()).toList(),
        'topRated': topRated.map((e) => e.toJson()).toList(),
        'fetchedAt': fetchedAt.toIso8601String(),
      };
}
