import 'dart:io';
import 'package:audio_service/audio_service.dart';
import 'package:flutter/material.dart';
import 'package:zuno/services/session_guard.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:path_provider/path_provider.dart';
import 'package:terminate_restart/terminate_restart.dart';

import 'package:zuno/ui/screens/Search/search_screen_controller.dart';
import 'package:zuno/utils/get_localization.dart';
import 'package:zuno/services/downloader.dart';
import 'package:zuno/services/piped_service.dart';
import 'utils/app_link_controller.dart';
import 'package:zuno/services/audio_handler.dart';
import 'package:zuno/services/music_service.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:zuno/ui/app_gate.dart';
import 'package:zuno/utils/helper.dart';
import 'package:zuno/ui/player/player_controller.dart';
import 'ui/screens/Settings/settings_screen_controller.dart';
import 'package:zuno/ui/utils/theme_controller.dart';
import 'ui/screens/Home/home_screen_controller.dart';
import 'ui/screens/Library/library_controller.dart';
import 'utils/system_tray.dart';
import 'utils/update_check_flag_file.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await _loadBundledRootCerts();
  await _initFirebase();
  await initHive();
  _setAppInitPrefs();
  startApplicationServices();
  Get.put<AudioHandler>(await initAudioService(), permanent: true);
  WidgetsBinding.instance.addObserver(LifecycleHandler());
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  TerminateRestart.instance.initialize();
  runApp(const MyApp());
  SessionGuard.start();
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  // This widget is the root of your application.
  @override
  Widget build(BuildContext context) {
    if (!GetPlatform.isDesktop) Get.put(AppLinksController());
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    return GetMaterialApp(
        title: 'Zuno',
        initialRoute: '/',
        getPages: [GetPage(name: '/', page: () => const AppGate())],
        debugShowCheckedModeBanner: false,
        translations: Languages(),
        locale:
            Locale(Hive.box('AppPrefs').get('currentAppLanguageCode') ?? "en"),
        fallbackLocale: const Locale("en"),
        builder: (context, child) {
          final mQuery = MediaQuery.of(context);
          final scale =
              mQuery.textScaler.clamp(minScaleFactor: 1.0, maxScaleFactor: 1.1);
          return Stack(
            children: [
              GetX<ThemeController>(
                builder: (controller) => MediaQuery(
                  data: mQuery.copyWith(textScaler: scale),
                  child: AnimatedTheme(
                      duration: const Duration(milliseconds: 700),
                      data: controller.themedata.value!,
                      child: child!),
                ),
              ),
              GestureDetector(
                child: Align(
                  alignment: Alignment.bottomCenter,
                  child: Container(
                    color: Colors.transparent,
                    height: mQuery.padding.bottom,
                    width: mQuery.size.width,
                  ),
                ),
              )
            ],
          );
        });
  }
}

Future<void> startApplicationServices() async {
  Get.lazyPut(() => PipedServices(), fenix: true);
  Get.lazyPut(() => MusicServices(), fenix: true);
  Get.lazyPut(() => ThemeController(), fenix: true);
  Get.lazyPut(() => PlayerController(), fenix: true);
  Get.lazyPut(() => HomeScreenController(), fenix: true);
  Get.lazyPut(() => LibrarySongsController(), fenix: true);
  Get.lazyPut(() => LibraryPlaylistsController(), fenix: true);
  Get.lazyPut(() => LibraryAlbumsController(), fenix: true);
  Get.lazyPut(() => LibraryArtistsController(), fenix: true);
  Get.lazyPut(() => SettingsScreenController(), fenix: true);
  Get.lazyPut(() => Downloader(), fenix: true);
  if (GetPlatform.isDesktop) {
    Get.lazyPut(() => SearchScreenController(), fenix: true);
    Get.put(DesktopSystemTray());
  }
}

/// Firebase Auth backs the login screen. Android reads google-services.json
/// and iOS GoogleService-Info.plist; other platforms have no config, so the
/// app still starts (only the demo login works there).
Future<void> _loadBundledRootCerts() async {
  if (!Platform.isAndroid) return;
  try {
    final data = await rootBundle.load('assets/certs/roots.pem');
    SecurityContext.defaultContext
        .setTrustedCertificatesBytes(data.buffer.asUint8List());
  } catch (e) {
    printERROR('Root CA bundle load failed: $e');
  }
}

Future<void> _initFirebase() async {
  if (!GetPlatform.isAndroid && !GetPlatform.isIOS) return;
  try {
    await Firebase.initializeApp();
  } catch (e) {
    printERROR("Firebase init failed: $e");
  }
}

initHive() async {
  String applicationDataDirectoryPath;
  if (GetPlatform.isDesktop) {
    applicationDataDirectoryPath =
        "${(await getApplicationSupportDirectory()).path}/db";
  } else {
    applicationDataDirectoryPath =
        (await getApplicationDocumentsDirectory()).path;
  }
  await Hive.initFlutter(applicationDataDirectoryPath);
  await Hive.openBox("SongsCache");
  await Hive.openBox("SongDownloads");
  await Hive.openBox('SongsUrlCache');
  await Hive.openBox("AppPrefs");
}

void _setAppInitPrefs() {
  final appPrefs = Hive.box('AppPrefs');
  if (appPrefs.isNotEmpty && !appPrefs.containsKey('lightThemeIntroduced')) {
    if (appPrefs.get('themeModeType') == ThemeType.dynamic.index) {
      appPrefs.put('themeModeType', ThemeType.light.index);
    }
    appPrefs.put('lightThemeIntroduced', true);
  }
  if (appPrefs.isEmpty) {
    appPrefs.putAll({
      'themeModeType': ThemeType.light.index,
      'lightThemeIntroduced': true,
      "cacheSongs": false,
      "skipSilenceEnabled": false,
      'streamingQuality': 1,
      'themePrimaryColor': 4278199603,
      'discoverContentType': "QP",
      'newVersionVisibility': updateCheckFlag,
      "cacheHomeScreenData": true
    });
  }
}

class LifecycleHandler extends WidgetsBindingObserver {
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) async {
    if (state == AppLifecycleState.resumed) {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
      SessionGuard.verify();
    } else if (state == AppLifecycleState.detached) {
      await Get.find<AudioHandler>().customAction("saveSession");
    }
  }
}
