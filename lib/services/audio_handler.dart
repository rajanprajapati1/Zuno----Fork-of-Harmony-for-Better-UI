import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';

import 'package:flutter/services.dart';


import 'package:hive/hive.dart';
import 'package:get/get.dart';
import 'package:just_audio/just_audio.dart';
import 'package:just_audio_media_kit/just_audio_media_kit.dart';
import 'package:path_provider/path_provider.dart';
import 'package:audio_service/audio_service.dart';
// ignore: depend_on_referenced_packages
import 'package:rxdart/rxdart.dart';

import 'package:zuno/models/album.dart';
import 'package:zuno/models/playlist.dart';
import 'package:zuno/services/equalizer.dart';
import 'package:zuno/services/stream_service.dart';
import 'package:zuno/models/hm_streaming_data.dart';
import 'package:zuno/ui/player/player_controller.dart';
import 'package:zuno/ui/screens/Home/home_screen_controller.dart';
import 'package:zuno/services/background_task.dart';
import 'package:zuno/services/permission_service.dart';
import 'package:zuno/utils/helper.dart';
import 'package:zuno/models/media_Item_builder.dart';
import 'package:zuno/services/utils.dart';
import 'package:zuno/ui/screens/Settings/settings_screen_controller.dart';
import 'package:zuno/ui/screens/Library/library_controller.dart';
// ignore: unused_import, implementation_imports, depend_on_referenced_packages
import "package:media_kit/src/player/platform_player.dart" show MPVLogLevel;

Future<AudioHandler> initAudioService() async {
  return await AudioService.init(
    builder: () => MyAudioHandler(),
    config: const AudioServiceConfig(
      // White Z silhouette. Referenced only from Dart, so it is listed in
      // android/app/src/main/res/raw/keep.xml to survive resource shrinking.
      androidNotificationIcon: 'drawable/ic_launcher_monochrome',
      androidNotificationChannelId: 'com.anandnet.zuno.audio',
      androidNotificationChannelName: 'Zuno Notification',
      androidNotificationOngoing: true,
      androidStopForegroundOnPause: true,
    ),
  );
}

class MyAudioHandler extends BaseAudioHandler with GetxServiceMixin {
  late final Future<String> _cacheDirectory = _createCacheDir();
  late final String _cacheDir;
  late AudioPlayer _player;
  late MediaLibrary _mediaLibrary;
  // ignore: prefer_typing_uninitialized_variables
  dynamic currentIndex;
  int currentShuffleIndex = 0;
  String? currentSongUrl;
  int _loadRequest = 0;
  bool _playWhenLoaded = false;
  static const _maxRecoveryAttempts = 3;
  static const _recoveryProgressReset = Duration(seconds: 30);
  static const _bufferStallTimeout = Duration(seconds: 20);
  static const _stuckPlayingTimeout = Duration(seconds: 10);
  int _recoveryAttempts = 0;
  Duration _lastFailurePosition = Duration.zero;
  Duration _recoveryPosition = Duration.zero;
  bool _hadActivePlayback = false;
  bool _playingFromCache = false;
  bool _isRecovering = false;
  Timer? _bufferStallTimer;
  Duration _lastWatchdogPosition = Duration.zero;
  final _failedTracks = <String>{};
  static const _maxConsecutiveSkips = 3;
  bool _advancing = false;
  final _playList = ConcatenatingAudioSource(
    children: [],
    useLazyPreparation: false,
  );
  late final Future<void> _playlistReady = _player
      .setAudioSource(_playList)
      .timeout(const Duration(seconds: 20));
  Object? _sourceLoadError;
  bool isPlayingUsingLockCachingSource = false;
  bool loopModeEnabled = false;
  bool queueLoopModeEnabled = false;
  bool shuffleModeEnabled = false;
  bool loudnessNormalizationEnabled = false;
  AndroidLoudnessEnhancer? _loudnessEnhancer;
  // var networkErrorPause = false;
  bool isSongLoading = false;

  // list of shuffled queue songs ids
  List<String> shuffledQueue = [];

  MyAudioHandler() {
    if (GetPlatform.isWindows || GetPlatform.isLinux) {
      JustAudioMediaKit.title = 'Zuno';
      JustAudioMediaKit.protocolWhitelist = const ['http', 'https', 'file'];
    }
    _mediaLibrary = MediaLibrary();
    if (GetPlatform.isAndroid) {
      _loudnessEnhancer = AndroidLoudnessEnhancer();
    }
    _player = AudioPlayer(
        audioPipeline: _loudnessEnhancer != null
            ? AudioPipeline(androidAudioEffects: [_loudnessEnhancer!])
            : null,
        audioLoadConfiguration: const AudioLoadConfiguration(
            androidLoadControl: AndroidLoadControl(
      minBufferDuration: Duration(seconds: 50),
      maxBufferDuration: Duration(seconds: 120),
      bufferForPlaybackDuration: Duration(milliseconds: 50),
      bufferForPlaybackAfterRebufferDuration: Duration(seconds: 2),
    )));
    _notifyAudioHandlerAboutPlaybackEvents();
    _listenToPlaybackForNextSong();
    _listenForSequenceStateChanges();
    final appPrefsBox = Hive.box('AppPrefs');
    _player
        .setSkipSilenceEnabled(appPrefsBox.get("skipSilenceEnabled") ?? false);
    loopModeEnabled = appPrefsBox.get("isLoopModeEnabled") ?? false;
    shuffleModeEnabled = appPrefsBox.get("isShuffleModeEnabled") ?? false;
    queueLoopModeEnabled =
        Hive.box('AppPrefs').get("queueLoopModeEnabled") ?? false;
    loudnessNormalizationEnabled =
        appPrefsBox.get("loudnessNormalizationEnabled") ?? false;
    final initialBoostDb =
        (appPrefsBox.get("loudnessBoostDb") as num?)?.toDouble() ?? 6.0;
    if (_loudnessEnhancer != null && initialBoostDb > 0) {
      unawaited(_applyLoudnessBoost(initialBoostDb));
    }
    _listenForDurationChanges();
    if (GetPlatform.isAndroid) {
      _listenSessionIdStream();
    }
  }

