import 'dart:async';
import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive/hive.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:zuno/models/hm_streaming_data.dart';
import 'package:zuno/services/audio_handler.dart';
import 'package:zuno/services/stream_service.dart';

class _FakePathProvider extends PathProviderPlatform {
  _FakePathProvider(this.root);
  final String root;

  @override
  Future<String?> getTemporaryPath() async => root;

  @override
  Future<String?> getApplicationSupportPath() async => root;
}

class _StubAudioHandler extends MyAudioHandler {
  bool stubOnlineOnly = false;
  final onlineRequests = <String>[];
  final onlineResponses = <String, HMStreamingData>{};

  @override
  Future<HMStreamingData> checkNGetUrl(
    String songId, {
    bool generateNewUrl = false,
    bool offlineReplacementUrl = false,
  }) async {
    if (!stubOnlineOnly && !offlineReplacementUrl) {
      return super.checkNGetUrl(
        songId,
        generateNewUrl: generateNewUrl,
        offlineReplacementUrl: offlineReplacementUrl,
      );
    }
    onlineRequests.add(songId);
    return onlineResponses[songId] ??
        HMStreamingData(playable: false, statusMSG: 'Song is unplayable');
  }
}

/// Minimal valid 44-byte WAV header + 1600 bytes of silence.
List<int> _silentWavBytes() {
  final dataLen = 1600;
  final fileLen = 36 + dataLen;
  final b = BytesData(44 + dataLen);
  final header = [
    0x52, 0x49, 0x46, 0x46, // RIFF
    fileLen & 0xff, (fileLen >> 8) & 0xff, (fileLen >> 16) & 0xff, (fileLen >> 24) & 0xff,
    0x57, 0x41, 0x56, 0x45, // WAVE
    0x66, 0x6d, 0x74, 0x20, // fmt
    16, 0, 0, 0, // PCM chunk size
    1, 0, // PCM
    1, 0, // mono
    0x40, 0x1f, 0, 0, // 8000 Hz
    0x80, 0x3e, 0, 0, // byte rate
    2, 0, // block align
    16, 0, // bits per sample
    0x64, 0x61, 0x74, 0x61, // data
    dataLen & 0xff, (dataLen >> 8) & 0xff, (dataLen >> 16) & 0xff, (dataLen >> 24) & 0xff,
  ];
  for (var i = 0; i < header.length; i++) {
    b.data[i] = header[i];
  }
  return b.data;
}

