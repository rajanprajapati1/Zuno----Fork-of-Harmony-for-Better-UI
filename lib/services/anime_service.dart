import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:dio/dio.dart';
import 'package:html/dom.dart';
import 'package:html/parser.dart' as html_parser;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart' as path_provider;
import 'package:zuno/models/anime_models.dart';

/// Thrown when no streaming provider can resolve a playable stream.
class AnimeStreamException implements Exception {
  final String message;
  const AnimeStreamException(this.message);

  @override
  String toString() => 'AnimeStreamException: $message';
}

/// Thrown when an episode download fails or encounters an unsupported stream.
class AnimeDownloadException implements Exception {
  final String message;
  const AnimeDownloadException(this.message);

  @override
  String toString() => 'AnimeDownloadException: $message';
}

/// Abstraction for an anime stream provider (used for multi-source fallback).
abstract class AnimeStreamProvider {
  String get id;
  String get name;

  /// Resolves playable [AnimeStreamSource]s for [animeTitle] and [episodeNumber].
  Future<List<AnimeStreamSource>> resolveStreams({
    required String animeTitle,
    required int episodeNumber,
    bool dub = false,
    List<String> alternativeTitles = const [],
  });
}

/// Core anime service handling metadata (AniList + Jikan fallback),
/// multi-source stream resolution with automatic mirror/provider fallback,
/// and episode downloading (direct MP4 and pure-Dart HLS).
class AnimeService {
  static const String anilistEndpoint = 'https://graphql.anilist.co';
  static const String jikanBaseUrl = 'https://api.jikan.moe/v4';
  static const String defaultUserAgent =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36';

  static const List<String> remoteRulesUrls = [
    'https://raw.githubusercontent.com/NonLaHu/ani_mobile/main/scraping_logic.json',
    'https://cdn.jsdelivr.net/gh/NonLaHu/ani_mobile@main/scraping_logic.json',
  ];

  static const String _spycliKeyManifestUrl =
      'https://api.github.com/repos/junioralive/spycli-api/contents/keys/apikey.txt';

  final Dio _dio;
  final List<AnimeStreamProvider>? _customProviders;
  final Future<Directory> Function()? _directoryResolver;
  String? _resolvedSpycliApiUrl;

  Map<String, dynamic>? _cachedRules;
  DateTime? _rulesFetchedAt;
  static const Duration _rulesTtl = Duration(hours: 24);

