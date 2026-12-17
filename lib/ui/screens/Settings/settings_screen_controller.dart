import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:zuno/services/permission_service.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../../utils/update_check_flag_file.dart';
import 'package:zuno/services/piped_service.dart';
import '../Library/library_controller.dart';
import '../../widgets/snackbar.dart';
import '../../../utils/helper.dart';
import 'package:zuno/services/music_service.dart';
import 'package:zuno/ui/player/player_controller.dart';
import '../Home/home_screen_controller.dart';
import 'package:zuno/ui/utils/theme_controller.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

enum _DownloadFolderChoice { saved, inApp, browse }

class SettingsScreenController extends GetxController {
  late String _supportDir;
  late final Future<void> _downloadSettingsReady;
  final cacheSongs = false.obs;
  final setBox = Hive.box('AppPrefs');
  final themeModetype = ThemeType.light.obs;
  final skipSilenceEnabled = false.obs;
  final loudnessNormalizationEnabled = false.obs;
  final loudnessBoostDb = 6.0.obs;
  final noOfHomeScreenContent = 10.obs;
  final streamingQuality = AudioQuality.High.obs;
  final playerUi = 0.obs;
  final slidableActionEnabled = true.obs;
  final isIgnoringBatteryOptimizations = false.obs;
  final autoOpenPlayer = false.obs;
  final discoverContentType = "QP".obs;
  final isNewVersionAvailable = false.obs;
  final isLinkedWithPiped = false.obs;
  final stopPlyabackOnSwipeAway = false.obs;
  final currentAppLanguageCode = "en".obs;
  final downloadLocationPath = "".obs;

  /// Ask for a folder every time a download starts.
  final askDownloadLocation = true.obs;
  final exportLocationPath = "".obs;
  final downloadingFormat = "".obs;
  final autoDownloadFavoriteSongEnabled = false.obs;
  final isTransitionAnimationDisabled = false.obs;
  final isBottomNavBarEnabled = false.obs;
  final backgroundPlayEnabled = true.obs;
  final keepScreenAwake = false.obs;
  final restorePlaybackSession = false.obs;
  final cacheHomeScreenData = true.obs;
  final _package = Rxn<PackageInfo>();
  late final Future<bool> updateAvailable;
  String get currentVersion =>
      _package.value == null ? '' : 'V${_package.value!.version}';
  String get versionLabel {
    final package = _package.value;
    if (package == null) return '';
    final build = package.buildNumber;
    return 'Version ${package.version}${build.isEmpty ? "" : " ($build)"}';
  }

  Future<bool> _loadVersion() async {
    try {
      _package.value = await PackageInfo.fromPlatform();
    } on Exception {
      // Package metadata can be unavailable on unsupported platforms.
      return false;
    }
    if (!updateCheckFlag) return false;
    final available = await newVersionCheck(currentVersion);
    isNewVersionAvailable.value = available;
    return available;
  }

  @override
  void onInit() {
    _downloadSettingsReady = _initDownloadSettings();
    _setInitValue();
    updateAvailable = _loadVersion();
    super.onInit();
  }

  /// True on phone-sized screens (shortest side under 600 logical pixels).
  bool get _isPhone {
    final views = WidgetsBinding.instance.platformDispatcher.views;
    if (views.isEmpty) return false;
    final view = views.first;
    return (view.physicalSize / view.devicePixelRatio).shortestSide < 600;
  }

  get currentVision => currentVersion;
  bool get isCurrentPathsupportDownDir =>
      downloadLocationPath.value.isEmpty ||
      downloadLocationPath.value == _inAppDownloadPath;
  String get supportDirPath => _supportDir;
  String get _inAppDownloadPath => p.join(_supportDir, 'Music');

  Future<void> _initDownloadSettings() async {
    askDownloadLocation.value = setBox.get('askDownloadLocation') ?? true;
    _supportDir = (await getApplicationSupportDirectory()).path;
    await Directory(_inAppDownloadPath).create(recursive: true);
    final saved = setBox.get('downloadLocationPath');
    downloadLocationPath.value = saved is String &&
            p.isAbsolute(saved) &&
            !(GetPlatform.isDesktop && saved.contains("emulated"))
        ? p.normalize(saved)
        : _inAppDownloadPath;
  }

