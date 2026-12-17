import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zuno/models/anime_models.dart';
import 'package:zuno/services/anime_service.dart';

class _MockHttpAdapter implements HttpClientAdapter {
  final Future<ResponseBody> Function(RequestOptions options) handler;

  _MockHttpAdapter(this.handler);

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    return handler(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _jsonResponse(Object data, {int statusCode = 200}) {
  return ResponseBody.fromString(
    jsonEncode(data),
    statusCode,
    headers: {
      Headers.contentTypeHeader: ['application/json'],
    },
  );
}

ResponseBody _textResponse(String text, {int statusCode = 200}) {
  return ResponseBody.fromString(
    text,
    statusCode,
    headers: {
      Headers.contentTypeHeader: ['text/plain'],
    },
  );
}

ResponseBody _bytesResponse(List<int> bytes, {int statusCode = 200}) {
  return ResponseBody.fromBytes(bytes, statusCode);
}

class _FailingProvider implements AnimeStreamProvider {
  @override
  String get id => 'failing';

  @override
  String get name => 'Failing Provider';

  @override
  Future<List<AnimeStreamSource>> resolveStreams({
    required String animeTitle,
    required int episodeNumber,
    bool dub = false,
    List<String> alternativeTitles = const [],
  }) async {
    throw Exception('503 Service Unavailable');
  }
}

class _EmptyProvider implements AnimeStreamProvider {
  @override
  String get id => 'empty';

  @override
  String get name => 'Empty Provider';

  @override
  Future<List<AnimeStreamSource>> resolveStreams({
    required String animeTitle,
    required int episodeNumber,
    bool dub = false,
    List<String> alternativeTitles = const [],
  }) async {
    return const [];
  }
}

class _WorkingProvider implements AnimeStreamProvider {
  @override
  String get id => 'working';

  @override
  String get name => 'Working Mirror';

  @override
  Future<List<AnimeStreamSource>> resolveStreams({
    required String animeTitle,
    required int episodeNumber,
    bool dub = false,
    List<String> alternativeTitles = const [],
  }) async {
    return [
      AnimeStreamSource(
        url: 'https://cdn.example.com/$animeTitle/$episodeNumber/master.m3u8',
        quality: '1080p',
        serverName: name,
        headers: const {
          'Referer': 'https://embed.example.com/',
          'Origin': 'https://embed.example.com',
        },
        isM3u8: true,
        subtitles: const [
          AnimeSubtitle(
            url: 'https://cdn.example.com/en.vtt',
            language: 'English',
            label: 'English',
          ),
        ],
      ),
    ];
  }
}

void main() {
  group('Anime models parsing & serialization', () {
    test('AnimeItem.fromAniListJson parses titles, images, and strips HTML', () {
      final item = AnimeItem.fromAniListJson({
        'id': 21,
        'idMal': 21,
        'title': {
          'english': 'One Piece',
          'romaji': 'ONE PIECE',
          'native': 'ワンピース',
        },
        'description': '<p>Pirate adventure<br/>with <b>Luffy</b>.</p>',
        'coverImage': {
          'extraLarge': 'https://img.anilist.co/xl.jpg',
          'large': 'https://img.anilist.co/l.jpg',
        },
        'bannerImage': 'https://img.anilist.co/banner.jpg',
        'episodes': 1100,
        'averageScore': 88,
        'status': 'RELEASING',
        'format': 'TV',
        'seasonYear': 1999,
        'season': 'FALL',
        'genres': ['Action', 'Adventure'],
      });

      expect(item.id, 21);
      expect(item.malId, 21);
      expect(item.title, 'One Piece');
      expect(item.coverImage, 'https://img.anilist.co/xl.jpg');
      expect(item.description, 'Pirate adventure\nwith Luffy.');
      expect(item.averageScore, 88.0);
      expect(item.genres, ['Action', 'Adventure']);
      expect(item.source, 'anilist');

      final roundTrip = AnimeItem.fromJson(item.toJson());
      expect(roundTrip.id, 21);
      expect(roundTrip.title, 'One Piece');
      expect(roundTrip.genres, ['Action', 'Adventure']);
    });

    test('AnimeDetail.fromJikanJson parses studio, trailer, and duration', () {
      final detail = AnimeDetail.fromJikanJson({
        'mal_id': 5114,
        'title': 'Fullmetal Alchemist: Brotherhood',
        'title_english': 'Fullmetal Alchemist: Brotherhood',
        'images': {
          'jpg': {'large_image_url': 'https://cdn.myanimelist.net/fma.jpg'},
        },
        'score': 9.1,
        'episodes': 64,
        'duration': '24 min per ep',
        'studios': [
          {'name': 'Bones'},
        ],
        'trailer': {'url': 'https://www.youtube.com/watch?v=abc'},
        'genres': [
          {'name': 'Action'},
          {'name': 'Drama'},
        ],
      });

      expect(detail.id, 5114);
      expect(detail.averageScore, closeTo(91.0, 0.01));
      expect(detail.durationMinutes, 24);
      expect(detail.studios, ['Bones']);
      expect(detail.trailerUrl, 'https://www.youtube.com/watch?v=abc');
    });

    test('AnimeDownloadTask computes progress and round-trips JSON', () {
      const task = AnimeDownloadTask(
        id: 'dl_1',
        animeTitle: 'Frieren',
        episodeNumber: 1,
        savePath: '/tmp/frieren_01.mp4',
        source: AnimeStreamSource(
          url: 'https://cdn.example.com/1.m3u8',
          quality: '1080p',
          serverName: 'ZokoAnime',
          headers: {'Referer': 'https://embed.example.com/'},
        ),
        status: AnimeDownloadStatus.downloading,
        receivedBytes: 500,
        totalBytes: 1000,
      );

      expect(task.progress, 0.5);
      final decoded = AnimeDownloadTask.fromJson(task.toJson());
      expect(decoded.status, AnimeDownloadStatus.downloading);
      expect(decoded.source.headers['Referer'], 'https://embed.example.com/');
    });
  });

  group('AniList & Jikan payload parsing and fallback', () {
    test('parseAniListHomeResponse parses all 4 homepage sections', () {
      final feed = AnimeService.parseAniListHomeResponse({
        'trending': {
          'media': [
            {
              'id': 1,
              'title': {'english': 'Trending Show'},
              'coverImage': {'large': 'https://img/1.jpg'},
            },
          ],
        },
        'popular': {
          'media': [
            {
              'id': 2,
              'title': {'english': 'Popular Show'},
              'coverImage': {'large': 'https://img/2.jpg'},
            },
          ],
        },
        'topAiring': {
          'media': [
            {
              'id': 3,
              'title': {'english': 'Airing Show'},
              'coverImage': {'large': 'https://img/3.jpg'},
            },
          ],
        },
        'recentlyUpdated': {
          'media': [
            {
              'id': 4,
              'title': {'english': 'Recent Show'},
              'coverImage': {'large': 'https://img/4.jpg'},
            },
          ],
        },
      });

      expect(feed.source, 'anilist');
      expect(feed.trending.single.title, 'Trending Show');
      expect(feed.popular.single.title, 'Popular Show');
      expect(feed.topAiring.single.title, 'Airing Show');
      expect(feed.recentlyUpdated.single.title, 'Recent Show');
    });

    test('fetchHomeFeed falls back to Jikan when AniList fails', () async {
      final dio = Dio();
      dio.httpClientAdapter = _MockHttpAdapter((options) async {
        if (options.uri.host == 'graphql.anilist.co') {
          return _jsonResponse({'errors': [{'message': 'Rate limit'}]}, statusCode: 429);
        }
        if (options.uri.host == 'api.jikan.moe') {
          return _jsonResponse({
            'data': [
              {
                'mal_id': 99,
                'title': 'Jikan Fallback Anime',
                'images': {
                  'jpg': {'large_image_url': 'https://jikan/99.jpg'},
                },
                'score': 8.5,
              },
            ],
          });
        }
        return _textResponse('Not Found', statusCode: 404);
      });

      final service = AnimeService(customDio: dio);
      final feed = await service.fetchHomeFeed(perPage: 5);

      expect(feed.source, 'jikan');
      expect(feed.trending.first.title, 'Jikan Fallback Anime');
      expect(feed.popular.first.id, 99);
      expect(feed.topAiring.isNotEmpty, isTrue);
      expect(feed.recentlyUpdated.isNotEmpty, isTrue);
    });

    test('searchAnime falls back to Jikan when AniList returns error', () async {
      final dio = Dio();
      dio.httpClientAdapter = _MockHttpAdapter((options) async {
        if (options.uri.host == 'graphql.anilist.co') {
          return _textResponse('Server Error', statusCode: 500);
        }
        return _jsonResponse({
          'data': [
            {
              'mal_id': 52991,
              'title': 'Sousou no Frieren',
              'title_english': 'Frieren: Beyond Journey\'s End',
              'images': {
                'jpg': {'large_image_url': 'https://jikan/frieren.jpg'},
              },
            },
          ],
        });
      });

      final service = AnimeService(customDio: dio);
      final results = await service.searchAnime('Frieren');
      expect(results.length, 1);
      expect(results.first.source, 'jikan');
      expect(results.first.title, 'Frieren: Beyond Journey\'s End');
    });
  });

  group('Multi-source streaming & automatic fallback', () {
    test('deobfuscateXorBlob decodes base64 XOR payload', () {
      const key = 'otaku-embed-v1';
      final payload = jsonEncode({
        'src': 'https://cdn.example.com/master.m3u8',
        'subtitles': [
          {'file': 'https://cdn.example.com/en.vtt', 'label': 'English'},
        ],
      });
      final raw = utf8.encode(payload);
      final keyBytes = utf8.encode(key);
      final encoded = base64Encode(
        List<int>.generate(raw.length, (i) => raw[i] ^ keyBytes[i % keyBytes.length]),
      );

      final decoded = AnimeService.deobfuscateXorBlob(encoded, xorKey: key);
      expect(decoded, payload);
    });

    test('parseM3u8MasterPlaylist extracts variants sorted by resolution', () {
      const master = '''
#EXTM3U
#EXT-X-STREAM-INF:BANDWIDTH=800000,RESOLUTION=1280x720
720p/index.m3u8
#EXT-X-STREAM-INF:BANDWIDTH=2000000,RESOLUTION=1920x1080
1080p/index.m3u8
''';
      final sources = AnimeService.parseM3u8MasterPlaylist(
        master,
        'https://cdn.example.com/video/master.m3u8',
        serverName: 'ZokoAnime',
        headers: const {'Referer': 'https://embed.example.com/'},
      );

      expect(sources.length, 3);
      expect(sources[0].quality, '1080p');
      expect(sources[0].url, 'https://cdn.example.com/video/1080p/index.m3u8');
      expect(sources[1].quality, '720p');
      expect(sources[2].quality, 'Auto');
    });

    test('resolveStreamSources falls back when earlier providers fail or return empty', () async {
      final service = AnimeService(
        providers: [
          _FailingProvider(),
          _EmptyProvider(),
          _WorkingProvider(),
        ],
      );

      final sources = await service.resolveStreamSources(
        animeTitle: 'Frieren',
        episodeNumber: 1,
      );

      expect(sources.length, 1);
      expect(sources.first.serverName, 'Working Mirror');
      expect(sources.first.headers['Referer'], 'https://embed.example.com/');
      expect(sources.first.subtitles.first.language, 'English');
    });

    test('resolveStreamSources throws AnimeStreamException when all providers fail', () async {
      final service = AnimeService(
        providers: [_FailingProvider(), _EmptyProvider()],
      );

      expect(
        () => service.resolveStreamSources(animeTitle: 'Frieren', episodeNumber: 1),
        throwsA(isA<AnimeStreamException>()),
      );
    });

    test('HiAnimeStreamProvider resolves XOR embed, subtitles, and headers end-to-end', () async {
      const xorKey = 'otaku-embed-v1';
      final embedPayload = jsonEncode({
        'src': 'https://cdn.streamhost.test/ep1/master.m3u8',
        'subtitles': [
          {'file': 'https://cdn.streamhost.test/ep1/en.vtt', 'label': 'English'},
        ],
        'skip': {'intro_start': 10, 'intro_end': 95},
      });
      final raw = utf8.encode(embedPayload);
      final keyBytes = utf8.encode(xorKey);
      final xorBlob = base64Encode(
        List<int>.generate(raw.length, (i) => raw[i] ^ keyBytes[i % keyBytes.length]),
      );
      final embedHash = base64Encode(utf8.encode('https://embed.test/e/123'));

      final dio = Dio();
      dio.httpClientAdapter = _MockHttpAdapter((options) async {
        final url = options.uri.toString();
        if (url.contains('/search?keyword=')) {
          return _textResponse('''
            <div class="film-detail">
              <h3 class="film-name"><a href="/watch/frieren-18542" title="Frieren">Frieren</a></h3>
            </div>
          ''');
        }
        if (url.contains('/api/theme/episode/list/18542')) {
          return _jsonResponse({
            'html': '<a class="ep-item" data-number="1" data-id="ep-999">1</a>',
          });
        }
        if (url.contains('/api/theme/episode/servers?episodeId=ep-999')) {
          return _jsonResponse({
            'html': '<div class="server-item" data-type="sub" data-server-name="ZokoAnime" data-hash="$embedHash"></div>',
          });
        }
        if (url == 'https://embed.test/e/123') {
          expect(options.headers['Referer'], 'https://embed.test/');
          expect(options.headers['Origin'], 'https://embed.test');
          return _textResponse('<script>window.__P = "$xorBlob";</script>');
        }
        if (url == 'https://cdn.streamhost.test/ep1/master.m3u8') {
          return _textResponse('''
#EXTM3U
#EXT-X-STREAM-INF:BANDWIDTH=1500000,RESOLUTION=1920x1080
1080/index.m3u8
''');
        }
        return _textResponse('Not found', statusCode: 404);
      });

      final provider = HiAnimeStreamProvider(
        dio: dio,
        rules: Map<String, dynamic>.from(
          (AnimeService.defaultScrapingRules['providers'] as Map)['primary'] as Map,
        ),
      );

      final sources = await provider.resolveStreams(
        animeTitle: 'Frieren',
        episodeNumber: 1,
      );

      expect(sources.length, 2);
      expect(sources.first.quality, '1080p');
      expect(sources.first.url, 'https://cdn.streamhost.test/ep1/1080/index.m3u8');
      expect(sources.first.headers['Referer'], 'https://embed.test/');
      expect(sources.first.subtitles.single.url, 'https://cdn.streamhost.test/ep1/en.vtt');
      expect(sources.first.introStart, 10);
      expect(sources.first.introEnd, 95);
    });
  });

  group('Episode download support', () {
    test('defaultDownloadPath sanitizes title and formats episode filename', () async {
      final tempDir = await Directory.systemTemp.createTemp('zuno_anime_test_');
      addTearDown(() => tempDir.deleteSync(recursive: true));

      final service = AnimeService(directoryResolver: () async => tempDir);
      final path = await service.defaultDownloadPath('Re:Zero / Season 2?', 3);

      expect(path, endsWith('Zuno/Anime/Re_Zero _ Season 2_/Re_Zero _ Season 2__EP03_SUB.mp4'));
    });

    test('downloadEpisode downloads HLS segments and reports progress', () async {
      final tempDir = await Directory.systemTemp.createTemp('zuno_hls_dl_');
      addTearDown(() => tempDir.deleteSync(recursive: true));

      final dio = Dio();
      dio.httpClientAdapter = _MockHttpAdapter((options) async {
        final url = options.uri.toString();
        if (url == 'https://cdn.test/ep1/master.m3u8') {
          return _textResponse('''
#EXTM3U
#EXTINF:5.0,
seg1.ts
#EXTINF:5.0,
seg2.ts
''');
        }
        if (url == 'https://cdn.test/ep1/seg1.ts') {
          return _bytesResponse([1, 2, 3, 4]);
        }
        if (url == 'https://cdn.test/ep1/seg2.ts') {
          return _bytesResponse([5, 6, 7, 8]);
        }
        return _textResponse('Not found', statusCode: 404);
      });

      final service = AnimeService(customDio: dio);
      final savePath = '${tempDir.path}/ep1.mp4';
      final progressUpdates = <(int, int)>[];

      final file = await service.downloadEpisode(
        const AnimeStreamSource(
          url: 'https://cdn.test/ep1/master.m3u8',
          quality: '1080p',
          serverName: 'Test',
          isM3u8: true,
        ),
        savePath,
        onProgress: (received, total) => progressUpdates.add((received, total)),
      );

      expect(file.existsSync(), isTrue);
      expect(file.readAsBytesSync(), [1, 2, 3, 4, 5, 6, 7, 8]);
      expect(progressUpdates.last, (8, 8));
    });

    test('downloadEpisode rejects encrypted/DRM HLS streams cleanly', () async {
      final tempDir = await Directory.systemTemp.createTemp('zuno_drm_dl_');
      addTearDown(() => tempDir.deleteSync(recursive: true));

      final dio = Dio();
      dio.httpClientAdapter = _MockHttpAdapter((options) async {
        return _textResponse('''
#EXTM3U
#EXT-X-KEY:METHOD=AES-128,URI="https://cdn.test/key.bin"
#EXTINF:5.0,
seg1.ts
''');
      });

      final service = AnimeService(customDio: dio);
      expect(
        () => service.downloadEpisode(
          const AnimeStreamSource(
            url: 'https://cdn.test/drm/master.m3u8',
            quality: '1080p',
            serverName: 'DRM',
            isM3u8: true,
          ),
          '${tempDir.path}/drm.mp4',
        ),
        throwsA(isA<AnimeDownloadException>()),
      );
    });
  });

  group('Playable stream verification & CloudStream embed extractors', () {
    test('resolvePlayableStream skips 403/unreachable source and picks reachable fallback', () async {
      final dio = Dio();
      dio.httpClientAdapter = _MockHttpAdapter((options) async {
        final url = options.uri.toString();
        if (url.contains('dead.cdn')) {
          return _textResponse('Forbidden', statusCode: 403);
        }
        if (url.contains('live.cdn')) {
          return _textResponse('OK', statusCode: 200);
        }
        return _textResponse('Not Found', statusCode: 404);
      });

      final provider = _MultiCandidateProvider([
        const AnimeStreamSource(
          url: 'https://dead.cdn/ep1.m3u8',
          quality: '1080p',
          serverName: 'Dead Server',
        ),
        const AnimeStreamSource(
          url: 'https://live.cdn/ep1.m3u8',
          quality: '720p',
          serverName: 'Live Fallback',
          headers: {'Referer': 'https://embed.live/'},
        ),
      ]);

      final service = AnimeService(customDio: dio, providers: [provider]);
      final playable = await service.resolvePlayableStream(
        animeTitle: 'Frieren',
        episodeNumber: 1,
        verifyReachability: true,
      );

      expect(playable, isNotNull);
      expect(playable!.url, 'https://live.cdn/ep1.m3u8');
      expect(playable.serverName, 'Live Fallback');
    });

    test('resolvePlayableStream falls back to TMDB embeds when direct providers fail', () async {
      final dio = Dio();
      dio.httpClientAdapter = _MockHttpAdapter((options) async {
        if (options.uri.host == 'vidlink.pro') {
          return _textResponse('OK', statusCode: 200);
        }
        return _textResponse('Not Found', statusCode: 404);
      });

      final service = AnimeService(
        customDio: dio,
        providers: [_FailingProvider()],
      );

      final playable = await service.resolvePlayableStream(
        animeTitle: 'Frieren',
        episodeNumber: 1,
        tmdbId: 209867,
        season: 1,
        verifyReachability: true,
        includeEmbedFallbacks: true,
      );

      expect(playable, isNotNull);
      expect(playable!.serverName, 'VidLink Pro');
      expect(playable.url, contains('209867/1/1'));
    });

    test('AnimeEmbedExtractor unpacks packed JS and extracts StreamWish m3u8 + subtitles', () async {
      const packed =
          "eval(function(p,a,c,k,e,d){return p}('0:\"1://2.3/4.5\",6:\"1://2.3/7.8\"',9,9,'file|https|cdn|wish|video|m3u8|track|sub|vtt'.split('|'),0,{}))";

      final dio = Dio();
      dio.httpClientAdapter = _MockHttpAdapter((options) async {
        return _textResponse('<script>$packed</script>');
      });

      final extractor = AnimeEmbedExtractor(dio);
      final sources = await extractor.tryExtractFromEmbed(
        'https://streamwish.to/e/abc123',
        referer: 'https://anitaku.pe/',
      );

      expect(sources.length, 1);
      expect(sources.first.url, 'https://cdn.wish/video.m3u8');
      expect(sources.first.isM3u8, isTrue);
      expect(sources.first.subtitles.single.url, 'https://cdn.wish/sub.vtt');
      expect(sources.first.headers['Referer'], 'https://streamwish.to/');
    });
  });
}

class _MultiCandidateProvider implements AnimeStreamProvider {
  final List<AnimeStreamSource> _sources;
  _MultiCandidateProvider(this._sources);

  @override
  String get id => 'multi';

  @override
  String get name => 'Multi Candidate';

  @override
  Future<List<AnimeStreamSource>> resolveStreams({
    required String animeTitle,
    required int episodeNumber,
    bool dub = false,
    List<String> alternativeTitles = const [],
  }) async {
    return _sources;
  }
}
