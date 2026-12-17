import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:dio/dio.dart';
import 'package:html/parser.dart' as html_parser;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:zuno/models/kdrama_models.dart';
import 'package:zuno/services/kisskh_token.dart';

/// Core K-Drama & Asian Drama service providing:
/// - Homepage discovery (TMDB Korean/Asian endpoints + scraper fallback)
/// - Search & drama/episode details
/// - Multi-source streaming with automatic server/provider fallback
/// - Episode download with Referer/Origin headers & progress tracking
class KdramaService {
  static const String _tmdbPrimaryUrl = 'https://api.themoviedb.org/3';
  static const String _tmdbMirrorUrl = 'https://api.tmdb.org/3';
  static const String _tmdbBearerToken =
      'eyJhbGciOiJIUzI1NiJ9.eyJhdWQiOiIwMTFmMGY4MjYxMTAzMDk1MTRiM2U5MjMxODY3NjE0ZSIsInN1YiI6IjY0ZDM1ZDZhMDM3MjY0MDBmZmZjN2M3ZCIsInNjb3BlcyI6WyJhcGlfcmVhZCJdLCJ2ZXJzaW9uIjoxfQ.TpzrrzlL_IEwa7uovSoSWI_8fwByw8FbP0aCbMk_2Y0';

  static const String _defaultUserAgent =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36';

  /// TMDB adult/erotica keyword exclusions (ported from kstream categories.ts).
  static const String _excludedKeywords =
      '256466,325693,155477,159551,198385,195669,320667,341305';

  /// TMDB reality/talk genre IDs excluded from scripted K-Drama feeds.
  static const String _genreReality = '10764';

  /// Supported Asian drama original languages on TMDB.
  static const Set<String> asianLanguages = {'ko', 'zh', 'ja', 'th', 'tl'};

  static const Duration _probeTimeout = Duration(seconds: 5);
  static const Duration _mirrorTimeout = Duration(seconds: 6);

  /// Known Dramacool HTML mirrors for direct scraping fallback.
  /// Ordered by observed reachability (`watchasian.sk` is primary; others are
  /// kept as fallbacks with fast timeouts).
  static const List<String> _dramacoolMirrors = [
    'https://watchasian.sk',
    'https://asianc.sh',
    'https://dramacool.pa',
  ];

  /// Ordered server names tried on Consumet/SpyCLI Dramacool API.
  static const List<String> _defaultServers = [
    'asianload',
    'streamwish',
    'doodstream',
    'streamtape',
  ];

  /// Korean broadcast network IDs on TMDB (ported from kstream tmdb.ts).
  static const Map<String, String> koreanNetworks = {
    'KBS': '2',
    'MBC': '86',
    'SBS': '2141',
    'tvN': '866',
    'JTBC': '885',
  };

  static const String _spycliKeyManifestUrl =
      'https://api.github.com/repos/junioralive/spycli-api/contents/keys/apikey.txt';

  final Dio _dio;
  final String? _dramacoolApiBaseUrl;
  String? _resolvedSpycliApiUrl;
  final Future<Directory> Function()? _documentsDirProvider;

  KdramaService({
    Dio? dio,
    String? dramacoolApiBaseUrl,
    Future<Directory> Function()? documentsDirProvider,
  })  : _dio = dio ??
            Dio(BaseOptions(
              connectTimeout: const Duration(seconds: 10),
              receiveTimeout: const Duration(seconds: 15),
              headers: const {
                'User-Agent': _defaultUserAgent,
                'Accept': 'application/json, text/html, */*',
              },
            )),
        _dramacoolApiBaseUrl = dramacoolApiBaseUrl,
        _documentsDirProvider = documentsDirProvider;

  /// Resolves the Dramacool/AIOS API base URL: uses explicit constructor URL
  /// if provided, or dynamically fetches SpyCLI's base URL from GitHub manifest.
  Future<String?> resolveApiBaseUrl() async {
    if (_dramacoolApiBaseUrl != null && _dramacoolApiBaseUrl!.isNotEmpty) {
      return _dramacoolApiBaseUrl!.endsWith('/')
          ? _dramacoolApiBaseUrl!
          : '$_dramacoolApiBaseUrl/';
    }
    if (_resolvedSpycliApiUrl != null) return _resolvedSpycliApiUrl;

    try {
      final res = await _dio.get(_spycliKeyManifestUrl);
      if (res.data is Map && res.data['content'] != null) {
        final rawB64 =
            res.data['content'].toString().replaceAll(RegExp(r'\s+'), '');
        final decoded = utf8.decode(base64Decode(rawB64)).trim();
        if (decoded.startsWith('http')) {
          _resolvedSpycliApiUrl =
              decoded.endsWith('/') ? decoded : '$decoded/';
          return _resolvedSpycliApiUrl;
        }
      }
    } catch (_) {
      // Optional dynamic discovery; fall back to direct HTML mirrors.
    }
    return null;
  }

  Map<String, String> get _tmdbHeaders => const {
        'Authorization': 'Bearer $_tmdbBearerToken',
        'Content-Type': 'application/json',
      };

  Future<Response<dynamic>> _tmdbGet(
    String path, {
    Map<String, dynamic>? queryParameters,
  }) async {
    try {
      return await _dio.get(
        '$_tmdbPrimaryUrl$path',
        queryParameters: queryParameters,
        options: Options(headers: _tmdbHeaders),
      );
    } catch (_) {
      return await _dio.get(
        '$_tmdbMirrorUrl$path',
        queryParameters: queryParameters,
        options: Options(headers: _tmdbHeaders),
      );
    }
  }

  List<KdramaItem> _parseTmdbList(dynamic data) {
    if (data is! Map || data['results'] is! List) return const [];
    return (data['results'] as List)
        .whereType<Map>()
        .where((item) => item['adult'] != true)
        .map((item) => KdramaItem.fromTmdbJson(Map<String, dynamic>.from(item)))
        .where((item) => item.title.isNotEmpty)
        .toList();
  }

  // ==================== HOMEPAGE DATA ====================

  /// Fetches K-Drama & Asian Drama homepage sections:
  /// trending, popular (Asian dramas), currently airing, and top rated.
  /// Falls back to Dramacool HTML homepage scraping if TMDB is unreachable.
  Future<KdramaHomeFeed> getHomeFeed() async {
    try {
      final results = await Future.wait([
        getTrendingKdramas(),
        getPopularAsianDramas(),
        getCurrentlyAiringKdramas(),
        getTopRatedKdramas(),
      ]);

      final feed = KdramaHomeFeed(
        trending: results[0],
        popular: results[1],
        currentlyAiring: results[2],
        topRated: results[3],
      );

      if (!feed.isEmpty) return feed;
    } catch (_) {
      // Fall through to scraper fallback.
    }

    return _scrapeHomepageFallback();
  }

  Future<List<KdramaItem>> getTrendingKdramas({int page = 1}) async {
    try {
      final response = await _tmdbGet('/discover/tv', queryParameters: {
        'language': 'en-US',
        'with_original_language': 'ko',
        'without_genres': _genreReality,
        'without_keywords': _excludedKeywords,
        'sort_by': 'popularity.desc',
        'vote_count.gte': 20,
        'include_adult': false,
        'page': page,
      });
      return _parseTmdbList(response.data);
    } catch (_) {
      return const [];
    }
  }

  Future<List<KdramaItem>> getPopularAsianDramas({int page = 1}) async {
    try {
      final response = await _tmdbGet('/discover/tv', queryParameters: {
        'language': 'en-US',
        'with_original_language': 'ko|zh|ja|th',
        'without_genres': '16,$_genreReality',
        'without_keywords': _excludedKeywords,
        'sort_by': 'popularity.desc',
        'vote_count.gte': 20,
        'include_adult': false,
        'page': page,
      });
      return _parseTmdbList(response.data);
    } catch (_) {
      return const [];
    }
  }