  Future<void> _setInitValue() async {
    final isDesktop = GetPlatform.isDesktop;
    final appLang = setBox.get('currentAppLanguageCode') ?? "en";
    currentAppLanguageCode.value = appLang == "zh_Hant"
        ? "zh-TW"
        : appLang == "zh_Hans"
            ? "zh-CN"
            : appLang;
    // Phones always get bottom tabs: the side bar is a fixed 200px and takes
    // over half of a phone screen. Tablets keep the user's choice.
    isBottomNavBarEnabled.value = isDesktop
        ? false
        : _isPhone || (setBox.get("isBottomNavBarEnabled") ?? false);
    int homeLimit = setBox.get("noOfHomeScreenContent") ?? 10;
    noOfHomeScreenContent.value = homeLimit;
    isTransitionAnimationDisabled.value =
        setBox.get("isTransitionAnimationDisabled") ?? false;
    cacheSongs.value = setBox.get('cacheSongs') ?? false;
    themeModetype.value = ThemeType.values[setBox.get('themeModeType') ?? ThemeType.light.index];
    skipSilenceEnabled.value =
        isDesktop ? false : setBox.get("skipSilenceEnabled");
    loudnessNormalizationEnabled.value = isDesktop
        ? false
        : (setBox.get("loudnessNormalizationEnabled") ?? false);
    loudnessBoostDb.value = isDesktop
        ? 0.0
        : ((setBox.get("loudnessBoostDb") as num?)?.toDouble() ?? 6.0)
            .clamp(0.0, 20.0);
    autoOpenPlayer.value = (setBox.get("autoOpenPlayer") ?? true);
    restorePlaybackSession.value =
        setBox.get("restrorePlaybackSession") ?? false;
    cacheHomeScreenData.value = setBox.get("cacheHomeScreenData") ?? true;
    streamingQuality.value =
        AudioQuality.values[setBox.get('streamingQuality')];
    playerUi.value = isDesktop ? 0 : (setBox.get('playerUi') ?? 0);
    backgroundPlayEnabled.value = setBox.get("backgroundPlayEnabled") ?? true;
    keepScreenAwake.value =
        setBox.get("keepScreenAwake") ?? GetPlatform.isDesktop ? true : false;
    exportLocationPath.value =
        setBox.get("exportLocationPath") ?? "/storage/emulated/0/Music";
    downloadingFormat.value = setBox.get('downloadingFormat') ?? "m4a";
    discoverContentType.value = setBox.get('discoverContentType') ?? "QP";
    slidableActionEnabled.value = setBox.get('slidableActionEnabled') ?? true;
    if (setBox.containsKey("piped")) {
      isLinkedWithPiped.value = setBox.get("piped")['isLoggedIn'];
    }
    stopPlyabackOnSwipeAway.value =
        setBox.get('stopPlyabackOnSwipeAway') ?? false;
    if (GetPlatform.isAndroid) {
      isIgnoringBatteryOptimizations.value =
          (await Permission.ignoreBatteryOptimizations.isGranted);
    }
    autoDownloadFavoriteSongEnabled.value =
        setBox.get("autoDownloadFavoriteSongEnabled") ?? false;
  }

  void setAppLanguage(String? val) {
    Get.updateLocale(Locale(val!));
    Get.find<MusicServices>().hlCode = val;
    Get.find<HomeScreenController>().loadContentFromNetwork(silent: true);
    currentAppLanguageCode.value = val;
    setBox.put('currentAppLanguageCode', val);
  }

  void setContentNumber(int? no) {
    noOfHomeScreenContent.value = no!;
    setBox.put("noOfHomeScreenContent", no);
  }

  void setStreamingQuality(dynamic val) {
    setBox.put("streamingQuality", AudioQuality.values.indexOf(val));
    streamingQuality.value = val;
  }

  void setPlayerUi(dynamic val) {
    final playerCon = Get.find<PlayerController>();
    setBox.put("playerUi", val);
    if (val == 1 && playerCon.gesturePlayerStateAnimationController == null) {
      playerCon.initGesturePlayerStateAnimationController();
    }

    playerUi.value = val;
  }

  void enableBottomNavBar(bool val) {
    final homeScrCon = Get.find<HomeScreenController>();
    final playerCon = Get.find<PlayerController>();
    if (val && homeScrCon.tabIndex.value >= 4) {
      homeScrCon.onBottonBarTabSelected(0);
    }
    isBottomNavBarEnabled.value = val;
    if (!Get.find<PlayerController>().initFlagForPlayer) {
      playerCon.playerPanelMinHeight.value =
          val ? 64.0 : 64.0 + Get.mediaQuery.viewPadding.bottom;
    }
    setBox.put("isBottomNavBarEnabled", val);
  }

  void toggleSlidableAction(bool val) {
    setBox.put("slidableActionEnabled", val);
    slidableActionEnabled.value = val;
  }

  void changeDownloadingFormat(String? val) {
    setBox.put("downloadingFormat", val);
    downloadingFormat.value = val!;
  }