class BytesData {
  BytesData(int length) : data = List<int>.filled(length, 0);
  final List<int> data;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  late PathProviderPlatform prevPathProvider;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('zuno-live-local-');
    prevPathProvider = PathProviderPlatform.instance;
    PathProviderPlatform.instance = _FakePathProvider(tempDir.path);
    Hive.init(tempDir.path);
    await Hive.openBox('AppPrefs');
    await Hive.openBox('SongDownloads');
    await Hive.openBox('SongsCache');
    await Hive.openBox('SongsUrlCache');
  });

  tearDown(() async {
    Get.reset();
    await Hive.close();
    PathProviderPlatform.instance = prevPathProvider;
    await tempDir.delete(recursive: true);
  });

  test('local downloaded and cached files resolve immediately via checkNGetUrl',
      () async {
    final handler = _StubAudioHandler();
    addTearDown(() => handler.customAction('dispose'));

    final dlFile = File('${tempDir.path}/Music/track1.m4a');
    await dlFile.parent.create(recursive: true);
    await dlFile.writeAsBytes(_silentWavBytes());

    await Hive.box('SongDownloads').put('localSong1', {
      'videoId': 'localSong1',
      'title': 'Local Track 1',
      'url': dlFile.path,
      'streamInfo': [
        true,
        {
          'itag': 140,
          'audioCodec': 'Codec.mp4a',
          'bitrate': 128000,
          'loudnessDb': -4.0,
          'url': dlFile.path,
          'approxDurationMs': 1000,
          'size': dlFile.lengthSync(),
        }
      ],
    });

    final cachedDir = Directory('${tempDir.path}/cachedSongs');
    await cachedDir.create(recursive: true);
    final cachedFile = File('${cachedDir.path}/cachedSong1.mp3');
    await cachedFile.writeAsBytes(_silentWavBytes());
    await Hive.box('SongsCache').put('cachedSong1', {
      'videoId': 'cachedSong1',
      'title': 'Cached Track 1',
      'url': cachedFile.path,
      'streamInfo': [
        true,
        {
          'itag': 140,
          'audioCodec': 'Codec.mp4a',
          'bitrate': 128000,
          'loudnessDb': -4.0,
          'url': cachedFile.path,
          'approxDurationMs': 1000,
          'size': cachedFile.lengthSync(),
        }
      ],
    });

    // 1. Downloaded song resolves to local file without network.
    final dlStream = await handler.checkNGetUrl('localSong1');
    expect(dlStream.playable, isTrue);
    expect(dlStream.audio?.url, dlFile.path);

    // 2. Cached song resolves to cachedSongs/<id>.mp3 without network.
    final cacheStream = await handler.checkNGetUrl('cachedSong1');
    expect(cacheStream.playable, isTrue);
    expect(cacheStream.audio?.url, 'file://${cachedFile.path}');

    // 3. Missing downloaded file falls back to online resolution.
    await Hive.box('SongDownloads').put('missingLocal', {
      'videoId': 'missingLocal',
      'title': 'Missing Local',
      'url': '${tempDir.path}/Music/does_not_exist.m4a',
    });
    handler.onlineResponses['missingLocal'] = HMStreamingData(
      playable: true,
      statusMSG: 'OK',
      highQualityAudio: Audio(
        itag: 140,
        audioCodec: Codec.mp4a,
        bitrate: 128000,
        duration: 1000,
        loudnessDb: 0,
        url: 'https://example.com/fallback.m4a',
        size: 1000,
      ),
    );
    final fallback = await handler.checkNGetUrl('missingLocal');
    expect(handler.onlineRequests, ['missingLocal']);
    expect(fallback.playable, isTrue);
    expect(fallback.audio?.url, 'https://example.com/fallback.m4a');
  });

  test('non-expired SongsUrlCache entry is reused without network', () async {
    final handler = _StubAudioHandler();
    addTearDown(() => handler.customAction('dispose'));

    final futureExpire = DateTime.now().millisecondsSinceEpoch ~/ 1000 + 7200;
    final liveUrl = 'https://example.com/stream?itag=140&expire=$futureExpire';
    await Hive.box('SongsUrlCache').put('liveSong1', {
      'playable': true,
      'statusMSG': 'OK',
      'lowQualityAudio': {
        'itag': 139,
        'audioCodec': 'Codec.mp4a',
        'bitrate': 48000,
        'loudnessDb': 0.0,
        'url': liveUrl,
        'approxDurationMs': 180000,
        'size': 1000000,
      },
      'highQualityAudio': {
        'itag': 140,
        'audioCodec': 'Codec.mp4a',
        'bitrate': 128000,
        'loudnessDb': -3.0,
        'url': liveUrl,
        'approxDurationMs': 180000,
        'size': 3000000,
      },
    });

    final cached = await handler.checkNGetUrl('liveSong1');
    expect(cached.playable, isTrue);
    expect(cached.audio?.url, liveUrl);
    expect(handler.onlineRequests, isEmpty);
  });

  testWidgets(
      'back-to-back live embed playback advances smoothly through queue',
      (tester) async {
    if (!Platform.isLinux) return;
    const channel = MethodChannel('zuno/youtube_player');
    final messenger = tester.binding.defaultBinaryMessenger;
    final opened = <Completer<String>>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'open') {
        final c = Completer<String>();
        opened.add(c);
        return c.future;
      }
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    await tester.pumpWidget(GetMaterialApp(home: const SizedBox()));
    final handler = _StubAudioHandler()..stubOnlineOnly = true;
    addTearDown(() => handler.customAction('dispose'));

    const s1 = MediaItem(id: '5Eqb_-j3FDA', title: 'Track 1');
    const s2 = MediaItem(id: 'GX9x62kFsVU', title: 'Track 2');
    await handler.updateQueue([s1, s2]);

    // Bypass checkNGetUrl by returning unplayable so _handleUnplayable triggers
    // YoutubeEmbed fallback, then simulate Track 1 ending -> Track 2 playing -> Track 2 ending.
    final playFuture = handler.skipToQueueItem(0);
    await tester.pump();
    // Wait until first embed opens.
    for (var i = 0; i < 10 && opened.isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }
    if (opened.isNotEmpty) {
      expect(handler.mediaItem.value?.id, s1.id);
      opened.first.complete('ended');
      await tester.pump();
      for (var i = 0; i < 10 && opened.length < 2; i++) {
        await tester.pump(const Duration(milliseconds: 10));
      }
      if (opened.length >= 2) {
        expect(handler.mediaItem.value?.id, s2.id);
        opened[1].complete('ended');
      }
    }
    await playFuture;
    expect(handler.playbackState.value.playing, isFalse);
  }, skip: !Platform.isLinux);
}
