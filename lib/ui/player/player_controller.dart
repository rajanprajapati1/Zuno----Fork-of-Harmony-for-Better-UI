import 'dart:async';
import 'package:flutter_lyric/lyric_ui/ui_netease.dart';
import 'package:hive/hive.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:get/get.dart';
import 'package:flutter/material.dart';
import 'package:audio_service/audio_service.dart';
import 'package:flutter_keyboard_visibility/flutter_keyboard_visibility.dart';

import '../../models/playling_from.dart';
import '../../services/downloader.dart';
import '../screens/Playlist/playlist_screen_controller.dart';
import '../widgets/snackbar.dart';
import 'package:zuno/services/synced_lyrics_service.dart';
import 'package:zuno/ui/screens/Settings/settings_screen_controller.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import '../../services/windows_audio_service.dart';
import '../../utils/helper.dart';
import 'package:zuno/models/media_Item_builder.dart';
import '../screens/Home/home_screen_controller.dart';
import '../widgets/sliding_up_panel.dart';
import 'package:zuno/models/durationstate.dart';
import 'package:zuno/services/music_service.dart';
import 'package:media_kit/media_kit.dart' as mk;
import 'package:media_kit_video/media_kit_video.dart';
import 'package:zuno/services/music_video_service.dart';
import 'package:zuno/services/stream_service.dart';

