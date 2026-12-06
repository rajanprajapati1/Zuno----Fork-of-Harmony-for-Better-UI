import 'dart:async';
import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:zuno/models/hm_streaming_data.dart';
import 'package:zuno/services/audio_handler.dart';

class _TestAudioHandler extends MyAudioHandler {
  final requests = <(String, bool)>[];
  final resolutions = <Completer<HMStreamingData>>[];

  @override
  Future<HMStreamingData> checkNGetUrl(
    String songId, {
    bool generateNewUrl = false,
    bool offlineReplacementUrl = false,
  }) {
    requests.add((songId, generateNewUrl));
    final resolution = Completer<HMStreamingData>();
    resolutions.add(resolution);
    return resolution.future;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory directory;
  late _TestAudioHandler handler;
  const songA = MediaItem(id: 'GX9x62kFsVU', title: 'Gehra Hua');
  const songB = MediaItem(id: 'lGO21pNVLK8', title: 'Second track');
  const rejected = 'Song is unplayable';

  Future<void> start(MediaItem song) =>
      handler.customAction('setSourceNPlay', {'mediaItem': song});

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('zuno-audio-test');
    Hive.init(directory.path);
    await Hive.openBox('AppPrefs');
    handler = _TestAudioHandler();
  });

  tearDown(() async {
    await handler.customAction('dispose');
    await Hive.close();
    await directory.delete(recursive: true);
  });

  test('Play with an empty queue leaves playback idle', () async {
    await handler.play();

    expect(handler.requests, isEmpty);
    expect(
        handler.playbackState.value.processingState, AudioProcessingState.idle);
  });

  test('Play during resolution reuses the request and retries after failure',
      () async {
    final first = start(songA);
    await handler.play();
    await handler.play();

    expect(handler.requests, [(songA.id, false)]);
    expect(handler.playbackState.value.processingState,
        AudioProcessingState.loading);

    handler.resolutions.single.complete(
      HMStreamingData(playable: false, statusMSG: rejected),
    );
    await first;

    final retry = handler.play();
    await Future<void>.delayed(Duration.zero);
    expect(handler.requests, [(songA.id, false), (songA.id, true)]);
    handler.resolutions.last.complete(
      HMStreamingData(playable: false, statusMSG: rejected),
    );
    await retry;

    expect(handler.playbackState.value.processingState,
        AudioProcessingState.error);
    expect(handler.playbackState.value.errorMessage, rejected);
    expect(handler.playbackState.value.playing, isFalse);
  });

  test('an older selection at the same queue index cannot replace the new one',
      () async {
    final first = start(songA);
    await Future<void>.delayed(Duration.zero);
    final second = start(songB);
    await Future<void>.delayed(Duration.zero);

    handler.resolutions.first.complete(
      HMStreamingData(playable: false, statusMSG: rejected),
    );
    await first;
    expect(handler.mediaItem.value?.id, songB.id);
    expect(handler.playbackState.value.processingState,
        AudioProcessingState.loading);

    handler.resolutions.last.complete(
      HMStreamingData(playable: false, statusMSG: 'networkError'),
    );
    await second;
    expect(handler.playbackState.value.errorMessage, 'networkError');
  });

  test('an unexpected resolution failure retries once and exits loading',
      () async {
    final first = start(songA);
    await Future<void>.delayed(Duration.zero);
    handler.resolutions.first.completeError(StateError('Resolver failed'));
    await Future<void>.delayed(Duration.zero);

    expect(handler.requests, [(songA.id, false), (songA.id, true)]);
    handler.resolutions.last.completeError(StateError('Resolver failed again'));
    await first;

    expect(handler.playbackState.value.processingState,
        AudioProcessingState.error);
    expect(handler.playbackState.value.playing, isFalse);
  });
  test('a looping queue tries each unplayable song once', () async {
    handler.queueLoopModeEnabled = true;
    await handler.updateQueue([songA, songB]);
    final first = handler.skipToQueueItem(0);
    await Future<void>.delayed(Duration.zero);
    handler.resolutions.first.complete(
      HMStreamingData(playable: false, statusMSG: rejected),
    );
    await Future<void>.delayed(Duration.zero);

    expect(handler.requests, [(songA.id, false), (songB.id, false)]);
    expect(handler.mediaItem.value?.id, songB.id);
    handler.resolutions.last.complete(
      HMStreamingData(playable: false, statusMSG: rejected),
    );
    await first;

    expect(handler.requests, hasLength(2));
    expect(handler.playbackState.value.processingState,
        AudioProcessingState.error);
  });

  test('networkError stops on current track without skipping queue', () async {
    await handler.updateQueue([songA, songB]);
    final first = handler.skipToQueueItem(0);
    await Future<void>.delayed(Duration.zero);

    handler.resolutions.first.complete(
      HMStreamingData(playable: false, statusMSG: 'networkError'),
    );
    await first;

    expect(handler.requests, [(songA.id, false)]);
    expect(handler.mediaItem.value?.id, songA.id);
    expect(handler.playbackState.value.processingState,
        AudioProcessingState.error);
    expect(handler.playbackState.value.errorMessage, 'networkError');
  });

  test('rapid switching cancels earlier loads and keeps the final track',
      () async {
    const songC = MediaItem(id: 'kJQP7kiw5Fk', title: 'Third track');
    await handler.updateQueue([songA, songB, songC]);

    final f1 = handler.skipToQueueItem(0);
    await Future<void>.delayed(Duration.zero);
    final f2 = handler.skipToQueueItem(1);
    await Future<void>.delayed(Duration.zero);
    final f3 = handler.skipToQueueItem(2);
    await Future<void>.delayed(Duration.zero);

    handler.resolutions[0]
        .complete(HMStreamingData(playable: false, statusMSG: rejected));
    handler.resolutions[1]
        .complete(HMStreamingData(playable: false, statusMSG: rejected));
    handler.resolutions[2]
        .complete(HMStreamingData(playable: false, statusMSG: 'networkError'));

    await Future.wait([f1, f2, f3]);

    expect(handler.mediaItem.value?.id, songC.id);
    expect(handler.currentIndex, 2);
    expect(handler.playbackState.value.errorMessage, 'networkError');
  });

  test('shuffle mode with empty shuffledQueue does not crash on next or prev',
      () async {
    handler.shuffleModeEnabled = true;
    await handler.updateQueue([songA, songB]);
    handler.currentIndex = 0;

    final nextFuture = handler.skipToNext();
    await Future<void>.delayed(Duration.zero);
    expect(handler.shuffledQueue, hasLength(2));
    expect(handler.currentIndex, 1);
    handler.resolutions.last.complete(
      HMStreamingData(playable: false, statusMSG: 'networkError'),
    );
    await nextFuture;

    handler.shuffledQueue.clear();
    handler.currentShuffleIndex = 0;
    final prevFuture = handler.skipToPrevious();
    await Future<void>.delayed(Duration.zero);
    expect(handler.shuffledQueue, hasLength(2));
    if (handler.resolutions.length > 1) {
      handler.resolutions.last.complete(
        HMStreamingData(playable: false, statusMSG: 'networkError'),
      );
    }
    await prevFuture;
  });

  test('queue mutations (remove, reorder, clear) stay within bounds', () async {
    await handler.updateQueue([songA, songB]);
    handler.currentIndex = 1;
    await handler.setShuffleMode(AudioServiceShuffleMode.all);

    // Removing a non-existent item leaves indices intact.
    const missing = MediaItem(id: 'missing', title: 'Missing');
    await handler.removeQueueItem(missing);
    expect(handler.queue.value, hasLength(2));
    expect(handler.currentIndex, 1);

    // Reorder out of bounds is safely ignored.
    await handler.customAction('reorderQueue', {'oldIndex': 5, 'newIndex': 0});
    expect(handler.queue.value, hasLength(2));

    // Clear queue keeps only the current song at index 0.
    await handler.customAction('clearQueue');
    expect(handler.queue.value.map((e) => e.id).toList(), [songB.id]);
    expect(handler.currentIndex, 0);
    expect(handler.shuffledQueue, [songB.id]);
  });

  test('stop during in-flight resolution cancels loading cleanly', () async {
    final load = start(songA);
    await Future<void>.delayed(Duration.zero);
    expect(handler.isSongLoading, isTrue);

    await handler.stop();
    expect(handler.isSongLoading, isFalse);

    handler.resolutions.single.complete(
      HMStreamingData(playable: false, statusMSG: rejected),
    );
    await load;
    expect(handler.isSongLoading, isFalse);
  });

  test('consecutive unplayable tracks stop after 3 skips instead of hanging',
      () async {
    const songC = MediaItem(id: 'kJQP7kiw5Fk', title: 'Third track');
    const songD = MediaItem(id: '5Eqb_-j3FDA', title: 'Fourth track');
    const songE = MediaItem(id: '9bZkp7q19f0', title: 'Fifth track');
    await handler.updateQueue([songA, songB, songC, songD, songE]);

    final future = handler.skipToQueueItem(0);
    for (var i = 0; i < 3; i++) {
      await Future<void>.delayed(Duration.zero);
      handler.resolutions[i]
          .complete(HMStreamingData(playable: false, statusMSG: rejected));
    }
    await future;

    expect(handler.requests, hasLength(3));
    expect(handler.playbackState.value.processingState,
        AudioProcessingState.error);
  });
}
