import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:youtube_explode_dart/youtube_explode_dart.dart';

class StreamProvider {
  final bool playable;
  final List<Audio>? audioFormats;
  final String statusMSG;
  StreamProvider(
      {required this.playable, this.audioFormats, this.statusMSG = ""});

  static const visionOsUa =
      'Mozilla/5.0 (Macintosh; Intel Mac OS X 14_6) AppleWebKit/605.1.15 '
      '(KHTML, like Gecko) Version/17.5 Safari/605.1.15';
  static String? _cachedVisitorData;
  static DateTime? _visitorDataFetchedAt;

  /// Query Metrolist's VISIONOS 0.1 + VISITOR_DATA client first for fast,
  /// unthrottled audio streams; fall back to android/ios if unavailable.
  static Future<StreamProvider> fetch(String videoId,
      {bool download = false, String? visitorData}) async {
    final vision = await _fetchVisionOs(videoId,
        download: download, visitorData: visitorData);
    if (vision != null && vision.playable) return vision;

    final primary = await _fetch(videoId,
        download: download, clients: [YoutubeApiClient.android]);
    if (primary.playable ||
        primary.statusMSG == 'networkError' ||
        primary.statusMSG == 'Song is unplayable') {
      return primary;
    }
    return _fetch(videoId,
        download: download, clients: [YoutubeApiClient.ios]);
  }

  static Stream<Audio> downloadCandidates(
      String videoId, Codec preferred) async* {
    final seen = <String>{};
    final vision = await _fetchVisionOs(videoId, download: true);
    if (vision != null && vision.playable) {
      final vFormats = [...?vision.audioFormats]..sort((a, b) {
          if (a.audioCodec != b.audioCodec) {
            return a.audioCodec == preferred ? -1 : 1;
          }
          return b.bitrate.compareTo(a.bitrate);
        });
      for (final audio in vFormats) {
        if (seen.add(audio.url)) yield audio;
      }
    }
    // Query each fallback client separately so a failing primary client does
    // not shadow another client's URL for the same itag during manifest merging.
    for (final client in [
      YoutubeApiClient.android,
      YoutubeApiClient.androidSdkless,
      YoutubeApiClient.ios,
      YoutubeApiClient.androidVr,
      YoutubeApiClient.tv,
    ]) {
      final response = await _fetch(videoId, download: true, clients: [client]);
      if (response.statusMSG == 'networkError' && seen.isEmpty) return;
      final formats = [...?response.audioFormats]..sort((a, b) {
          if (a.audioCodec != b.audioCodec) {
            return a.audioCodec == preferred ? -1 : 1;
          }
          return b.bitrate.compareTo(a.bitrate);
        });
      for (final audio in formats) {
        if (seen.add(audio.url)) yield audio;
      }
    }
  }

  static Future<String?> _getVisitorData(HttpClient client) async {
    final now = DateTime.now();
    if (_cachedVisitorData != null &&
        _visitorDataFetchedAt != null &&
        now.difference(_visitorDataFetchedAt!) < const Duration(minutes: 30)) {
      return _cachedVisitorData;
    }
    for (final url in const [
      'https://www.youtube.com/',
      'https://music.youtube.com/',
    ]) {
      try {
        final req = await client.getUrl(Uri.parse(url));
        req.headers.set(HttpHeaders.userAgentHeader,
            'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36');
        req.headers.set(HttpHeaders.cookieHeader, 'CONSENT=YES+1; SOCS=CAI');
        final res = await req.close().timeout(const Duration(seconds: 4));
        final html = await res
            .transform(utf8.decoder)
            .join()
            .timeout(const Duration(seconds: 4));
        final match = RegExp(r'"(?:VISITOR_DATA|visitorData)":"([^"]+)"')
            .firstMatch(html);
        if (match != null) {
          _cachedVisitorData = match.group(1);
          _visitorDataFetchedAt = now;
          return _cachedVisitorData;
        }
      } catch (_) {}
    }
    return _cachedVisitorData;
  }