  Future<void> setExportedLocation() async {
    if (!await PermissionService.getExtStoragePermission()) {
      return;
    }

    final String? pickedFolderPath = await FilePicker.platform
        .getDirectoryPath(dialogTitle: "Select export file folder");
    if (pickedFolderPath == '/' || pickedFolderPath == null) {
      return;
    }

    setBox.put("exportLocationPath", pickedFolderPath);
    exportLocationPath.value = pickedFolderPath;
  }

  /// Sets the default used by downloads and automatic saves.
  Future<void> setDownloadLocation() async {
    await _downloadSettingsReady;
    final path = await _pickDownloadFolder(downloadLocationPath.value);
    if (path == null) return;
    await setBox.put('downloadLocationPath', path);
    downloadLocationPath.value = path;
  }

  Future<String?> resolveDownloadLocation({required bool automatic}) async {
    await _downloadSettingsReady;
    final saved = downloadLocationPath.value;
    if (automatic || !askDownloadLocation.value) {
      if (await _canWriteDownloadFolder(saved)) return saved;
      if (automatic) return null;
    }

    final choice = await Get.dialog<_DownloadFolderChoice>(
      SimpleDialog(
        title: const Text('Save downloads to'),
        children: [
          SimpleDialogOption(
            onPressed: () => Get.back(result: _DownloadFolderChoice.saved),
            child: Text(saved == _inAppDownloadPath ? 'Inside Zuno' : saved),
          ),
          if (saved != _inAppDownloadPath)
            SimpleDialogOption(
              onPressed: () => Get.back(result: _DownloadFolderChoice.inApp),
              child: const Text('Inside Zuno'),
            ),
          SimpleDialogOption(
            onPressed: () => Get.back(result: _DownloadFolderChoice.browse),
            child: const Text('Choose folder…'),
          ),
          SimpleDialogOption(
            onPressed: () => Get.back(),
            child: Text('cancel'.tr),
          ),
        ],
      ),
    );
    switch (choice) {
      case _DownloadFolderChoice.saved:
        return await _checkDownloadFolder(saved) ? saved : null;
      case _DownloadFolderChoice.inApp:
        return await _checkDownloadFolder(_inAppDownloadPath)
            ? _inAppDownloadPath
            : null;
      case _DownloadFolderChoice.browse:
        return _pickDownloadFolder(saved);
      case null:
        return null;
    }
  }

  Future<String?> _pickDownloadFolder(String initialDirectory) async {
    try {
      final selection = await FilePicker.platform.getDirectoryPath(
        dialogTitle: 'Select downloads folder',
        initialDirectory: initialDirectory,
      );
      if (selection == null) return null;
      final path = p.normalize(selection);
      return await _checkDownloadFolder(path) ? path : null;
    } catch (_) {
      _showDownloadFolderError();
      return null;
    }
  }

  Future<bool> _checkDownloadFolder(String path) async {
    if (p.isAbsolute(path) && p.dirname(path) != path) {
      if (await _canWriteDownloadFolder(path)) return true;
      if (GetPlatform.isAndroid && path != _inAppDownloadPath) {
        if (!await PermissionService.getExtStoragePermission()) return false;
        if (await _canWriteDownloadFolder(path)) return true;
      }
    }
    _showDownloadFolderError();
    return false;
  }

  Future<bool> _canWriteDownloadFolder(String path) async {
    if (!p.isAbsolute(path) || p.dirname(path) == path) return false;
    try {
      final directory = Directory(path);
      if (path == _inAppDownloadPath) await directory.create(recursive: true);
      final probe = await directory.createTemp('.zuno-write-');
      await probe.delete();
      return true;
    } on FileSystemException {
      return false;
    }
  }

  void _showDownloadFolderError() {
    Get.snackbar(
      "Can't save here",
      'Choose a writable folder or save inside Zuno.',
      snackPosition: SnackPosition.BOTTOM,
      margin: const EdgeInsets.all(12),
    );
  }

  void toggleAskDownloadLocation(bool val) {
    setBox.put('askDownloadLocation', val);
    askDownloadLocation.value = val;
  }

  void disableTransitionAnimation(bool val) {
    setBox.put('isTransitionAnimationDisabled', val);
    isTransitionAnimationDisabled.value = val;
  }

  Future<void> clearImagesCache() async {
    final tempImgDirPath =
        "${(await getApplicationCacheDirectory()).path}/libCachedImageData";
    final tempImgDir = Directory(tempImgDirPath);
    try {
      if (await tempImgDir.exists()) {
        await tempImgDir.delete(recursive: true);
      }
      // ignore: empty_catches
    } catch (e) {}
  }

