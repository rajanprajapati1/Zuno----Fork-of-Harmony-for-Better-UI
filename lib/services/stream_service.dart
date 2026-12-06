import 'dart:async';
import 'dart:io';
import 'package:youtube_explode_dart/youtube_explode_dart.dart';

class StreamProvider {
  final bool playable;
  final List<Audio>? audioFormats;
  final String statusMSG;
  StreamProvider(
      {required this.playable, this.audioFormats, this.statusMSG = ""});

  /// Query Android client first for fast resolution, then fall back to the
  /// remaining clients only if it returns no usable streams.
  static Future<StreamProvider> fetch(String videoId,
      {bool download = false}) async {
    final primary = await _fetch(videoId,
        download: download, clients: [YoutubeApiClient.android]);
    if (primary.playable || primary.statusMSG == 'networkError') {
      return primary;
    }
    return _fetch(videoId,
        download: download,
        clients: [YoutubeApiClient.androidVr, YoutubeApiClient.ios, YoutubeApiClient.tv]);
  }

  static Stream<Audio> downloadCandidates(
      String videoId, Codec preferred) async* {
    final seen = <String>{};
    // Query each client separately so a failing primary client does not shadow
    // another client's URL for the same itag during manifest merging.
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
        .timeout(const Duration(seconds: 15));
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
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 4);

    Future<bool> acceptsRange(int start, int end) async {
      try {
        final req = await client.getUrl(Uri.parse(audio.url));
        req.headers.set(HttpHeaders.rangeHeader, 'bytes=$start-$end');
        final res = await req.close().timeout(const Duration(seconds: 5));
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