  Future<List<KdramaItem>> getCurrentlyAiringKdramas({int page = 1}) async {
    try {
      final now = DateTime.now();
      final recent = now.subtract(const Duration(days: 60));
      final dateStr =
          '${recent.year}-${recent.month.toString().padLeft(2, '0')}-${recent.day.toString().padLeft(2, '0')}';

      final response = await _tmdbGet('/discover/tv', queryParameters: {
        'language': 'en-US',
        'with_original_language': 'ko',
        'without_genres': _genreReality,
        'without_keywords': _excludedKeywords,
        'air_date.gte': dateStr,
        'sort_by': 'popularity.desc',
        'include_adult': false,
        'page': page,
      });
      return _parseTmdbList(response.data);
    } catch (_) {
      return const [];
    }
  }

  Future<List<KdramaItem>> getTopRatedKdramas({int page = 1}) async {
    try {
      final response = await _tmdbGet('/discover/tv', queryParameters: {
        'language': 'en-US',
        'with_original_language': 'ko',
        'without_genres': _genreReality,
        'without_keywords': _excludedKeywords,
        'sort_by': 'vote_average.desc',
        'vote_count.gte': 100,
        'include_adult': false,
        'page': page,
      });
      return _parseTmdbList(response.data);
    } catch (_) {
      return const [];
    }
  }

  Future<KdramaHomeFeed> _scrapeHomepageFallback() async {
    for (final mirror in _dramacoolMirrors) {
      try {
        final response = await _dio
            .get<String>(
              mirror,
              options: Options(
                responseType: ResponseType.plain,
                headers: {'Referer': '$mirror/'},
                sendTimeout: _mirrorTimeout,
                receiveTimeout: _mirrorTimeout,
              ),
            )
            .timeout(_mirrorTimeout);
        final body = response.data;
        if (body == null || body.isEmpty || hasBrowserChallenge(body)) continue;
        final items = parseDramacoolListHtml(body, baseUrl: mirror);
        if (items.isNotEmpty) {
          return KdramaHomeFeed(
            trending: items.take(10).toList(),
            popular: items,
            currentlyAiring: items.take(10).toList(),
            topRated: items,
          );
        }
      } catch (_) {
        continue;
      }
    }
    return KdramaHomeFeed();
  }

  // ==================== SEARCH & DETAILS ====================

  /// Searches K-Dramas and Asian dramas by title.
  /// Filters TMDB results by Asian original languages (or [language] if given)
  /// and falls back to Dramacool search if TMDB fails or returns empty.
  Future<List<KdramaItem>> searchDramas(
    String query, {
    int page = 1,
    String? language,
  }) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return const [];

    try {
      final response = await _tmdbGet('/search/tv', queryParameters: {
        'query': trimmed,
        'language': 'en-US',
        'include_adult': false,
        'page': page,
      });

      final all = _parseTmdbList(response.data);
      final targetLangs =
          language != null ? {language.toLowerCase()} : asianLanguages;
      final filtered = all
          .where((d) => targetLangs.contains(d.originalLanguage.toLowerCase()))
          .toList();

      if (filtered.isNotEmpty) return filtered;
    } catch (_) {
      // Fall back to Dramacool search.
    }