  Future<void> resetDownloadLocation() async {
    await _downloadSettingsReady;
    await setBox.put('downloadLocationPath', _inAppDownloadPath);
    downloadLocationPath.value = _inAppDownloadPath;
  }

  void onThemeChange(dynamic val) {
    setBox.put('themeModeType', ThemeType.values.indexOf(val));
    themeModetype.value = val;
    Get.find<ThemeController>().changeThemeModeType(val);
  }

  void onContentChange(dynamic value) {
    setBox.put('discoverContentType', value);
    discoverContentType.value = value;
    Get.find<HomeScreenController>().changeDiscoverContent(value);
  }

  void toggleCachingSongsValue(bool value) {
    setBox.put("cacheSongs", value);
    cacheSongs.value = value;
  }

  void toggleSkipSilence(bool val) {
    Get.find<PlayerController>().toggleSkipSilence(val);
    setBox.put('skipSilenceEnabled', val);
    skipSilenceEnabled.value = val;
  }

  Future<void> setLoudnessBoostDb(double db) async {
    final clamped = db.clamp(0.0, 20.0);
    loudnessBoostDb.value = clamped;
    setBox.put("loudnessBoostDb", clamped);
    if (Get.isRegistered<AudioHandler>()) {
      await Get.find<AudioHandler>()
          .customAction('setLoudnessBoost', {'db': clamped});
    }
  }

  void toggleLoudnessNormalization(bool val) {
    Get.find<PlayerController>().toggleLoudnessNormalization(val);
    setBox.put("loudnessNormalizationEnabled", val);
    loudnessNormalizationEnabled.value = val;
  }

  void toggleRestorePlaybackSession(bool val) {
    setBox.put("restrorePlaybackSession", val);
    restorePlaybackSession.value = val;
  }

  Future<void> toggleCacheHomeScreenData(bool val) async {
    setBox.put("cacheHomeScreenData", val);
    cacheHomeScreenData.value = val;
    if (!val) {
      Hive.openBox("homeScreenData").then((box) async {
        await box.clear();
        await box.close();
      });
    } else {
      await Hive.openBox("homeScreenData");
      Get.find<HomeScreenController>().cachedHomeScreenData(updateAll: true);
    }
  }

  void toggleAutoDownloadFavoriteSong(bool val) {
    setBox.put("autoDownloadFavoriteSongEnabled", val);
    autoDownloadFavoriteSongEnabled.value = val;
  }

  void toggleBackgroundPlay(bool val) {
    setBox.put('backgroundPlayEnabled', val);
    backgroundPlayEnabled.value = val;
  }

  void toggleKeepScreenAwake(bool val) {
    setBox.put('keepScreenAwake', val);
    keepScreenAwake.value = val;
    try {
        if (val) {
          // enable wakelock immediately if music is playing
          if (Get.find<PlayerController>().buttonState.value ==
              PlayButtonState.playing) {
            WakelockPlus.enable();
          }
        } else {
          WakelockPlus.disable();
        }
     
    } catch (e) {
      // ignore if player/controller not available
    }
  }

  Future<void> enableIgnoringBatteryOptimizations() async {
    await Permission.ignoreBatteryOptimizations.request();
    isIgnoringBatteryOptimizations.value =
        await Permission.ignoreBatteryOptimizations.isGranted;
  }

  void toggleAutoOpenPlayer(bool val) {
    setBox.put('autoOpenPlayer', val);
    autoOpenPlayer.value = val;
  }

  Future<void> unlinkPiped() async {
    Get.find<PipedServices>().logout();
    isLinkedWithPiped.value = false;
    Get.find<LibraryPlaylistsController>().removePipedPlaylists();
    final box = await Hive.openBox('blacklistedPlaylist');
    box.clear();
    ScaffoldMessenger.of(Get.context!).showSnackBar(
        snackbar(Get.context!, "unlinkAlert".tr, size: SanckBarSize.MEDIUM));
    box.close();
  }

  Future<void> resetAppSettingsToDefault() async {
    await setBox.clear();
  }

  void toggleStopPlyabackOnSwipeAway(bool val) {
    setBox.put('stopPlyabackOnSwipeAway', val);
    stopPlyabackOnSwipeAway.value = val;
  }

  Future<void> closeAllDatabases() async {
    await Hive.close();
  }

  Future<String> get dbDir async {
    if (GetPlatform.isDesktop) {
      return "$supportDirPath/db";
    } else {
      return (await getApplicationDocumentsDirectory()).path;
    }
  }
}