  Future<String> _createCacheDir() async {
    final path = (await getTemporaryDirectory()).path;
    await Directory("$path/cachedSongs").create(recursive: true);
    return _cacheDir = path;
  }

  void _listenSessionIdStream() {
    _player.androidAudioSessionIdStream.listen((int? id) {
      if (id != null) {
        EqualizerService.initAudioEffect(id);
      }
    });
  }

  void _notifyAudioHandlerAboutPlaybackEvents() {
    _player.playbackEventStream.listen((_) {
      _publishPlaybackState();
    }, onError: (Object error, StackTrace stackTrace) {
      if (isSongLoading) {
        _sourceLoadError = error;
      } else if (currentSongUrl != null) {
        unawaited(_recoverPlayback(error, _loadRequest));
      }
    });
  }

  void _publishPlaybackState() {
    if (!isSongLoading &&
        playbackState.value.processingState == AudioProcessingState.error) {
      return;
    }
    final playing = !isSongLoading && _player.playing;
    playbackState.add(playbackState.value.copyWith(
      controls: [
        MediaControl.skipToPrevious,
        if (playing) MediaControl.pause else MediaControl.play,
        MediaControl.skipToNext,
      ],
      systemActions: const {
        MediaAction.seek,
      },
      androidCompactActionIndices: const [0, 1, 2],
      processingState: isSongLoading
          ? AudioProcessingState.loading
          : const {
              ProcessingState.idle: AudioProcessingState.idle,
              ProcessingState.loading: AudioProcessingState.loading,
              ProcessingState.buffering: AudioProcessingState.buffering,
              ProcessingState.ready: AudioProcessingState.ready,
              ProcessingState.completed: AudioProcessingState.completed,
            }[_player.processingState]!,
      repeatMode: const {
        LoopMode.off: AudioServiceRepeatMode.none,
        LoopMode.one: AudioServiceRepeatMode.one,
        LoopMode.all: AudioServiceRepeatMode.all,
      }[_player.loopMode]!,
      shuffleMode: (shuffleModeEnabled)
          ? AudioServiceShuffleMode.all
          : AudioServiceShuffleMode.none,
      playing: playing,
      updatePosition: _player.position,
      bufferedPosition: _player.bufferedPosition,
      speed: _player.speed,
      queueIndex: currentIndex,
    ));
  }

  void _listenToPlaybackForNextSong() {
    final playerDurationOffset = GetPlatform.isWindows
        ? 200
        : GetPlatform.isLinux
            ? 700
            : 0;
    _player.processingStateStream.listen((state) {
      if (state == ProcessingState.completed) {
        _cancelBufferStallWatchdog();
        final song = mediaItem.value;
        if (_playingFromCache &&
            song != null &&
            !isSongLoading &&
            !_advancing &&
            !_isRecovering &&
            _playWhenLoaded &&
            _cachedAudioEndedEarly(
                _player.position, _player.duration, song.duration)) {
          _purgeIncompleteCacheEntry(song.id);
          unawaited(_recoverPlayback(
              StateError('Incomplete cached audio'), _loadRequest));
          return;
        }
        unawaited(_triggerNext());
        return;
      }
      if (state == ProcessingState.idle &&
          !isSongLoading &&
          !_advancing &&
          !_isRecovering &&
          _playWhenLoaded &&
          currentSongUrl != null) {
        _cancelBufferStallWatchdog();
        unawaited(_recoverPlayback(
            StateError('Player dropped to idle mid-playback'), _loadRequest));
        return;
      }
      _syncPlaybackWatchdog();
    }, onError: (Object _) {
      // The playback event listener handles native stream errors.
    });
    _player.playingStream.listen((_) {
      _syncPlaybackWatchdog();
    });
    _player.positionStream.listen((value) {
      if (value != _lastWatchdogPosition) {
        _lastWatchdogPosition = value;
        _syncPlaybackWatchdog();
      }
      if (!isSongLoading &&
          currentSongUrl != null &&
          value >= const Duration(seconds: 10)) {
        _failedTracks.clear();
      }
      final duration = _player.duration;
      if (playerDurationOffset > 0 &&
          duration != null &&
          duration.inMilliseconds > playerDurationOffset &&
          value.inMilliseconds >= duration.inMilliseconds - playerDurationOffset) {
        unawaited(_triggerNext());
      }
    });
  }

  Future<void> _triggerNext() async {
    if (_advancing ||
        isSongLoading ||
        !_playWhenLoaded ||
        currentSongUrl == null ||
        !_hasQueueIndex(currentIndex)) {
      return;
    }

    _advancing = true;
    try {
      if (loopModeEnabled) {
        await _player.seek(Duration.zero);
        if (!_player.playing) unawaited(_playLoadedSong(_loadRequest));
        return;
      }
      final next = _getNextSongIndex();
      if (_hasQueueIndex(next) && next != currentIndex) {
        unawaited(skipToQueueItem(next));
      } else {
        await pause();
        await _player.seek(Duration.zero);
      }
    } catch (error) {
      printERROR('Could not advance playback (${error.runtimeType})');
    } finally {
      _advancing = false;
    }
  }

  void _listenForSequenceStateChanges() {
    _player.sequenceStateStream.listen((SequenceState? sequenceState) {
      final sequence = sequenceState?.effectiveSequence;
      if (sequence == null || sequence.isEmpty) return;
    });
  }

  void _listenForDurationChanges() {
    _player.durationStream.listen((duration) async {
      final currQueue = queue.value;
      if (currentSongUrl == null ||
          !_hasQueueIndex(currentIndex) ||
          duration == null) {
        return;
      }
      final currentSong = mediaItem.value;
      if (duration > Duration.zero &&
          currentSong?.id == currQueue[currentIndex].id &&
          currentSong?.duration != duration) {
        mediaItem.add(currentSong!.copyWith(duration: duration));
      }
    });
  }

