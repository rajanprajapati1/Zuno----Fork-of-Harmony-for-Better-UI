import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:get/get.dart';
import 'package:hive/hive.dart';
import 'package:html/parser.dart' as html_parser;
import 'package:xml/xml.dart';
import 'package:zuno/models/podcast.dart';

class PodcastService extends GetxService {
  static const _boxName = 'PodcastSubscriptions';

  final Dio _dio = Dio(BaseOptions(
    connectTimeout: const Duration(seconds: 12),
    receiveTimeout: const Duration(seconds: 20),
    headers: {'User-Agent': 'ZunoPodcasts/2.0'},
  ));

  final subscriptions = <PodcastShow>[].obs;

  Future<Box> _openBox() async {
    if (Hive.isBoxOpen(_boxName)) return Hive.box(_boxName);
    return Hive.openBox(_boxName);
  }

  @override
  void onInit() {
    super.onInit();
    loadSubscriptions();
  }

  Future<void> loadSubscriptions() async {
    final box = await _openBox();
    final list = <PodcastShow>[];
    for (final v in box.values) {
      if (v is Map) list.add(PodcastShow.fromJson(v));
    }
    subscriptions.assignAll(list.reversed.toList());
  }

  bool isSubscribed(String id) => subscriptions.any((s) => s.id == id);

  Future<void> toggleSubscribe(PodcastShow show) async {
    final box = await _openBox();
    if (box.containsKey(show.id)) {
      await box.delete(show.id);
    } else {
      await box.put(show.id, show.toJson());
    }
    await loadSubscriptions();
  }

  // ── Apple Podcasts / iTunes Search & Top Charts ─────────────────────────

  Future<List<PodcastShow>> getTopPodcasts({int limit = 20, String? genre}) async {
    if (genre != null && genre.isNotEmpty) {
      return searchPodcasts(genre, limit: limit);
    }
    final res = await _dio.get(
      'https://itunes.apple.com/us/rss/toppodcasts/limit=$limit/json',
    );
    final rawData = res.data is String ? jsonDecode(res.data) : res.data;
    final entries = (rawData is Map && rawData['feed'] is Map)
        ? rawData['feed']['entry']
        : null;
    if (entries is! List) return [];
    final out = <PodcastShow>[];
    for (final e in entries) {
      if (e is! Map) continue;
      final id = e['id']?['attributes']?['im:id']?.toString() ?? '';
      if (id.isEmpty) continue;
      final imgs = e['im:image'];
      final art = (imgs is List && imgs.isNotEmpty)
          ? imgs.last['label']?.toString()
          : null;
      out.add(PodcastShow(
        id: 'itunes_$id',
        title: e['im:name']?['label']?.toString() ?? 'Podcast',
        author: e['im:artist']?['label']?.toString() ?? 'Unknown',
        artworkUrl: art,
        description: e['summary']?['label']?.toString(),
        genres: [
          if (e['category']?['attributes']?['label'] != null)
            e['category']['attributes']['label'].toString(),
        ],
        source: 'itunes',
      ));
    }
    return out;
  }

  Future<List<PodcastShow>> searchPodcasts(String term, {int limit = 20}) async {
    final res = await _dio.get(
      'https://itunes.apple.com/search',
      queryParameters: {
        'media': 'podcast',
        'term': term,
        'limit': limit,
      },
    );
    final rawData = res.data is String ? jsonDecode(res.data) : res.data;
    final results = rawData is Map ? rawData['results'] : null;
    if (results is! List) return [];
    return results.whereType<Map>().map((r) {
      final id = '${r['collectionId'] ?? r['trackId'] ?? ''}';
      return PodcastShow(
        id: 'itunes_$id',
        title: (r['collectionName'] ?? r['trackName'] ?? 'Podcast').toString(),
        author: (r['artistName'] ?? 'Unknown').toString(),
        artworkUrl:
            (r['artworkUrl600'] ?? r['artworkUrl100'])?.toString(),
        feedUrl: r['feedUrl']?.toString(),
        genres: (r['genres'] as List?)?.map((e) => e.toString()).toList() ??
            const [],
        source: 'itunes',
      );
    }).toList();
  }

  Future<PodcastShow> resolveFeedUrl(PodcastShow show) async {
    if (show.feedUrl != null && show.feedUrl!.isNotEmpty) return show;
    if (!show.id.startsWith('itunes_')) return show;
    final numericId = show.id.replaceFirst('itunes_', '');
    final res = await _dio.get(
      'https://itunes.apple.com/lookup',
      queryParameters: {'id': numericId},
    );
    final rawData = res.data is String ? jsonDecode(res.data) : res.data;
    final results = rawData is Map ? rawData['results'] : null;
    if (results is List && results.isNotEmpty && results.first is Map) {
      final r = results.first as Map;
      return PodcastShow(
        id: show.id,
        title: show.title,
        author: show.author,
        artworkUrl: (r['artworkUrl600'] ?? show.artworkUrl)?.toString(),
        feedUrl: r['feedUrl']?.toString(),
        description: show.description,
        genres: show.genres,
        source: show.source,
      );
    }
    return show;
  }

