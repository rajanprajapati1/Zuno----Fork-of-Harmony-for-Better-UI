import 'package:dio/dio.dart';
import 'package:get/get.dart';
import 'package:hive/hive.dart';
import 'package:zuno/models/youtube_video.dart';

class ZunoTubeService extends GetxService {
  static const _savedBox = 'ZunoTubeSaved';
  static const _historyBox = 'ZunoTubeHistory';

  final Dio _dio = Dio(BaseOptions(
    connectTimeout: const Duration(seconds: 10),
    receiveTimeout: const Duration(seconds: 15),
    headers: {
      'Content-Type': 'application/json',
      'User-Agent':
          'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
              '(KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36',
    },
  ));

  final savedVideos = <YouTubeVideo>[].obs;
  final historyVideos = <YouTubeVideo>[].obs;

  static const Map<String, dynamic> _webContext = {
    'client': {
      'clientName': 'WEB',
      'clientVersion': '2.20250310.00.00',
      'hl': 'en',
      'gl': 'US',
    },
  };

  @override
  void onInit() {
    super.onInit();
    _loadLocal();
  }

  Future<void> _loadLocal() async {
    final saved = Hive.isBoxOpen(_savedBox)
        ? Hive.box(_savedBox)
        : await Hive.openBox(_savedBox);
    final hist = Hive.isBoxOpen(_historyBox)
        ? Hive.box(_historyBox)
        : await Hive.openBox(_historyBox);
    savedVideos.assignAll(
      saved.values
          .whereType<Map>()
          .map(YouTubeVideo.fromJson)
          .toList()
          .reversed,
    );
    historyVideos.assignAll(
      hist.values
          .whereType<Map>()
          .map(YouTubeVideo.fromJson)
          .toList()
          .reversed,
    );
  }

  bool isSaved(String id) => savedVideos.any((v) => v.id == id);

  Future<void> toggleSave(YouTubeVideo video) async {
    final box = Hive.isBoxOpen(_savedBox)
        ? Hive.box(_savedBox)
        : await Hive.openBox(_savedBox);
    if (box.containsKey(video.id)) {
      await box.delete(video.id);
    } else {
      await box.put(video.id, video.toJson());
    }
    await _loadLocal();
  }

  Future<void> recordWatch(YouTubeVideo video) async {
    final box = Hive.isBoxOpen(_historyBox)
        ? Hive.box(_historyBox)
        : await Hive.openBox(_historyBox);
    if (box.containsKey(video.id)) await box.delete(video.id);
    await box.put(video.id, video.toJson());
    await _loadLocal();
  }

  Future<List<YouTubeVideo>> searchVideos(String query, {int limit = 24}) async {
    final res = await _dio.post(
      'https://www.youtube.com/youtubei/v1/search?prettyPrint=false',
      data: {
        'context': _webContext,
        'query': query,
        // Filter: Videos only
        'params': 'EgIQAQ%3D%3D',
      },
    );
    return _parseVideoRenderers(res.data, limit: limit);
  }

  Future<List<YouTubeVideo>> getRelatedVideos(String videoId,
      {int limit = 16}) async {
    try {
      final res = await _dio.post(
        'https://www.youtube.com/youtubei/v1/next?prettyPrint=false',
        data: {
          'context': _webContext,
          'videoId': videoId,
        },
      );
      return _parseCompactRenderers(res.data, limit: limit)
          .where((v) => v.id != videoId)
          .toList();
    } catch (_) {
      return [];
    }
  }

  static List<YouTubeVideo> _parseVideoRenderers(dynamic root,
      {int limit = 24}) {
    final out = <YouTubeVideo>[];
    final seen = <String>{};
    for (final r in _findObjects(root, 'videoRenderer')) {
      final id = r['videoId']?.toString();
      if (id == null || id.isEmpty || !seen.add(id)) continue;
      final title = _runsText(r['title']) ?? 'Video';
      final channel = _runsText(r['ownerText']) ?? 'YouTube';
      final thumbs = r['thumbnail']?['thumbnails'];
      final thumb = (thumbs is List && thumbs.isNotEmpty)
          ? thumbs.last['url']?.toString() ??
              'https://i.ytimg.com/vi/$id/hqdefault.jpg'
          : 'https://i.ytimg.com/vi/$id/hqdefault.jpg';
      final dur = r['lengthText']?['simpleText']?.toString();
      final views = r['shortViewCountText']?['simpleText']?.toString() ??
          r['viewCountText']?['simpleText']?.toString();
      final pub = r['publishedTimeText']?['simpleText']?.toString();

      out.add(YouTubeVideo(
        id: id,
        title: title,
        channelName: channel,
        thumbnailUrl: thumb,
        durationText: dur,
        viewCountText: views,
        publishedAt: pub,
      ));
      if (out.length >= limit) break;
    }
    return out;
  }

  static List<YouTubeVideo> _parseCompactRenderers(dynamic root,
      {int limit = 16}) {
    final out = <YouTubeVideo>[];
    final seen = <String>{};
    for (final r in _findObjects(root, 'compactVideoRenderer')) {
      final id = r['videoId']?.toString();
      if (id == null || id.isEmpty || !seen.add(id)) continue;
      final title =
          r['title']?['simpleText']?.toString() ?? _runsText(r['title']) ?? 'Video';
      final channel = _runsText(r['longBylineText']) ??
          _runsText(r['shortBylineText']) ??
          'YouTube';
      final thumbs = r['thumbnail']?['thumbnails'];
      final thumb = (thumbs is List && thumbs.isNotEmpty)
          ? thumbs.last['url']?.toString() ??
              'https://i.ytimg.com/vi/$id/hqdefault.jpg'
          : 'https://i.ytimg.com/vi/$id/hqdefault.jpg';
      final dur = r['lengthText']?['simpleText']?.toString();
      final views = r['shortViewCountText']?['simpleText']?.toString();
      final pub = r['publishedTimeText']?['simpleText']?.toString();

      out.add(YouTubeVideo(
        id: id,
        title: title,
        channelName: channel,
        thumbnailUrl: thumb,
        durationText: dur,
        viewCountText: views,
        publishedAt: pub,
      ));
      if (out.length >= limit) break;
    }
    return out;
  }

  static String? _runsText(dynamic node) {
    if (node is! Map) return null;
    if (node['simpleText'] != null) return node['simpleText'].toString();
    final runs = node['runs'];
    if (runs is List && runs.isNotEmpty) {
      return runs.map((e) => e['text']?.toString() ?? '').join();
    }
    return null;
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