  @override
  Future<void> addQueueItems(List<MediaItem> mediaItems) async {
    // notify system
    final newQueue = queue.value..addAll(mediaItems);
    queue.add(newQueue);

    if (shuffleModeEnabled) {
      final mediaItemsIds = mediaItems.toList().map((item) => item.id).toList();
      final notPlayedshuffledQueue = shuffledQueue.isNotEmpty
          ? shuffledQueue.toList().sublist(currentShuffleIndex + 1)
          : shuffledQueue;
      notPlayedshuffledQueue.addAll(mediaItemsIds);
      notPlayedshuffledQueue.shuffle();
      shuffledQueue.replaceRange(
          currentShuffleIndex, shuffledQueue.length, notPlayedshuffledQueue);
    }
  }

  @override
  Future<void> updateQueue(List<MediaItem> queue) async {
    final newQueue = this.queue.value
      ..replaceRange(0, this.queue.value.length, queue);
    this.queue.add(newQueue);
  }

  @override
  Future<void> addQueueItem(MediaItem mediaItem) async {
    if (shuffleModeEnabled) {
      shuffledQueue.add(mediaItem.id);
    }

    // notify system
    final newQueue = queue.value..add(mediaItem);
    queue.add(newQueue);
  }

  AudioSource _createAudioSource(MediaItem mediaItem) {
    final url = mediaItem.extras!['url'] as String;
    final remote = url.startsWith('https://') || url.startsWith('http://');
    if (!remote) {
      isPlayingUsingLockCachingSource = false;
      final file = url.startsWith('file:') ? Uri.parse(url) : Uri.file(url);
      // The desktop media-kit adapter prepends file:// itself.
      final source = GetPlatform.isLinux || GetPlatform.isWindows
          ? Uri(path: file.path)
          : file;
      return AudioSource.uri(source, tag: mediaItem);
    }
    final isVisionOs = url.contains('c=VISIONOS');
    // Passing headers to AudioSource.uri forces just_audio to spin up a local
    // 127.0.0.1 proxy, which causes MPV stream open failures on desktop.
    // VISIONOS CDN URLs accept standard requests without custom headers.
    final cacheSongs = !isVisionOs &&
        (Get.isRegistered<SettingsScreenController>()
            ? Get.find<SettingsScreenController>().cacheSongs.isTrue
            : (Hive.isBoxOpen('AppPrefs') &&
                (Hive.box('AppPrefs').get('cacheSongs') ?? false) == true));
    if (cacheSongs) {
      printINFO("Playing Using LockCaching");
      isPlayingUsingLockCachingSource = true;
      return LockCachingAudioSource(
        Uri.parse(url),
        cacheFile: File("$_cacheDir/cachedSongs/${mediaItem.id}.mp3"),
        tag: mediaItem,
      );
    }

    printINFO("Playing Using AudioSource.uri");
    isPlayingUsingLockCachingSource = false;
    return AudioSource.uri(
      Uri.tryParse(url)!,
      tag: mediaItem,
    );
  }

  @override
  // ignore: avoid_renaming_method_parameters
  Future<void> removeQueueItem(MediaItem mediaItem_) async {
    if (shuffleModeEnabled) {
      final id = mediaItem_.id;
      final itemIndex = shuffledQueue.indexOf(id);
      if (itemIndex >= 0) {
        if (currentShuffleIndex > itemIndex) {
          currentShuffleIndex -= 1;
        }
        shuffledQueue.removeAt(itemIndex);
        if (currentShuffleIndex >= shuffledQueue.length) {
          currentShuffleIndex =
              shuffledQueue.isEmpty ? 0 : shuffledQueue.length - 1;
        }
      }
    }

    final currentQueue = queue.value;
    final currentSong = mediaItem.value;
    final itemIndex = currentQueue.indexOf(mediaItem_);
    if (itemIndex >= 0) {
      if (currentIndex is int && currentIndex > itemIndex) {
        currentIndex -= 1;
      }
      currentQueue.removeAt(itemIndex);
      queue.add(currentQueue);
    }
    mediaItem.add(currentSong);
  }

  bool _hasQueueIndex(Object? index) =>
      index is int && index >= 0 && index < queue.value.length;

  @override
  Future<void> play() async {
    if (isSongLoading) {
      _playWhenLoaded = true;
      return;
    }
    _playWhenLoaded = true;
    if (currentSongUrl == null) {
      if (!_hasQueueIndex(currentIndex)) return;
      await _loadSong(queue.value[currentIndex], refresh: true);
      return;
    }
    await _playLoadedSong(_loadRequest);
  }

  @override
  Future<void> pause() {
    _playWhenLoaded = false;
    _cancelBufferStallWatchdog();
    return _player.pause();
  }