  Future<List<PodcastEpisode>> fetchFeedEpisodes(PodcastShow show) async {
    final resolved = await resolveFeedUrl(show);
    final url = resolved.feedUrl;
    if (url == null || url.isEmpty) {
      throw StateError('No RSS feed URL found for this podcast.');
    }
    final res = await _dio.get<String>(
      url,
      options: Options(
        responseType: ResponseType.plain,
        followRedirects: true,
        maxRedirects: 5,
      ),
    );
    final xmlText = res.data ?? '';
    return parseRssEpisodes(xmlText, resolved);
  }

  static List<PodcastEpisode> parseRssEpisodes(
      String xmlText, PodcastShow show) {
    final doc = XmlDocument.parse(xmlText);
    final rssItems = doc.findAllElements('item').toList();
    final entries = rssItems.isNotEmpty
        ? rssItems
        : doc.findAllElements('entry').toList();

    final episodes = <PodcastEpisode>[];
    for (var i = 0; i < entries.length && i < 60; i++) {
      final item = entries[i];
      final title =
          item.getElement('title')?.innerText.trim() ?? 'Episode ${i + 1}';

      String? audioUrl = item.getElement('enclosure')?.getAttribute('url')?.trim();
      audioUrl ??= item
          .findElements('content', namespace: '*')
          .map((e) => e.getAttribute('url')?.trim())
          .firstWhere((u) => u != null && u.isNotEmpty, orElse: () => null);
      audioUrl ??= item
          .findElements('link')
          .where((e) => e.getAttribute('rel') == 'enclosure')
          .map((e) => e.getAttribute('href')?.trim())
          .firstWhere((u) => u != null && u.isNotEmpty, orElse: () => null);
      if (audioUrl == null || audioUrl.isEmpty) continue;

      final guid = item.getElement('guid')?.innerText.trim() ??
          item.getElement('id')?.innerText.trim() ??
          '$audioUrl#$i';
      final rawDesc = item.getElement('description')?.innerText ??
          item.getElement('itunes:summary')?.innerText ??
          item.getElement('summary')?.innerText ??
          '';
      final cleanDesc = html_parser
          .parseFragment(rawDesc)
          .text
          ?.replaceAll(RegExp(r'\s+'), ' ')
          .trim();
      final dur = item.getElement('itunes:duration')?.innerText.trim();
      final pub = item.getElement('pubDate')?.innerText.trim() ??
          item.getElement('published')?.innerText.trim();
      final img = item.getElement('itunes:image')?.getAttribute('href')?.trim();

      episodes.add(PodcastEpisode(
        id: guid,
        showId: show.id,
        showTitle: show.title,
        title: title,
        description: cleanDesc,
        audioUrl: audioUrl,
        artworkUrl: (img != null && img.isNotEmpty) ? img : show.artworkUrl,
        durationText: dur,
        publishedAt: pub,
      ));
    }
    return episodes;
  }

  // ── YouTube Videos & Video Podcasts ─────────────────────────────────────

  Future<List<PodcastEpisode>> searchYouTubeVideos(String query,
      {int limit = 20}) async {
    final res = await _dio.post(
      'https://www.youtube.com/youtubei/v1/search?prettyPrint=false',
      data: {
        'context': {
          'client': {
            'clientName': 'WEB',
            'clientVersion': '2.20250310.00.00',
            'hl': 'en',
            'gl': 'US',
          },
        },
        'query': query,
      },
    );
    final videos = <PodcastEpisode>[];
    for (final r in _findObjects(res.data, 'videoRenderer')) {
      final videoId = r['videoId']?.toString();
      if (videoId == null || videoId.isEmpty) continue;
      final titleRuns = r['title']?['runs'];
      final title = (titleRuns is List && titleRuns.isNotEmpty)
          ? titleRuns.first['text']?.toString() ?? 'Video'
          : 'Video';
      final ownerRuns = r['ownerText']?['runs'];
      final channel = (ownerRuns is List && ownerRuns.isNotEmpty)
          ? ownerRuns.first['text']?.toString() ?? 'YouTube'
          : 'YouTube';
      final thumbs = r['thumbnail']?['thumbnails'];
      final art = (thumbs is List && thumbs.isNotEmpty)
          ? thumbs.last['url']?.toString()
          : 'https://i.ytimg.com/vi/$videoId/hqdefault.jpg';
      final dur = r['lengthText']?['simpleText']?.toString();
      final pub = r['publishedTimeText']?['simpleText']?.toString();

      videos.add(PodcastEpisode(
        id: 'yt_$videoId',
        showId: channel,
        showTitle: channel,
        title: title,
        videoId: videoId,
        artworkUrl: art,
        durationText: dur,
        publishedAt: pub,
      ));
      if (videos.length >= limit) break;
    }
    return videos;
  }

  static Iterable<Map<dynamic, dynamic>> _findObjects(
      dynamic node, String key) sync* {
    if (node is Map) {
      if (node.containsKey(key) && node[key] is Map) {
        yield node[key] as Map<dynamic, dynamic>;
      }
      for (final value in node.values) {
        yield* _findObjects(value, key);
      }
    } else if (node is List) {
      for (final item in node) {
        yield* _findObjects(item, key);
      }
    }
  }
}
