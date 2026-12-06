import 'dart:convert';
import 'dart:io';

/// Segment mapping between an audio track and its music video counterpart.
class CounterpartSegment {
  final int sourceStartMs;
  final int targetStartMs;
  final int durationMs;

  const CounterpartSegment({
    required this.sourceStartMs,
    required this.targetStartMs,
    required this.durationMs,
  });
}

class CounterpartPositionMap {
  final List<CounterpartSegment> segments;

  const CounterpartPositionMap(this.segments);

  int mapPosition(int positionMs) {
    final pos = positionMs < 0 ? 0 : positionMs;
    for (final seg in segments) {
      if (pos < seg.sourceStartMs) return seg.targetStartMs;
      final offset = pos - seg.sourceStartMs;
      if (offset < seg.durationMs) return seg.targetStartMs + offset;
    }
    if (segments.isNotEmpty) {
      final last = segments.last;
      return last.targetStartMs + last.durationMs;
    }
    return pos;
  }

  CounterpartPositionMap reversed() => CounterpartPositionMap(
        segments
            .map((s) => CounterpartSegment(
                  sourceStartMs: s.targetStartMs,
                  targetStartMs: s.sourceStartMs,
                  durationMs: s.durationMs,
                ))
            .toList(),
      );
}

class MusicVideoCounterpart {
  final String sourceVideoId;
  final String targetVideoId;
  final CounterpartPositionMap? positionMap;

  const MusicVideoCounterpart({
    required this.sourceVideoId,
    required this.targetVideoId,
    this.positionMap,
  });
}

/// Ported from Metrolist `MusicVideoCounterpart.kt` + `MusicVideoResolver.kt`.
/// Resolves the official Music Video counterpart of a YouTube Music song
/// using `/next` `playlistPanelVideoWrapperRenderer` + `segmentMap`, with a
/// video-search fallback when `/next` has no counterpart.
class MusicVideoService {
  static final Map<String, MusicVideoCounterpart> _cache = {};

  static Future<MusicVideoCounterpart?> resolveCounterpart(
    String videoId, {
    String? title,
    String? artist,
  }) async {
    final cached = _cache[videoId];
    if (cached != null) return cached;

    final client = HttpClient()..connectionTimeout = const Duration(seconds: 6);
    try {
      final nextMatch = await _resolveFromNext(client, videoId);
      if (nextMatch != null) {
        _cache[videoId] = nextMatch;
        return nextMatch;
      }

      if (title != null && title.trim().isNotEmpty) {
        final query = artist != null && artist.trim().isNotEmpty
            ? '$title $artist official video'
            : '$title official video';
        final searchedId = await _searchVideoFallback(client, query, videoId);
        if (searchedId != null) {
          final fallback = MusicVideoCounterpart(
            sourceVideoId: videoId,
            targetVideoId: searchedId,
          );
          _cache[videoId] = fallback;
          return fallback;
        }
      }

      return MusicVideoCounterpart(
        sourceVideoId: videoId,
        targetVideoId: videoId,
      );
    } catch (_) {
      return MusicVideoCounterpart(
        sourceVideoId: videoId,
        targetVideoId: videoId,
      );
    } finally {
      client.close(force: true);
    }
  }

  static Future<MusicVideoCounterpart?> _resolveFromNext(
      HttpClient client, String videoId) async {
    final req = await client.postUrl(
      Uri.parse('https://music.youtube.com/youtubei/v1/next?prettyPrint=false'),
    );
    req.headers.contentType = ContentType.json;
    req.headers.set('User-Agent',
        'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36');
    req.add(utf8.encode(jsonEncode({
      'context': {
        'client': {
          'clientName': 'WEB_REMIX',
          'clientVersion': '1.20250310.01.00',
          'hl': 'en',
          'gl': 'US',
        },
      },
      'videoId': videoId,
      'enablePersistentPlaylistPanel': true,
    })));
    final res = await req.close().timeout(const Duration(seconds: 6));
    if (res.statusCode != 200) return null;
    final body = await res.transform(utf8.decoder).join();
    final decoded = jsonDecode(body);
    return parseMusicVideoCounterpart(decoded, videoId);
  }