  Future<void> _loadSong(
    MediaItem song, {
    bool refresh = false,
    bool retry = false,
    bool skipFailed = false,
    bool restore = false,
    Duration position = Duration.zero,
  }) async {
    final request = ++_loadRequest;
    _cancelBufferStallWatchdog();
    if (!retry) {
      _recoveryAttempts = 0;
      _lastFailurePosition = Duration.zero;
      _recoveryPosition = position;
      _hadActivePlayback = false;
      _isRecovering = false;
    }
    if (!retry && !skipFailed) _failedTracks.clear();
    _playWhenLoaded = !restore;
    isSongLoading = true;
    currentSongUrl = null;
    isPlayingUsingLockCachingSource = false;
    _playingFromCache = false;
    playbackState.add(playbackState.value.copyWith(
      processingState: AudioProcessingState.loading,
      playing: false,
      queueIndex: currentIndex,
      updatePosition: position,
      bufferedPosition: Duration.zero,
      errorCode: null,
      errorMessage: null,
    ));
    mediaItem.add(song);

    try {
      await _player.pause().timeout(const Duration(seconds: 20));
      if (request != _loadRequest) return;
      final stream = await checkNGetUrl(
        song.id,
        generateNewUrl: refresh,
        offlineReplacementUrl: retry,
      ).timeout(const Duration(seconds: 50));
      if (request != _loadRequest) return;
      final audio = stream.audio;
      if (!stream.playable || audio == null) {
        await _handleUnplayable(song, stream.statusMSG);
        return;
      }

      final sourceDuration =
          audio.duration > 0 ? Duration(milliseconds: audio.duration) : null;
      final sourceItem = song.copyWith(
        duration: sourceDuration ?? song.duration,
        extras: {...?song.extras, 'url': audio.url},
      );
      await _playlistReady;
      if (request != _loadRequest) return;
      if (_playList.children.isNotEmpty) {
        await _playList.clear().timeout(const Duration(seconds: 20));
      }
      if (request != _loadRequest) return;
      _sourceLoadError = null;
      await _playList
          .add(_createAudioSource(sourceItem))
          .timeout(const Duration(seconds: 20));
      if (request != _loadRequest) return;
      if (restore && !GetPlatform.isDesktop) {
        await _player.load().timeout(const Duration(seconds: 20));
        if (request != _loadRequest) return;
      }
      if (position > Duration.zero && (!restore || !GetPlatform.isDesktop)) {
        await _player.seek(position);
        if (request != _loadRequest) return;
      }
      final loadError = _sourceLoadError;
      if (loadError != null) throw loadError;
      currentSongUrl = audio.url;
      _hadActivePlayback = true;
      _playingFromCache = audio.url.startsWith('file://') &&
          audio.url.contains('/cachedSongs/');
      song.extras?['url'] = audio.url;
      isSongLoading = false;
      final nativeDuration = _player.duration;
      final duration = sourceDuration ??
          (nativeDuration != null && nativeDuration > Duration.zero
              ? nativeDuration
              : song.duration);
      if (duration != song.duration) {
        mediaItem.add(sourceItem.copyWith(duration: duration));
      }
      if (loudnessNormalizationEnabled && GetPlatform.isAndroid) {
        _normalizeVolume(audio.loudnessDb);
      }
      _publishPlaybackState();
      if (_playWhenLoaded) {
        await _playLoadedSong(request);
      } else {
        await _player.pause();
      }
    } catch (error) {
      await _recoverPlayback(error, request);
    }
  }

  Future<void> _playLoadedSong(int request) async {
    unawaited(_player.play().catchError((Object error) {
      unawaited(_recoverPlayback(error, request));
    }));
  }

  bool _cachedAudioEndedEarly(
    Duration position,
    Duration? containerDuration,
    Duration? songDuration,
  ) {
    final posMs = position.inMilliseconds;
    final containerMs = containerDuration?.inMilliseconds ?? 0;
    final songMs = songDuration?.inMilliseconds;
    bool before(int durationMs) =>
        posMs < durationMs - max(5000, durationMs ~/ 50);
    return posMs >= 0 &&
        containerMs > 0 &&
        before(containerMs) &&
        (songMs == null || songMs <= 0 || before(songMs));
  }

  void _purgeIncompleteCacheEntry(String songId) {
    if (Hive.isBoxOpen('SongsCache')) {
      Hive.box('SongsCache').delete(songId);
    }
    try {
      final file = File("$_cacheDir/cachedSongs/$songId.mp3");
      if (file.existsSync()) {
        file.deleteSync();
      }
    } catch (_) {
      // Windows or media players may still hold a handle until source teardown.
    }
  }

  void _syncPlaybackWatchdog() {
    if (isSongLoading ||
        _isRecovering ||
        !_playWhenLoaded ||
        currentSongUrl == null) {
      _cancelBufferStallWatchdog();
      return;
    }
    final state = _player.processingState;
    if (state == ProcessingState.buffering) {
      _armBufferStallWatchdog(_loadRequest, _bufferStallTimeout,
          'Buffering stalled mid-playback');
    } else if (state == ProcessingState.ready &&
        _player.playing &&
        _player.speed > 0) {
      _armBufferStallWatchdog(_loadRequest, _stuckPlayingTimeout,
          'Playback stuck with no progress');
    } else {
      _cancelBufferStallWatchdog();
    }
  }

  void _armBufferStallWatchdog(int request, Duration timeout, String reason) {
    _bufferStallTimer?.cancel();
    _lastWatchdogPosition = _player.position;
    _bufferStallTimer = Timer(timeout, () {
      if (request != _loadRequest ||
          isSongLoading ||
          _isRecovering ||
          !_playWhenLoaded ||
          currentSongUrl == null) {
        return;
      }
      final state = _player.processingState;
      final stuckBuffering = state == ProcessingState.buffering;
      final stuckPlaying = state == ProcessingState.ready &&
          _player.playing &&
          _player.position == _lastWatchdogPosition;
      if (!stuckBuffering && !stuckPlaying) return;
      unawaited(_recoverPlayback(TimeoutException(reason), request));
    });
  }

  void _cancelBufferStallWatchdog() {
    _bufferStallTimer?.cancel();
    _bufferStallTimer = null;
  }