class PlayerController extends GetxController
    with GetSingleTickerProviderStateMixin {
  final _audioHandler = Get.find<AudioHandler>();
  final _musicServices = Get.find<MusicServices>();
  final currentQueue = <MediaItem>[].obs;

  final playerPaneOpacity = (1.0).obs;

  /// How far the full player panel is open (0 = closed, 1 = open).
  final playerPanelPosition = 0.0.obs;
  final isPlayerpanelTopVisible = true.obs;
  final isPanelGTHOpened = false.obs;
  final playerPanelMinHeight = 0.0.obs;
  bool initFlagForPlayer = true;
  final isQueueReorderingInProcess = false.obs;
  PanelController playerPanelController = PanelController();
  PanelController queuePanelController = PanelController();
  AnimationController? gesturePlayerStateAnimationController;
  Animation<double>? gesturePlayerStateAnimation;
  bool isRadioModeOn = false;
  String? radioContinuationParam;
  dynamic radioInitiatorItem;
  Timer? sleepTimer;
  int timerDuration = 0;
  final timerDurationLeft = 0.obs;
  final isSleepTimerActive = false.obs;
  final isSleepEndOfSongActive = false.obs;
  final volume = 100.obs;

  final progressBarStatus = ProgressBarState(
          buffered: Duration.zero, current: Duration.zero, total: Duration.zero)
      .obs;

  final currentSongIndex = (0).obs;
  final isFirstSong = true;
  final isLastSong = true;
  final isQueueLoopModeEnabled = false.obs;
  final isLoopModeEnabled = false.obs;
  final isShuffleModeEnabled = false.obs;
  final currentSong = Rxn<MediaItem>();
  final isCurrentSongFav = false.obs;
  final playinfrom = PlaylingFrom(type: PlaylingFromType.SELECTION).obs;
  final showLyricsflag = false.obs;
  final isLyricsLoading = false.obs;
  final lyricsMode = 0.obs;
  bool isDesktopLyricsDialogOpen = false;
  // 0 for play, 1 for pause, 2 for blank
  final gesturePlayerVisibleState = 2.obs;
  final lyricUi =
      UINetease(highlight: true, defaultSize: 20, defaultExtSize: 12);
  RxMap<String, dynamic> lyrics =
      <String, dynamic>{"synced": "", "plainLyrics": ""}.obs;
  ScrollController scrollController = ScrollController();
  final GlobalKey<ScaffoldState> homeScaffoldkey = GlobalKey<ScaffoldState>();

  final buttonState = PlayButtonState.paused.obs;

  // track whether wakelock is currently enabled to avoid repeated calls
  bool _wakelockActive = false;

  var _newSongFlag = true;
  int _queueRequestId = 0;
  final isCurrentSongBuffered = false.obs;

  late StreamSubscription<bool> keyboardSubscription;

  @override
  onInit() {
    _init();
    super.onInit();
  }

  @override
  void onReady() {
    if (GetPlatform.isWindows) {
      Get.put(WindowsAudioService());
    }
    _restorePrevSession();
    super.onReady();
  }

  void _init() async {
    //_createAppDocDir();
    _listenForChangesInPlayerState();
    _listenForChangesInPosition();
    _listenForChangesInBufferedPosition();
    _listenForChangesInDuration();
    _listenForPlaylistChange();
    _listenForKeyboardActivity();
    _setInitLyricsMode();
    final appPrefs = Hive.box('AppPrefs');
    isLoopModeEnabled.value = appPrefs.get("isLoopModeEnabled") ?? false;
    isShuffleModeEnabled.value = appPrefs.get("isShuffleModeEnabled") ?? false;
    isQueueLoopModeEnabled.value =
        appPrefs.get("queueLoopModeEnabled") ?? false;

    final savedVolume = appPrefs.get("volume");
    if (savedVolume is int) setVolume(savedVolume.clamp(0, 100));

    ever(currentSong, (MediaItem? song) {
      if (!isVideoMode.value) return;
      if (song == null) {
        closeVideo();
      } else if (_videoSongId != song.id) {
        _loadVideoForSong(song);
      }
    });

    if ((appPrefs.get("playerUi") ?? 0) == 1) {
      initGesturePlayerStateAnimationController();
    }

    // only for android auto
    if (GetPlatform.isAndroid) {
      _listenForCustomEvents();
    }
  }

  void initGesturePlayerStateAnimationController() {
    gesturePlayerStateAnimationController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 1),
    );

    gesturePlayerStateAnimation = Tween<double>(begin: 1, end: 0).animate(
        CurvedAnimation(
            parent: gesturePlayerStateAnimationController!,
            curve: Curves.easeIn));
  }

  void _setInitLyricsMode() {
    lyricsMode.value = Hive.box('AppPrefs').get("lyricsMode") ?? 0;
  }

  void panellistener(double x) {
    playerPanelPosition.value = x;
    if (x == 0 && isVideoMode.value) closeVideo();
    if (x >= 0 && x <= 0.2) {
      playerPaneOpacity.value = 1 - (x * 5);
      isPlayerpanelTopVisible.value = true;
    } else if (x > 0.2) {
      isPlayerpanelTopVisible.value = false;
    }

    if (x > 0.6) {
      isPanelGTHOpened.value = true;
    } else {
      isPanelGTHOpened.value = false;
    }
  }

  void _listenForKeyboardActivity() {
    var keyboardVisibilityController = KeyboardVisibilityController();
    keyboardSubscription =
        keyboardVisibilityController.onChange.listen((bool visible) {
      visible ? playerPanelController.hide() : playerPanelController.show();
    });
  }

  void _listenForChangesInPlayerState() {
    _audioHandler.playbackState.listen((playerState) {
      final isPlaying = playerState.playing;
      final processingState = playerState.processingState;
      // with nothing loaded there is nothing to wait for: an idle/connecting
      // session must not keep every loading spinner in the app spinning
      if (currentSong.value == null &&
          (processingState == AudioProcessingState.loading ||
              processingState == AudioProcessingState.buffering)) {
        buttonState.value = PlayButtonState.paused;
      } else if (processingState == AudioProcessingState.loading) {
        buttonState.value = PlayButtonState.loading;
      } else if (processingState == AudioProcessingState.buffering) {
        buttonState.value = PlayButtonState.loading;
      } else if (!isPlaying ||
          processingState == AudioProcessingState.error ||
          processingState == AudioProcessingState.completed) {
        buttonState.value = PlayButtonState.paused;
      } else {
        buttonState.value = PlayButtonState.playing;
      }

      final settings = Get.find<SettingsScreenController>();
      // Keep the screen awake whenever playback is active and the setting is enabled.
      final shouldEnable = settings.keepScreenAwake.isTrue && isPlaying;
      _setWakelock(shouldEnable);
    });
  }

  void _setWakelock(bool enable) {
    if (_wakelockActive == enable) return; // no-op if already in desired state

    try {
      if (enable) {
        printINFO("Enabling wakelock");
        WakelockPlus.enable();
        _wakelockActive = true;
      } else {
        printINFO("Disabling wakelock");
        WakelockPlus.disable();
        _wakelockActive = false;
      }
    } catch (e) {
      printERROR(e);
    }
  }

  void _listenForChangesInPosition() {
    AudioService.position.listen((position) {
      final oldState = progressBarStatus.value;
      if (isSleepEndOfSongActive.isTrue) {
        timerDurationLeft.value = oldState.total.inSeconds - position.inSeconds;
        if (oldState.total.inSeconds > 0 && timerDurationLeft.value <= 1) {
          pause();
          cancelSleepTimer();
        }
      }
      progressBarStatus.update((val) {
        val!.current = position;
        val.buffered = oldState.buffered;
        val.total = oldState.total;
      });
    });
  }

  void _listenForChangesInBufferedPosition() {
    _audioHandler.playbackState.listen((playbackState) {
      final oldState = progressBarStatus.value;
      if (progressBarStatus.value.total.inSeconds != 0 &&
          currentSong.value != null &&
          playbackState.bufferedPosition.inSeconds /
                  progressBarStatus.value.total.inSeconds >=
              0.98) {
        if (_newSongFlag) {
          _audioHandler.customAction(
              "checkWithCacheDb", {'mediaItem': currentSong.value!});
          _newSongFlag = false;
        }
      }
      progressBarStatus.update((val) {
        val!.buffered = playbackState.bufferedPosition;
        val.current = oldState.current;
        val.total = oldState.total;
      });
    });
  }

  void _listenForChangesInDuration() {
    _audioHandler.mediaItem.listen((mediaItem) async {
      final oldState = progressBarStatus.value;
      progressBarStatus.update((val) {
        val!.total = mediaItem?.duration ?? Duration.zero;
        val.current = oldState.current;
        val.buffered = oldState.buffered;
      });
      if (mediaItem != null) {
        printINFO(mediaItem.title);
        _newSongFlag = true;
        isCurrentSongBuffered.value = false;
        final changed = currentSong.value?.id != mediaItem.id;
        currentSong.value = mediaItem;
        if (changed) {
          lyrics.value = {"synced": "", "plainLyrics": ""};
          isLyricsLoading.value = false;
          if (showLyricsflag.value && !isDesktopLyricsDialogOpen) {
            unawaited(_loadLyrics(mediaItem));
          } else {
            showLyricsflag.value = false;
          }
        }
        currentSongIndex.value = currentQueue
            .indexWhere((element) => element.id == currentSong.value!.id);
        await _checkFav();
        await _addToRP(currentSong.value!);
        if (isRadioModeOn && (currentSong.value!.id == currentQueue.last.id)) {
          await _addRadioContinuation(radioInitiatorItem!);
        }
        if (isDesktopLyricsDialogOpen) {
          Navigator.pop(Get.context!);
        }

        // reset player visible state when player is in gesture mode
        if (Get.find<SettingsScreenController>().playerUi.value == 1) {
          gesturePlayerVisibleState.value = 2;
        }
      }
    });
  }

  void _listenForPlaylistChange() {
    _audioHandler.queue.listen((queue) {
      currentQueue.value = queue;
      currentQueue.refresh();
    });
  }

  Future<void> _restorePrevSession() async {
    final restrorePrevSessionEnabled =
        Hive.box('AppPrefs').get("restrorePlaybackSession") ?? false;
    if (restrorePrevSessionEnabled) {
      final prevSessionData = await Hive.openBox("prevSessionData");
      if (prevSessionData.keys.isNotEmpty) {
        final rawQueue = prevSessionData.get("queue");
        if (rawQueue is! List || rawQueue.isEmpty) {
          await prevSessionData.close();
          return;
        }
        final songList =
            rawQueue.map((e) => MediaItemBuilder.fromJson(e)).toList();
        final rawIndex = prevSessionData.get("index");
        final int currentIndex =
            rawIndex is int && rawIndex >= 0 && rawIndex < songList.length
                ? rawIndex
                : 0;
        final rawPos = prevSessionData.get("position");
        final int position = rawPos is int && rawPos >= 0 ? rawPos : 0;
        await prevSessionData.close();
        await _audioHandler.addQueueItems(songList);
        _playerPanelCheck(restoreSession: true);
        await _audioHandler.customAction("playByIndex", {
          "index": currentIndex,
          "position": position,
          "restoreSession": true
        });
      }
    }
  }

  void _listenForCustomEvents() {
    _audioHandler.customEvent.listen((event) {
      if (event['eventType'] == 'playFromMediaId') {
        _playViaAndroidAuto(event['songId'], event['libraryId']);
      }
    });
  }

  ///pushSongToPlaylist method clear previous song queue, plays the tapped song and push related
  ///songs into Queue
  Future<void> pushSongToQueue(MediaItem? mediaItem,
      {String? playlistid, bool radio = false}) async {
    final queueRequest = ++_queueRequestId;

    /// update playing from value
    playinfrom.value = PlaylingFrom(
        type: PlaylingFromType.SELECTION,
        name: radio ? "randomRadio".tr : "randomSelection".tr);

    /// set global radio mode flag
    isRadioModeOn = radio;

    Future.delayed(
      Duration.zero,
      () async {
        try {
          final content = await _musicServices.getWatchPlaylist(
              videoId: mediaItem?.id ?? "",
              radio: radio,
              playlistId: playlistid);
          if (queueRequest != _queueRequestId) return false;
          radioContinuationParam = content['additionalParamsForNext'];
          await _audioHandler
              .updateQueue(List<MediaItem>.from(content['tracks']));
          if (queueRequest != _queueRequestId) return false;
          if (isShuffleModeEnabled.isTrue) {
            await _audioHandler.customAction("shuffleCmd", {"index": 0});
          }

          // added here to broadcast current mediaitem via Audio Service as list is updated
          // if radio is started on current playing song
          if (radio && (currentSong.value?.id == mediaItem?.id)) {
            _audioHandler
                .customAction("upadateMediaItemInAudioService", {"index": 0});
          }
          return true;
        } catch (error) {
          printERROR('Failed to load watch playlist (${error.runtimeType})');
          return false;
        }
      },
    ).then((loaded) async {
      if (!loaded || queueRequest != _queueRequestId) return;
      if (playlistid != null) {
        _playerPanelCheck();
        await _audioHandler.customAction("playByIndex", {"index": 0});
      } else {
        if (Hive.box('AppPrefs').get("discoverContentType") == "BOLI") {
          Get.find<HomeScreenController>()
              .changeDiscoverContent("BOLI", songId: mediaItem!.id);
        }
      }
    });

    if (playlistid != null ||
        (radio && (currentSong.value?.id == mediaItem?.id))) {
      return;
    }

    //currentSong.value = mediaItem;
    _playerPanelCheck();
    await _audioHandler
        .customAction("setSourceNPlay", {'mediaItem': mediaItem});

    // disable queue loop mode when radio is started
    if (radio &&
        isQueueLoopModeEnabled.isTrue &&
        isShuffleModeEnabled.isFalse) {
      toggleQueueLoopMode();
    }
  }

  Future<void> playPlayListSong(List<MediaItem> mediaItems, int index,
      {PlaylingFrom? playfrom}) async {
    ++_queueRequestId;
    isRadioModeOn = false;
    //open player pane,set current song and push first song into playing list,

    /// update playing from value
    playinfrom.value =
        playfrom ?? PlaylingFrom(type: PlaylingFromType.SELECTION);

    //for changing home content based on last interation
    Future.delayed(const Duration(seconds: 3), () {
      if (Hive.box('AppPrefs').get("discoverContentType") == "BOLI") {
        Get.find<HomeScreenController>()
            .changeDiscoverContent("BOLI", songId: mediaItems[index].id);
      }
    });

    _playerPanelCheck();
    await _audioHandler.updateQueue(mediaItems);
    if (isShuffleModeEnabled.value) {
      await _audioHandler.customAction("shuffleCmd", {"index": index});
    }
    await _audioHandler.customAction("playByIndex", {"index": index});
  }

  Future<void> startRadio(MediaItem? mediaItem, {String? playlistid}) async {
    radioInitiatorItem = mediaItem ?? playlistid;
    await pushSongToQueue(mediaItem, playlistid: playlistid, radio: true);
  }

  Future<void> _addRadioContinuation(dynamic item) async {
    final isSong = item.runtimeType.toString() == "MediaItem";
    final content = await _musicServices.getWatchPlaylist(
        videoId: isSong ? item.id : "",
        radio: true,
        limit: 24,
        playlistId: isSong ? null : item,
        additionalParamsNext: radioContinuationParam);
    radioContinuationParam = content['additionalParamsForNext'];
    await enqueueSongList(List<MediaItem>.from(content['tracks']));
  }

  ///enqueueSong   append a song to current queue
  ///if current queue is empty, push the song into Queue and play that song
  Future<void> enqueueSong(MediaItem mediaItem) async {
    if (currentQueue.isEmpty) {
      await playPlayListSong([mediaItem], 0);
      return;
    }
    //check if song is available in queue and if not add it to queue
    if (!currentQueue.contains(mediaItem)) {
      _audioHandler.addQueueItem(mediaItem);
    }
  }

  ///enqueueSongList method add song List to current queue
  Future<void> enqueueSongList(List<MediaItem> mediaItems) async {
    if (currentQueue.isEmpty) {
      await playPlayListSong(mediaItems, 0);
      return;
    }
    final listToEnqueue = <MediaItem>[];
    for (MediaItem item in mediaItems) {
      if (!currentQueue.contains(item)) {
        listToEnqueue.add(item);
      }
    }
    _audioHandler.addQueueItems(listToEnqueue);
  }

  void _playViaAndroidAuto(String songId, String libraryId) {
    Hive.openBox(libraryId).then((box) {
      List<MediaItem> songList = [];
      final songJson = box.values.toList();
      int songIndex = 0;
      for (int i = 0; i < box.length; i++) {
        final song = MediaItemBuilder.fromJson(songJson[i]);
        if (song.id == songId) {
          songIndex = i;
        }
        songList.add(song);
      }
      playPlayListSong(songList, songIndex);
      if (libraryId != "SongDownloads") {
        box.close();
      }
    });
  }

  void playNext(MediaItem song) {
    if (currentQueue.isEmpty) {
      enqueueSong(song);
      return;
    }
    int index = -1;
    for (int i = 0; i < currentQueue.length; i++) {
      if (song.id == (currentQueue[i]).id) {
        index = i;
        break;
      }
    }
    final currentIndx = currentSongIndex.value;
    if (index == currentIndx) {
      return;
    }
    if (index != -1) {
      if (currentQueue.length == 1 ||
          (currentQueue.length == 2 && index == 1)) {
        return;
      }
      onReorder(index, currentSongIndex.value + 1);
    } else {
      //Will add song just below the current song
      (currentIndx == currentQueue.length - 1)
          ? enqueueSong(song)
          : _audioHandler.customAction("addPlayNextItem", {"mediaItem": song});
    }
  }

  void _playerPanelCheck({bool restoreSession = false}) {
    final isWideScreen = Get.size.width > 800;
    final autoOpenPlayer = Hive.box('AppPrefs').get("autoOpenPlayer") ?? true;
    if ((!isWideScreen && autoOpenPlayer && playerPanelController.isAttached) &&
        !restoreSession) {
      playerPanelController.open();
    }

    if (initFlagForPlayer) {
      final miniPlayerHeight = isWideScreen ? 105.0 : 64.0;
      if (Get.find<SettingsScreenController>().isBottomNavBarEnabled.isFalse ||
          getCurrentRouteName() != '/homeScreen') {
        playerPanelMinHeight.value =
            miniPlayerHeight + Get.mediaQuery.viewPadding.bottom;
      } else {
        playerPanelMinHeight.value = miniPlayerHeight;
      }
      initFlagForPlayer = false;
    }
  }

  void removeFromQueue(MediaItem song) {
    _audioHandler.removeQueueItem(song);
  }

  void clearQueue() {
    _audioHandler.customAction("clearQueue");
  }

  void shuffleQueue() {
    _audioHandler.customAction("shuffleQueue");
  }

  Future<void> toggleShuffleMode() async {
    final shuffleModeEnabled = isShuffleModeEnabled.value;
    shuffleModeEnabled
        ? _audioHandler.setShuffleMode(AudioServiceShuffleMode.none)
        : _audioHandler.setShuffleMode(AudioServiceShuffleMode.all);
    isShuffleModeEnabled.value = !shuffleModeEnabled;
    await Hive.box('AppPrefs').put("isShuffleModeEnabled", !shuffleModeEnabled);
    // restrict queue loop mode when shuffle mode is enabled
    if (isShuffleModeEnabled.isTrue && isQueueLoopModeEnabled.isFalse) {
      isQueueLoopModeEnabled.value = true;
    } else if (isShuffleModeEnabled.isFalse) {
      isQueueLoopModeEnabled.value =
          Hive.box('AppPrefs').get("queueLoopModeEnabled", defaultValue: false);
    }
  }

  void onReorder(int oldIndex, int newIndex) {
    _audioHandler.customAction(
        "reorderQueue", {"oldIndex": oldIndex, "newIndex": newIndex});
  }

  void onReorderStart(int index) {
    isQueueReorderingInProcess.value = true;
  }

  void onReorderEnd(int index) {
    isQueueReorderingInProcess.value = false;
  }

  void play() {
    _audioHandler.play();
  }

  void pause() {
    _audioHandler.pause();
  }

  void playPause() {
    if (initFlagForPlayer) return;
    _audioHandler.playbackState.value.playing ? pause() : play();
    // for gesture player
    if (Get.find<SettingsScreenController>().playerUi.value == 1) {
      gesturePlayerVisibleState.value =
          _audioHandler.playbackState.value.playing ? 0 : 1;
      gesturePlayerStateAnimationController?.reset();
      gesturePlayerStateAnimationController?.forward();
    }
  }

  void prev() {
    _audioHandler.skipToPrevious();
  }

  Future<void> next() async {
    await _audioHandler.skipToNext();
  }

  void seek(Duration position) {
    _audioHandler.seek(position);
  }

  void seekByIndex(int index) {
    _audioHandler.customAction("playByIndex", {"index": index});
  }

  void toggleSkipSilence(bool enable) {
    _audioHandler.customAction("toggleSkipSilence", {"enable": enable});
  }

  void toggleLoudnessNormalization(bool enable) {
    _audioHandler
        .customAction("toggleLoudnessNormalization", {"enable": enable});
  }

  Future<void> toggleLoopMode() async {
    isLoopModeEnabled.isFalse
        ? _audioHandler.setRepeatMode(AudioServiceRepeatMode.one)
        : _audioHandler.setRepeatMode(AudioServiceRepeatMode.none);
    isLoopModeEnabled.value = !isLoopModeEnabled.value;
    await Hive.box('AppPrefs')
        .put("isLoopModeEnabled", isLoopModeEnabled.value);
  }

  Future<void> toggleQueueLoopMode({bool showMessage = true}) async {
    if (isShuffleModeEnabled.isTrue && isQueueLoopModeEnabled.isTrue) {
      if (!showMessage) return;
      ScaffoldMessenger.of(Get.context!).showSnackBar(snackbar(
          Get.context!, "queueLoopNotDisMsg1".tr,
          size: SanckBarSize.BIG, duration: const Duration(seconds: 2)));
      return;
    }

    if (isRadioModeOn && isQueueLoopModeEnabled.isFalse) {
      if (!showMessage) return;
      ScaffoldMessenger.of(Get.context!).showSnackBar(snackbar(
          Get.context!, "queueLoopNotDisMsg2".tr,
          size: SanckBarSize.BIG, duration: const Duration(seconds: 2)));
      return;
    }

    isQueueLoopModeEnabled.value = !isQueueLoopModeEnabled.value;
    await _audioHandler.customAction(
        "toggleQueueLoopMode", {"enable": isQueueLoopModeEnabled.value});
    await Hive.box('AppPrefs')
        .put("queueLoopModeEnabled", isQueueLoopModeEnabled.value);
  }

  Future<void> setVolume(int value) async {
    _audioHandler.customAction("setVolume", {"value": value});
    volume.value = value;
    await Hive.box('AppPrefs').put("volume", value);
  }

  Future<void> mute() async {
    int? vol;
    if (volume.value != 0) {
      vol = 0;
    } else {
      vol = await Hive.box('AppPrefs').get("volume", defaultValue: 10);
      if (vol == 0) {
        vol = 10;
        await Hive.box('AppPrefs').put("volume", vol);
      }
    }
    _audioHandler.customAction("setVolume", {"value": vol!});
    volume.value = vol;
  }

  Future<void> _checkFav() async {
    isCurrentSongFav.value =
        (await Hive.openBox("LIBFAV")).containsKey(currentSong.value!.id);
  }

  Future<void> toggleFavourite() async {
    final song = currentSong.value;
    if (song != null) await toggleSongFavourite(song);
  }

  Future<void> toggleSongFavourite(MediaItem song) async {
    final box = await Hive.openBox("LIBFAV");
    final add = !box.containsKey(song.id);
    if (add) {
      await box.put(song.id, MediaItemBuilder.toJson(song));
    } else {
      await box.delete(song.id);
    }
    if (currentSong.value?.id == song.id) isCurrentSongFav.value = add;
    final tag = const Key("LIBFAV").hashCode.toString();
    if (Get.isRegistered<PlaylistScreenController>(tag: tag)) {
      final controller = Get.find<PlaylistScreenController>(tag: tag);
      if (add) {
        controller.addNRemoveItemsinList(song, action: 'add', index: 0);
      } else {
        controller.addNRemoveItemsinList(song, action: 'remove');
      }
    }
    if (add && Get.find<SettingsScreenController>()
        .autoDownloadFavoriteSongEnabled.isTrue) {
      Get.find<Downloader>().download(song, automatic: true);
    }
  }

  // ignore: prefer_typing_uninitialized_variables
  var recentItem;

  /// This function is used to add a mediaItem/Song to Recently played playlist
  Future<void> _addToRP(MediaItem mediaItem) async {
    if (recentItem != mediaItem) {
      final box = await Hive.openBox("LIBRP");
      String? removedSongId;
      if (box.keys.length >= 30) {
        removedSongId = box.getAt(0)['videoId'];
        box.deleteAt(0);
      }
      final valuesCopy = box.values.toList();
      for (int i = valuesCopy.length - 1; i >= 0; i--) {
        if (valuesCopy[i]['videoId'] == mediaItem.id) {
          box.deleteAt(i);
        }
      }
      box.add(MediaItemBuilder.toJson(mediaItem));
      try {
        final playlistController = Get.find<PlaylistScreenController>(
            tag: const Key("LIBRP").hashCode.toString());
        if (removedSongId != null) {
          playlistController.songList
              .removeWhere((element) => element.id == removedSongId);
        }
        // removes current duplicate item from list
        playlistController.songList
            .removeWhere((element) => element.id == mediaItem.id);
        // adds current item to list
        playlistController.addNRemoveItemsinList(mediaItem,
            action: 'add', index: 0);

        // ignore: empty_catches
      } catch (e) {}
    }
    recentItem = mediaItem;
  }

  Future<void> showLyrics() async {
    showLyricsflag.value = !showLyricsflag.value;
    final song = currentSong.value;
    if (song == null || isLyricsLoading.value) return;
    await _loadLyrics(song);
  }

  Future<void> _loadLyrics(MediaItem song) async {
    if (((lyrics["synced"]?.toString() ?? "").isEmpty &&
            (lyrics['plainLyrics']?.toString() ?? "").isEmpty) &&
        showLyricsflag.value) {
      final songId = song.id;
      isLyricsLoading.value = true;
      try {
        final Map<String, dynamic>? lyricsR =
            await SyncedLyricsService.getSyncedLyrics(
                song, progressBarStatus.value.total.inSeconds);
        if (currentSong.value?.id != songId) return;
        if (lyricsR != null) {
          lyrics.value = lyricsR;
          isLyricsLoading.value = false;
          return;
        }
        final related = await _musicServices.getWatchPlaylist(
            videoId: songId, onlyRelated: true);
        if (currentSong.value?.id != songId) return;
        final relatedLyricsId = related['lyrics'];
        if (relatedLyricsId != null) {
          final lyrics_ = await _musicServices.getLyrics(relatedLyricsId);
          if (currentSong.value?.id != songId) return;
          lyrics.value = {
            "synced": "",
            "plainLyrics":
                (lyrics_?.toString().isNotEmpty ?? false) ? lyrics_ : "NA"
          };
        } else {
          lyrics.value = {"synced": "", "plainLyrics": "NA"};
        }
      } catch (e) {
        if (currentSong.value?.id == songId) {
          lyrics.value = {"synced": "", "plainLyrics": "NA"};
        }
      }
      if (currentSong.value?.id == songId) {
        isLyricsLoading.value = false;
      }
    }
  }

  void changeLyricsMode(int? val) {
    Hive.box('AppPrefs').put("lyricsMode", val);
    lyricsMode.value = val!;
  }

  void sleepEndOfSong() {
    isSleepTimerActive.value = true;
    isSleepEndOfSongActive.value = true;
  }

  void startSleepTimer(int minutes) {
    timerDuration = minutes * 60;
    isSleepTimerActive.value = true;
    if ((sleepTimer != null && !sleepTimer!.isActive) || sleepTimer == null) {
      sleepTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
        if (timer.tick == timerDuration) {
          sleepTimer?.cancel();
          pause();
          isSleepTimerActive.value = false;
          timerDuration = 0;
          timerDurationLeft.value = 0;
        } else {
          timerDurationLeft.value = timerDuration - timer.tick;
        }
      });
    }
  }

  void addFiveMinutes() {
    timerDuration += 300;
  }

  void cancelSleepTimer() {
    if (isSleepEndOfSongActive.isTrue) {
      isSleepEndOfSongActive.value = false;
    }
    sleepTimer?.cancel();
    isSleepTimerActive.value = false;
    timerDuration = 0;
    timerDurationLeft.value = 0;
  }

  Future<void> openEqualizer() async {
    await _audioHandler.customAction("openEqualizer");
  }

  void notifyPlayError(String message, {String? songId}) {
    final context = Get.context;
    final messenger =
        context == null ? null : ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;

    final videoId = songId?.replaceFirst(RegExp(r'^MPED'), '');
    final youtubeUrl =
        videoId != null && RegExp(r'^[a-zA-Z0-9_-]{11}$').hasMatch(videoId)
            ? Uri.https('www.youtube.com', '/watch', {'v': videoId})
            : null;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(message == 'networkError' ? message.tr : message),
        duration: const Duration(seconds: 8),
        action: youtubeUrl == null
            ? null
            : SnackBarAction(
                label: 'Open in YouTube',
                onPressed: () async {
                  try {
                    if (await launchUrl(
                      youtubeUrl,
                      mode: LaunchMode.externalApplication,
                    )) {
                      return;
                    }
                  } catch (error) {
                    printERROR('Unable to open YouTube (${error.runtimeType})');
                  }
                  if (messenger.mounted) {
                    messenger.showSnackBar(const SnackBar(
                      content: Text('Unable to open YouTube.'),
                    ));
                  }
                },
              ),
      ));
  }

  // Video Mode (Audio / Music Video toggle)
  final isVideoMode = false.obs;
  final isVideoLoading = false.obs;
  final videoError = RxnString();
  mk.Player? _videoPlayer;
  VideoController? videoController;
  String? _videoSongId;
  int _videoRequest = 0;
  StreamSubscription<String>? _videoErrorSub;
  Timer? _videoSync;

  Future<void> toggleVideoMode() async {
    if (isVideoMode.value) {
      closeVideo();
      return;
    }
    final song = currentSong.value;
    if (song == null) return;
    isVideoMode.value = true;
    await _loadVideoForSong(song);
  }

  void _releaseVideo() {
    _videoRequest++;
    _videoSync?.cancel();
    _videoErrorSub?.cancel();
    _videoPlayer?.dispose();
    _videoPlayer = null;
    videoController = null;
    _videoSongId = null;
  }

  void closeVideo() {
    _releaseVideo();
    isVideoMode.value = false;
    isVideoLoading.value = false;
    videoError.value = null;
  }

  Future<void> retryVideo() async {
    final song = currentSong.value;
    if (song != null && isVideoMode.value) await _loadVideoForSong(song);
  }

  Future<void> _loadVideoForSong(MediaItem song) async {
    _releaseVideo();
    final request = _videoRequest;
    _videoSongId = song.id;
    isVideoLoading.value = true;
    videoError.value = null;

    void fail() {
      if (request != _videoRequest) return;
      _releaseVideo();
      videoError.value = 'Video unavailable';
      isVideoLoading.value = false;
    }

    try {
      final counterpart = await MusicVideoService.resolveCounterpart(
        song.id,
        title: song.title,
        artist: song.artist,
      ).timeout(const Duration(seconds: 12), onTimeout: () => null);
      if (request != _videoRequest) return;
      final visitor = Hive.box('AppPrefs').get('visitorId');
      final stream = await StreamProvider.fetchVideoUrl(
        counterpart?.targetVideoId ?? song.id,
        visitorData: visitor is Map ? visitor['id']?.toString() : null,
      ).timeout(const Duration(seconds: 20));
      if (request != _videoRequest) return;
      if (stream == null || stream.url.isEmpty) return fail();

      // The audio session owns transport, queue, lyrics and lock-screen controls.
      // Only the picture follows the counterpart's timeline.
      Duration targetPosition() {
        final ms = progressBarStatus.value.current.inMilliseconds;
        return Duration(
            milliseconds: counterpart?.positionMap?.mapPosition(ms) ?? ms);
      }

      mk.MediaKit.ensureInitialized();
      final player =
          mk.Player(configuration: const mk.PlayerConfiguration(muted: true));
      _videoPlayer = player;
      final controller = VideoController(player);
      videoController = controller;
      _videoErrorSub = player.stream.error.listen((error) {
        if (error.isNotEmpty && request == _videoRequest) {
          printERROR('Video playback error: $error');
          fail();
        }
      });
      await player
          .open(
            mk.Media(stream.url, httpHeaders: stream.headers),
            play: false,
          )
          .timeout(const Duration(seconds: 10));
      if (request != _videoRequest) return;
      await controller.waitUntilFirstFrameRendered
          .timeout(const Duration(seconds: 15));
      if (request != _videoRequest) return;

      // Some Android decoders show a blank frame when opening at a late offset.
      // Seek only after the texture exists and let it settle before correcting drift.
      bool shouldPlay() =>
          buttonState.value == PlayButtonState.playing &&
          WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
      var previousTarget = targetPosition();
      if (previousTarget > Duration.zero) await player.seek(previousTarget);
      if (request != _videoRequest) return;
      if (shouldPlay()) await player.play();
      if (request != _videoRequest) return;
      isVideoLoading.value = false;
      var previousFrame = player.state.position;
      final sinceSeek = Stopwatch()..start();
      bool syncing = false;
      _videoSync = Timer.periodic(const Duration(milliseconds: 300), (_) async {
        if (syncing || request != _videoRequest) return;
        syncing = true;
        try {
          final playing = shouldPlay();
          final target = targetPosition();
          final frame = player.state.position;
          final drift = (target - frame).inMilliseconds;
          final jumped = (target - previousTarget).abs().inMilliseconds > 1200;
          final advancing = frame > previousFrame && !player.state.buffering;
          previousTarget = target;
          previousFrame = frame;
          if (jumped ||
              (advancing &&
                  drift.abs() > 4000 &&
                  sinceSeek.elapsedMilliseconds > 12000)) {
            await player.seek(target);
            sinceSeek.reset();
          } else if (advancing && playing) {
            // Small corrections must not restart decoding on every audio tick.
            final rate = drift.abs() < 300
                ? 1.0
                : (1.0 + drift / 6000).clamp(0.85, 1.20);
            if ((player.state.rate - rate).abs() > .02 ||
                rate == 1 && player.state.rate != 1) {
              await player.setRate(rate);
            }
          }
          if (request != _videoRequest) return;
          if (playing != player.state.playing) {
            if (playing) {
              await player.play();
            } else {
              await player.pause();
            }
          }
        } catch (_) {
          fail();
        } finally {
          syncing = false;
        }
      });
    } catch (_) {
      fail();
    }
  }

  @override
  void onClose() {
    _releaseVideo();
    super.onClose();
  }

  @override
  void dispose() {
    _releaseVideo();
    _audioHandler.customAction('dispose');
    keyboardSubscription.cancel();
    scrollController.dispose();
    gesturePlayerStateAnimationController?.dispose();
    sleepTimer?.cancel();
    if (GetPlatform.isWindows) {
      Get.delete<WindowsAudioService>();
    }
    // ensure wakelock disabled when player controller disposed
    try {
      _setWakelock(false);
    } catch (e) {
      printERROR(e);
    }
    super.dispose();
  }
}

enum PlayButtonState { paused, playing, loading }
