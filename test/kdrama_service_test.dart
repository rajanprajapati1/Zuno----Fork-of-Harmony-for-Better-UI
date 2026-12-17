import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zuno/models/kdrama_models.dart';
import 'package:zuno/services/kdrama_service.dart';

typedef MockRouteHandler = Future<ResponseBody> Function(RequestOptions options);

class _MockHttpClientAdapter implements HttpClientAdapter {
  final MockRouteHandler handler;

  _MockHttpClientAdapter(this.handler);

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

ResponseBody _jsonResponse(dynamic data, {int statusCode = 200}) {
  return ResponseBody.fromString(
    jsonEncode(data),
    statusCode,
    headers: {
      Headers.contentTypeHeader: ['application/json; charset=utf-8'],
    },
  );
}

ResponseBody _htmlResponse(String html, {int statusCode = 200}) {
  return ResponseBody.fromString(
    html,
    statusCode,
    headers: {
      Headers.contentTypeHeader: ['text/html; charset=utf-8'],
    },
  );
}

void main() {
  group('Kdrama Models', () {
    test('KdramaItem.fromTmdbJson and getters work correctly', () {
      final item = KdramaItem.fromTmdbJson({
        'id': 99966,
        'name': 'All of Us Are Dead',
        'original_name': '지금 우리 학교는',
        'overview': 'A high school becomes ground zero for a zombie virus.',
        'poster_path': '/pTEFqAjLd5YTsMD6NSUxV6Dq7A6.jpg',
        'backdrop_path': '/8aCek7W6BifsJC7I5X6nY2f6Z2L.jpg',
        'first_air_date': '2022-01-28',
        'vote_average': 8.35,
        'vote_count': 3500,
        'original_language': 'ko',
        'origin_country': ['KR'],
        'genre_ids': [18, 10765],
      });

      expect(item.id, '99966');
      expect(item.tmdbId, 99966);
      expect(item.title, 'All of Us Are Dead');
      expect(item.year, '2022');
      expect(item.ratingText, '8.3');
      expect(
        item.posterUrl,
        'https://image.tmdb.org/t/p/w500/pTEFqAjLd5YTsMD6NSUxV6Dq7A6.jpg',
      );
      expect(
        item.backdropUrl,
        'https://image.tmdb.org/t/p/w1280/8aCek7W6BifsJC7I5X6nY2f6Z2L.jpg',
      );

      final roundTrip = KdramaItem.fromJson(item.toJson());
      expect(roundTrip.id, item.id);
      expect(roundTrip.title, item.title);
      expect(roundTrip.originalLanguage, 'ko');
    });

    test('KdramaStreamSource & KdramaHomeFeed JSON round-trip', () {
      const sub = KdramaSubtitle(
        url: 'https://cdn.example.com/en.vtt',
        lang: 'English',
      );
      const source = KdramaStreamSource(
        url: 'https://cdn.example.com/master.m3u8',
        quality: '1080p',
        serverName: 'AsianLoad',
        headers: {'Referer': 'https://asianc.sh/'},
        isM3u8: true,
        subtitles: [sub],
      );

      final decodedSource = KdramaStreamSource.fromJson(source.toJson());
      expect(decodedSource.url, source.url);
      expect(decodedSource.quality, '1080p');
      expect(decodedSource.serverName, 'AsianLoad');
      expect(decodedSource.headers['Referer'], 'https://asianc.sh/');
      expect(decodedSource.isM3u8, isTrue);
      expect(decodedSource.subtitles.length, 1);
      expect(decodedSource.subtitles.first.lang, 'English');

      final feed = KdramaHomeFeed(
        trending: [
          const KdramaItem(id: '1', title: 'Goblin'),
        ],
        popular: [
          const KdramaItem(id: '2', title: 'Crash Landing on You'),
        ],
      );
      final decodedFeed = KdramaHomeFeed.fromJson(feed.toJson());
      expect(decodedFeed.trending.first.title, 'Goblin');
      expect(decodedFeed.popular.first.title, 'Crash Landing on You');
      expect(decodedFeed.isEmpty, isFalse);
    });
  });

  group('KdramaService Homepage & Fallback', () {
    test('getHomeFeed parses TMDB Korean & Asian drama sections', () async {
      final dio = Dio();
      dio.httpClientAdapter = _MockHttpClientAdapter((options) async {
        final lang = options.queryParameters['with_original_language'];
        final sort = options.queryParameters['sort_by'];
        if (sort == 'vote_average.desc') {
          return _jsonResponse({
            'results': [
              {
                'id': 101,
                'name': 'My Mister',
                'original_language': 'ko',
                'vote_average': 9.1,
              },
            ],
          });
        }
        if (lang == 'ko|zh|ja|th') {
          return _jsonResponse({
            'results': [
              {
                'id': 102,
                'name': 'Hidden Love',
                'original_language': 'zh',
                'vote_average': 8.7,
              },
            ],
          });
        }
        return _jsonResponse({
          'results': [
            {
              'id': 103,
              'name': 'Queen of Tears',
              'original_language': 'ko',
              'vote_average': 8.6,
            },
            {
              'id': 104,
              'name': 'Filtered Adult',
              'adult': true,
              'original_language': 'ko',
            },
          ],
        });
      });

      final service = KdramaService(dio: dio);
      final feed = await service.getHomeFeed();

      expect(feed.trending.length, 1);
      expect(feed.trending.first.title, 'Queen of Tears');
      expect(feed.popular.first.title, 'Hidden Love');
      expect(feed.topRated.first.title, 'My Mister');
      expect(feed.currentlyAiring.first.title, 'Queen of Tears');
    });

    test('getHomeFeed falls back to Dramacool HTML when TMDB fails', () async {
      final dio = Dio();
      dio.httpClientAdapter = _MockHttpClientAdapter((options) async {
        if (options.uri.host.contains('themoviedb') ||
            options.uri.host.contains('tmdb.org')) {
          return _jsonResponse({'status_message': 'Down'}, statusCode: 503);
        }
        return _htmlResponse('''
          <html><body>
            <ul class="list-episode-item">
              <li>
                <a href="/drama-detail/lovely-runner">
                  <img data-original="https://img.example.com/lr.jpg" />
                  <h3 class="title">Lovely Runner</h3>
                </a>
              </li>
              <li>
                <a href="/drama-detail/the-glory">
                  <img src="https://img.example.com/glory.jpg" />
                  <h3 class="title">The Glory</h3>
                </a>
              </li>
            </ul>
          </body></html>
        ''');
      });

      final service = KdramaService(dio: dio);
      final feed = await service.getHomeFeed();

      expect(feed.isEmpty, isFalse);
      expect(feed.trending.length, 2);
      expect(feed.trending.first.title, 'Lovely Runner');
      expect(feed.trending.first.sourceProvider, 'dramacool');
      expect(
        feed.trending.first.posterUrl,
        'https://img.example.com/lr.jpg',
      );
    });
  });

  group('KdramaService Details, Episodes & Multi-Server Fallback', () {
    test('getDramaDetail parses TMDB details and season episodes', () async {
      final dio = Dio();
      dio.httpClientAdapter = _MockHttpClientAdapter((options) async {
        if (options.uri.path.endsWith('/tv/67915')) {
          return _jsonResponse({
            'id': 67915,
            'name': 'Goblin',
            'original_language': 'ko',
            'number_of_seasons': 1,
            'number_of_episodes': 16,
            'status': 'Ended',
            'genres': [
              {'id': 18, 'name': 'Drama'},
              {'id': 10765, 'name': 'Sci-Fi & Fantasy'},
            ],
            'external_ids': {'imdb_id': 'tt5994364'},
            'similar': {'results': []},
          });
        }
        if (options.uri.path.endsWith('/tv/67915/season/1')) {
          return _jsonResponse({
            'episodes': [
              {
                'id': 1,
                'episode_number': 1,
                'season_number': 1,
                'name': 'Episode 1',
                'still_path': '/ep1.jpg',
              },
              {
                'id': 2,
                'episode_number': 2,
                'season_number': 1,
                'name': 'Episode 2',
                'still_path': '/ep2.jpg',
              },
            ],
          });
        }
        return _jsonResponse({}, statusCode: 404);
      });

      final service = KdramaService(dio: dio);
      final detail = await service.getDramaDetail('67915');

      expect(detail.item.title, 'Goblin');
      expect(detail.imdbId, 'tt5994364');
      expect(detail.genres, ['Drama', 'Sci-Fi & Fantasy']);
      expect(detail.episodes.length, 2);
      expect(detail.episodes.first.episodeNumber, 1);
      expect(
        detail.episodes.first.stillUrl,
        'https://image.tmdb.org/t/p/w300/ep1.jpg',
      );
    });

    test('parseDramacoolDetailHtml & parseDramacoolEmbedServersHtml', () {
      final service = KdramaService();
      const detailHtml = '''
        <div class="details">
          <div class="img"><img src="https://img.example.com/poster.jpg" /></div>
          <div class="info">
            <h1>Moving</h1>
            <p>Supernatural action thriller.</p>
          </div>
        </div>
        <ul class="all-episode">
          <li><a href="/moving-episode-2"><h3 class="title">Moving Episode 2</h3></a></li>
          <li><a href="/moving-episode-1"><h3 class="title">Moving Episode 1</h3></a></li>
        </ul>
      ''';

      final detail = service.parseDramacoolDetailHtml(
        detailHtml,
        dramaId: '/drama-detail/moving',
        baseUrl: 'https://asianc.sh',
      );
      expect(detail.item.title, 'Moving');
      expect(detail.episodes.length, 2);
      expect(detail.episodes.first.episodeNumber, 1);
      expect(detail.episodes.first.url, 'https://asianc.sh/moving-episode-1');

      const epHtml = '''
        <div class="anime_muti_link">
          <ul>
            <li data-video="//asianload.cc/embed/abc">AsianLoad</li>
            <li data-video="https://dood.la/d/xyz123">DoodStream</li>
          </ul>
        </div>
      ''';
      final servers = service.parseDramacoolEmbedServersHtml(
        epHtml,
        baseUrl: 'https://asianc.sh',
      );
      expect(servers.length, 2);
      expect(servers[0].serverName, 'AsianLoad');
      expect(servers[0].url, 'https://asianload.cc/embed/abc');
      expect(servers[1].url, 'https://dood.la/d/xyz123');
    });

    test(
      'resolvePlayableStream falls back automatically when primary server fails',
      () async {
        final dio = Dio();
        dio.httpClientAdapter = _MockHttpClientAdapter((options) async {
          final url = options.uri.toString();

          // Primary server (asianload) returns 500
          if (url.contains('dramacool/streaming') &&
              options.queryParameters['server'] == 'asianload') {
            return _jsonResponse({'error': 'Server error'}, statusCode: 500);
          }

          // Second server (streamwish) returns two sources: first is 403, second is 200
          if (url.contains('dramacool/streaming') &&
              options.queryParameters['server'] == 'streamwish') {
            return _jsonResponse({
              'headers': {'Referer': 'https://streamwish.to/'},
              'subtitles': [
                {'url': 'https://subs.example.com/en.vtt', 'lang': 'English'},
              ],
              'sources': [
                {
                  'url': 'https://dead-cdn.example.com/master.m3u8',
                  'quality': '1080p',
                  'isM3U8': true,
                },
                {
                  'url': 'https://live-cdn.example.com/master.m3u8',
                  'quality': '720p',
                  'isM3U8': true,
                },
              ],
            });
          }

          // Reachability probes
          if (url == 'https://dead-cdn.example.com/master.m3u8') {
            return _htmlResponse('Forbidden', statusCode: 403);
          }
          if (url == 'https://live-cdn.example.com/master.m3u8') {
            // Verify Referer header was forwarded
            expect(options.headers['Referer'], 'https://streamwish.to/');
            return _htmlResponse('#EXTM3U', statusCode: 200);
          }

          return _jsonResponse({}, statusCode: 404);
        });

        final service = KdramaService(
          dio: dio,
          dramacoolApiBaseUrl: 'https://api.example.com/',
        );

        final playable = await service.resolvePlayableStream(
          episodeId: 'ep-1',
          dramaId: 'drama-1',
          servers: const ['asianload', 'streamwish'],
        );

        expect(playable, isNotNull);
        expect(playable!.url, 'https://live-cdn.example.com/master.m3u8');
        expect(playable.quality, '720p');
        expect(playable.serverName, 'streamwish');
        expect(playable.headers['Referer'], 'https://streamwish.to/');
        expect(playable.subtitles.length, 1);
        expect(playable.subtitles.first.lang, 'English');
      },
    );

    test('DoodStream & StreamTape extractors parse embed HTML', () async {
      final dio = Dio();
      dio.httpClientAdapter = _MockHttpClientAdapter((options) async {
        final url = options.uri.toString();
        if (url == 'https://dood.la/e/abc123') {
          return _htmlResponse(
            r"<title>Drama 1080p</title><script>$.get('/pass_md5/123-456/tok99')</script>",
          );
        }
        if (url == 'https://dood.la/pass_md5/123-456/tok99') {
          expect(options.headers['Referer'], 'https://dood.la/e/abc123');
          return _htmlResponse('https://video-cdn.dood.la/play/');
        }
        if (url == 'https://streamtape.com/e/tape1') {
          return _htmlResponse(
            "<script>document.getElementById('botlink').innerHTML = '//streamtape.com/get_video?' + 'id=tape1&expires=999';</script>",
          );
        }
        return _htmlResponse('', statusCode: 404);
      });

      final service = KdramaService(dio: dio);

      final dood = await service.tryExtractFromEmbed('https://dood.la/d/abc123');
      expect(dood.length, 1);
      expect(dood.first.quality, '1080p');
      expect(dood.first.url, startsWith('https://video-cdn.dood.la/play/'));
      expect(dood.first.url, endsWith('?token=tok99'));
      expect(dood.first.headers['Referer'], 'https://dood.la/');

      final tape = await service.tryExtractFromEmbed('https://streamtape.com/e/tape1');
      expect(tape.length, 1);
      expect(
        tape.first.url,
        'https://streamtape.com/get_video?id=tape1&expires=999&stream=1',
      );
      expect(tape.first.headers['Referer'], 'https://streamtape.com/e/tape1');
    });

    test('unpackPackedJs, FileMoon, MixDrop & embed fallback resolution', () async {
      final dio = Dio();
      dio.httpClientAdapter = _MockHttpClientAdapter((options) async {
        final url = options.uri.toString();
        if (url.contains('spycli-api')) {
          final encoded = base64Encode(utf8.encode('https://spycli.example.com/'));
          return _jsonResponse({'content': encoded});
        }
        if (url == 'https://filemoon.to/e/fm1') {
          return _htmlResponse(
            r"<script>eval(function(p,a,c,k,e,d){return p}('0://1.2/3.4',5,5,'https|cdn|filemoon|master|m3u8'.split('|'),0,{}))</script>",
          );
        }
        if (url == 'https://mixdrop.co/e/md1') {
          return _htmlResponse(
            r'<script>var wurl="//cdn.mixdrop.co/v/video.mp4";</script>',
          );
        }
        if (url == 'https://www.dailymotion.com/player/metadata/video/x8abc12') {
          return _jsonResponse({
            'qualities': {
              'auto': [
                {'type': 'application/x-mpegURL', 'url': 'https://dm.example.com/master.m3u8'},
              ],
            },
            'subtitles': {
              'enable': true,
              'data': {
                'en': {
                  'label': 'English',
                  'urls': ['https://dm.example.com/en.vtt'],
                },
              },
            },
          });
        }
        if (url.contains('vidlink.pro')) {
          return _htmlResponse('OK', statusCode: 200);
        }
        return _jsonResponse({}, statusCode: 500);
      });

      final service = KdramaService(dio: dio);

      final apiBase = await service.resolveApiBaseUrl();
      expect(apiBase, 'https://spycli.example.com/');

      final fm = await service.tryExtractFromEmbed('https://filemoon.to/e/fm1');
      expect(fm.length, 1);
      expect(fm.first.url, 'https://cdn.filemoon/master.m3u8');
      expect(fm.first.isM3u8, isTrue);

      final md = await service.tryExtractFromEmbed('https://mixdrop.co/f/md1');
      expect(md.length, 1);
      expect(md.first.url, 'https://cdn.mixdrop.co/v/video.mp4');

      final dm = await service.tryExtractFromEmbed(
        'https://www.dailymotion.com/embed/video/x8abc12',
      );
      expect(dm.length, 1);
      expect(dm.first.url, 'https://dm.example.com/master.m3u8');
      expect(dm.first.isM3u8, isTrue);
      expect(dm.first.subtitles.first.lang, 'English');

      final fallback = await service.resolvePlayableStream(
        episodeId: 'ep-1',
        tmdbId: 67915,
        season: 1,
        episode: 1,
        includeEmbedFallbacks: true,
      );
      expect(fallback, isNotNull);
      expect(fallback!.serverName, 'VidLink Pro');
      expect(fallback.url, contains('vidlink.pro/tv/67915/1/1'));
    });

    test(
      'isSourceReachable fails fast on timeout without fallback GET and rejects Cloudflare challenges',
      () async {
        var requestCount = 0;
        final dio = Dio();
        dio.httpClientAdapter = _MockHttpClientAdapter((options) async {
          requestCount++;
          final url = options.uri.toString();
          if (url.contains('hanging.example.com')) {
            throw DioException.connectionTimeout(
              timeout: const Duration(seconds: 5),
              requestOptions: options,
            );
          }
          if (url.contains('cf.example.com')) {
            return _htmlResponse(
              '<html><title>Just a moment...</title><div>Checking your browser</div></html>',
              statusCode: 200,
            );
          }
          return _htmlResponse('OK', statusCode: 200);
        });

        final service = KdramaService(dio: dio);

        final hangingOk = await service.isSourceReachable(
          const KdramaStreamSource(
            url: 'https://hanging.example.com/stream.m3u8',
            serverName: 'Dead',
          ),
        );
        expect(hangingOk, isFalse);
        expect(requestCount, 1);

        final cfOk = await service.isSourceReachable(
          const KdramaStreamSource(
            url: 'https://cf.example.com/embed',
            serverName: 'CF',
          ),
        );
        expect(cfOk, isFalse);
      },
    );
  });

  group('KdramaService Downloads', () {
    test('defaultDownloadPath sanitizes title and pads episode number', () async {
      final tempDir = await Directory.systemTemp.createTemp('zuno-kdrama-path-');
      addTearDown(() async => tempDir.delete(recursive: true));

      final service = KdramaService(
        documentsDirProvider: () async => tempDir,
      );

      final path = await service.defaultDownloadPath('Crash: Landing / On You?', 3);
      expect(path, contains('Crash_ Landing _ On You_'));
      expect(path, endsWith('Episode_03.mp4'));
    });

    test('downloadEpisode writes file with stream headers and progress', () async {
      final tempDir = await Directory.systemTemp.createTemp('zuno-kdrama-dl-');
      addTearDown(() async => tempDir.delete(recursive: true));

      final dio = Dio();
      dio.httpClientAdapter = _MockHttpClientAdapter((options) async {
        expect(options.headers['Referer'], 'https://asianc.sh/');
        expect(options.headers['Origin'], 'https://asianc.sh');
        return ResponseBody.fromBytes(
          utf8.encode('mock-video-bytes'),
          200,
          headers: {
            Headers.contentLengthHeader: ['16'],
          },
        );
      });

      final service = KdramaService(dio: dio);
      final savePath = '${tempDir.path}/ep1/episode_01.mp4';
      var lastReceived = 0;

      final file = await service.downloadEpisode(
        const KdramaStreamSource(
          url: 'https://cdn.example.com/ep1.mp4',
          serverName: 'AsianLoad',
          headers: {
            'Referer': 'https://asianc.sh/',
            'Origin': 'https://asianc.sh',
          },
        ),
        savePath,
        onProgress: (received, total) {
          lastReceived = received;
        },
      );

      expect(await file.exists(), isTrue);
      expect(await file.readAsString(), 'mock-video-bytes');
      expect(lastReceived, 16);
    });
  });
}