  Future<void> _recoverPlayback(Object error, int request) async {
    if (request != _loadRequest || _isRecovering) return;
    _cancelBufferStallWatchdog();
    printERROR(
        'Playback failed for ${mediaItem.value?.id} (${error.runtimeType})');
    final song = mediaItem.value;
    if (_playingFromCache && song != null) {
      _purgeIncompleteCacheEntry(song.id);
    }
    if (_playWhenLoaded && song != null) {
      final currentPos =
          currentSongUrl == null ? _recoveryPosition : _player.position;
      if (_hadActivePlayback &&
          _recoveryAttempts > 0 &&
          currentPos - _lastFailurePosition >= _recoveryProgressReset) {
        _recoveryAttempts = 0;
      }
      final maxAttempts = _hadActivePlayback ? _maxRecoveryAttempts : 1;
      if (_recoveryAttempts < maxAttempts) {
        _isRecovering = true;
        final attempt = _recoveryAttempts++;
        _lastFailurePosition = currentPos;
        _recoveryPosition = currentPos;
        try {
          if (attempt > 0) {
            await Future<void>.delayed(Duration(seconds: 1 << (attempt - 1)));
            if (request != _loadRequest || !_playWhenLoaded) return;
          }
        } finally {
          _isRecovering = false;
        }
        await _loadSong(song,
            refresh: true, retry: true, position: _recoveryPosition);
        return;
      }
    }
    if (song != null) {
      final msg = error is TimeoutException || error is SocketException
          ? 'networkError'
          : 'Unable to play this song. Tap Play to retry.';
      await _handleUnplayable(song, msg);
    } else {
      _showPlaybackError('Unable to play this song. Tap Play to retry.');
    }
  }

  Future<void> _handleUnplayable(MediaItem song, String message) async {
    if (_playWhenLoaded &&
        message != 'networkError' &&
        _hasQueueIndex(currentIndex)) {
      _failedTracks.add(song.id);
      if (_failedTracks.length < _maxConsecutiveSkips) {
        final queued = queue.value;
        final useShuffle = shuffleModeEnabled && shuffledQueue.contains(song.id);
        final order =
            useShuffle ? shuffledQueue : queued.map((item) => item.id).toList();
        final start = useShuffle ? order.indexOf(song.id) : currentIndex as int;
        final end = useShuffle || queueLoopModeEnabled
            ? start + order.length
            : order.length;
        for (var i = start + 1; i < end; i++) {
          final slot = i % order.length;
          final id = order[slot];
          if (_failedTracks.contains(id)) continue;
          final index =
              useShuffle ? queued.indexWhere((item) => item.id == id) : slot;
          if (index < 0) continue;
          if (useShuffle) currentShuffleIndex = slot;
          currentIndex = index;
          await _loadSong(queued[index], skipFailed: true);
          return;
        }
      }
    }

    _showPlaybackError(message);
    try {
      await _player.pause();
    } catch (pauseError) {
      printERROR('Unable to pause failed source (${pauseError.runtimeType})');
    }
  }

  void _showPlaybackError(String message) {
    currentSongUrl = null;
    isSongLoading = false;
    playbackState.add(playbackState.value.copyWith(
      processingState: AudioProcessingState.error,
      playing: false,
      errorCode: 1,
      errorMessage: message,
    ));
    if (Get.isRegistered<PlayerController>() && Get.context != null) {
      Get.find<PlayerController>()
          .notifyPlayError(message, songId: mediaItem.value?.id);
    }
  }

  @override
  Future<void> seek(Duration position) => _player.seek(position);

  @override
  Future<void> skipToQueueItem(int index) async {
    if (index < 0 || index >= queue.value.length) return;
    await customAction("playByIndex", {'index': index});
  }

  int _getNextSongIndex() {
    if (shuffleModeEnabled &&
        shuffledQueue.isEmpty &&
        queue.value.isNotEmpty &&
        _hasQueueIndex(currentIndex)) {
      _shuffleCmd(currentIndex as int);
    }
    if (shuffleModeEnabled && shuffledQueue.isNotEmpty) {
      if (currentShuffleIndex + 1 >= shuffledQueue.length) {
        shuffledQueue.shuffle();
        currentShuffleIndex = 0;
      } else {
        currentShuffleIndex += 1;
      }
      return queue.value
          .indexWhere((item) => item.id == shuffledQueue[currentShuffleIndex]);
    }

    if (queue.value.length > currentIndex + 1) {
      return currentIndex + 1;
    } else if (queueLoopModeEnabled) {
      return 0;
    } else {
      return currentIndex;
    }
  }

  int _getPrevSongIndex() {
    if (shuffleModeEnabled &&
        shuffledQueue.isEmpty &&
        queue.value.isNotEmpty &&
        _hasQueueIndex(currentIndex)) {
      _shuffleCmd(currentIndex as int);
    }
    if (shuffleModeEnabled && shuffledQueue.isNotEmpty) {
      if (currentShuffleIndex - 1 < 0) {
        shuffledQueue.shuffle();
        currentShuffleIndex = shuffledQueue.length - 1;
      } else {
        currentShuffleIndex -= 1;
      }
      return queue.value
          .indexWhere((item) => item.id == shuffledQueue[currentShuffleIndex]);
    }

    if (currentIndex - 1 >= 0) {
      return currentIndex - 1;
    } else {
      return currentIndex;
    }
  }

  @override
  Future<void> skipToNext() async {
    if (!_hasQueueIndex(currentIndex)) return;
    final index = _getNextSongIndex();
    if (index != currentIndex) {
      await customAction("playByIndex", {'index': index});
    } else {
      await pause();
      await seek(Duration.zero);
    }
  }

  @override
  Future<void> skipToPrevious() async {
    if (!_hasQueueIndex(currentIndex)) return;
    final position = _player.position;
    if (position.inMilliseconds > 5000) {
      await seek(Duration.zero);
      return;
    }
    await seek(Duration.zero);
    final index = _getPrevSongIndex();
    if (index != currentIndex) {
      await customAction("playByIndex", {'index': index});
    }
  }

  @override
  Future<void> setRepeatMode(AudioServiceRepeatMode repeatMode) async {
    if (repeatMode == AudioServiceRepeatMode.none) {
      loopModeEnabled = false;
    } else {
      loopModeEnabled = true;
    }
  }

  @override
  Future<void> setShuffleMode(AudioServiceShuffleMode shuffleMode) async {
    if (shuffleMode == AudioServiceShuffleMode.none) {
      shuffleModeEnabled = false;
      shuffledQueue.clear();
    } else {
      _shuffleCmd(currentIndex);
      shuffleModeEnabled = true;
    }
  }