    return searchDramacool(trimmed, page: page);
  }

  /// Searches Dramacool via configured/SpyCLI REST API or direct HTML mirror scraping.
  Future<List<KdramaItem>> searchDramacool(String query, {int page = 1}) async {
    final base = await resolveApiBaseUrl();
    if (base != null) {
      try {
        final response = await _dio.get(
          '${base}dramacool/search',
          queryParameters: {'query': query, 'page': page},
        );
        final data = response.data;
        if (data is Map && data['results'] is List) {
          return (data['results'] as List)
              .whereType<Map>()
              .map((e) => KdramaItem.fromJson({
                    ...Map<String, dynamic>.from(e),
                    'sourceProvider': 'dramacool',
                  }))
              .where((item) => item.title.isNotEmpty)
              .toList();
        }
      } catch (_) {
        // Fall back to HTML mirrors.
      }
    }

    for (final mirror in _dramacoolMirrors) {
      try {
        final response = await _dio
            .get<String>(
              '$mirror/search',
              queryParameters: {'keyword': query, 'page': page},
              options: Options(
                responseType: ResponseType.plain,
                headers: {'Referer': '$mirror/'},
                sendTimeout: _mirrorTimeout,
                receiveTimeout: _mirrorTimeout,
              ),
            )
            .timeout(_mirrorTimeout);
        final body = response.data;
        if (body == null || body.isEmpty || hasBrowserChallenge(body)) continue;
        final items = parseDramacoolListHtml(body, baseUrl: mirror);
        if (items.isNotEmpty) return items;
      } catch (_) {
        continue;
      }
    }

    return const [];
  }

  /// Fetches full drama details and episodes.
  /// Supports TMDB numeric IDs as well as Dramacool slugs/URLs.
  Future<KdramaDetail> getDramaDetail(
    String idOrSlug, {
    int? tmdbId,
    int season = 1,
  }) async {
    final resolvedTmdbId = tmdbId ?? int.tryParse(idOrSlug);
    if (resolvedTmdbId != null && resolvedTmdbId > 0) {
      try {
        final response = await _tmdbGet('/tv/$resolvedTmdbId', queryParameters: {
          'language': 'en-US',
          'append_to_response': 'similar,external_ids',
        });

        final data = Map<String, dynamic>.from(response.data as Map);
        final item = KdramaItem.fromTmdbJson(data);
        final genres = (data['genres'] as List?)
                ?.whereType<Map>()
                .map((g) => (g['name'] ?? '').toString())
                .where((n) => n.isNotEmpty)
                .toList() ??
            const <String>[];
        final similar = _parseTmdbList(data['similar']);
        final episodes = await getSeasonEpisodes(resolvedTmdbId, season);

        return KdramaDetail(
          item: item,
          numberOfSeasons: (data['number_of_seasons'] as num?)?.toInt(),
          numberOfEpisodes: (data['number_of_episodes'] as num?)?.toInt(),
          genres: genres,
          episodes: episodes,
          similar: similar,
          status: data['status']?.toString(),
          imdbId: data['external_ids']?['imdb_id']?.toString(),
        );
      } catch (_) {
        // Fall through to scraper detail if TMDB fails.
      }
    }

    return _getDramacoolDetail(idOrSlug);
  }

  Future<List<KdramaEpisode>> getSeasonEpisodes(
    int tmdbId,
    int seasonNumber,
  ) async {
    try {
      final response = await _tmdbGet(
        '/tv/$tmdbId/season/$seasonNumber',
        queryParameters: {'language': 'en-US'},
      );
      final data = response.data;
      if (data is! Map || data['episodes'] is! List) return const [];
      return (data['episodes'] as List)
          .whereType<Map>()
          .map((e) => KdramaEpisode.fromTmdbJson(
                Map<String, dynamic>.from(e),
                tvId: tmdbId,
              ))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<KdramaDetail> _getDramacoolDetail(String idOrUrl) async {
    final base = await resolveApiBaseUrl();
    if (base != null) {
      try {
        final response = await _dio.get(
          '${base}dramacool/info',
          queryParameters: {'id': idOrUrl},
        );
        final data = response.data;
        if (data is Map) {
          final map = Map<String, dynamic>.from(data);
          final episodes = (map['episodes'] as List?)
                  ?.whereType<Map>()
                  .map((e) => KdramaEpisode.fromJson(Map<String, dynamic>.from(e)))
                  .toList() ??
              const <KdramaEpisode>[];
          return KdramaDetail(
            item: KdramaItem.fromJson({
              ...map,
              'id': idOrUrl,
              'sourceProvider': 'dramacool',
            }),
            numberOfSeasons: 1,
            numberOfEpisodes: episodes.length,
            genres: (map['genres'] as List?)
                    ?.map((e) => e.toString())
                    .toList() ??
                const [],
            episodes: episodes,
            status: map['status']?.toString(),
            dramaSlug: idOrUrl,
          );
        }
      } catch (_) {
        // Fall through to HTML scraping.
      }
    }

    final candidateUrls = idOrUrl.startsWith('http')
        ? [idOrUrl]
        : _dramacoolMirrors
            .map((m) => idOrUrl.startsWith('/') ? '$m$idOrUrl' : '$m/$idOrUrl')
            .toList();

    for (final url in candidateUrls) {
      try {
        final uri = Uri.parse(url);
        final origin = '${uri.scheme}://${uri.host}';
        final response = await _dio
            .get<String>(
              url,
              options: Options(
                responseType: ResponseType.plain,
                headers: {'Referer': '$origin/'},
                sendTimeout: _mirrorTimeout,
                receiveTimeout: _mirrorTimeout,
              ),
            )
            .timeout(_mirrorTimeout);
        final body = response.data;
        if (body == null || body.isEmpty || hasBrowserChallenge(body)) continue;
        final detail = parseDramacoolDetailHtml(
          body,
          dramaId: idOrUrl,
          baseUrl: origin,
        );
        if (detail.item.title.isNotEmpty || detail.episodes.isNotEmpty) {
          return detail;
        }
      } catch (_) {
        continue;
      }
    }

    throw Exception('Unable to fetch drama details for "$idOrUrl"');
  }

  // ==================== MULTI-SOURCE STREAMING & FALLBACK ====================

  static const String _kissKhBaseUrl = 'https://kisskh.is';
  final Map<String, List<Map<String, dynamic>>> _kissKhEpisodesCache = {};

  dynamic _decodeJsonIfNeeded(dynamic data) {
    if (data is String) {
      final trimmed = data.trim();
      if (trimmed.startsWith('{') || trimmed.startsWith('[')) {
        try {
          return jsonDecode(trimmed);
        } catch (_) {}
      }
    }
    return data;
  }

  /// Resolves direct MP4/HLS streams + subtitles from KissKH (`kisskh.is`)
  /// using pure-Dart [KissKhToken] generation.
  Future<List<KdramaStreamSource>> getKissKhEpisodeStreams({
    required String dramaTitle,
    required int episode,
  }) async {
    final cleanTitle = dramaTitle.trim();
    if (cleanTitle.isEmpty) return const [];
    final cacheKey = cleanTitle.toLowerCase();

    try {
      var episodes = _kissKhEpisodesCache[cacheKey];
      if (episodes == null) {
        final searchRes = await _dio.get<dynamic>(
          '$_kissKhBaseUrl/api/DramaList/Search',
          queryParameters: {'q': cleanTitle, 'type': '0'},
          options: Options(
            sendTimeout: _mirrorTimeout,
            receiveTimeout: _mirrorTimeout,
            headers: {
              'User-Agent': _defaultUserAgent,
              'Referer': '$_kissKhBaseUrl/',
            },
          ),
        );
        final searchDecoded = _decodeJsonIfNeeded(searchRes.data);
        final list = searchDecoded is List ? searchDecoded : const [];
        if (list.isEmpty) return const [];

        Map<String, dynamic>? picked;
        for (final raw in list) {
          if (raw is! Map) continue;
          final map = Map<String, dynamic>.from(raw);
          final title = map['title']?.toString().trim().toLowerCase() ?? '';
          if (title == cacheKey) {
            picked = map;
            break;
          }
          picked ??= map;
        }
        final kissId = (picked?['id'] as num?)?.toInt();
        if (kissId == null || kissId <= 0) return const [];

        final detailRes = await _dio.get<dynamic>(
          '$_kissKhBaseUrl/api/DramaList/Drama/$kissId',
          queryParameters: {'isq': 'false'},
          options: Options(
            sendTimeout: _mirrorTimeout,
            receiveTimeout: _mirrorTimeout,
            headers: {
              'User-Agent': _defaultUserAgent,
              'Referer': '$_kissKhBaseUrl/',
            },
          ),
        );
        final detailDecoded = _decodeJsonIfNeeded(detailRes.data);
        final detailData = detailDecoded is Map
            ? Map<String, dynamic>.from(detailDecoded)
            : const <String, dynamic>{};
        final rawEps = detailData['episodes'] is List
            ? detailData['episodes'] as List
            : const [];
        episodes = rawEps
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
        if (episodes.isNotEmpty) {
          _kissKhEpisodesCache[cacheKey] = episodes;
        }
      }

      Map<String, dynamic>? targetEp;
      for (final ep in episodes) {
        final numVal = (ep['number'] as num?)?.round();
        if (numVal == episode) {
          targetEp = ep;
          break;
        }
      }
      final epId = (targetEp?['id'] as num?)?.toInt();
      if (epId == null || epId <= 0) return const [];

      final kkey = KissKhToken.generate(epId);
      final epRes = await _dio.get<dynamic>(
        '$_kissKhBaseUrl/api/DramaList/Episode/$epId.png',
        queryParameters: {'err': 'false', 'ts': '', 'time': '', 'kkey': kkey},
        options: Options(
          sendTimeout: _mirrorTimeout,
          receiveTimeout: _mirrorTimeout,
          headers: {
            'User-Agent': _defaultUserAgent,
            'Referer': '$_kissKhBaseUrl/',
            'Origin': _kissKhBaseUrl,
          },
        ),
      );
      final epDecoded = _decodeJsonIfNeeded(epRes.data);
      final epData = epDecoded is Map
          ? Map<String, dynamic>.from(epDecoded)
          : const <String, dynamic>{};
      final videoUrl = epData['Video']?.toString().trim() ?? '';
      if (videoUrl.isEmpty || !videoUrl.startsWith('http')) return const [];

      final subs = <KdramaSubtitle>[];
      try {
        final subKey =
            KissKhToken.generate(epId, uid: KissKhToken.subtitleUid);
        final subRes = await _dio.get<dynamic>(
          '$_kissKhBaseUrl/api/Sub/$epId',
          queryParameters: {'kkey': subKey},
          options: Options(
            sendTimeout: _probeTimeout,
            receiveTimeout: _probeTimeout,
            headers: {
              'User-Agent': _defaultUserAgent,
              'Referer': '$_kissKhBaseUrl/',
            },
          ),
        );
        if (subRes.data is List) {
          for (final rawSub in subRes.data as List) {
            if (rawSub is! Map) continue;
            final src = rawSub['src']?.toString().trim() ?? '';
            if (src.isEmpty ||
                (!src.contains('.srt') && !src.contains('.vtt'))) {
              continue;
            }
            subs.add(KdramaSubtitle(
              url: src,
              label: rawSub['label']?.toString() ?? 'Subtitle',
              lang: rawSub['land']?.toString() ?? 'en',
            ));
          }
        }
      } catch (_) {}

      return [
        KdramaStreamSource(
          url: videoUrl,
          quality: 'HD',
          serverName: 'KissKH',
          headers: const {
            'Referer': '$_kissKhBaseUrl/',
            'Origin': _kissKhBaseUrl,
            'User-Agent': _defaultUserAgent,
          },
          isM3u8: videoUrl.contains('.m3u8'),
          subtitles: subs,
        ),
      ];
    } catch (_) {
      return const [];
    }
  }

  /// Collects streaming sources for an episode across KissKH, Dramacool API
  /// servers, direct HTML embed scraping, and SpyCLI AIOS endpoints.
  Future<List<KdramaStreamSource>> getEpisodeStreams({
    String? episodeId,
    String? dramaId,
    String? dramaTitle,
    String? episodeUrl,
    int? tmdbId,
    int season = 1,
    int episode = 1,
    List<String> servers = _defaultServers,
  }) async {
    if (dramaTitle != null && dramaTitle.trim().isNotEmpty) {
      final kissSources = await getKissKhEpisodeStreams(
        dramaTitle: dramaTitle,
        episode: episode,
      );
      if (kissSources.isNotEmpty) {
        return kissSources;
      }
    }

    final sources = <KdramaStreamSource>[];
    var resolvedEpisodeUrl = episodeUrl;

    final apiBase = await resolveApiBaseUrl();

    // 0. If opened from TMDB without a Dramacool episodeUrl, look up by title.
    if ((resolvedEpisodeUrl == null || resolvedEpisodeUrl.isEmpty) &&
        dramaTitle != null &&
        dramaTitle.trim().isNotEmpty) {
      try {
        final matches = await searchDramacool(dramaTitle.trim());
        if (matches.isNotEmpty) {
          final detail = await getDramaDetail(matches.first.id);
          final epMatch = detail.episodes.where((e) => e.episodeNumber == episode);
          if (epMatch.isNotEmpty) {
            resolvedEpisodeUrl = epMatch.first.url;
          }
        }
      } catch (_) {}
    }

    // 1. SpyCLI / Consumet Dramacool API across multiple servers (parallel).
    if (apiBase != null && episodeId != null && episodeId.isNotEmpty) {
      final serverResults = await Future.wait(
        servers.map((server) async {
          try {
            final response = await _dio
                .get(
                  '${apiBase}dramacool/streaming',
                  queryParameters: {
                    'episodeId': episodeId,
                    if (dramaId != null && dramaId.isNotEmpty)
                      'mediaId': dramaId,
                    'server': server,
                  },
                  options: Options(
                    sendTimeout: _mirrorTimeout,
                    receiveTimeout: _mirrorTimeout,
                  ),
                )
                .timeout(_mirrorTimeout);
            return parseDramacoolApiSources(
              response.data,
              serverName: server,
            );
          } catch (_) {
            return const <KdramaStreamSource>[];
          }
        }),
      );
      for (final parsed in serverResults) {
        sources.addAll(parsed);
      }
    }

    // 2. Direct Dramacool HTML episode page -> server embeds -> extractors.
    if (resolvedEpisodeUrl != null && resolvedEpisodeUrl.isNotEmpty) {
      try {
        final uri = Uri.parse(resolvedEpisodeUrl);
        final origin = '${uri.scheme}://${uri.host}';
        final response = await _dio
            .get<String>(
              resolvedEpisodeUrl,
              options: Options(
                responseType: ResponseType.plain,
                headers: {'Referer': '$origin/'},
                sendTimeout: _mirrorTimeout,
                receiveTimeout: _mirrorTimeout,
              ),
            )
            .timeout(_mirrorTimeout);
        final body = response.data;
        if (body != null && body.isNotEmpty && !hasBrowserChallenge(body)) {
          final embeds = parseDramacoolEmbedServersHtml(body, baseUrl: origin);
          final extractedLists = await Future.wait(
            embeds.map(
              (entry) => tryExtractFromEmbed(
                entry.url,
                serverName: entry.serverName,
                referer: resolvedEpisodeUrl,
              ),
            ),
          );
          for (final extracted in extractedLists) {
            sources.addAll(extracted);
          }
        }
      } catch (_) {
        // Continue to next provider.
      }
    }

    // 3. SpyCLI AIOS fallback (VidSrc / VidSrcMe / FlixHQ) when TMDB ID is available.
    if (apiBase != null && tmdbId != null && tmdbId > 0) {
      final route = 'tv/$tmdbId/$season/$episode';
      final aiosResults = await Future.wait(
        ['vidsrc', 'vidsrcme', 'flixhq'].map((provider) async {
          try {
            final response = await _dio
                .get(
                  '${apiBase}aios/$provider/$route',
                  options: Options(
                    sendTimeout: _mirrorTimeout,
                    receiveTimeout: _mirrorTimeout,
                  ),
                )
                .timeout(_mirrorTimeout);
            return parseAiosSources(response.data, serverName: provider);
          } catch (_) {
            return const <KdramaStreamSource>[];
          }
        }),
      );
      for (final parsed in aiosResults) {
        sources.addAll(parsed);
      }
    }

    return _dedupeSources(sources);
  }

  /// Returns ordered embed fallback sources (ported from Zuno's MovieStreamService)
  /// so playback can always switch to an embed player if direct M3U8/MP4
  /// extractors are unavailable or blocked.
  List<KdramaStreamSource> getTvEmbedFallbacks(
    int tmdbId,
    int season,
    int episode, {
    String? imdbId,
  }) {
    final cleanImdb =
        (imdbId != null && imdbId.startsWith('tt')) ? imdbId : null;
    if (tmdbId <= 0 && cleanImdb == null) return const [];

    final list = <KdramaStreamSource>[];
    if (tmdbId > 0) {
      list.addAll([
        KdramaStreamSource(
          url: 'https://www.2embed.cc/embedtv/$tmdbId&s=$season&e=$episode',
          quality: 'HD',
          serverName: '2Embed',
          headers: const {'Referer': 'https://www.2embed.cc/'},
        ),
        KdramaStreamSource(
          url: 'https://vidlink.pro/tv/$tmdbId/$season/$episode?primaryColor=FF6F61&autoplay=true',
          quality: '4K / HD',
          serverName: 'VidLink Pro',
          headers: const {'Referer': 'https://vidlink.pro/'},
        ),
        KdramaStreamSource(
          url: 'https://vidsrc.cc/v2/embed/tv/$tmdbId/$season/$episode',
          quality: 'HD',
          serverName: 'VidSrc CC',
          headers: const {'Referer': 'https://vidsrc.cc/'},
        ),
        KdramaStreamSource(
          url: 'https://vidsrc.xyz/embed/tv/$tmdbId/$season-$episode',
          quality: 'HD',
          serverName: 'VidSrc XYZ',
          headers: const {'Referer': 'https://vidsrc.xyz/'},
        ),
        KdramaStreamSource(
          url: 'https://vidsrc.to/embed/tv/$tmdbId/$season/$episode',
          quality: 'HD',
          serverName: 'VidSrc TO',
          headers: const {'Referer': 'https://vidsrc.to/'},
        ),
        KdramaStreamSource(
          url: 'https://vidsrc.me/embed/tv?tmdb=$tmdbId&season=$season&episode=$episode',
          quality: 'HD',
          serverName: 'VidSrc ME',
          headers: const {'Referer': 'https://vidsrc.me/'},
        ),
      ]);
    }
    if (cleanImdb != null) {
      list.addAll([
        KdramaStreamSource(
          url: 'https://vidsrc.to/embed/tv/$cleanImdb/$season/$episode',
          quality: 'HD',
          serverName: 'VidSrc TO (IMDb)',
          headers: const {'Referer': 'https://vidsrc.to/'},
        ),
        KdramaStreamSource(
          url: 'https://multiembed.mov/?video_id=$cleanImdb&s=$season&e=$episode',
          quality: 'HD',
          serverName: 'MultiEmbed (IMDb)',
          headers: const {'Referer': 'https://multiembed.mov/'},
        ),
      ]);
    }
    return list;
  }

  /// Resolves the first working [KdramaStreamSource] from candidates,
  /// automatically falling back to the next server/provider if one fails.
  ///
  /// When [verifyReachability] is true, performs a lightweight HEAD/GET probe
  /// with each source's headers before returning it.
  /// When [includeEmbedFallbacks] is true and [tmdbId] is provided, falls back
  /// to [getTvEmbedFallbacks] if all direct streams fail.
  Future<KdramaStreamSource?> resolvePlayableStream({
    String? episodeId,
    String? dramaId,
    String? dramaTitle,
    String? episodeUrl,
    int? tmdbId,
    String? imdbId,
    int season = 1,
    int episode = 1,
    List<String> servers = _defaultServers,
    bool verifyReachability = true,
    bool includeEmbedFallbacks = false,
  }) async {
    final candidates = await getEpisodeStreams(
      episodeId: episodeId,
      dramaId: dramaId,
      dramaTitle: dramaTitle,
      episodeUrl: episodeUrl,
      tmdbId: tmdbId,
      season: season,
      episode: episode,
      servers: servers,
    );

    if (candidates.isNotEmpty) {
      if (!verifyReachability) return candidates.first;
      for (final source in candidates) {
        if (await isSourceReachable(source)) {
          return source;
        }
      }
    }

    if (includeEmbedFallbacks && tmdbId != null && tmdbId > 0) {
      final embeds = getTvEmbedFallbacks(
        tmdbId,
        season,
        episode,
        imdbId: imdbId,
      );
      if (!verifyReachability && embeds.isNotEmpty) return embeds.first;
      for (final embed in embeds) {
        if (await isSourceReachable(embed)) {
          return embed;
        }
      }
    }

    return null;
  }

  /// Detects Cloudflare / anti-bot browser verification pages.
  static bool hasBrowserChallenge(String body) {
    final lower = body.toLowerCase();
    return lower.contains('your browser is being checked') ||
        lower.contains('checking your browser') ||
        lower.contains('just a moment') ||
        lower.contains('cf-browser-verification') ||
        lower.contains('challenge-platform') ||
        lower.contains('enable javascript and cookies to continue');
  }

  /// Probes whether a [KdramaStreamSource] responds with 2xx/3xx using its
  /// headers and is not gated by a Cloudflare/browser-check challenge.
  /// Uses a fast 5-second timeout so dead servers do not stall playback.
  Future<bool> isSourceReachable(KdramaStreamSource source) async {
    if (source.url.isEmpty) return false;
    var timedOut = false;
    try {
      final response = await _dio
          .head<dynamic>(
            source.url,
            options: Options(
              headers: {
                'User-Agent': _defaultUserAgent,
                ...source.headers,
              },
              followRedirects: true,
              sendTimeout: _probeTimeout,
              receiveTimeout: _probeTimeout,
              validateStatus: (code) => code != null && code < 400,
            ),
          )
          .timeout(_probeTimeout);
      final ct = response.headers.value('content-type')?.toLowerCase() ?? '';
      if (response.statusCode != null &&
          response.statusCode! < 400 &&
          !ct.contains('text/html')) {
        return true;
      }
    } on DioException catch (e) {
      if (e.type == DioExceptionType.connectionTimeout ||
          e.type == DioExceptionType.sendTimeout ||
          e.type == DioExceptionType.receiveTimeout) {
        timedOut = true;
      }
    } on TimeoutException {
      timedOut = true;
    } catch (_) {}

    if (timedOut) return false;

    // Some CDNs reject HEAD, or HTML embeds need a snippet check for Cloudflare.
    try {
      final response = await _dio
          .get<dynamic>(
            source.url,
            options: Options(
              headers: {
                'User-Agent': _defaultUserAgent,
                'Range': 'bytes=0-4095',
                ...source.headers,
              },
              responseType: ResponseType.plain,
              followRedirects: true,
              sendTimeout: _probeTimeout,
              receiveTimeout: _probeTimeout,
              validateStatus: (code) => code != null && code < 400,
            ),
          )
          .timeout(_probeTimeout);
      if (response.statusCode == null || response.statusCode! >= 400) {
        return false;
      }
      final body = response.data?.toString() ?? '';
      if (body.isNotEmpty && hasBrowserChallenge(body)) {
        return false;
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  // ==================== EMBED EXTRACTORS (CLOUDSTREAM PORT) ====================

  /// Dispatches an embed URL to the matching extractor (DoodStream, StreamWish,
  /// Filemoon, MixDrop, Mp4Upload, StreamTape, or generic M3U8/MP4 extractor)
  /// with Referer/Origin headers.
  Future<List<KdramaStreamSource>> tryExtractFromEmbed(
    String embedUrl, {
    String? serverName,
    String? referer,
  }) async {
    final lower = embedUrl.toLowerCase();
    try {
      if (lower.contains('dood') ||
          lower.contains('d000') ||
          lower.contains('ds2play') ||
          lower.contains('dsvplay') ||
          lower.contains('myvidplay') ||
          lower.contains('vide0.net')) {
        return await extractDoodStream(
          embedUrl,
          serverName: serverName ?? 'DoodStream',
          referer: referer,
        );
      }
      if (lower.contains('filemoon')) {
        return await extractFilemoon(
          embedUrl,
          serverName: serverName ?? 'FileMoon',
          referer: referer,
        );
      }
      if (lower.contains('mixdrop') || lower.contains('mxdrop') || lower.contains('mdy48tn97')) {
        return await extractMixDrop(
          embedUrl,
          serverName: serverName ?? 'MixDrop',
          referer: referer,
        );
      }
      if (lower.contains('mp4upload')) {
        return await extractMp4Upload(
          embedUrl,
          serverName: serverName ?? 'Mp4Upload',
          referer: referer,
        );
      }
      if (lower.contains('wish') ||
          lower.contains('dwish') ||
          lower.contains('mwish') ||
          lower.contains('awish')) {
        return await extractStreamWish(
          embedUrl,
          serverName: serverName ?? 'StreamWish',
          referer: referer,
        );
      }
      if (lower.contains('dailymotion') || lower.contains('dai.ly')) {
        return await extractDailymotion(
          embedUrl,
          serverName: serverName ?? 'Dailymotion',
          referer: referer,
        );
      }
      if (lower.contains('luluvdo') ||
          lower.contains('lulustream') ||
          lower.contains('kinoger.pw')) {
        return await extractLuluStream(
          embedUrl,
          serverName: serverName ?? 'LuluStream',
          referer: referer,
        );
      }
      if (lower.contains('streamtape') ||
          lower.contains('shavetape') ||
          lower.contains('watchadsontape')) {
        return await extractStreamTape(
          embedUrl,
          serverName: serverName ?? 'StreamTape',
          referer: referer,
        );
      }
      return await extractGenericM3u8(
        embedUrl,
        serverName: serverName ?? 'AsianLoad',
        referer: referer,
      );
    } catch (_) {
      return const [];
    }
  }

  /// Ported from Cloudstream `DoodExtractor.kt`:
  /// Fetches `/e/` embed, locates `/pass_md5/...`, requests tokenised URL with
  /// Referer, and appends 10-char random hash + `?token=...`.
  Future<List<KdramaStreamSource>> extractDoodStream(
    String url, {
    String serverName = 'DoodStream',
    String? referer,
  }) async {
    final embedUrl = url.replaceFirst('/d/', '/e/');
    final uri = Uri.parse(embedUrl);
    final host = '${uri.scheme}://${uri.host}';

    final pageRes = await _dio.get<String>(
      embedUrl,
      options: Options(
        responseType: ResponseType.plain,
        headers: {
          'User-Agent': _defaultUserAgent,
          if (referer != null) 'Referer': referer,
        },
      ),
    );
    final html = pageRes.data ?? '';
    final md5Match = RegExp(r"/pass_md5/[^']+").firstMatch(html);
    if (md5Match == null) return const [];

    final md5Path = md5Match.group(0)!;
    final md5Url = '$host$md5Path';
    final token = md5Path.split('/').last;

    final trueBaseRes = await _dio.get<String>(
      md5Url,
      options: Options(
        responseType: ResponseType.plain,
        headers: {
          'User-Agent': _defaultUserAgent,
          'Referer': embedUrl,
        },
      ),
    );
    final baseStream = (trueBaseRes.data ?? '').trim();
    if (baseStream.isEmpty) return const [];

    final randomHash = _randomAlphanumeric(10);
    final finalUrl = '$baseStream$randomHash?token=$token';

    final titleMatch = RegExp(r'<title>(.*?)</title>', dotAll: true)
        .firstMatch(html)
        ?.group(1);
    final qualityMatch =
        RegExp(r'\d{3,4}[pP]').firstMatch(titleMatch ?? '')?.group(0);

    return [
      KdramaStreamSource(
        url: finalUrl,
        quality: qualityMatch ?? 'HD',
        serverName: serverName,
        headers: {
          'Referer': '$host/',
          'Origin': host,
          'User-Agent': _defaultUserAgent,
        },
        isM3u8: finalUrl.contains('.m3u8'),
      ),
    ];
  }

  /// Ported from Cloudstream `StreamWishExtractor.kt`:
  /// Extracts m3u8/mp4 `sources` and VTT/SRT `tracks` from JWPlayer setup scripts.
  Future<List<KdramaStreamSource>> extractStreamWish(
    String url, {
    String serverName = 'StreamWish',
    String? referer,
  }) async {
    final uri = Uri.parse(url);
    final host = '${uri.scheme}://${uri.host}';
    final resolvedUrl = url.contains('/f/')
        ? '$host/${url.split('/f/').last}'
        : url;

    final pageRes = await _dio.get<String>(
      resolvedUrl,
      options: Options(
        responseType: ResponseType.plain,
        headers: {
          'User-Agent': _defaultUserAgent,
          'Referer': referer ?? '$host/',
        },
      ),
    );
    final html = pageRes.data ?? '';
    return _extractMediaFromHtml(
      html,
      host: host,
      serverName: serverName,
    );
  }

  /// Ported from Cloudstream `Dailymotion.kt`:
  /// Queries `/player/metadata/video/{id}` for HLS `.m3u8` and subtitle tracks.
  Future<List<KdramaStreamSource>> extractDailymotion(
    String url, {
    String serverName = 'Dailymotion',
    String? referer,
  }) async {
    String? videoId;
    if (url.contains('geo.dailymotion.com') && url.contains('video=')) {
      videoId = Uri.tryParse(url)?.queryParameters['video'];
    } else {
      final match = RegExp(r'/(?:embed/)?video/([kx][a-zA-Z0-9]+)').firstMatch(url);
      videoId = match?.group(1);
    }
    if (videoId == null || videoId.isEmpty) return const [];

    final metadataUrl = 'https://www.dailymotion.com/player/metadata/video/$videoId';
    final res = await _dio.get<dynamic>(
      metadataUrl,
      options: Options(
        headers: {
          'User-Agent': _defaultUserAgent,
          'Referer': referer ?? url,
        },
      ),
    );
    final data = res.data;
    if (data is! Map) return const [];

    final subs = <KdramaSubtitle>[];
    final subData = data['subtitles']?['data'];
    if (subData is Map) {
      subData.forEach((_, entry) {
        if (entry is Map) {
          final label = (entry['label'] ?? 'English').toString();
          final urls = entry['urls'];
          if (urls is List) {
            for (final subUrl in urls) {
              if (subUrl != null && subUrl.toString().isNotEmpty) {
                subs.add(KdramaSubtitle(url: subUrl.toString(), lang: label));
              }
            }
          }
        }
      });
    }

    final autoQualities = data['qualities']?['auto'];
    if (autoQualities is! List) return const [];

    final sources = <KdramaStreamSource>[];
    for (final q in autoQualities) {
      if (q is! Map) continue;
      final videoUrl = q['url']?.toString() ?? '';
      if (videoUrl.isNotEmpty && videoUrl.contains('.m3u8')) {
        sources.add(KdramaStreamSource(
          url: videoUrl,
          quality: 'auto',
          serverName: serverName,
          headers: const {
            'Referer': 'https://www.dailymotion.com/',
            'Origin': 'https://www.dailymotion.com',
            'User-Agent': _defaultUserAgent,
          },
          isM3u8: true,
          subtitles: subs,
        ));
      }
    }
    return sources;
  }

  /// Ported from Cloudstream `LuluStream.kt`:
  /// Submits `/dl` embed form and extracts `vplayer` / M3U8 streams.
  Future<List<KdramaStreamSource>> extractLuluStream(
    String url, {
    String serverName = 'LuluStream',
    String? referer,
  }) async {
    final uri = Uri.parse(url);
    final host = '${uri.scheme}://${uri.host}';
    final fileCode = uri.pathSegments.isNotEmpty ? uri.pathSegments.last : '';
    if (fileCode.isEmpty) return const [];

    final res = await _dio.post<String>(
      '$host/dl',
      data: {
        'op': 'embed',
        'file_code': fileCode,
        'auto': '1',
        'referer': referer ?? '',
      },
      options: Options(
        contentType: Headers.formUrlEncodedContentType,
        responseType: ResponseType.plain,
        headers: {
          'User-Agent': _defaultUserAgent,
          'Referer': url,
        },
      ),
    );
    return _extractMediaFromHtml(
      res.data ?? '',
      host: host,
      serverName: serverName,
    );
  }

  /// Ported from Cloudstream `StreamTape.kt`:
  /// Extracts `botlink` innerHTML concatenation and appends `&stream=1`.
  Future<List<KdramaStreamSource>> extractStreamTape(
    String url, {
    String serverName = 'StreamTape',
    String? referer,
  }) async {
    final pageRes = await _dio.get<String>(
      url,
      options: Options(
        responseType: ResponseType.plain,
        headers: {
          'User-Agent': _defaultUserAgent,
          if (referer != null) 'Referer': referer,
        },
      ),
    );
    final html = pageRes.data ?? '';
    final botMatch = RegExp(
      r"botlink'\)\.innerHTML\s*=\s*([^\n;]+)",
    ).firstMatch(html);
    if (botMatch == null) return const [];

    final expr = botMatch.group(1)!;
    final parts = RegExp(r"""['"]([^'"]+)['"]""")
        .allMatches(expr)
        .map((m) => m.group(1)!)
        .join();
    if (parts.isEmpty) return const [];

    final cleanPath = parts.startsWith('//') ? 'https:$parts' : parts;
    final finalUrl =
        cleanPath.contains('stream=1') ? cleanPath : '$cleanPath&stream=1';

    final uri = Uri.parse(url);
    final host = '${uri.scheme}://${uri.host}';

    return [
      KdramaStreamSource(
        url: finalUrl,
        quality: 'HD',
        serverName: serverName,
        headers: {
          'Referer': url,
          'Origin': host,
          'User-Agent': _defaultUserAgent,
        },
        isM3u8: false,
      ),
    ];
  }

  /// Generic M3U8/MP4 + subtitle extractor for AsianLoad and similar embeds.
  Future<List<KdramaStreamSource>> extractGenericM3u8(
    String url, {
    String serverName = 'AsianLoad',
    String? referer,
  }) async {
    final uri = Uri.parse(url);
    final host = '${uri.scheme}://${uri.host}';

    final pageRes = await _dio.get<String>(
      url,
      options: Options(
        responseType: ResponseType.plain,
        headers: {
          'User-Agent': _defaultUserAgent,
          'Referer': referer ?? '$host/',
        },
      ),
    );
    final html = pageRes.data ?? '';
    return _extractMediaFromHtml(
      html,
      host: host,
      serverName: serverName,
    );
  }

  /// Ported from Cloudstream `Filemoon.kt`:
  /// Follows optional iframe redirect and unpacks `p,a,c,k,e,d` JS before
  /// extracting HLS/MP4 & subtitles.
  Future<List<KdramaStreamSource>> extractFilemoon(
    String url, {
    String serverName = 'FileMoon',
    String? referer,
  }) async {
    final uri = Uri.parse(url);
    final host = '${uri.scheme}://${uri.host}';
    final pageRes = await _dio.get<String>(
      url,
      options: Options(
        responseType: ResponseType.plain,
        headers: {
          'User-Agent': _defaultUserAgent,
          'Referer': referer ?? url,
        },
      ),
    );
    var html = pageRes.data ?? '';
    final doc = html_parser.parse(html);
    final iframeSrc = doc.querySelector('iframe')?.attributes['src'];
    if (iframeSrc != null && iframeSrc.isNotEmpty) {
      final resolvedIframe =
          iframeSrc.startsWith('http') ? iframeSrc : '$host$iframeSrc';
      final iframeRes = await _dio.get<String>(
        resolvedIframe,
        options: Options(
          responseType: ResponseType.plain,
          headers: {
            'User-Agent': _defaultUserAgent,
            'Referer': url,
          },
        ),
      );
      html = iframeRes.data ?? html;
    }
    return _extractMediaFromHtml(
      html,
      host: host,
      serverName: serverName,
    );
  }

  /// Ported from Cloudstream `MixDrop.kt`:
  /// Unpacks `p,a,c,k,e,d` JS and extracts `wurl = "..."`.
  Future<List<KdramaStreamSource>> extractMixDrop(
    String url, {
    String serverName = 'MixDrop',
    String? referer,
  }) async {
    final embedUrl = url.replaceFirst('/f/', '/e/');
    final uri = Uri.parse(embedUrl);
    final host = '${uri.scheme}://${uri.host}';
    final pageRes = await _dio.get<String>(
      embedUrl,
      options: Options(
        responseType: ResponseType.plain,
        headers: {
          'User-Agent': _defaultUserAgent,
          if (referer != null) 'Referer': referer,
        },
      ),
    );
    final html = pageRes.data ?? '';
    final unpacked = unpackPackedJs(html) ?? html;
    final match = RegExp(r'wurl.*?=.*?"(.*?)";').firstMatch(unpacked);
    if (match == null) return const [];
    var link = match.group(1)!.trim();
    if (link.isEmpty) return const [];
    if (link.startsWith('//')) link = 'https:$link';

    return [
      KdramaStreamSource(
        url: link,
        quality: 'HD',
        serverName: serverName,
        headers: {
          'Referer': embedUrl,
          'Origin': host,
          'User-Agent': _defaultUserAgent,
        },
        isM3u8: link.contains('.m3u8'),
      ),
    ];
  }

  /// Ported from Cloudstream `Mp4Upload.kt`:
  /// Unpacks JS and extracts `player.src("...")` or `src: "..."`.
  Future<List<KdramaStreamSource>> extractMp4Upload(
    String url, {
    String serverName = 'Mp4Upload',
    String? referer,
  }) async {
    final idMatch =
        RegExp(r'mp4upload\.com/(?:embed-)?([A-Za-z0-9]+)').firstMatch(url);
    final embedUrl = idMatch != null
        ? 'https://www.mp4upload.com/embed-${idMatch.group(1)}.html'
        : url;
    final pageRes = await _dio.get<String>(
      embedUrl,
      options: Options(
        responseType: ResponseType.plain,
        headers: {
          'User-Agent': _defaultUserAgent,
          if (referer != null) 'Referer': referer,
        },
      ),
    );
    final html = pageRes.data ?? '';
    final unpacked = unpackPackedJs(html) ?? html;
    final match = RegExp(r'player\.src\("([^"]+)"\)').firstMatch(unpacked) ??
        RegExp(r'player\.src\([\s\S]*?src:\s*"([^"]+)"').firstMatch(unpacked);
    final link = match?.group(1)?.trim() ?? '';
    if (link.isEmpty) return const [];

    return [
      KdramaStreamSource(
        url: link,
        quality: 'HD',
        serverName: serverName,
        headers: {
          'Referer': embedUrl,
          'Origin': 'https://www.mp4upload.com',
          'User-Agent': _defaultUserAgent,
        },
        isM3u8: false,
      ),
    ];
  }

  List<KdramaStreamSource> _extractMediaFromHtml(
    String html, {
    required String host,
    required String serverName,
  }) {
    if (html.isEmpty) return const [];

    final unpacked = unpackPackedJs(html);
    final searchable = unpacked != null ? '$html\n$unpacked' : html;

    final subtitles = RegExp(
      r'''https?://[^\s"'<>\\]+?\.(?:vtt|srt)(?:\?[^\s"'<>\\]*)?''',
      caseSensitive: false,
    )
        .allMatches(searchable)
        .map((m) => m.group(0)!)
        .toSet()
        .map((subUrl) => KdramaSubtitle(url: subUrl, lang: 'English'))
        .toList();

    final mediaUrls = RegExp(
      r'''https?://[^\s"'<>\\]+?\.(?:m3u8|mp4)(?:\?[^\s"'<>\\]*)?''',
      caseSensitive: false,
    )
        .allMatches(searchable)
        .map((m) => m.group(0)!)
        .toSet()
        .toList();

    final headers = {
      'Referer': '$host/',
      'Origin': host,
      'User-Agent': _defaultUserAgent,
    };

    return mediaUrls.map((mediaUrl) {
      final isM3u8 = mediaUrl.toLowerCase().contains('.m3u8');
      return KdramaStreamSource(
        url: mediaUrl,
        quality: isM3u8 ? 'auto' : 'HD',
        serverName: serverName,
        headers: headers,
        isM3u8: isM3u8,
        subtitles: subtitles,
      );
    }).toList();
  }

  // ==================== PARSERS (HTML & API) ====================

  /// Parses Dramacool / AsianLoad listing HTML (`ul.list-episode-item li a`).
  List<KdramaItem> parseDramacoolListHtml(
    String html, {
    required String baseUrl,
  }) {
    final doc = html_parser.parse(html);
    final links = doc.querySelectorAll('ul.list-episode-item li a');
    final items = <KdramaItem>[];
    final seen = <String>{};

    for (final a in links) {
      final href = a.attributes['href']?.trim() ?? '';
      if (href.isEmpty) continue;
      final fullUrl = href.startsWith('http')
          ? href
          : (href.startsWith('/') ? '$baseUrl$href' : '$baseUrl/$href');
      if (!seen.add(fullUrl)) continue;

      final titleEl = a.querySelector('h3.title') ?? a.querySelector('.title');
      final title = (titleEl?.text ?? a.attributes['title'] ?? a.text).trim();
      if (title.isEmpty) continue;

      final img = a.querySelector('img');
      final poster =
          (img?.attributes['data-original'] ?? img?.attributes['src'] ?? '')
              .trim();

      items.add(KdramaItem(
        id: href,
        title: title,
        posterPath: poster.isEmpty ? null : poster,
        sourceProvider: 'dramacool',
        detailUrl: fullUrl,
      ));
    }
    return items;
  }

  /// Parses Dramacool detail page HTML (`div.details` + `ul.all-episode li a`).
  KdramaDetail parseDramacoolDetailHtml(
    String html, {
    required String dramaId,
    required String baseUrl,
  }) {
    final doc = html_parser.parse(html);
    final title =
        (doc.querySelector('div.info h1')?.text ?? doc.querySelector('h1')?.text ?? '')
            .trim();
    final poster = doc.querySelector('div.details div.img img')?.attributes['src'];
    final overview = doc
        .querySelectorAll('div.info p')
        .map((p) => p.text.trim())
        .where((t) => t.isNotEmpty && !t.startsWith('Country:') && !t.startsWith('Status:'))
        .join('\n');

    final episodes = <KdramaEpisode>[];
    final epLinks = doc.querySelectorAll('ul.all-episode li a');
    for (var i = 0; i < epLinks.length; i++) {
      final a = epLinks[i];
      final href = a.attributes['href']?.trim() ?? '';
      if (href.isEmpty) continue;
      final fullUrl = href.startsWith('http')
          ? href
          : (href.startsWith('/') ? '$baseUrl$href' : '$baseUrl/$href');
      final epText =
          (a.querySelector('h3.title')?.text ?? a.text).trim();
      final epNumMatch = RegExp(r'episode[\s-]*(\d+)', caseSensitive: false)
          .firstMatch(epText);
      final epNum = int.tryParse(epNumMatch?.group(1) ?? '') ?? (epLinks.length - i);

      episodes.add(KdramaEpisode(
        id: href,
        episodeNumber: epNum,
        seasonNumber: 1,
        title: epText.isNotEmpty ? epText : 'Episode $epNum',
        url: fullUrl,
      ));
    }

    episodes.sort((a, b) => a.episodeNumber.compareTo(b.episodeNumber));

    return KdramaDetail(
      item: KdramaItem(
        id: dramaId,
        title: title,
        overview: overview.isEmpty ? null : overview,
        posterPath: poster,
        sourceProvider: 'dramacool',
        detailUrl: dramaId.startsWith('http') ? dramaId : '$baseUrl$dramaId',
      ),
      numberOfSeasons: 1,
      numberOfEpisodes: episodes.length,
      episodes: episodes,
      dramaSlug: dramaId,
    );
  }

  /// Parses embed server URLs from Dramacool episode page (`div.anime_muti_link ul li[data-video]`).
  List<({String serverName, String url})> parseDramacoolEmbedServersHtml(
    String html, {
    required String baseUrl,
  }) {
    final doc = html_parser.parse(html);
    final nodes = doc.querySelectorAll('div.anime_muti_link ul li[data-video]');
    final servers = <({String serverName, String url})>[];

    for (final li in nodes) {
      var videoUrl = li.attributes['data-video']?.trim() ?? '';
      if (videoUrl.isEmpty) continue;
      if (videoUrl.startsWith('//')) {
        videoUrl = 'https:$videoUrl';
      } else if (videoUrl.startsWith('/')) {
        videoUrl = '$baseUrl$videoUrl';
      }
      final name = li.text.trim().isNotEmpty ? li.text.trim() : 'Server';
      servers.add((serverName: name, url: videoUrl));
    }
    return servers;
  }

  /// Parses SpyCLI / Consumet `dramacool/streaming` JSON response.
  List<KdramaStreamSource> parseDramacoolApiSources(
    dynamic data, {
    required String serverName,
  }) {
    if (data is! Map) return const [];
    final rawSources = data['sources'];
    if (rawSources is! List) return const [];

    final rawHeaders = data['headers'];
    final baseHeaders = <String, String>{};
    if (rawHeaders is Map) {
      rawHeaders.forEach((k, v) {
        if (k != null && v != null) baseHeaders[k.toString()] = v.toString();
      });
    }

    final rawSubs = data['subtitles'];
    final subs = rawSubs is List
        ? rawSubs
            .whereType<Map>()
            .map((s) => KdramaSubtitle.fromJson(Map<String, dynamic>.from(s)))
            .where((s) => s.url.isNotEmpty)
            .toList()
        : const <KdramaSubtitle>[];

    return rawSources.whereType<Map>().map((src) {
      final parsed = KdramaStreamSource.fromJson(
        Map<String, dynamic>.from(src),
        defaultServer: serverName,
      );
      return parsed.copyWith(
        headers: {...baseHeaders, ...parsed.headers},
        subtitles: parsed.subtitles.isNotEmpty ? parsed.subtitles : subs,
      );
    }).where((s) => s.url.isNotEmpty).toList();
  }

  /// Parses SpyCLI `aios/vidsrc`, `aios/vidsrcme`, and `aios/flixhq` responses.
  List<KdramaStreamSource> parseAiosSources(
    dynamic data, {
    required String serverName,
  }) {
    Map<String, dynamic>? streamData;
    if (data is List && data.length >= 2 && data[1] is Map) {
      final inner = (data[1] as Map)['data'];
      if (inner is Map) streamData = Map<String, dynamic>.from(inner);
    } else if (data is Map) {
      final inner = data['data'];
      if (inner is Map) streamData = Map<String, dynamic>.from(inner);
    }
    if (streamData == null) return const [];

    // Note: spycli's vidsrc endpoint has a known typo 'sourcses' alongside 'sources'.
    final rawSources = streamData['sources'] ?? streamData['sourcses'];
    if (rawSources is! List) return const [];

    final rawSubs = streamData['subtitles'];
    final subs = rawSubs is List
        ? rawSubs
            .whereType<Map>()
            .map((s) => KdramaSubtitle.fromJson(Map<String, dynamic>.from(s)))
            .where((s) => s.url.isNotEmpty)
            .toList()
        : const <KdramaSubtitle>[];

    return rawSources
        .whereType<Map>()
        .map((src) {
          final s = KdramaStreamSource.fromJson(
            Map<String, dynamic>.from(src),
            defaultServer: serverName,
          );
          return s.copyWith(
            subtitles: s.subtitles.isNotEmpty ? s.subtitles : subs,
          );
        })
        .where((s) => s.url.isNotEmpty)
        .toList();
  }

  // ==================== DOWNLOAD SUPPORT ====================

  /// Computes a safe default file path for downloading a K-Drama episode.
  Future<String> defaultDownloadPath(
    String title,
    int ep, {
    String extension = 'mp4',
  }) async {
    final docsDir = _documentsDirProvider != null
        ? await _documentsDirProvider!()
        : await getApplicationDocumentsDirectory();

    final sanitizedTitle = title
        .replaceAll(RegExp(r'[<>:"/\\|?*\x00-\x1F]'), '_')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    final safeFolder = sanitizedTitle.isEmpty ? 'KDrama' : sanitizedTitle;
    final cleanExt = extension.replaceAll('.', '').trim();
    final epPadded = ep.toString().padLeft(2, '0');

    return p.join(
      docsDir.path,
      'Zuno',
      'KDrama',
      safeFolder,
      'Episode_$epPadded.${cleanExt.isEmpty ? 'mp4' : cleanExt}',
    );
  }

  /// Downloads an episode from [source] to [savePath] using `dio` with the
  /// source's required headers (`Referer`, `Origin`, `User-Agent`).
  Future<File> downloadEpisode(
    KdramaStreamSource source,
    String savePath, {
    void Function(int received, int total)? onProgress,
    CancelToken? cancelToken,
  }) async {
    if (source.url.isEmpty) {
      throw ArgumentError('Stream source URL cannot be empty.');
    }

    final targetFile = File(savePath);
    if (!await targetFile.parent.exists()) {
      await targetFile.parent.create(recursive: true);
    }

    await _dio.download(
      source.url,
      savePath,
      cancelToken: cancelToken,
      onReceiveProgress: onProgress,
      options: Options(
        headers: {
          'User-Agent': _defaultUserAgent,
          ...source.headers,
        },
        followRedirects: true,
      ),
    );

    return targetFile;
  }

  // ==================== HELPERS ====================

  List<KdramaStreamSource> _dedupeSources(List<KdramaStreamSource> list) {
    final seen = <String>{};
    final deduped = <KdramaStreamSource>[];
    for (final s in list) {
      if (s.url.isNotEmpty && seen.add(s.url)) {
        deduped.add(s);
      }
    }
    return deduped;
  }

  String _randomAlphanumeric(int length) {
    const chars =
        'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789';
    final rng = Random.secure();
    return List.generate(length, (_) => chars[rng.nextInt(chars.length)]).join();
  }

  /// Ported from Cloudstream `JsUnpacker.kt`:
  /// Unpacks Dean Edwards `eval(function(p,a,c,k,e,d){...})` packed JS.
  String? unpackPackedJs(String packedJs) {
    final match = RegExp(
      r"\}\s*\('(.*)',\s*(\d+),\s*(\d+),\s*'(.*?)'\.split\('\|'\)",
      dotAll: true,
    ).firstMatch(packedJs);
    if (match == null) return null;

    final payload = match.group(1)!.replaceAll(r"\'", "'");
    final radix = int.tryParse(match.group(2)!) ?? 36;
    final count = int.tryParse(match.group(3)!) ?? 0;
    final symtab = match.group(4)!.split('|');
    if (symtab.length != count) return null;

    return payload.replaceAllMapped(RegExp(r'\b[a-zA-Z0-9_]+\b'), (m) {
      final word = m.group(0)!;
      final index = _unbase(word, radix);
      if (index != null && index >= 0 && index < symtab.length) {
        final replacement = symtab[index];
        if (replacement.isNotEmpty) return replacement;
      }
      return word;
    });
  }

  int? _unbase(String str, int radix) {
    const alphabet62 =
        '0123456789abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ';
    if (radix <= 36) {
      return int.tryParse(str, radix: radix);
    }
    if (radix > 62) return null;
    final alphabet = alphabet62.substring(0, radix);
    var value = 0;
    for (var i = 0; i < str.length; i++) {
      final digit = alphabet.indexOf(str[i]);
      if (digit < 0) return null;
      value = value * radix + digit;
    }
    return value;
  }
}