  AnimeService({
    Dio? customDio,
    List<AnimeStreamProvider>? providers,
    Future<Directory> Function()? directoryResolver,
  })  : _dio = customDio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 15),
                receiveTimeout: const Duration(seconds: 25),
                sendTimeout: const Duration(seconds: 15),
                followRedirects: true,
                maxRedirects: 5,
                headers: const {
                  'User-Agent': defaultUserAgent,
                  'Accept-Language': 'en-US,en;q=0.9',
                },
                validateStatus: (status) => status != null && status < 500,
              ),
            ),
        _customProviders = providers,
        _directoryResolver = directoryResolver;

  // ---------------------------------------------------------------------------
  // Homepage, Search, Details & Episodes (AniList primary + Jikan fallback)
  // ---------------------------------------------------------------------------

  /// Fetches homepage anime sections (Trending, Popular, Top Airing, Recently Updated).
  /// Uses AniList GraphQL API with automatic fallback to Jikan v4 REST API.
  Future<AnimeHomeFeed> fetchHomeFeed({int perPage = 15}) async {
    try {
      const query = r'''
        query ($perPage: Int) {
          trending: Page(page: 1, perPage: $perPage) {
            media(type: ANIME, sort: TRENDING_DESC, isAdult: false) {
              ...mediaFields
            }
          }
          popular: Page(page: 1, perPage: $perPage) {
            media(type: ANIME, sort: POPULARITY_DESC, isAdult: false) {
              ...mediaFields
            }
          }
          topAiring: Page(page: 1, perPage: $perPage) {
            media(type: ANIME, status: RELEASING, sort: [SCORE_DESC, POPULARITY_DESC], isAdult: false) {
              ...mediaFields
            }
          }
          recentlyUpdated: Page(page: 1, perPage: $perPage) {
            media(type: ANIME, status: RELEASING, sort: [UPDATED_AT_DESC, POPULARITY_DESC], isAdult: false, countryOfOrigin: "JP") {
              ...mediaFields
            }
          }
        }
        fragment mediaFields on Media {
          id
          idMal
          title {
            userPreferred
            romaji
            english
            native
          }
          description
          coverImage {
            large
            extraLarge
          }
          bannerImage
          episodes
          averageScore
          status
          format
          seasonYear
          season
          genres
        }
      ''';

      final data = await _postAniList(query, variables: {'perPage': perPage});
      final feed = parseAniListHomeResponse(data);
      if (feed.isNotEmpty) {
        return feed;
      }
    } catch (_) {
      // Fall through to Jikan fallback.
    }

    return _fetchJikanHomeFeed(perPage: perPage);
  }

  Future<AnimeHomeFeed> _fetchJikanHomeFeed({int perPage = 15}) async {
    final limit = perPage.clamp(1, 25);
    final results = await Future.wait([
      _getJikanList('/seasons/now', {'limit': limit, 'sfw': true}),
      _getJikanList(
          '/top/anime', {'filter': 'bypopularity', 'limit': limit, 'sfw': true}),
      _getJikanList(
          '/top/anime', {'filter': 'airing', 'limit': limit, 'sfw': true}),
      _getJikanList('/seasons/now', {'page': 2, 'limit': limit, 'sfw': true}),
    ]);

    return parseJikanHomeResponse(
      trending: results[0],
      popular: results[1],
      topAiring: results[2],
      recentlyUpdated: results[3],
    );
  }

  /// Searches anime by [query]. Uses AniList first, falling back to Jikan v4.
  Future<List<AnimeItem>> searchAnime(
    String query, {
    int page = 1,
    int perPage = 20,
  }) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return const [];

    try {
      const gql = r'''
        query ($search: String, $page: Int, $perPage: Int) {
          Page(page: $page, perPage: $perPage) {
            media(type: ANIME, search: $search, sort: [POPULARITY_DESC, SEARCH_MATCH], isAdult: false) {
              id
              idMal
              title {
                userPreferred
                romaji
                english
                native
              }
              description
              coverImage {
                large
                extraLarge
              }
              bannerImage
              episodes
              averageScore
              status
              format
              seasonYear
              season
              genres
            }
          }
        }
      ''';

      final data = await _postAniList(
        gql,
        variables: {'search': trimmed, 'page': page, 'perPage': perPage},
      );
      final media = (data['Page'] as Map?)?['media'];
      if (media is List && media.isNotEmpty) {
        return media
            .whereType<Map>()
            .map((e) => AnimeItem.fromAniListJson(Map<String, dynamic>.from(e)))
            .toList();
      }
    } catch (_) {
      // Fall through to Jikan search.
    }

    final jikanList = await _getJikanList('/anime', {
      'q': trimmed,
      'page': page,
      'limit': perPage.clamp(1, 25),
      'sfw': true,
    });
    return jikanList
        .whereType<Map>()
        .map((e) => AnimeItem.fromJikanJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  /// Fetches full anime details and episode list.
  /// If [isMalId] is true or AniList fails, falls back to Jikan v4.
  Future<AnimeDetail> fetchAnimeDetails(int id, {bool isMalId = false}) async {
    if (!isMalId) {
      try {
        const gql = r'''
          query ($id: Int) {
            Media(id: $id, type: ANIME) {
              id
              idMal
              title {
                userPreferred
                romaji
                english
                native
              }
              synonyms
              description
              coverImage {
                large
                extraLarge
              }
              bannerImage
              episodes
              averageScore
              status
              format
              seasonYear
              season
              duration
              genres
              studios(isMain: true) {
                nodes {
                  name
                }
              }
              trailer {
                id
                site
              }
              nextAiringEpisode {
                episode
                airingAt
                timeUntilAiring
              }
            }
          }
        ''';

        final data = await _postAniList(gql, variables: {'id': id});
        final media = data['Media'];
        if (media is Map) {
          final detail = AnimeDetail.fromAniListJson(
            Map<String, dynamic>.from(media),
          );
          final episodes = await fetchEpisodes(
            detail.id,
            malId: detail.malId,
            totalEpisodes: detail.episodes,
          );
          return detail.copyWith(episodeList: episodes);
        }
      } catch (_) {
        // Fall through to Jikan fallback.
      }
    }

    final resp = await _dio.get<dynamic>('$jikanBaseUrl/anime/$id/full');
    final body = _decodeJsonMap(resp.data);
    final rawData = body['data'];
    if (rawData is! Map) {
      throw Exception('Anime details not found for id $id');
    }
    final detail = AnimeDetail.fromJikanJson(Map<String, dynamic>.from(rawData));
    final episodes = await fetchEpisodes(
      detail.id,
      malId: detail.malId ?? id,
      totalEpisodes: detail.episodes,
    );
    return detail.copyWith(episodeList: episodes);
  }

  /// Fetches episode metadata from Jikan when [malId] is available,
  /// falling back to a generated list up to [totalEpisodes].
  Future<List<AnimeEpisode>> fetchEpisodes(
    int animeId, {
    int? malId,
    int? totalEpisodes,
  }) async {
    final episodes = <AnimeEpisode>[];
    if (malId != null && malId > 0) {
      int page = 1;
      bool hasNext = true;
      const int maxPages = 5;

      while (hasNext && page <= maxPages) {
        try {
          final resp = await _dio.get<dynamic>(
            '$jikanBaseUrl/anime/$malId/episodes',
            queryParameters: {'page': page},
          );
          if (resp.statusCode != 200) break;

          final body = _decodeJsonMap(resp.data);
          final list = body['data'];
          if (list is! List || list.isEmpty) break;

          for (final raw in list) {
            if (raw is! Map) continue;
            final epNum = (raw['mal_id'] as num?)?.toInt() ?? (episodes.length + 1);
            final title = raw['title']?.toString().trim();
            episodes.add(
              AnimeEpisode(
                id: '${animeId}_ep_$epNum',
                number: epNum,
                title: (title != null && title.isNotEmpty)
                    ? title
                    : 'Episode $epNum',
                isFiller: raw['filler'] == true,
              ),
            );
          }

          final pagination = body['pagination'];
          hasNext = pagination is Map && pagination['has_next_page'] == true;
          page++;
        } catch (_) {
          break;
        }
      }
    }

    if (episodes.isNotEmpty) return episodes;

    final count = totalEpisodes ?? 0;
    if (count <= 0) return const [];
    return List.generate(
      count,
      (i) => AnimeEpisode(
        id: '${animeId}_ep_${i + 1}',
        number: i + 1,
        title: 'Episode ${i + 1}',
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Multi-source Stream Resolution with Automatic Fallback
  // ---------------------------------------------------------------------------

  /// Resolves playable streams for [animeTitle] and [episodeNumber].
  /// Automatically falls back across providers and servers if one fails or
  /// returns empty.
  Future<List<AnimeStreamSource>> resolveStreamSources({
    required String animeTitle,
    required int episodeNumber,
    bool dub = false,
    List<String> alternativeTitles = const [],
  }) async {
    final providers = await _getProviders();
    final errors = <String>[];
    final collected = <AnimeStreamSource>[];

    for (final provider in providers) {
      try {
        final sources = await provider.resolveStreams(
          animeTitle: animeTitle,
          episodeNumber: episodeNumber,
          dub: dub,
          alternativeTitles: alternativeTitles,
        );
        if (sources.isNotEmpty) {
          collected.addAll(sources);
          return collected;
        }
        errors.add('${provider.name}: returned no sources');
      } catch (e) {
        errors.add('${provider.name}: $e');
      }
    }

    throw AnimeStreamException(
      'All stream providers failed for "$animeTitle" EP $episodeNumber. '
      '(${errors.join(' | ')})',
    );
  }

  /// Resolves the first playable [AnimeStreamSource] across all providers,
  /// probing each candidate with [isSourceReachable] when [verifyReachability]
  /// is true so broken/403 mirrors are skipped automatically.
  ///
  /// When [includeEmbedFallbacks] is true and [tmdbId] is provided, falls back
  /// to [getAnimeEmbedFallbacks] if all direct stream providers fail.
  Future<AnimeStreamSource?> resolvePlayableStream({
    required String animeTitle,
    required int episodeNumber,
    bool dub = false,
    List<String> alternativeTitles = const [],
    int? tmdbId,
    int season = 1,
    bool verifyReachability = true,
    bool includeEmbedFallbacks = false,
  }) async {
    final providers = await _getProviders();
    for (final provider in providers) {
      try {
        final candidates = await provider.resolveStreams(
          animeTitle: animeTitle,
          episodeNumber: episodeNumber,
          dub: dub,
          alternativeTitles: alternativeTitles,
        );
        if (candidates.isEmpty) continue;
        if (!verifyReachability) return candidates.first;
        for (final source in candidates) {
          if (await isSourceReachable(source)) {
            return source;
          }
        }
      } catch (_) {
        // Continue to next fallback provider.
      }
    }

    if (includeEmbedFallbacks && tmdbId != null && tmdbId > 0) {
      final embeds = getAnimeEmbedFallbacks(tmdbId, season, episodeNumber);
      if (!verifyReachability && embeds.isNotEmpty) return embeds.first;
      for (final embed in embeds) {
        if (await isSourceReachable(embed)) {
          return embed;
        }
      }
    }

    return null;
  }

  /// Probes whether an [AnimeStreamSource] responds with 2xx/3xx using its
  /// Referer/Origin/User-Agent headers (HEAD with ranged-GET fallback).
  Future<bool> isSourceReachable(AnimeStreamSource source) async {
    if (source.url.trim().isEmpty) return false;
    final headers = _buildCdnHeaders(source.url, source.headers);
    try {
      final response = await _dio.head<dynamic>(
        source.url,
        options: Options(
          headers: headers,
          followRedirects: true,
          validateStatus: (code) => code != null && code < 400,
        ),
      );
      return response.statusCode != null && response.statusCode! < 400;
    } catch (_) {
      try {
        final response = await _dio.get<dynamic>(
          source.url,
          options: Options(
            headers: {
              ...headers,
              'Range': 'bytes=0-1023',
            },
            followRedirects: true,
            validateStatus: (code) => code != null && code < 400,
          ),
        );
        return response.statusCode != null && response.statusCode! < 400;
      } catch (_) {
        return false;
      }
    }
  }

  /// Returns ordered embed fallback sources (ported from Zuno's MovieStreamService
  /// and KdramaService) for TMDB-mapped anime series.
  List<AnimeStreamSource> getAnimeEmbedFallbacks(
    int tmdbId,
    int season,
    int episode,
  ) {
    if (tmdbId <= 0) return const [];
    return [
      AnimeStreamSource(
        url: 'https://vidlink.pro/tv/$tmdbId/$season/$episode?autoplay=true',
        quality: '4K / HD',
        serverName: 'VidLink Pro',
        headers: const {'Referer': 'https://vidlink.pro/'},
        isM3u8: false,
      ),
      AnimeStreamSource(
        url: 'https://vidsrc.cc/v2/embed/tv/$tmdbId/$season/$episode',
        quality: 'HD',
        serverName: 'VidSrc CC',
        headers: const {'Referer': 'https://vidsrc.cc/'},
        isM3u8: false,
      ),
      AnimeStreamSource(
        url: 'https://vidsrc.icu/embed/tv/$tmdbId/$season/$episode',
        quality: 'HD',
        serverName: 'VidSrc ICU',
        headers: const {'Referer': 'https://vidsrc.icu/'},
        isM3u8: false,
      ),
      AnimeStreamSource(
        url: 'https://vidsrc.xyz/embed/tv/$tmdbId/$season-$episode',
        quality: 'HD',
        serverName: 'VidSrc XYZ',
        headers: const {'Referer': 'https://vidsrc.xyz/'},
        isM3u8: false,
      ),
      AnimeStreamSource(
        url: 'https://player.autoembed.cc/embed/tv/$tmdbId/$season/$episode',
        quality: 'Multi',
        serverName: 'AutoEmbed',
        headers: const {'Referer': 'https://player.autoembed.cc/'},
        isM3u8: false,
      ),
      AnimeStreamSource(
        url: 'https://embed.su/embed/tv/$tmdbId/$season/$episode',
        quality: 'HD',
        serverName: 'Embed.su',
        headers: const {'Referer': 'https://embed.su/'},
        isM3u8: false,
      ),
    ];
  }

  /// Dynamically discovers SpyCLI's Consumet-compatible API base URL from GitHub.
  Future<String?> resolveSpycliApiBaseUrl() async {
    if (_resolvedSpycliApiUrl != null) return _resolvedSpycliApiUrl;
    try {
      final res = await _dio.get<dynamic>(_spycliKeyManifestUrl);
      final map = _decodeJsonMap(res.data);
      final content = map['content']?.toString();
      if (content != null && content.isNotEmpty) {
        final rawB64 = content.replaceAll(RegExp(r'\s+'), '');
        final decoded = utf8.decode(base64Decode(rawB64)).trim();
        if (decoded.startsWith('http')) {
          _resolvedSpycliApiUrl = decoded.endsWith('/') ? decoded : '$decoded/';
          return _resolvedSpycliApiUrl;
        }
      }
    } catch (_) {}
    return null;
  }

  Future<List<AnimeStreamProvider>> _getProviders() async {
    if (_customProviders != null) return _customProviders!;
    final rules = await syncScrapingRules();
    final providersMap = rules['providers'] is Map
        ? Map<String, dynamic>.from(rules['providers'] as Map)
        : const <String, dynamic>{};
    final userAgent = rules['user_agent']?.toString() ?? defaultUserAgent;

    final list = <AnimeStreamProvider>[
      MiruroStreamProvider(dio: _dio, userAgent: userAgent),
    ];
    if (providersMap['primary'] is Map) {
      list.add(
        HiAnimeStreamProvider(
          dio: _dio,
          rules: Map<String, dynamic>.from(providersMap['primary'] as Map),
          userAgent: userAgent,
        ),
      );
    }
    if (providersMap['secondary'] is Map) {
      list.add(
        AnitakuStreamProvider(
          dio: _dio,
          rules: Map<String, dynamic>.from(providersMap['secondary'] as Map),
          userAgent: userAgent,
        ),
      );
    }
    list.add(SpycliAnimeProvider(dio: _dio, resolveBaseUrl: resolveSpycliApiBaseUrl));
    return list;
  }

  /// Syncs remote `scraping_logic.json` rules with a 24h in-memory cache and
  /// built-in default rules fallback.
  Future<Map<String, dynamic>> syncScrapingRules({bool force = false}) async {
    if (!force &&
        _cachedRules != null &&
        _rulesFetchedAt != null &&
        DateTime.now().difference(_rulesFetchedAt!) < _rulesTtl) {
      return _cachedRules!;
    }

    for (final url in remoteRulesUrls) {
      try {
        final resp = await _dio.get<dynamic>(
          url,
          options: Options(
            headers: const {
              'Accept': 'application/json',
              'Cache-Control': 'no-cache',
            },
          ),
        );
        if (resp.statusCode == 200 && resp.data != null) {
          final parsed = _decodeJsonMap(resp.data);
          if (parsed['providers'] is Map) {
            _cachedRules = parsed;
            _rulesFetchedAt = DateTime.now();
            return parsed;
          }
        }
      } catch (_) {
        // Try next mirror or fall back to built-in rules.
      }
    }

    _cachedRules ??= defaultScrapingRules;
    _rulesFetchedAt ??= DateTime.now();
    return _cachedRules!;
  }

  // ---------------------------------------------------------------------------
  // Download Support (Direct MP4 + Pure-Dart HLS Segment Downloader)
  // ---------------------------------------------------------------------------

  /// Returns the default local file path for saving an anime episode.
  Future<String> defaultDownloadPath(
    String title,
    int ep, {
    bool isDub = false,
    String extension = 'mp4',
  }) async {
    Directory? baseDir;
    if (_directoryResolver != null) {
      baseDir = await _directoryResolver!();
    } else {
      try {
        baseDir = await path_provider.getDownloadsDirectory();
      } catch (_) {}
      baseDir ??= await path_provider.getApplicationDocumentsDirectory();
    }

    final safeTitle = sanitizeFilename(title);
    final epPadded = ep.toString().padLeft(2, '0');
    final audioTag = isDub ? 'DUB' : 'SUB';
    final fileName = '${safeTitle}_EP${epPadded}_$audioTag.$extension';

    return p.join(baseDir.path, 'Zuno', 'Anime', safeTitle, fileName);
  }

  /// Downloads an episode [source] to [savePath].
  /// Supports direct MP4 streams via `dio.download` and HLS `.m3u8` streams
  /// via pure-Dart segment downloading. Throws [AnimeDownloadException] cleanly
  /// for DRM/encrypted HLS streams or empty playlists.
  Future<File> downloadEpisode(
    AnimeStreamSource source,
    String savePath, {
    AnimeDownloadProgressCallback? onProgress,
    CancelToken? cancelToken,
  }) async {
    if (source.url.trim().isEmpty) {
      throw const AnimeDownloadException('Stream source URL is empty.');
    }

    final targetFile = File(savePath);
    if (!targetFile.parent.existsSync()) {
      targetFile.parent.createSync(recursive: true);
    }
    final tempFile = File('$savePath.tmp');
    if (tempFile.existsSync()) {
      tempFile.deleteSync();
    }

    final headers = _buildCdnHeaders(source.url, source.headers);
    final isHls = source.isM3u8 || source.url.toLowerCase().contains('.m3u8');

    try {
      if (!isHls) {
        await _dio.download(
          source.url,
          tempFile.path,
          cancelToken: cancelToken,
          options: Options(headers: headers),
          onReceiveProgress: (received, total) {
            onProgress?.call(received, total > 0 ? total : received);
          },
        );
      } else {
        await _downloadHlsStream(
          sourceUrl: source.url,
          headers: headers,
          tempFile: tempFile,
          onProgress: onProgress,
          cancelToken: cancelToken,
        );
      }

      if (cancelToken?.isCancelled == true) {
        if (tempFile.existsSync()) tempFile.deleteSync();
        throw const AnimeDownloadException('Download cancelled.');
      }

      if (targetFile.existsSync()) {
        targetFile.deleteSync();
      }
      tempFile.renameSync(targetFile.path);
      return targetFile;
    } on DioException catch (e) {
      if (tempFile.existsSync()) {
        try {
          tempFile.deleteSync();
        } catch (_) {}
      }
      if (CancelToken.isCancel(e)) {
        throw const AnimeDownloadException('Download cancelled.');
      }
      throw AnimeDownloadException('Network error during download: ${e.message}');
    } catch (e) {
      if (tempFile.existsSync()) {
        try {
          tempFile.deleteSync();
        } catch (_) {}
      }
      if (e is AnimeDownloadException) rethrow;
      throw AnimeDownloadException('Download failed: $e');
    }
  }

  Future<void> _downloadHlsStream({
    required String sourceUrl,
    required Map<String, String> headers,
    required File tempFile,
    AnimeDownloadProgressCallback? onProgress,
    CancelToken? cancelToken,
  }) async {
    final masterResp = await _dio.get<String>(
      sourceUrl,
      cancelToken: cancelToken,
      options: Options(headers: headers, responseType: ResponseType.plain),
    );
    final masterText = masterResp.data ?? '';

    String variantUrl = sourceUrl;
    String variantText = masterText;

    if (masterText.contains('#EXT-X-STREAM-INF')) {
      final variants = parseM3u8MasterPlaylist(
        masterText,
        sourceUrl,
        serverName: 'HLS',
        headers: headers,
      );
      if (variants.isNotEmpty) {
        variantUrl = variants.first.url;
        final variantResp = await _dio.get<String>(
          variantUrl,
          cancelToken: cancelToken,
          options: Options(headers: headers, responseType: ResponseType.plain),
        );
        variantText = variantResp.data ?? '';
      }
    }

    if (RegExp(r'#EXT-X-KEY:[^\n]*METHOD=(AES-128|SAMPLE-AES)', caseSensitive: false)
        .hasMatch(variantText)) {
      throw const AnimeDownloadException(
        'Encrypted/DRM HLS streams are not supported for direct download.',
      );
    }

    final segments = parseM3u8Segments(variantText, variantUrl);
    if (segments.isEmpty) {
      throw const AnimeDownloadException(
        'No media segments found in HLS playlist.',
      );
    }

    final sink = tempFile.openSync(mode: FileMode.writeOnlyAppend);
    int downloadedBytes = 0;

    try {
      for (var i = 0; i < segments.length; i++) {
        if (cancelToken?.isCancelled == true) {
          throw const AnimeDownloadException('Download cancelled.');
        }

        final segUrl = segments[i];
        List<int>? bytes;
        Object? lastError;

        for (var attempt = 0; attempt < 3; attempt++) {
          if (cancelToken?.isCancelled == true) {
            throw const AnimeDownloadException('Download cancelled.');
          }
          try {
            final segResp = await _dio.get<List<int>>(
              segUrl,
              cancelToken: cancelToken,
              options: Options(
                headers: headers,
                responseType: ResponseType.bytes,
              ),
            );
            bytes = segResp.data;
            if (bytes != null && bytes.isNotEmpty) {
              lastError = null;
              break;
            }
          } catch (e) {
            lastError = e;
          }
        }

        if (bytes == null || lastError != null) {
          throw AnimeDownloadException(
            'Failed to download HLS segment ${i + 1}/${segments.length}: $lastError',
          );
        }

        sink.writeFromSync(bytes);
        downloadedBytes += bytes.length;
        final avgSegBytes = downloadedBytes / (i + 1);
        final estimatedTotal = (avgSegBytes * segments.length).round();
        onProgress?.call(downloadedBytes, estimatedTotal);
      }
    } finally {
      sink.closeSync();
    }
  }

  // ---------------------------------------------------------------------------
  // Static Parsing & Deobfuscation Helpers (Public for unit testing)
  // ---------------------------------------------------------------------------

  /// Parses an AniList GraphQL homepage payload into [AnimeHomeFeed].
  static AnimeHomeFeed parseAniListHomeResponse(Map<String, dynamic> data) {
    List<AnimeItem> parseSection(String key) {
      final section = data[key];
      if (section is! Map) return const [];
      final media = section['media'];
      if (media is! List) return const [];
      return media
          .whereType<Map>()
          .map((e) => AnimeItem.fromAniListJson(Map<String, dynamic>.from(e)))
          .toList();
    }

    return AnimeHomeFeed(
      trending: parseSection('trending'),
      popular: parseSection('popular'),
      topAiring: parseSection('topAiring'),
      recentlyUpdated: parseSection('recentlyUpdated'),
      source: 'anilist',
    );
  }

  /// Parses Jikan v4 lists into [AnimeHomeFeed].
  static AnimeHomeFeed parseJikanHomeResponse({
    required List<dynamic> trending,
    required List<dynamic> popular,
    required List<dynamic> topAiring,
    required List<dynamic> recentlyUpdated,
  }) {
    List<AnimeItem> parseList(List<dynamic> raw) {
      return raw
          .whereType<Map>()
          .map((e) => AnimeItem.fromJikanJson(Map<String, dynamic>.from(e)))
          .toList();
    }

    return AnimeHomeFeed(
      trending: parseList(trending),
      popular: parseList(popular),
      topAiring: parseList(topAiring),
      recentlyUpdated: parseList(recentlyUpdated),
      source: 'jikan',
    );
  }

  /// Deobfuscates a base64 XOR-encoded payload (ported from `ani_mobile`).
  static String deobfuscateXorBlob(
    String base64Blob, {
    required String xorKey,
  }) {
    if (base64Blob.trim().isEmpty || xorKey.isEmpty) return '';
    try {
      final rawBytes = base64Decode(base64Blob.trim());
      final keyBytes = utf8.encode(xorKey);
      final outBytes = List<int>.generate(
        rawBytes.length,
        (i) => rawBytes[i] ^ keyBytes[i % keyBytes.length],
      );
      return utf8.decode(outBytes);
    } catch (_) {
      return '';
    }
  }

  /// Parses an HLS master playlist into quality-tagged [AnimeStreamSource]s.
  static List<AnimeStreamSource> parseM3u8MasterPlaylist(
    String playlistText,
    String masterUrl, {
    required String serverName,
    required Map<String, String> headers,
    List<AnimeSubtitle> subtitles = const [],
    int? introStart,
    int? introEnd,
  }) {
    final sources = <AnimeStreamSource>[];
    final lines = playlistText.split('\n');
    final masterUri = Uri.tryParse(masterUrl);

    for (var i = 0; i < lines.length; i++) {
      final line = lines[i].trim();
      if (line.startsWith('#EXT-X-STREAM-INF:')) {
        final resMatch = RegExp(r'RESOLUTION=\d+x(\d+)').firstMatch(line);
        final quality = resMatch != null ? '${resMatch.group(1)}p' : 'Auto';
        if (i + 1 < lines.length) {
          final nextLine = lines[i + 1].trim();
          if (nextLine.isEmpty || nextLine.startsWith('#')) continue;
          final resolvedUrl = masterUri != null
              ? masterUri.resolve(nextLine).toString()
              : nextLine;
          sources.add(
            AnimeStreamSource(
              url: resolvedUrl,
              quality: quality,
              serverName: '$serverName ($quality)',
              headers: headers,
              isM3u8: true,
              subtitles: subtitles,
              introStart: introStart,
              introEnd: introEnd,
            ),
          );
        }
      }
    }

    // Sort highest resolution first when numeric resolutions are present.
    sources.sort((a, b) {
      final aNum = int.tryParse(a.quality.replaceAll('p', '')) ?? 0;
      final bNum = int.tryParse(b.quality.replaceAll('p', '')) ?? 0;
      return bNum.compareTo(aNum);
    });

    sources.add(
      AnimeStreamSource(
        url: masterUrl,
        quality: 'Auto',
        serverName: '$serverName (Auto)',
        headers: headers,
        isM3u8: true,
        subtitles: subtitles,
        introStart: introStart,
        introEnd: introEnd,
      ),
    );

    return sources;
  }

  /// Extracts segment URLs from an HLS media playlist.
  static List<String> parseM3u8Segments(
    String playlistText,
    String playlistUrl,
  ) {
    final segments = <String>[];
    final playlistUri = Uri.tryParse(playlistUrl);
    for (final rawLine in playlistText.split('\n')) {
      final line = rawLine.trim();
      if (line.isEmpty || line.startsWith('#')) continue;
      final resolved = playlistUri != null
          ? playlistUri.resolve(line).toString()
          : line;
      segments.add(resolved);
    }
    return segments;
  }

  /// Sanitizes a string for safe filesystem usage.
  static String sanitizeFilename(String input) {
    final cleaned = input
        .replaceAll(RegExp(r'[<>:"/\\|?*\x00-\x1F]'), '_')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    return cleaned.isEmpty ? 'anime' : cleaned;
  }

  // ---------------------------------------------------------------------------
  // Internal HTTP Helpers
  // ---------------------------------------------------------------------------

  Future<Map<String, dynamic>> _postAniList(
    String query, {
    Map<String, dynamic> variables = const {},
  }) async {
    final resp = await _dio.post<dynamic>(
      anilistEndpoint,
      data: jsonEncode({'query': query, 'variables': variables}),
      options: Options(
        headers: const {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
      ),
    );

    if (resp.statusCode != 200) {
      throw Exception('AniList HTTP ${resp.statusCode}');
    }

    final decoded = _decodeJsonMap(resp.data);
    if (decoded['errors'] != null) {
      throw Exception('AniList GraphQL error: ${decoded['errors']}');
    }

    final data = decoded['data'];
    if (data is! Map) {
      throw Exception('AniList response missing data');
    }
    return Map<String, dynamic>.from(data);
  }

  Future<List<dynamic>> _getJikanList(
    String path,
    Map<String, dynamic> queryParameters,
  ) async {
    try {
      final resp = await _dio.get<dynamic>(
        '$jikanBaseUrl$path',
        queryParameters: queryParameters,
      );
      if (resp.statusCode != 200) return const [];
      final decoded = _decodeJsonMap(resp.data);
      final data = decoded['data'];
      return data is List ? data : const [];
    } catch (_) {
      return const [];
    }
  }

  static Map<String, dynamic> _decodeJsonMap(dynamic raw) {
    if (raw is Map<String, dynamic>) return raw;
    if (raw is Map) return Map<String, dynamic>.from(raw);
    if (raw is String && raw.trim().isNotEmpty) {
      final decoded = jsonDecode(raw);
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
    }
    return const <String, dynamic>{};
  }

  static Map<String, String> _buildCdnHeaders(
    String url,
    Map<String, String> existing,
  ) {
    final headers = Map<String, String>.from(existing);
    headers.putIfAbsent('User-Agent', () => defaultUserAgent);
    final uri = Uri.tryParse(url);
    if (uri != null && uri.hasScheme && uri.host.isNotEmpty) {
      final origin = '${uri.scheme}://${uri.host}';
      headers.putIfAbsent('Referer', () => '$origin/');
      headers.putIfAbsent('Origin', () => origin);
    }
    return headers;
  }

  /// Built-in default scraping rules (from `ani_mobile/scraping_logic.json`)
  /// used when remote rules cannot be fetched.
  static const Map<String, dynamic> defaultScrapingRules = {
    'schema_version': 1,
    'user_agent': defaultUserAgent,
    'providers': {
      'primary': {
        'name': 'HiAnime',
        'base_url': 'https://hianime.fm',
        'endpoints': {
          'search': '{base_url}/search?keyword={query}',
          'episodes': '{base_url}/api/theme/episode/list/{numeric_id}',
          'servers': '{base_url}/api/theme/episode/servers?episodeId={episode_id}',
        },
        'search': {
          'remove_selectors': ['#main-sidebar'],
          'item_selector': 'div.film-detail',
          'title_selector': 'h3.film-name a',
          'title_attr': 'title',
          'href_attr': 'href',
        },
        'episodes': {
          'response_html_key': 'html',
          'item_selector': 'a.ep-item',
          'number_attr': 'data-number',
          'id_attr': 'data-id',
        },
        'stream': {
          'response_html_key': 'html',
          'server_item_selector': '.server-item',
          'server_type_attr': 'data-type',
          'server_name_attr': 'data-server-name',
          'preferred_server_name': 'ZokoAnime',
          'hash_attr': 'data-hash',
          'blob_regex': r'''window\.__P\s*=\s*["']([^"']*)["']''',
          'xor_key': 'otaku-embed-v1',
          'direct_m3u8_regex': r'''["'](https?://[^"']+\.m3u8[^"']*)["']''',
          'src_json_keys': ['src', 'file'],
          'subtitles_json_key': 'subtitles',
          'subtitle_url_keys': ['file', 'src', 'url'],
          'subtitle_label_keys': ['label', 'lang'],
          'skip_json_key': 'skip',
          'intro_start_key': 'intro_start',
          'intro_end_key': 'intro_end',
          'not_found_markers': [
            "We couldn't find anything to play here",
            'Error</span><span class="code">404',
            'Not <span class="stroke">found',
          ],
        },
      },
      'secondary': {
        'name': 'Anitaku',
        'base_url': 'https://anitaku.pe',
        'ajax_url': 'https://ajax.gogocdn.net/ajax',
        'endpoints': {
          'search': '{base_url}/search.html',
          'search_query_param': 'keyword',
          'category': '{base_url}/category/{anime_id}',
          'episode_list':
              '{ajax_url}/load-list-episode?ep_start=0&ep_end=2000&id={movie_id}&default_ep={default_ep}&alias={alias}',
          'episode_page': '{base_url}/{episode_id}',
        },
        'search': {
          'item_selector': 'ul.items li',
          'title_selector': 'p.name a',
          'title_attr': 'title',
          'href_attr': 'href',
          'category_prefix': '/category/',
        },
        'episodes': {
          'movie_id_selector': '#movie_id',
          'default_ep_selector': '#default_ep',
          'alias_selector': '#alias_anime',
          'item_selector': '#episode_related a',
          'name_selector': '.name',
          'name_strip_prefix': 'EP',
        },
        'stream': {
          'iframe_selector': 'div.play-video iframe',
          'iframe_attr': 'src',
          'm3u8_regex': r'''file:\s*["'](https?://[^"']+\.m3u8[^"']*)["']''',
        },
      },
    },
  };
}

// -----------------------------------------------------------------------------
// Provider 0: Miruro.cx Direct HLS Provider (ported from pystardust/ani-cli)
// -----------------------------------------------------------------------------

class MiruroStreamProvider implements AnimeStreamProvider {
  static const String _baseUrl = 'https://miruro.cx';
  final Dio _dio;
  final String _userAgent;
  final Map<String, String> _idCache = {};

  MiruroStreamProvider({required Dio dio, String? userAgent})
      : _dio = dio,
        _userAgent = userAgent ?? AnimeService.defaultUserAgent;

  @override
  String get id => 'miruro';

  @override
  String get name => 'Miruro (ani-cli)';

  @override
  Future<List<AnimeStreamSource>> resolveStreams({
    required String animeTitle,
    required int episodeNumber,
    bool dub = false,
    List<String> alternativeTitles = const [],
  }) async {
    final showId = await _findShowId([animeTitle, ...alternativeTitles]);
    if (showId == null || showId.isEmpty) return const [];

    final response = await _dio.get<String>(
      '$_baseUrl/watch/$showId/x',
      queryParameters: {'ep': '$episodeNumber'},
      options: Options(
        responseType: ResponseType.plain,
        sendTimeout: const Duration(seconds: 8),
        receiveTimeout: const Duration(seconds: 10),
        headers: {'User-Agent': _userAgent},
      ),
    );
    final html = response.data ?? '';
    if (html.isEmpty) return const [];
    return parseWatchHtml(html, dub: dub, userAgent: _userAgent);
  }

  Future<String?> _findShowId(List<String> titles) async {
    for (final raw in titles) {
      final q = raw.trim();
      if (q.isEmpty) continue;
      final cached = _idCache[q.toLowerCase()];
      if (cached != null) return cached;
      try {
        final response = await _dio.get<String>(
          '$_baseUrl/search',
          queryParameters: {'q': q},
          options: Options(
            responseType: ResponseType.plain,
            sendTimeout: const Duration(seconds: 8),
            receiveTimeout: const Duration(seconds: 10),
            headers: {'User-Agent': _userAgent},
          ),
        );
        final id = parseSearchHtml(response.data ?? '', query: q);
        if (id != null && id.isNotEmpty) {
          _idCache[q.toLowerCase()] = id;
          return id;
        }
      } catch (_) {}
    }
    return null;
  }

  /// Extracts the best matching Miruro show ID from the `items:[...]` payload.
  static String? parseSearchHtml(String html, {String? query}) {
    final itemsMatch = RegExp(r'items:\[([^\n]+)').firstMatch(html);
    if (itemsMatch == null) return null;
    final itemsBody = itemsMatch.group(1) ?? '';
    final idMatches = RegExp(r'\{id:"([^"]+)"').allMatches(itemsBody);
    if (idMatches.isEmpty) return null;
    if (query != null && query.trim().isNotEmpty) {
      final lowerQ = query.trim().toLowerCase();
      for (final m in idMatches) {
        final start = m.start;
        final end = (start + 350).clamp(0, itemsBody.length);
        final chunk = itemsBody.substring(start, end).toLowerCase();
        if (chunk.contains(lowerQ)) return m.group(1);
      }
    }
    return idMatches.first.group(1);
  }

  /// Parses `tracks:[...],config:` from a Miruro watch page into direct
  /// [AnimeStreamSource] entries with `Referer` & `Origin` headers.
  static List<AnimeStreamSource> parseWatchHtml(
    String html, {
    bool dub = false,
    String userAgent = AnimeService.defaultUserAgent,
  }) {
    final tracksMatch =
        RegExp(r'tracks:\[(.+?)\],config:', dotAll: true).firstMatch(html);
    if (tracksMatch == null) return const [];
    final tracksBody = tracksMatch.group(1) ?? '';

    final wantedKinds = dub ? const ['dub'] : const ['ssub', 'sub'];
    final out = <AnimeStreamSource>[];
    final seenUrls = <String>{};

    for (final kind in wantedKinds) {
      final trackIdx = tracksBody.indexOf('{track:"$kind"');
      if (trackIdx < 0) continue;
      final nextTrack = tracksBody.indexOf('{track:"', trackIdx + 10);
      final trackSlice = nextTrack > trackIdx
          ? tracksBody.substring(trackIdx, nextTrack)
          : tracksBody.substring(trackIdx);

      // Collect any English subtitle files in this track block.
      final subs = <AnimeSubtitle>[];
      final subMatches = RegExp(
        r'\{[^}]*?(?:language:"(en[^"]*|[Ee]nglish)"|label:"([Ee]nglish[^"]*)")[^}]*?file:"([^"]+)"',
      ).allMatches(trackSlice);
      for (final sm in subMatches) {
        final file = sm.group(3);
        if (file != null && file.isNotEmpty) {
          subs.add(AnimeSubtitle(
            url: file,
            label: sm.group(2) ?? sm.group(1) ?? 'English',
            language: 'en',
          ));
        }
      }

      final serverBlocks = trackSlice.split('{server:"');
      for (var i = 1; i < serverBlocks.length; i++) {
        final block = serverBlocks[i];
        final quoteIdx = block.indexOf('"');
        if (quoteIdx <= 0) continue;
        final serverName = block.substring(0, quoteIdx);

        final ref = RegExp(r'Referer:"([^"]+)"').firstMatch(block)?.group(1);
        var origin = RegExp(r'Origin:"([^"]+)"').firstMatch(block)?.group(1);
        if ((origin == null || origin.isEmpty) && ref != null && ref.isNotEmpty) {
          final parsedRef = Uri.tryParse(ref);
          if (parsedRef != null && parsedRef.hasAuthority) {
            origin = '${parsedRef.scheme}://${parsedRef.authority}';
          }
        }

        final headers = <String, String>{
          'User-Agent': userAgent,
          if (ref != null && ref.isNotEmpty) 'Referer': ref,
          if (origin != null && origin.isNotEmpty) 'Origin': origin,
        };

        final urlMatches = RegExp(r'url:"([^"]+)"').allMatches(block);
        for (final um in urlMatches) {
          final streamUrl = um.group(1);
          if (streamUrl == null || streamUrl.isEmpty) continue;
          if (!seenUrls.add(streamUrl)) continue;
          final isHls = streamUrl.contains('.m3u8') ||
              block.contains('format:"hls"');
          final quality = RegExp(r'quality:"([^"]+)"')
                  .firstMatch(block)
                  ?.group(1) ??
              'Auto';
          out.add(AnimeStreamSource(
            url: streamUrl,
            quality: quality,
            serverName: 'Miruro · $serverName',
            headers: headers,
            isM3u8: isHls,
            subtitles: subs,
          ));
        }
      }
      if (out.isNotEmpty) break;
    }

    return out;
  }
}

// -----------------------------------------------------------------------------
// Provider 1: HiAnime Scraper (ported from ani_mobile)
// -----------------------------------------------------------------------------

class HiAnimeStreamProvider implements AnimeStreamProvider {
  final Dio _dio;
  final Map<String, dynamic> _rules;
  final String _userAgent;

  HiAnimeStreamProvider({
    required Dio dio,
    required Map<String, dynamic> rules,
    String? userAgent,
  })  : _dio = dio,
        _rules = rules,
        _userAgent = userAgent ?? AnimeService.defaultUserAgent;

  @override
  String get id => 'hianime';

  @override
  String get name => _rules['name']?.toString() ?? 'HiAnime';

  String _resolveEndpoint(String key, Map<String, String> params) {
    final baseUrl = _rules['base_url']?.toString() ?? '';
    final endpoints = _rules['endpoints'] is Map
        ? Map<String, dynamic>.from(_rules['endpoints'] as Map)
        : const <String, dynamic>{};
    var template = endpoints[key]?.toString() ?? '';
    template = template.replaceAll('{base_url}', baseUrl);
    params.forEach((k, v) {
      template = template.replaceAll('{$k}', v);
    });
    return template;
  }

  @override
  Future<List<AnimeStreamSource>> resolveStreams({
    required String animeTitle,
    required int episodeNumber,
    bool dub = false,
    List<String> alternativeTitles = const [],
  }) async {
    final candidates = [animeTitle, ...alternativeTitles]
        .map((t) => t.trim())
        .where((t) => t.isNotEmpty)
        .toList();
    if (candidates.isEmpty) return const [];

    String? matchedSlug;
    for (final query in candidates) {
      matchedSlug = await _searchSlug(query);
      if (matchedSlug != null) break;
    }
    if (matchedSlug == null) return const [];

    final episodeId = await _findEpisodeId(matchedSlug, episodeNumber);
    if (episodeId == null) return const [];

    return _extractFromServers(episodeId, dub: dub);
  }

  Future<String?> _searchSlug(String query) async {
    final sRules = _rules['search'] is Map
        ? Map<String, dynamic>.from(_rules['search'] as Map)
        : const <String, dynamic>{};
    final url = _resolveEndpoint('search', {
      'query': Uri.encodeQueryComponent(query),
    });
    final resp = await _dio.get<String>(
      url,
      options: Options(
        headers: {'User-Agent': _userAgent},
        responseType: ResponseType.plain,
      ),
    );
    if (resp.data == null || resp.data!.isEmpty) return null;

    final doc = html_parser.parse(resp.data!);
    final removeSelectors = (sRules['remove_selectors'] as List?) ?? const [];
    for (final sel in removeSelectors) {
      if (sel.toString().isNotEmpty) {
        doc.querySelector(sel.toString())?.remove();
      }
    }

    final itemSel = sRules['item_selector']?.toString() ?? 'div.film-detail';
    final titleSel = sRules['title_selector']?.toString() ?? 'h3.film-name a';
    final titleAttr = sRules['title_attr']?.toString() ?? 'title';
    final hrefAttr = sRules['href_attr']?.toString() ?? 'href';

    final normalizedQuery = _normalizeTitle(query);
    String? fallbackSlug;

    for (final el in doc.querySelectorAll(itemSel)) {
      final titleEl = el.querySelector(titleSel);
      if (titleEl == null) continue;
      final href = titleEl.attributes[hrefAttr] ?? '';
      if (href.isEmpty) continue;
      final slug = href.split('/').last.split('?').first;
      if (slug.isEmpty) continue;

      fallbackSlug ??= slug;
      final title = titleEl.attributes[titleAttr] ?? titleEl.text.trim();
      if (_normalizeTitle(title) == normalizedQuery) {
        return slug;
      }
    }
    return fallbackSlug;
  }

  Future<String?> _findEpisodeId(String animeSlug, int episodeNumber) async {
    final epRules = _rules['episodes'] is Map
        ? Map<String, dynamic>.from(_rules['episodes'] as Map)
        : const <String, dynamic>{};
    final numericId = animeSlug.split('-').last;
    final url = _resolveEndpoint('episodes', {'numeric_id': numericId});

    final resp = await _dio.get<dynamic>(
      url,
      options: Options(headers: {'User-Agent': _userAgent}),
    );
    final data = AnimeService._decodeJsonMap(resp.data);
    final htmlKey = epRules['response_html_key']?.toString() ?? 'html';
    final htmlContent = data[htmlKey]?.toString() ?? '';
    if (htmlContent.isEmpty) return null;

    final doc = Document.html(htmlContent);
    final itemSel = epRules['item_selector']?.toString() ?? 'a.ep-item';
    final numAttr = epRules['number_attr']?.toString() ?? 'data-number';
    final idAttr = epRules['id_attr']?.toString() ?? 'data-id';

    for (final a in doc.querySelectorAll(itemSel)) {
      final numVal = int.tryParse(a.attributes[numAttr] ?? '');
      if (numVal == episodeNumber) {
        final id = a.attributes[idAttr] ?? '';
        if (id.isNotEmpty) return id;
      }
    }
    return null;
  }

  Future<List<AnimeStreamSource>> _extractFromServers(
    String episodeId, {
    required bool dub,
  }) async {
    final stRules = _rules['stream'] is Map
        ? Map<String, dynamic>.from(_rules['stream'] as Map)
        : const <String, dynamic>{};
    final url = _resolveEndpoint('servers', {'episode_id': episodeId});
    final resp = await _dio.get<dynamic>(
      url,
      options: Options(headers: {'User-Agent': _userAgent}),
    );
    final data = AnimeService._decodeJsonMap(resp.data);
    final htmlKey = stRules['response_html_key']?.toString() ?? 'html';
    final htmlContent = data[htmlKey]?.toString() ?? '';
    if (htmlContent.isEmpty) return const [];

    final doc = Document.html(htmlContent);
    final targetType = dub ? 'dub' : 'sub';
    final itemSel = stRules['server_item_selector']?.toString() ?? '.server-item';
    final typeAttr = stRules['server_type_attr']?.toString() ?? 'data-type';
    final nameAttr = stRules['server_name_attr']?.toString() ?? 'data-server-name';
    final prefName = stRules['preferred_server_name']?.toString() ?? '';
    final hashAttr = stRules['hash_attr']?.toString() ?? 'data-hash';

    final allItems = doc.querySelectorAll(itemSel);
    final matchingType = allItems
        .where((e) => e.attributes[typeAttr] == targetType)
        .toList();
    final ordered = <Element>[
      ...matchingType.where((e) => e.attributes[nameAttr] == prefName),
      ...matchingType.where((e) => e.attributes[nameAttr] != prefName),
      if (matchingType.isEmpty) ...allItems,
    ];

    for (final serverEl in ordered) {
      final hash = serverEl.attributes[hashAttr] ?? '';
      if (hash.isEmpty) continue;
      final serverLabel = serverEl.attributes[nameAttr] ?? name;

      try {
        final embedUrl = utf8.decode(base64Decode(hash));
        final sources = await _extractEmbedSources(
          embedUrl: embedUrl,
          serverLabel: serverLabel,
          stRules: stRules,
        );
        if (sources.isNotEmpty) return sources;
      } catch (_) {
        // Try next server in ordered list.
      }
    }

    return const [];
  }

  Future<List<AnimeStreamSource>> _extractEmbedSources({
    required String embedUrl,
    required String serverLabel,
    required Map<String, dynamic> stRules,
  }) async {
    final embedUri = Uri.parse(embedUrl);
    final embedOrigin = '${embedUri.scheme}://${embedUri.host}';
    final embedReferer = '$embedOrigin/';

    final embedResp = await _dio.get<String>(
      embedUrl,
      options: Options(
        headers: {
          'User-Agent': _userAgent,
          'Referer': embedReferer,
          'Origin': embedOrigin,
        },
        responseType: ResponseType.plain,
      ),
    );
    final embedHtml = embedResp.data ?? '';
    if (embedResp.statusCode == 404 || embedHtml.isEmpty) return const [];

    final notFoundMarkers =
        (stRules['not_found_markers'] as List?)?.map((e) => e.toString()) ??
            const <String>[];
    if (notFoundMarkers.any((m) => m.isNotEmpty && embedHtml.contains(m))) {
      return const [];
    }

    String masterM3u8Url = '';
    final subtitles = <AnimeSubtitle>[];
    int? introStart;
    int? introEnd;

    final blobRegex = stRules['blob_regex']?.toString() ?? '';
    final xorKey = stRules['xor_key']?.toString() ?? '';
    if (blobRegex.isNotEmpty && xorKey.isNotEmpty) {
      final pMatch = RegExp(blobRegex).firstMatch(embedHtml);
      if (pMatch != null && pMatch.groupCount >= 1) {
        final deobfuscated = AnimeService.deobfuscateXorBlob(
          pMatch.group(1)!,
          xorKey: xorKey,
        );
        if (deobfuscated.isNotEmpty) {
          final jsonMap = AnimeService._decodeJsonMap(deobfuscated);
          masterM3u8Url = _firstString(
            jsonMap,
            (stRules['src_json_keys'] as List?)?.map((e) => e.toString()).toList() ??
                const ['src', 'file'],
          );

          final subKey = stRules['subtitles_json_key']?.toString() ?? 'subtitles';
          final rawSubs = jsonMap[subKey];
          if (rawSubs is List) {
            final urlKeys = (stRules['subtitle_url_keys'] as List?)
                    ?.map((e) => e.toString())
                    .toList() ??
                const ['file', 'src', 'url'];
            final labelKeys = (stRules['subtitle_label_keys'] as List?)
                    ?.map((e) => e.toString())
                    .toList() ??
                const ['label', 'lang'];
            for (final sub in rawSubs.whereType<Map>()) {
              final subMap = Map<String, dynamic>.from(sub);
              final src = _firstString(subMap, urlKeys);
              final lang = _firstString(subMap, labelKeys);
              if (src.isNotEmpty) {
                final label = lang.isNotEmpty ? lang : 'English';
                subtitles.add(
                  AnimeSubtitle(
                    url: src,
                    language: label,
                    label: label,
                    format: src.toLowerCase().contains('.srt') ? 'srt' : 'vtt',
                  ),
                );
              }
            }
          }

          final skipKey = stRules['skip_json_key']?.toString() ?? 'skip';
          if (jsonMap[skipKey] is Map) {
            final skip = Map<String, dynamic>.from(jsonMap[skipKey] as Map);
            introStart =
                (skip[stRules['intro_start_key']?.toString() ?? 'intro_start']
                        as num?)
                    ?.toInt();
            introEnd =
                (skip[stRules['intro_end_key']?.toString() ?? 'intro_end']
                        as num?)
                    ?.toInt();
          }
        }
      }
    }

    if (masterM3u8Url.isEmpty) {
      final directRegex = stRules['direct_m3u8_regex']?.toString() ?? '';
      if (directRegex.isNotEmpty) {
        final match = RegExp(directRegex).firstMatch(embedHtml);
        if (match != null && match.groupCount >= 1) {
          masterM3u8Url = match.group(1)!;
        }
      }
    }

    if (masterM3u8Url.isEmpty) return const [];

    final cdnHeaders = {
      'User-Agent': _userAgent,
      'Referer': embedReferer,
      'Origin': embedOrigin,
    };

    try {
      final playlistResp = await _dio.get<String>(
        masterM3u8Url,
        options: Options(headers: cdnHeaders, responseType: ResponseType.plain),
      );
      final playlistText = playlistResp.data ?? '';
      if (playlistText.contains('#EXT-X-STREAM-INF:')) {
        return AnimeService.parseM3u8MasterPlaylist(
          playlistText,
          masterM3u8Url,
          serverName: serverLabel,
          headers: cdnHeaders,
          subtitles: subtitles,
          introStart: introStart,
          introEnd: introEnd,
        );
      }
    } catch (_) {
      // Return master URL directly if playlist inspection fails.
    }

    return [
      AnimeStreamSource(
        url: masterM3u8Url,
        quality: 'Auto',
        serverName: serverLabel,
        headers: cdnHeaders,
        isM3u8: true,
        subtitles: subtitles,
        introStart: introStart,
        introEnd: introEnd,
      ),
    ];
  }

  static String _firstString(Map<String, dynamic> map, List<String> keys) {
    for (final k in keys) {
      final v = map[k];
      if (v is String && v.isNotEmpty) return v;
    }
    return '';
  }

  // Note: constructor userAgentOverride handles optional override cleanly.
}

// -----------------------------------------------------------------------------
// Provider 2: Anitaku / GogoCDN Scraper (ported from ani_mobile LiveScraper)
// -----------------------------------------------------------------------------

class AnitakuStreamProvider implements AnimeStreamProvider {
  final Dio _dio;
  final Map<String, dynamic> _rules;
  final String _userAgent;

  AnitakuStreamProvider({
    required Dio dio,
    required Map<String, dynamic> rules,
    String? userAgent,
  })  : _dio = dio,
        _rules = rules,
        _userAgent = userAgent ?? AnimeService.defaultUserAgent;

  @override
  String get id => 'anitaku';

  @override
  String get name => _rules['name']?.toString() ?? 'Anitaku';

  String _resolveEndpoint(String key, Map<String, String> params) {
    final baseUrl = _rules['base_url']?.toString() ?? '';
    final ajaxUrl = _rules['ajax_url']?.toString() ?? '';
    final endpoints = _rules['endpoints'] is Map
        ? Map<String, dynamic>.from(_rules['endpoints'] as Map)
        : const <String, dynamic>{};
    var template = endpoints[key]?.toString() ?? '';
    template = template
        .replaceAll('{base_url}', baseUrl)
        .replaceAll('{ajax_url}', ajaxUrl);
    params.forEach((k, v) {
      template = template.replaceAll('{$k}', v);
    });
    return template;
  }

  @override
  Future<List<AnimeStreamSource>> resolveStreams({
    required String animeTitle,
    required int episodeNumber,
    bool dub = false,
    List<String> alternativeTitles = const [],
  }) async {
    final candidates = [animeTitle, ...alternativeTitles]
        .map((t) => dub ? '$t (Dub)' : t)
        .where((t) => t.trim().isNotEmpty)
        .toList();

    String? animeSlug;
    for (final query in candidates) {
      animeSlug = await _searchSlug(query);
      if (animeSlug != null) break;
    }
    if (animeSlug == null) return const [];

    final episodeId = await _findEpisodeId(animeSlug, episodeNumber);
    if (episodeId == null) return const [];

    return _extractStream(episodeId);
  }

  Future<String?> _searchSlug(String query) async {
    final sRules = _rules['search'] is Map
        ? Map<String, dynamic>.from(_rules['search'] as Map)
        : const <String, dynamic>{};
    final endpoints = _rules['endpoints'] is Map
        ? Map<String, dynamic>.from(_rules['endpoints'] as Map)
        : const <String, dynamic>{};
    final queryParam = endpoints['search_query_param']?.toString() ?? 'keyword';

    final resp = await _dio.get<String>(
      _resolveEndpoint('search', const {}),
      queryParameters: {queryParam: query},
      options: Options(
        headers: {'User-Agent': _userAgent},
        responseType: ResponseType.plain,
      ),
    );
    if (resp.data == null || resp.data!.isEmpty) return null;

    final doc = html_parser.parse(resp.data!);
    final itemSel = sRules['item_selector']?.toString() ?? 'ul.items li';
    final titleSel = sRules['title_selector']?.toString() ?? 'p.name a';
    final hrefAttr = sRules['href_attr']?.toString() ?? 'href';
    final prefix = sRules['category_prefix']?.toString() ?? '/category/';

    for (final el in doc.querySelectorAll(itemSel)) {
      final a = el.querySelector(titleSel);
      final href = a?.attributes[hrefAttr] ?? '';
      if (href.isEmpty) continue;
      final id = prefix.isNotEmpty ? href.replaceAll(prefix, '').trim() : href.trim();
      if (id.isNotEmpty) return id;
    }
    return null;
  }

  Future<String?> _findEpisodeId(String animeSlug, int episodeNumber) async {
    final epRules = _rules['episodes'] is Map
        ? Map<String, dynamic>.from(_rules['episodes'] as Map)
        : const <String, dynamic>{};

    final catResp = await _dio.get<String>(
      _resolveEndpoint('category', {'anime_id': animeSlug}),
      options: Options(
        headers: {'User-Agent': _userAgent},
        responseType: ResponseType.plain,
      ),
    );
    if (catResp.data == null || catResp.data!.isEmpty) return null;
    final pageDoc = html_parser.parse(catResp.data!);

    final movieId = pageDoc
            .querySelector(epRules['movie_id_selector']?.toString() ?? '#movie_id')
            ?.attributes['value'] ??
        '';
    final defaultEp = pageDoc
            .querySelector(
                epRules['default_ep_selector']?.toString() ?? '#default_ep')
            ?.attributes['value'] ??
        '0';
    final alias = pageDoc
            .querySelector(
                epRules['alias_selector']?.toString() ?? '#alias_anime')
            ?.attributes['value'] ??
        animeSlug;
    if (movieId.isEmpty) return null;

    final ajaxResp = await _dio.get<String>(
      _resolveEndpoint('episode_list', {
        'movie_id': movieId,
        'default_ep': defaultEp,
        'alias': alias,
      }),
      options: Options(
        headers: {'User-Agent': _userAgent},
        responseType: ResponseType.plain,
      ),
    );
    if (ajaxResp.data == null || ajaxResp.data!.isEmpty) return null;

    final epDoc = html_parser.parse(ajaxResp.data!);
    final itemSel = epRules['item_selector']?.toString() ?? '#episode_related a';
    final nameSel = epRules['name_selector']?.toString() ?? '.name';
    final stripPrefix = epRules['name_strip_prefix']?.toString() ?? 'EP';

    for (final el in epDoc.querySelectorAll(itemSel)) {
      final rawNum = el
              .querySelector(nameSel)
              ?.text
              .replaceAll(stripPrefix, '')
              .trim() ??
          '';
      final numVal = int.tryParse(rawNum);
      if (numVal == episodeNumber) {
        final href = el.attributes['href']?.trim() ?? '';
        if (href.isNotEmpty) {
          return href.startsWith('/') ? href.substring(1) : href;
        }
      }
    }
    return null;
  }

  Future<List<AnimeStreamSource>> _extractStream(String episodeId) async {
    final stRules = _rules['stream'] is Map
        ? Map<String, dynamic>.from(_rules['stream'] as Map)
        : const <String, dynamic>{};
    final baseUrl = _rules['base_url']?.toString() ?? '';

    final epResp = await _dio.get<String>(
      _resolveEndpoint('episode_page', {'episode_id': episodeId}),
      options: Options(
        headers: {'User-Agent': _userAgent},
        responseType: ResponseType.plain,
      ),
    );
    if (epResp.data == null || epResp.data!.isEmpty) return const [];

    final doc = html_parser.parse(epResp.data!);
    final iframe = doc.querySelector(
      stRules['iframe_selector']?.toString() ?? 'div.play-video iframe',
    );
    var iframeUrl =
        iframe?.attributes[stRules['iframe_attr']?.toString() ?? 'src'] ?? '';
    if (iframeUrl.startsWith('//')) {
      iframeUrl = 'https:$iframeUrl';
    }
    if (iframeUrl.isEmpty) return const [];

    final baseUri = Uri.tryParse(baseUrl);
    final baseOrigin = baseUri != null && baseUri.hasScheme
        ? '${baseUri.scheme}://${baseUri.host}'
        : '';

    final embedResp = await _dio.get<String>(
      iframeUrl,
      options: Options(
        headers: {
          'User-Agent': _userAgent,
          if (baseUrl.isNotEmpty) 'Referer': '$baseUrl/',
          if (baseOrigin.isNotEmpty) 'Origin': baseOrigin,
        },
        responseType: ResponseType.plain,
      ),
    );
    final embedHtml = embedResp.data ?? '';
    if (embedHtml.isEmpty) return const [];

    final m3u8Regex = stRules['m3u8_regex']?.toString() ??
        r'''file:\s*["'](https?://[^"']+\.m3u8[^"']*)["']''';
    final match = RegExp(m3u8Regex).firstMatch(embedHtml);
    if (match != null && match.groupCount >= 1) {
      final m3u8Url = match.group(1)!;
      final embedUri = Uri.parse(iframeUrl);
      final embedOrigin = '${embedUri.scheme}://${embedUri.host}';

      return [
        AnimeStreamSource(
          url: m3u8Url,
          quality: 'Auto',
          serverName: '$name (${embedUri.host})',
          headers: {
            'User-Agent': _userAgent,
            'Referer': '$embedOrigin/',
            'Origin': embedOrigin,
          },
          isM3u8: true,
        ),
      ];
    }

    // Fallback: CloudStream embed extractors (StreamWish, DoodStream, FileMoon, MixDrop, Mp4Upload, StreamTape)
    final extractor = AnimeEmbedExtractor(_dio, userAgent: _userAgent);
    final extracted = await extractor.tryExtractFromEmbed(
      iframeUrl,
      referer: baseUrl.isNotEmpty ? '$baseUrl/' : null,
    );
    if (extracted.isNotEmpty) return extracted;

    // Also try alternate server links on the episode page (`div.anime_muti_link ul li a[data-video]`)
    for (final li in doc.querySelectorAll('div.anime_muti_link ul li a[data-video]')) {
      var altUrl = li.attributes['data-video']?.trim() ?? '';
      if (altUrl.isEmpty) continue;
      if (altUrl.startsWith('//')) altUrl = 'https:$altUrl';
      if (altUrl == iframeUrl) continue;
      final altSources = await extractor.tryExtractFromEmbed(
        altUrl,
        serverName: li.text.trim().isNotEmpty ? li.text.trim() : null,
        referer: baseUrl.isNotEmpty ? '$baseUrl/' : null,
      );
      if (altSources.isNotEmpty) return altSources;
    }

    return const [];
  }
}

// -----------------------------------------------------------------------------
// Provider 3: SpyCLI / Consumet Anime API Fallback (ported from KdramaService)
// -----------------------------------------------------------------------------

class SpycliAnimeProvider implements AnimeStreamProvider {
  final Dio _dio;
  final Future<String?> Function() _resolveBaseUrl;

  SpycliAnimeProvider({
    required Dio dio,
    required Future<String?> Function() resolveBaseUrl,
  })  : _dio = dio,
        _resolveBaseUrl = resolveBaseUrl;

  @override
  String get id => 'spycli';

  @override
  String get name => 'SpyCLI Anime';

  @override
  Future<List<AnimeStreamSource>> resolveStreams({
    required String animeTitle,
    required int episodeNumber,
    bool dub = false,
    List<String> alternativeTitles = const [],
  }) async {
    final baseUrl = await _resolveBaseUrl();
    if (baseUrl == null || baseUrl.isEmpty) return const [];

    final queries = [animeTitle, ...alternativeTitles]
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();

    for (final provider in const ['gogoanime', 'zoro']) {
      for (final query in queries) {
        try {
          final searchResp = await _dio.get<dynamic>(
            '${baseUrl}anime/$provider/${Uri.encodeComponent(query)}',
          );
          final searchMap = AnimeService._decodeJsonMap(searchResp.data);
          final results = searchMap['results'];
          if (results is! List || results.isEmpty) continue;

          final first = results.first;
          if (first is! Map || first['id'] == null) continue;
          final animeId = first['id'].toString();

          final infoResp = await _dio.get<dynamic>(
            '${baseUrl}anime/$provider/info/$animeId',
          );
          final infoMap = AnimeService._decodeJsonMap(infoResp.data);
          final episodes = infoMap['episodes'];
          if (episodes is! List || episodes.isEmpty) continue;

          String? epId;
          for (final ep in episodes.whereType<Map>()) {
            final numVal = (ep['number'] as num?)?.toInt();
            if (numVal == episodeNumber && ep['id'] != null) {
              epId = ep['id'].toString();
              break;
            }
          }
          if (epId == null) continue;

          final watchResp = await _dio.get<dynamic>(
            '${baseUrl}anime/$provider/watch/$epId',
          );
          final watchMap = AnimeService._decodeJsonMap(watchResp.data);
          final rawSources = watchMap['sources'];
          if (rawSources is! List || rawSources.isEmpty) continue;

          final rawHeaders = watchMap['headers'];
          final headers = <String, String>{};
          if (rawHeaders is Map) {
            rawHeaders.forEach((k, v) {
              if (k != null && v != null) headers[k.toString()] = v.toString();
            });
          }

          final rawSubs = watchMap['subtitles'];
          final subs = rawSubs is List
              ? rawSubs
                  .whereType<Map>()
                  .map((s) => AnimeSubtitle.fromJson(Map<String, dynamic>.from(s)))
                  .where((s) => s.url.isNotEmpty)
                  .toList()
              : const <AnimeSubtitle>[];

          final parsed = rawSources.whereType<Map>().map((src) {
            final url = src['url']?.toString() ?? '';
            final quality = src['quality']?.toString() ?? 'Auto';
            final isM3u8 = src['isM3U8'] == true || url.contains('.m3u8');
            return AnimeStreamSource(
              url: url,
              quality: quality,
              serverName: 'SpyCLI ($provider)',
              headers: headers,
              isM3u8: isM3u8,
              subtitles: subs,
            );
          }).where((s) => s.url.isNotEmpty).toList();

          if (parsed.isNotEmpty) return parsed;
        } catch (_) {
          // Try next query/provider.
        }
      }
    }
    return const [];
  }
}

// -----------------------------------------------------------------------------
// CloudStream Embed Extractors (ported from KdramaService / Cloudstream)
// -----------------------------------------------------------------------------

class AnimeEmbedExtractor {
  final Dio _dio;
  final String _userAgent;

  AnimeEmbedExtractor(
    this._dio, {
    String? userAgent,
  }) : _userAgent = userAgent ?? AnimeService.defaultUserAgent;

  Future<List<AnimeStreamSource>> tryExtractFromEmbed(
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
      if (lower.contains('mixdrop') ||
          lower.contains('mxdrop') ||
          lower.contains('mdy48tn97')) {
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
        serverName: serverName ?? 'Embed',
        referer: referer,
      );
    } catch (_) {
      return const [];
    }
  }

  Future<List<AnimeStreamSource>> extractDoodStream(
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
          'User-Agent': _userAgent,
          if (referer != null) 'Referer': referer,
        },
      ),
    );
    final html = pageRes.data ?? '';
    final md5Match = RegExp(r"/pass_md5/[^']+").firstMatch(html);
    if (md5Match == null) return const [];

    final md5Path = md5Match.group(0)!;
    final token = md5Path.split('/').last;
    final trueBaseRes = await _dio.get<String>(
      '$host$md5Path',
      options: Options(
        responseType: ResponseType.plain,
        headers: {
          'User-Agent': _userAgent,
          'Referer': embedUrl,
        },
      ),
    );
    final baseStream = (trueBaseRes.data ?? '').trim();
    if (baseStream.isEmpty) return const [];

    final finalUrl = '$baseStream${_randomAlphanumeric(10)}?token=$token';
    final titleMatch =
        RegExp(r'<title>(.*?)</title>', dotAll: true).firstMatch(html)?.group(1);
    final qualityMatch =
        RegExp(r'\d{3,4}[pP]').firstMatch(titleMatch ?? '')?.group(0);

    return [
      AnimeStreamSource(
        url: finalUrl,
        quality: qualityMatch ?? 'HD',
        serverName: serverName,
        headers: {
          'Referer': '$host/',
          'Origin': host,
          'User-Agent': _userAgent,
        },
        isM3u8: finalUrl.contains('.m3u8'),
      ),
    ];
  }

  Future<List<AnimeStreamSource>> extractStreamWish(
    String url, {
    String serverName = 'StreamWish',
    String? referer,
  }) async {
    final uri = Uri.parse(url);
    final host = '${uri.scheme}://${uri.host}';
    final resolvedUrl =
        url.contains('/f/') ? '$host/${url.split('/f/').last}' : url;

    final pageRes = await _dio.get<String>(
      resolvedUrl,
      options: Options(
        responseType: ResponseType.plain,
        headers: {
          'User-Agent': _userAgent,
          'Referer': referer ?? '$host/',
        },
      ),
    );
    return _extractMediaFromHtml(
      pageRes.data ?? '',
      host: host,
      serverName: serverName,
    );
  }

  Future<List<AnimeStreamSource>> extractStreamTape(
    String url, {
    String serverName = 'StreamTape',
    String? referer,
  }) async {
    final pageRes = await _dio.get<String>(
      url,
      options: Options(
        responseType: ResponseType.plain,
        headers: {
          'User-Agent': _userAgent,
          if (referer != null) 'Referer': referer,
        },
      ),
    );
    final html = pageRes.data ?? '';
    final botMatch =
        RegExp(r"botlink'\)\.innerHTML\s*=\s*([^\n;]+)").firstMatch(html);
    if (botMatch == null) return const [];

    final parts = RegExp(r"""['"]([^'"]+)['"]""")
        .allMatches(botMatch.group(1)!)
        .map((m) => m.group(1)!)
        .join();
    if (parts.isEmpty) return const [];

    final cleanPath = parts.startsWith('//') ? 'https:$parts' : parts;
    final finalUrl =
        cleanPath.contains('stream=1') ? cleanPath : '$cleanPath&stream=1';
    final uri = Uri.parse(url);
    final host = '${uri.scheme}://${uri.host}';

    return [
      AnimeStreamSource(
        url: finalUrl,
        quality: 'HD',
        serverName: serverName,
        headers: {
          'Referer': url,
          'Origin': host,
          'User-Agent': _userAgent,
        },
        isM3u8: false,
      ),
    ];
  }

  Future<List<AnimeStreamSource>> extractFilemoon(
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
          'User-Agent': _userAgent,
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
            'User-Agent': _userAgent,
            'Referer': url,
          },
        ),
      );
      html = iframeRes.data ?? html;
    }
    return _extractMediaFromHtml(html, host: host, serverName: serverName);
  }

  Future<List<AnimeStreamSource>> extractMixDrop(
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
          'User-Agent': _userAgent,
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
      AnimeStreamSource(
        url: link,
        quality: 'HD',
        serverName: serverName,
        headers: {
          'Referer': embedUrl,
          'Origin': host,
          'User-Agent': _userAgent,
        },
        isM3u8: link.contains('.m3u8'),
      ),
    ];
  }

  Future<List<AnimeStreamSource>> extractMp4Upload(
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
          'User-Agent': _userAgent,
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
      AnimeStreamSource(
        url: link,
        quality: 'HD',
        serverName: serverName,
        headers: {
          'Referer': embedUrl,
          'Origin': 'https://www.mp4upload.com',
          'User-Agent': _userAgent,
        },
        isM3u8: false,
      ),
    ];
  }

  Future<List<AnimeStreamSource>> extractGenericM3u8(
    String url, {
    String serverName = 'Embed',
    String? referer,
  }) async {
    final uri = Uri.parse(url);
    final host = '${uri.scheme}://${uri.host}';
    final pageRes = await _dio.get<String>(
      url,
      options: Options(
        responseType: ResponseType.plain,
        headers: {
          'User-Agent': _userAgent,
          'Referer': referer ?? '$host/',
        },
      ),
    );
    return _extractMediaFromHtml(
      pageRes.data ?? '',
      host: host,
      serverName: serverName,
    );
  }

  List<AnimeStreamSource> _extractMediaFromHtml(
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
        .map((u) => AnimeSubtitle(url: u, language: 'English', label: 'English'))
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
      'User-Agent': _userAgent,
    };

    return mediaUrls.map((mediaUrl) {
      final isM3u8 = mediaUrl.toLowerCase().contains('.m3u8');
      return AnimeStreamSource(
        url: mediaUrl,
        quality: isM3u8 ? 'Auto' : 'HD',
        serverName: serverName,
        headers: headers,
        isM3u8: isM3u8,
        subtitles: subtitles,
      );
    }).toList();
  }

  static String _randomAlphanumeric(int length) {
    const chars =
        'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789';
    final rng = Random.secure();
    return List.generate(length, (_) => chars[rng.nextInt(chars.length)]).join();
  }

  /// Unpacks Dean Edwards `eval(function(p,a,c,k,e,d){...})` packed JS.
  static String? unpackPackedJs(String packedJs) {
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

  static int? _unbase(String str, int radix) {
    const alphabet62 =
        '0123456789abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ';
    if (radix <= 36) return int.tryParse(str, radix: radix);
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

String _normalizeTitle(String input) {
  return input
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9\s]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}