  @override
  Future<void> customAction(String name, [Map<String, dynamic>? extras]) async {
    switch (name) {

      case 'dispose':
        _loadRequest++;
        _cancelBufferStallWatchdog();
        await _player.dispose();
        super.stop();
        break;

      case 'playByIndex':
        final index = extras?['index'];
        if (!_hasQueueIndex(index)) return;
        currentIndex = index;
        await _loadSong(
          queue.value[index],
          refresh: extras?['newUrl'] == true,
          restore: extras?['restoreSession'] == true,
          position: Duration(milliseconds: extras?['position'] as int? ?? 0),
        );
        break;

      case 'checkWithCacheDb':
        if (isPlayingUsingLockCachingSource) {
          final song = extras!['mediaItem'] as MediaItem;
          final songsCacheBox = Hive.box("SongsCache");
          if (!songsCacheBox.containsKey(song.id) &&
              await File("$_cacheDir/cachedSongs/${song.id}.mp3").exists()) {
            final updatedSong = song.copyWith(extras: {
              ...?song.extras,
              'url': currentSongUrl,
              'date': DateTime.now().millisecondsSinceEpoch,
            });
            final dbStreamData = Hive.box("SongsUrlCache").get(song.id);
            final jsonData = MediaItemBuilder.toJson(updatedSong);
            jsonData['duration'] = (_player.duration ?? Duration.zero).inSeconds;
            // playbility status and info
            jsonData['streamInfo'] = dbStreamData != null
                ? [
                    true,
                    dbStreamData[
                        Hive.box('AppPrefs').get('streamingQuality') == 0
                            ? 'lowQualityAudio'
                            : "highQualityAudio"]
                  ]
                : null;
            songsCacheBox.put(song.id, jsonData);
            if (Get.isRegistered<LibrarySongsController>()) {
              LibrarySongsController librarySongsController =
                  Get.find<LibrarySongsController>();
              if (!librarySongsController.isClosed) {
                librarySongsController.librarySongsList.value =
                    librarySongsController.librarySongsList.toList() +
                        [updatedSong];
              }
            }
          }
        }
        break;

      case 'setSourceNPlay':
        final song = extras!['mediaItem'] as MediaItem;
        currentIndex = 0;
        queue.add([song]);
        await _loadSong(song);
        break;

      case 'toggleSkipSilence':
        final enable = (extras!['enable'] as bool);
        await _player.setSkipSilenceEnabled(enable);
        break;

      case 'toggleLoudnessNormalization':
        loudnessNormalizationEnabled = (extras!['enable'] as bool);
        if (!loudnessNormalizationEnabled) {
          _player.setVolume(1.0);
          return;
        }

        if (loudnessNormalizationEnabled) {
          try {
            final currentSongId = (queue.value[currentIndex]).id;
            if (Hive.box("SongsUrlCache").containsKey(currentSongId)) {
              final songJson = Hive.box("SongsUrlCache").get(currentSongId);
              _normalizeVolume((songJson)["highQualityAudio"]["loudnessDb"]);
              return;
            }

            if (Hive.box("SongDownloads").containsKey(currentSongId)) {
              final streamInfo =
                  (Hive.box("SongDownloads").get(currentSongId))["streamInfo"];

              _normalizeVolume(
                  streamInfo == null ? 0 : streamInfo[1]["loudnessDb"]);
            }
          } catch (e) {
            printERROR(e);
          }
        }
        break;

      case 'shuffleQueue':
        final currentQueue = queue.value;
        final currentItem = currentQueue[currentIndex];
        currentQueue.remove(currentItem);
        currentQueue.shuffle();
        currentQueue.insert(0, currentItem);
        queue.add(currentQueue);
        mediaItem.add(currentItem);
        currentIndex = 0;
        break;

      case 'reorderQueue':
        final oldIndex = extras?['oldIndex'];
        int? newIndex = extras?['newIndex'];
        final currentQueue = queue.value;
        if (oldIndex is! int ||
            newIndex == null ||
            oldIndex < 0 ||
            oldIndex >= currentQueue.length ||
            !_hasQueueIndex(currentIndex)) {
          break;
        }

        if (oldIndex < newIndex) {
          newIndex--;
        }
        newIndex = newIndex.clamp(0, currentQueue.length - 1);

        final currentItem = currentQueue[currentIndex];
        final item = currentQueue.removeAt(
          oldIndex,
        );
        currentQueue.insert(newIndex, item);
        currentIndex = currentQueue.indexOf(currentItem);
        queue.add(currentQueue);
        mediaItem.add(currentItem);
        break;

      case 'addPlayNextItem':
        final song = extras!['mediaItem'] as MediaItem;
        final currentQueue = queue.value;
        currentQueue.insert(currentIndex + 1, song);
        queue.add(currentQueue);
        if (shuffleModeEnabled) {
          shuffledQueue.insert(currentShuffleIndex + 1, song.id);
        }
        break;

      case 'openEqualizer':
        EqualizerService.openEqualizer(_player.androidAudioSessionId!);
        break;

      case 'setLoudnessBoost':
        final db = (extras?['db'] as num?)?.toDouble() ?? 0.0;
        await _applyLoudnessBoost(db);
        break;

      case 'saveSession':
        await saveSessionData();
        break;

      case 'setVolume':
        final percent = (extras!['value'] as num).toDouble().clamp(0.0, 100.0);
        await _player.setVolume(percent / 100);
        break;

      case 'shuffleCmd':
        final songIndex = extras!['index'];
        _shuffleCmd(songIndex);
        break;

      case 'upadateMediaItemInAudioService':
        //added to update media item from player controller
        final songIndex = extras!['index'];
        currentIndex = songIndex;
        mediaItem.add(queue.value[currentIndex]);
        break;

      case 'toggleQueueLoopMode':
        queueLoopModeEnabled = extras!['enable'];
        break;

      case 'clearQueue':
        if (queue.value.isEmpty || !_hasQueueIndex(currentIndex)) break;
        await customAction(
            "reorderQueue", {'oldIndex': currentIndex, 'newIndex': 0});
        final newQueue = queue.value;
        if (newQueue.length > 1) {
          newQueue.removeRange(1, newQueue.length);
          queue.add(newQueue);
        }
        if (shuffleModeEnabled) {
          shuffledQueue.clear();
          shuffledQueue.add(newQueue[0].id);
          currentShuffleIndex = 0;
        }
        break;
      default:
        break;
    }
  }