  static Future<String?> _searchVideoFallback(
      HttpClient client, String query, String originalId) async {
    final req = await client.postUrl(
      Uri.parse(
          'https://music.youtube.com/youtubei/v1/search?prettyPrint=false'),
    );
    req.headers.contentType = ContentType.json;
    req.headers.set('User-Agent',
        'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36');
    req.add(utf8.encode(jsonEncode({
      'context': {
        'client': {
          'clientName': 'WEB_REMIX',
          'clientVersion': '1.20250310.01.00',
          'hl': 'en',
          'gl': 'US',
        },
      },
      'query': query,
      // Videos filter in YouTube Music
      'params': 'EgWKAQIQAWoKEAkQChADEAUQBA%3D%3D',
    })));
    final res = await req.close().timeout(const Duration(seconds: 6));
    if (res.statusCode != 200) return null;
    final body = await res.transform(utf8.decoder).join();
    final decoded = jsonDecode(body);
    for (final renderer in _findObjects(decoded, 'musicResponsiveListItemRenderer')) {
      final navWatch = renderer['navigationEndpoint']?['watchEndpoint']?['videoId'] ??
          renderer['overlay']?['musicItemThumbnailOverlayRenderer']?['content']
              ?['musicPlayButtonRenderer']?['playNavigationEndpoint']
              ?['watchEndpoint']?['videoId'];
      final id = navWatch?.toString();
      if (id != null && id.isNotEmpty && id != originalId) {
        return id;
      }
    }
    return null;
  }

  static MusicVideoCounterpart? parseMusicVideoCounterpart(
    dynamic response,
    String sourceVideoId,
  ) {
    for (final wrapper
        in _findObjects(response, 'playlistPanelVideoWrapperRenderer')) {
      final primaryId = _rendererVideoId(wrapper['primaryRenderer']);
      if (primaryId == null) continue;
      final counterparts = wrapper['counterpart'];
      if (counterparts is! List) continue;
      for (final entry in counterparts) {
        if (entry is! Map) continue;
        final counterpartId = _rendererVideoId(entry['counterpartRenderer']);
        if (counterpartId == null) continue;
        final forward = sourceVideoId == primaryId;
        if (!forward && sourceVideoId != counterpartId) continue;
        final targetId = forward ? counterpartId : primaryId;
        if (targetId == sourceVideoId) continue;
        final segments = _parseSegments(entry, forward);
        return MusicVideoCounterpart(
          sourceVideoId: sourceVideoId,
          targetVideoId: targetId,
          positionMap:
              segments.isNotEmpty ? CounterpartPositionMap(segments) : null,
        );
      }
    }
    return null;
  }

  static String? _rendererVideoId(dynamic node) {
    if (node is! Map) return null;
    final id = node['playlistPanelVideoRenderer']?['videoId']?.toString();
    return (id != null && id.isNotEmpty) ? id : null;
  }

  static List<CounterpartSegment> _parseSegments(
      Map<dynamic, dynamic> counterpart, bool forward) {
    final segs = counterpart['segmentMap']?['segment'];
    if (segs is! List) return const [];
    final out = <CounterpartSegment>[];
    for (final el in segs) {
      if (el is! Map) continue;
      final primary =
          int.tryParse('${el['primaryVideoStartTimeMilliseconds'] ?? ''}');
      final target =
          int.tryParse('${el['counterpartVideoStartTimeMilliseconds'] ?? ''}');
      final duration = int.tryParse('${el['durationMilliseconds'] ?? ''}');
      if (primary == null || target == null || duration == null || duration < 0) {
        continue;
      }
      out.add(CounterpartSegment(
        sourceStartMs: forward ? primary : target,
        targetStartMs: forward ? target : primary,
        durationMs: duration,
      ));
    }
    out.sort((a, b) => a.sourceStartMs.compareTo(b.sourceStartMs));
    return out;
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