  static Future<Map<dynamic, dynamic>?> _requestVisionOsPlayer(
      HttpClient client, String videoId,
      {String? visitorData}) async {
    final id = videoId.length == 15 && videoId.startsWith("MPED")
        ? videoId.substring(4)
        : videoId;
    final effectiveVisitor = (visitorData != null && visitorData.isNotEmpty)
        ? visitorData
        : await _getVisitorData(client);
    final req = await client.postUrl(Uri.parse(
        'https://music.youtube.com/youtubei/v1/player?prettyPrint=false'));
    req.headers.set(HttpHeaders.contentTypeHeader, 'application/json');
    req.headers.set(HttpHeaders.userAgentHeader, visionOsUa);
    req.headers.set('X-YouTube-Client-Name', '101');
    req.headers.set('X-YouTube-Client-Version', '0.1');
    if (effectiveVisitor != null && effectiveVisitor.isNotEmpty) {
      req.headers.set('X-Goog-Visitor-Id', effectiveVisitor);
    }
    req.write(jsonEncode({
      'videoId': id,
      'context': {
        'client': {
          'clientName': 'VISIONOS',
          'clientVersion': '0.1',
          'osName': 'VISION_OS',
          'osVersion': '1.3',
          'deviceMake': 'Apple',
          'deviceModel': 'RealityDevice14,1',
          'platform': 'MOBILE',
          'hl': 'en',
          'gl': 'US',
          if (effectiveVisitor != null && effectiveVisitor.isNotEmpty)
            'visitorData': effectiveVisitor,
        }
      }
    }));
    final res = await req.close().timeout(const Duration(seconds: 6));
    if (res.statusCode != 200) return null;
    final body = jsonDecode(await res.transform(utf8.decoder).join());
    if (body is! Map) return null;
    if (body['playabilityStatus']?['status'] != 'OK') return null;
    return body;
  }

  static const _androidVrUa =
      'com.google.android.apps.youtube.vr.oculus/1.61.48 '
      '(Linux; U; Android 12; en_US; Oculus Quest 3; '
      'Build/SQ3A.220605.009.A1; Cronet/132.0.6808.3)';