  void _shuffleCmd(int index) {
    if (!_hasQueueIndex(index)) return;
    final queueIds = queue.value.toList().map((item) => item.id).toList();
    final currentSongId = queueIds.removeAt(index);
    queueIds.shuffle();
    queueIds.insert(0, currentSongId);
    shuffledQueue.replaceRange(0, shuffledQueue.length, queueIds);
    currentShuffleIndex = 0;
  }

  void _normalizeVolume(double currentLoudnessDb) {
    double loudnessDifference = -5 - currentLoudnessDb;

    // Converted loudness difference to a volume multiplier
    // We use a factor to convert dB difference to a linear scale
    // 10^(difference / 20) converts dB difference to a linear volume factor
    final volumeAdjustment = pow(10.0, loudnessDifference / 20.0);
    printINFO(
        "loudness:$currentLoudnessDb Normalized volume: $volumeAdjustment");
    _player.setVolume(volumeAdjustment.toDouble().clamp(0, 1.0));
  }

  Future<void> _applyLoudnessBoost(double db) async {
    final enhancer = _loudnessEnhancer;
    if (enhancer == null) return;
    final clamped = db.clamp(0.0, 20.0);
    try {
      await enhancer.setEnabled(clamped > 0.0);
      await enhancer.setTargetGain(clamped);
    } catch (e) {
      printERROR("LoudnessEnhancer error: $e");
    }
  }

  Future<void> saveSessionData() async {
    if (Get.isRegistered<SettingsScreenController>() &&
        Get.find<SettingsScreenController>().restorePlaybackSession.isFalse) {
      return;
    }
    final currQueue = queue.value;
    if (currQueue.isNotEmpty) {
      final queueData =
          currQueue.map((e) => MediaItemBuilder.toJson(e)).toList();
      final currIndex = currentIndex ?? 0;
      final position = _player.position.inMilliseconds;
      final prevSessionData = await Hive.openBox("prevSessionData");
      await prevSessionData.clear();
      await prevSessionData.putAll(
          {"queue": queueData, "position": position, "index": currIndex});
      await prevSessionData.close();
      printINFO("Saved session data");
    }
  }

  /// Android Auto
  @override
  Future<List<MediaItem>> getChildren(String parentMediaId,
      [Map<String, dynamic>? options]) async {
    return _mediaLibrary.getByRootId(parentMediaId);
  }

  @override
  ValueStream<Map<String, dynamic>> subscribeToChildren(String parentMediaId) {
    return Stream.fromFuture(
            _mediaLibrary.getByRootId(parentMediaId).then((items) => items))
        .map((_) => <String, dynamic>{})
        .shareValue();
  }

  // only for Android Auto
  @override
  Future<void> playFromMediaId(String mediaId,
      [Map<String, dynamic>? extras]) async {
    customEvent.add({
      'eventType': 'playFromMediaId',
      'songId': mediaId,
      'libraryId': extras!['libraryId'],
    });
  }

  @override
  Future<void> onTaskRemoved() async {
    final stopForegroundService =
        Get.find<SettingsScreenController>().stopPlyabackOnSwipeAway.value;
    if (stopForegroundService) {
      await Get.find<HomeScreenController>().cachedHomeScreenData();
      await saveSessionData();
      await stop();
    }
  }

  @override
  Future<void> stop() async {
    _loadRequest++;
    _cancelBufferStallWatchdog();
    _playWhenLoaded = false;
    _isRecovering = false;
    isSongLoading = false;
    await _player.pause();
    await _player.stop();
    return super.stop();
  }

// Work around used [useNewInstanceOfExplode = false] to Fix Connection closed before full header was received issue
  bool _isYoutubeCacheEntry(dynamic song) {
    final source = song['url'];
    if (source is String && _isLegacyAlternateUrl(source)) return false;
    final stream = song['streamInfo'];
    if (stream is! List || stream.length < 2 || stream[1] is! Map) return true;
    final streamUrl = stream[1]['url'];
    return streamUrl is! String || !_isLegacyAlternateUrl(streamUrl);
  }

  bool _isLegacyAlternateUrl(String url) {
    final host = Uri.tryParse(url)?.host;
    return host != null &&
        (host == 'saavncdn.com' || host.endsWith('.saavncdn.com'));
  }

  Future<HMStreamingData> checkNGetUrl(
    String songId, {
    bool generateNewUrl = false,
    bool offlineReplacementUrl = false,
  }) async {
    await _cacheDirectory;
    printINFO("Requested id : $songId");
    final songDownloadsBox = Hive.box("SongDownloads");
    final cachedSong = (await Hive.openBox("SongsCache")).get(songId);
    final cacheFile = File("$_cacheDir/cachedSongs/$songId.mp3");
    if (!offlineReplacementUrl &&
        cachedSong != null &&
        _isYoutubeCacheEntry(cachedSong) &&
        await cacheFile.exists()) {
      if (await cacheFile.length() < 1024) {
        _purgeIncompleteCacheEntry(songId);
      } else {
        printINFO("Got Song from cachedbox ($songId)");
      // if contains stream Info
      final streamInfo = Hive.box("SongsCache").get(songId)["streamInfo"];
      Audio? cacheAudioPlaceholder;
      if (streamInfo != null && streamInfo.isNotEmpty) {
        streamInfo[1]['url'] = "file://$_cacheDir/cachedSongs/$songId.mp3";
        cacheAudioPlaceholder = Audio.fromJson(streamInfo[1]);
      } else {
        cacheAudioPlaceholder = Audio(
            audioCodec: Codec.mp4a,
            bitrate: 0,
            loudnessDb: 0,
            duration: 0,
            size: 0,
            url: "file://$_cacheDir/cachedSongs/$songId.mp3",
            itag: 0);
      }

        return HMStreamingData(
            playable: true,
            statusMSG: "OK",
            lowQualityAudio: cacheAudioPlaceholder,
            highQualityAudio: cacheAudioPlaceholder);
      }
    }
    if (!offlineReplacementUrl &&
        songDownloadsBox.containsKey(songId) &&
        _isYoutubeCacheEntry(songDownloadsBox.get(songId))) {
      final song = songDownloadsBox.get(songId);
      final streamInfoJson = song["streamInfo"];
      Audio? audio;
      final path = song['url'];
      if (streamInfoJson != null && streamInfoJson.isNotEmpty) {
        audio = Audio.fromJson(streamInfoJson[1]);
      } else {
        audio = Audio(
            itag: 140,
            audioCodec: Codec.mp4a,
            bitrate: 0,
            duration: 0,
            loudnessDb: 0,
            url: path,
            size: 0);
      }

      final streamInfo = HMStreamingData(
          playable: true,
          statusMSG: "OK",
          highQualityAudio: audio,
          lowQualityAudio: audio);

      if (await File(path).exists()) {
        return streamInfo;
      }
      //check file access and if file exist in storage
      final status = await PermissionService.getExtStoragePermission();
      if (status && await File(path).exists()) {
        return streamInfo;
      }
      //in case file doesnot found in storage, song will be played online
      return checkNGetUrl(
        songId,
        generateNewUrl: generateNewUrl,
        offlineReplacementUrl: true,
      );
    }
    //check if song stream url is cached and allocate url accordingly
      final songsUrlCacheBox = Hive.box("SongsUrlCache");
      final qualityIndex = Hive.box('AppPrefs').get('streamingQuality') ?? 1;
      HMStreamingData? streamInfo;
      if (songsUrlCacheBox.containsKey(songId) && !generateNewUrl) {
        final streamInfoJson = songsUrlCacheBox.get(songId);
        if (streamInfoJson is Map && streamInfoJson['playable'] == true) {
          try {
            final cached = HMStreamingData.fromJson(streamInfoJson)
              ..setQualityIndex(qualityIndex as int);
            if (cached.audio != null && !isExpired(url: cached.audio!.url)) {
              printINFO("Got cached Url ($songId)");
              streamInfo = cached;
            }
          } catch (_) {
            // Resolve the track again if an older cache entry cannot be read.
          }
        }
      }

      if (streamInfo == null) {
        final token = RootIsolateToken.instance;
        final cachedVisitor = Hive.box('AppPrefs').get('visitorId');
        final visitorData =
            cachedVisitor is Map ? cachedVisitor['id']?.toString() : null;
        final streamInfoJson = await Isolate.run(
            () => getStreamInfo(songId, token, visitorData: visitorData));
        streamInfo = HMStreamingData.fromJson(streamInfoJson);
        if (streamInfo.playable) songsUrlCacheBox.put(songId, streamInfoJson);
      }

      streamInfo.setQualityIndex(qualityIndex as int);
      return streamInfo;
  }
}

class UrlError extends Error {
  String message() => 'Unable to fetch url';
}


// for Android Auto
class MediaLibrary {
  static const albumsRootId = 'albums';
  static const songsRootId = 'songs';
  static const favoritesRootId = "LIBFAV";
  static const playlistsRootId = 'playlists';

  Future<List<MediaItem>> getByRootId(String id) async {
    switch (id) {
      case AudioService.browsableRootId:
        return Future.value(getRoot());
      case songsRootId:
        return getLibSongs("SongDownloads");
      case favoritesRootId:
        return getLibSongs("LIBFAV");
      case albumsRootId:
        return getAlbums();
      case playlistsRootId:
        return getPlaylists();
      case AudioService.recentRootId:
        return getLibSongs("LIBRP");
      default:
        return getLibSongs(id);
    }
  }

  List<MediaItem> getRoot() {
    return [
      MediaItem(
        id: songsRootId,
        title: "songs".tr,
        playable: false,
      ),
      MediaItem(
        id: favoritesRootId,
        title: "favorites".tr,
        playable: false,
      ),
      MediaItem(
        id: albumsRootId,
        title: "albums".tr,
        playable: false,
      ),
      MediaItem(
        id: playlistsRootId,
        title: "playlists".tr,
        playable: false,
      ),
    ];
  }

  Future<List<MediaItem>> getAlbums() async {
    final box = await Hive.openBox("LibraryAlbums");
    final albums =
        box.values.map((item) => Album.fromJson(item).toMediaItem()).toList();
    await box.close();
    return albums;
  }

  Future<List<MediaItem>> getPlaylists() async {
    final box = await Hive.openBox("LibraryPlaylists");
    final playlists = [
      ...LibraryPlaylistsController.initPlst.map((e) => e.toMediaItem()),
      ...(box.values
          .map((item) => Playlist.fromJson(item).toMediaItem())
          .toList())
    ];
    await box.close();
    return playlists;
  }

  Future<List<MediaItem>> getLibSongs(String libId) async {
    Box<dynamic> box;
    try {
      box = await Hive.openBox(libId);
    } catch (e) {
      box = await Hive.openBox(libId);
    }
    final songs = box.values.toList().map((e) {
      final song = MediaItemBuilder.fromJson(e);
      return MediaItem(
        id: song.id,
        title: song.title,
        artist: song.artist,
        artUri: song.artUri,
        extras: {"libraryId": libId},
        playable: true,
      );
    }).toList();

    if (!libId.contains("SongDownloads")) {
      await box.close();
    }

    if (libId == "LIBRP") {
      return songs.reversed.toList();
    }

    return songs;
  }
}