  static Future<({String url, String? audioUrl, Map<String, String> headers})?>
      _fetchAndroidVrVideo(String id, {String? visitorData}) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 5);
    try {
      final effectiveVisitor = (visitorData != null && visitorData.isNotEmpty)
          ? visitorData
          : await _getVisitorData(client);
      final req = await client.postUrl(Uri.parse(
          'https://music.youtube.com/youtubei/v1/player?prettyPrint=false'));
      req.headers.set(HttpHeaders.contentTypeHeader, 'application/json');
      req.headers.set(HttpHeaders.userAgentHeader, _androidVrUa);
      req.headers.set('X-YouTube-Client-Name', '28');
      req.headers.set('X-YouTube-Client-Version', '1.61.48');
      if (effectiveVisitor != null && effectiveVisitor.isNotEmpty) {
        req.headers.set('X-Goog-Visitor-Id', effectiveVisitor);
      }
      req.write(jsonEncode({
        'videoId': id,
        'context': {
          'client': {
            'clientName': 'ANDROID_VR',
            'clientVersion': '1.61.48',
            'userAgent': _androidVrUa,
            'hl': 'en',
            'gl': 'US',
            if (effectiveVisitor != null && effectiveVisitor.isNotEmpty)
              'visitorData': effectiveVisitor,
          }
        }
      }));
      final res = await req.close().timeout(const Duration(seconds: 7));
      if (res.statusCode != 200) return null;
      final body = jsonDecode(await res.transform(utf8.decoder).join());
      if (body is! Map || body['playabilityStatus']?['status'] != 'OK') {
        return null;
      }
      final sd = body['streamingData'];
      if (sd is! Map) return null;
      final rawFormats = (sd['formats'] as List?) ?? const [];
      final muxed = <Map<dynamic, dynamic>>[];
      for (final f in rawFormats) {
        if (f is! Map) continue;
        final url = f['url']?.toString();
        final mime = f['mimeType']?.toString() ?? '';
        if (url != null && url.isNotEmpty && mime.startsWith('video/')) {
          muxed.add(f);
        }
      }
      if (muxed.isNotEmpty) {
        muxed.sort((a, b) =>
            ((b['height'] as num?)?.toInt() ?? 0)
                .compareTo((a['height'] as num?)?.toInt() ?? 0));
        final preferred = muxed.firstWhere(
          (f) => ((f['height'] as num?)?.toInt() ?? 0) <= 720,
          orElse: () => muxed.first,
        );
        return (
          url: preferred['url'].toString(),
          audioUrl: null,
          headers: const <String, String>{'User-Agent': _androidVrUa},
        );
      }
      final hls = sd['hlsManifestUrl']?.toString();
      if (hls != null && hls.isNotEmpty) {
        return (
          url: hls,
          audioUrl: null,
          headers: const <String, String>{'User-Agent': _androidVrUa},
        );
      }
    } catch (_) {
    } finally {
      client.close(force: true);
    }
    return null;
  }

  static const _iosUa =
      'com.google.ios.youtube/20.10.4 '
      '(iPhone16,2; U; CPU iOS 18_3_2 like Mac OS X;)';

  static ({String url, String? audioUrl, Map<String, String> headers})?
      _pickAdaptiveMp4Pair(
    List<dynamic> adaptive,
    Map<String, String> headers,
  ) {
    final videos = <Map<dynamic, dynamic>>[];
    final audios = <Map<dynamic, dynamic>>[];
    for (final f in adaptive) {
      if (f is! Map) continue;
      final url = f['url']?.toString();
      final mime = f['mimeType']?.toString() ?? '';
      if (url == null || url.isEmpty) continue;
      if (mime.startsWith('video/mp4')) {
        videos.add(f);
      } else if (mime.startsWith('audio/mp4')) {
        audios.add(f);
      }
    }
    if (videos.isEmpty || audios.isEmpty) return null;
    videos.sort((a, b) {
      final hCmp = ((b['height'] as num?)?.toInt() ?? 0)
          .compareTo((a['height'] as num?)?.toInt() ?? 0);
      if (hCmp != 0) return hCmp;
      final aAvc = (a['mimeType']?.toString() ?? '').contains('avc1') ? 0 : 1;
      final bAvc = (b['mimeType']?.toString() ?? '').contains('avc1') ? 0 : 1;
      return aAvc.compareTo(bAvc);
    });
    audios.sort((a, b) =>
        ((b['bitrate'] as num?)?.toInt() ?? 0)
            .compareTo((a['bitrate'] as num?)?.toInt() ?? 0));
    final pickedVideo = videos.firstWhere(
      (f) => ((f['height'] as num?)?.toInt() ?? 0) <= 720,
      orElse: () => videos.first,
    );
    return (
      url: pickedVideo['url'].toString(),
      audioUrl: audios.first['url'].toString(),
      headers: headers,
    );
  }

  static Future<({String url, String? audioUrl, Map<String, String> headers})?>
      _fetchIosAdaptiveVideo(String id, {String? visitorData}) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 5);
    try {
      final effectiveVisitor = (visitorData != null && visitorData.isNotEmpty)
          ? visitorData
          : await _getVisitorData(client);
      final req = await client.postUrl(Uri.parse(
          'https://www.youtube.com/youtubei/v1/player?prettyPrint=false'));
      req.headers.set(HttpHeaders.contentTypeHeader, 'application/json');
      req.headers.set(HttpHeaders.userAgentHeader, _iosUa);
      req.headers.set('X-YouTube-Client-Name', '5');
      req.headers.set('X-YouTube-Client-Version', '20.10.4');
      if (effectiveVisitor != null && effectiveVisitor.isNotEmpty) {
        req.headers.set('X-Goog-Visitor-Id', effectiveVisitor);
      }
      req.write(jsonEncode({
        'videoId': id,
        'context': {
          'client': {
            'clientName': 'IOS',
            'clientVersion': '20.10.4',
            'deviceMake': 'Apple',
            'deviceModel': 'iPhone16,2',
            'osName': 'iPhone',
            'osVersion': '18.3.2.22D82',
            'hl': 'en',
            'gl': 'US',
            if (effectiveVisitor != null && effectiveVisitor.isNotEmpty)
              'visitorData': effectiveVisitor,
          }
        }
      }));
      final res = await req.close().timeout(const Duration(seconds: 7));
      if (res.statusCode != 200) return null;
      final body = jsonDecode(await res.transform(utf8.decoder).join());
      if (body is! Map || body['playabilityStatus']?['status'] != 'OK') {
        return null;
      }
      final sd = body['streamingData'];
      if (sd is! Map) return null;
      final hls = sd['hlsManifestUrl']?.toString();
      if (hls != null && hls.isNotEmpty) {
        return (
          url: hls,
          audioUrl: null,
          headers: const <String, String>{'User-Agent': _iosUa},
        );
      }
      final adaptive = (sd['adaptiveFormats'] as List?) ?? const [];
      return _pickAdaptiveMp4Pair(
        adaptive,
        const <String, String>{'User-Agent': _iosUa},
      );
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }

  static Future<({String url, String? audioUrl, Map<String, String> headers})?>
      _fetchVisionOsAdaptiveVideo(String id, {String? visitorData}) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 5);
    try {
      final body = await _requestVisionOsPlayer(client, id,
          visitorData: visitorData);
      final adaptive = (body?['streamingData']?['adaptiveFormats'] as List?) ??
          const [];
      return _pickAdaptiveMp4Pair(
        adaptive,
        const <String, String>{'User-Agent': visionOsUa},
      );
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }

  /// Fetch a direct playable video stream (muxed MP4, adaptive 720p MP4 + audio,
  /// or HLS) and matching headers for [videoId].
  static Future<({String url, String? audioUrl, Map<String, String> headers})?>
      fetchVideoUrl(String videoId, {String? visitorData}) async {
    final id = (videoId.length == 15 && videoId.startsWith('MPED'))
        ? videoId.substring(4)
        : videoId;

    final visionVideo =
        await _fetchVisionOsAdaptiveVideo(id, visitorData: visitorData);
    if (visionVideo != null) return visionVideo;

    final vr = await _fetchAndroidVrVideo(id, visitorData: visitorData);
    if (vr != null) return vr;

    final iosVideo =
        await _fetchIosAdaptiveVideo(id, visitorData: visitorData);
    if (iosVideo != null) return iosVideo;

    final yt = YoutubeExplode();
    try {
      for (final client in [
        YoutubeApiClient.ios,
        YoutubeApiClient.androidVr,
        YoutubeApiClient.androidSdkless,
        YoutubeApiClient.android,
        YoutubeApiClient.tv,
      ]) {
        try {
          final manifest = await yt.videos.streams.getManifest(
            id,
            ytClients: [client],
            requireWatchPage: false,
          );
          final ua = client.payload['context']?['client']?['userAgent']
              ?.toString();
          final headers = (ua != null && ua.isNotEmpty)
              ? <String, String>{'User-Agent': ua}
              : const <String, String>{};
          if (manifest.muxed.isNotEmpty) {
            final best = manifest.muxed.bestQuality;
            return (
              url: best.url.toString(),
              audioUrl: null,
              headers: headers,
            );
          }
          final mp4Videos = manifest.videoOnly
              .where((v) => v.container == StreamContainer.mp4)
              .toList()
            ..sort((a, b) =>
                b.videoResolution.height.compareTo(a.videoResolution.height));
          final mp4Audios = manifest.audioOnly
              .where((a) => a.container == StreamContainer.mp4)
              .toList()
            ..sort((a, b) =>
                b.bitrate.bitsPerSecond.compareTo(a.bitrate.bitsPerSecond));
          if (mp4Videos.isNotEmpty && mp4Audios.isNotEmpty) {
            final picked = mp4Videos.firstWhere(
              (v) => v.videoResolution.height <= 720,
              orElse: () => mp4Videos.first,
            );
            return (
              url: picked.url.toString(),
              audioUrl: mp4Audios.first.url.toString(),
              headers: headers,
            );
          }
        } catch (_) {}
      }
      try {
        final hlsUrl = await yt.videos.streamsClient.getHttpLiveStreamUrl(
          VideoId(id),
        );
        if (hlsUrl.isNotEmpty) {
          return (
            url: hlsUrl,
            audioUrl: null,
            headers: const <String, String>{},
          );
        }
      } catch (_) {}
    } finally {
      yt.close();
    }
    return null;
  }

  static Future<StreamProvider?> _fetchVisionOs(String videoId,
      {required bool download, String? visitorData}) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 4);
    try {
      final body = await _requestVisionOsPlayer(client, videoId,
          visitorData: visitorData);
      if (body == null) return null;
      final rawFormats = (body['streamingData']?['adaptiveFormats'] as List?) ?? [];
      final formats = <Audio>[];
      for (final f in rawFormats) {
        if (f is! Map) continue;
        final mime = f['mimeType']?.toString() ?? '';
        final url = f['url']?.toString();
        if (!mime.startsWith('audio/') || url == null || url.isEmpty) continue;
        final itag = (f['itag'] as num?)?.toInt() ?? 0;
        final bitrate = (f['bitrate'] as num?)?.toInt() ?? 0;
        final size = int.tryParse('${f['contentLength']}') ?? 0;
        final dur = int.tryParse('${f['approxDurationMs']}') ??
            _durationMsFromUrl(Uri.parse(url));
        final loudness = (f['loudnessDb'] as num?)?.toDouble() ?? 0.0;
        formats.add(Audio(
          itag: itag,
          audioCodec: mime.contains('mp4') ? Codec.mp4a : Codec.opus,
          bitrate: bitrate,
          duration: dur,
          loudnessDb: loudness,
          url: url,
          size: size,
        ));
      }
      if (formats.isEmpty) return null;
      formats.sort((a, b) => a.bitrate.compareTo(b.bitrate));
      if (download) return _ok(formats);
      final provider = _ok(formats);
      final preferred = {
        provider.lowQualityAudio!,
        provider.highestQualityAudio!,
      };
      final results = await Future.wait(preferred.map((audio) async =>
          (audio: audio, accessible: await _isStreamAccessible(audio))));
      final checked = [
        for (final r in results)
          if (r.accessible) r.audio
      ];
      if (checked.isEmpty) return null;
      return checked.length == preferred.length ? provider : _ok(checked);
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }

  static Future<StreamProvider> _fetch(String videoId,
      {required bool download, required List<YoutubeApiClient> clients}) async {
    final yt = YoutubeExplode();
    try {
      final id = videoId.length == 15 && videoId.startsWith("MPED")
          ? videoId.substring(4)
          : videoId;
      final audio =
          await _youtubeAudio(yt, id, download: download, clients: clients);
      if (audio != null) return _ok(audio);
      throw VideoUnplayableException(
          "Streams are not available for this video");
    } catch (e) {
      if (e is SocketException || e is TimeoutException) {
        return StreamProvider(
          playable: false,
          statusMSG: "networkError",
        );
      } else if (e is VideoUnplayableException) {
        return StreamProvider(
          playable: false,
          statusMSG: "Song is unplayable",
        );
      } else if (e is VideoRequiresPurchaseException) {
        return StreamProvider(
          playable: false,
          statusMSG: "Song requires purchase",
        );
      } else if (e is VideoUnavailableException) {
        return StreamProvider(
          playable: false,
          statusMSG: "Song is unavailable",
        );
      } else if (e is YoutubeExplodeException) {
        return StreamProvider(
          playable: false,
          statusMSG: e.message,
        );
      } else {
        return StreamProvider(
          playable: false,
          statusMSG: "Unknown error occurred",
        );
      }
    } finally {
      yt.close();
    }
  }

  static StreamProvider _ok(List<Audio> audio) =>
      StreamProvider(playable: true, statusMSG: "OK", audioFormats: audio);

  /// A manifest can list streams whose later byte ranges the CDN refuses.
  static Future<List<Audio>?> _youtubeAudio(YoutubeExplode yt, String videoId,
      {required bool download, required List<YoutubeApiClient> clients}) async {
    final res = await yt.videos.streamsClient
        .getManifest(videoId, ytClients: clients, requireWatchPage: false)
        .timeout(const Duration(seconds: 5));
    final audio = res.audioOnly.toList()
      ..sort((a, b) => a.bitrate.compareTo(b.bitrate));
    if (audio.isEmpty) {
      throw VideoUnplayableException(
          "Streams are not available for this video");
    }
    final formats = audio
        .map((e) => Audio(
            itag: e.tag,
            audioCodec: e.audioCodec.contains('mp') ? Codec.mp4a : Codec.opus,
            bitrate: e.bitrate.bitsPerSecond,
            duration: _durationMsFromUrl(e.url),
            loudnessDb: 0.0,
            url: e.url.toString(),
            size: e.size.totalBytes))
        .toList();
    // A full download verifies its own response and file size.
    if (download) return formats;
    final provider = _ok(formats);
    final preferred = {
      provider.lowQualityAudio!,
      provider.highestQualityAudio!,
    };
    Future<List<Audio>> accessibleFormats(Iterable<Audio> candidates) async {
      final results = await Future.wait(candidates.map((audio) async =>
          (audio: audio, accessible: await _isStreamAccessible(audio))));
      return [
        for (final result in results)
          if (result.accessible) result.audio
      ];
    }

    final checked = await accessibleFormats(preferred);
    if (checked.length == preferred.length) return formats;
    if (checked.isEmpty) return null;

    final accessible = {
      ...checked,
      ...await accessibleFormats(formats.where((a) => !preferred.contains(a))),
    };
    return accessible.isEmpty
        ? null
        : formats.where(accessible.contains).toList();
  }

  /// Reject a URL when the CDN refuses the opening or closing byte range.
  /// A transient network failure leaves the decision to the player.
  static Future<bool> _isStreamAccessible(Audio audio) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 3);

    Future<bool> acceptsRange(int start, int end) async {
      try {
        final req = await client.getUrl(Uri.parse(audio.url));
        req.headers.set(HttpHeaders.rangeHeader, 'bytes=$start-$end');
        final res = await req.close().timeout(const Duration(seconds: 2));
        return res.statusCode < 400 || res.statusCode >= 500;
      } on Exception {
        return true;
      }
    }

    try {
      final lastByte = audio.size - 1;
      final results = await Future.wait([
        acceptsRange(0, 0),
        if (lastByte > 0) acceptsRange(lastByte, lastByte),
      ]);
      return results.every((ok) => ok);
    } finally {
      // The HTTP status is sufficient. Closing the connection also prevents
      // a server that ignores Range from sending the rest of the file.
      client.close(force: true);
    }
  }

  /// Stream urls carry the duration in seconds as the `dur` query param.
  static int _durationMsFromUrl(Uri url) {
    final dur = double.tryParse(url.queryParameters['dur'] ?? '');
    return dur == null ? 0 : (dur * 1000).round();
  }

  Audio? get highestQualityAudio =>
      audioFormats == null || audioFormats!.isEmpty
          ? null
          : audioFormats!.lastWhere((item) => item.itag == 251 || item.itag == 140,
              orElse: () => audioFormats!.last);

  Audio? get highestBitrateMp4aAudio =>
      audioFormats == null || audioFormats!.isEmpty
          ? null
          : audioFormats!.lastWhere((item) => item.itag == 140 || item.itag == 139,
              orElse: () => audioFormats!.last);

  Audio? get highestBitrateOpusAudio =>
      audioFormats == null || audioFormats!.isEmpty
          ? null
          : audioFormats!.lastWhere((item) => item.itag == 251 || item.itag == 250,
              orElse: () => audioFormats!.last);

  Audio? get lowQualityAudio =>
      audioFormats == null || audioFormats!.isEmpty
          ? null
          : audioFormats!.lastWhere((item) => item.itag == 249 || item.itag == 139,
              orElse: () => audioFormats!.first);

  Map<String, dynamic> get hmStreamingData {
    return {
      "playable": playable,
      "statusMSG": statusMSG,
      "lowQualityAudio": lowQualityAudio?.toJson(),
      "highQualityAudio": highestQualityAudio?.toJson()
    };
  }
}

class Audio {
  final int itag;
  final Codec audioCodec;
  final int bitrate;
  final int duration;
  final int size;
  final double loudnessDb;
  final String url;
  Audio(
      {required this.itag,
      required this.audioCodec,
      required this.bitrate,
      required this.duration,
      required this.loudnessDb,
      required this.url,
      required this.size});

  Map<String, dynamic> toJson() => {
        "itag": itag,
        "audioCodec": audioCodec.toString(),
        "bitrate": bitrate,
        "loudnessDb": loudnessDb,
        "url": url,
        "approxDurationMs": duration,
        "size": size
      };

  factory Audio.fromJson(json) => Audio(
      audioCodec: (json["audioCodec"] as String).contains("mp4a")
          ? Codec.mp4a
          : Codec.opus,
      itag: json['itag'],
      duration: json["approxDurationMs"] ?? 0,
      bitrate: json["bitrate"] ?? 0,
      loudnessDb: (json['loudnessDb'])?.toDouble() ?? 0.0,
      url: json['url'],
      size: json["size"] ?? 0);
}

enum Codec { mp4a, opus }
