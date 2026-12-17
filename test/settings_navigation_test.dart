import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive/hive.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:zuno/ui/screens/Settings/settings_screen.dart';
import 'package:zuno/ui/screens/Settings/settings_screen_controller.dart';
import 'package:zuno/ui/utils/theme_controller.dart';

class _TestPaths extends PathProviderPlatform {
  _TestPaths(this.directory);

  final Directory directory;

  @override
  Future<String?> getApplicationSupportPath() async => directory.path;
}

class _TestThemeController extends GetxController implements ThemeController {
  @override
  final themedata = Rxn<ThemeData>(ThemeData.light());

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  for (final isMovies in [false, true]) {
    final mode = isMovies ? 'Movies' : 'Music';

    testWidgets('$mode settings and categories open as full pages',
        (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 680);
      tester.view.padding = const FakeViewPadding(top: 24);
      addTearDown(tester.view.reset);

      final originalPaths = PathProviderPlatform.instance;
      final directory = await tester.runAsync(() async {
        final directory =
            await Directory.systemTemp.createTemp('zuno-settings-');
        PathProviderPlatform.instance = _TestPaths(directory);
        Hive.init(directory.path);
        final prefs = await Hive.openBox('AppPrefs');
        await prefs.put('streamingQuality', 1);
        await prefs.put('skipSilenceEnabled', false);
        PackageInfo.setMockInitialValues(
            appName: 'Zuno',
            packageName: 'test.zuno',
            version: '3.2.1',
            buildNumber: '47',
            buildSignature: '');
        final settings = Get.put(SettingsScreenController());
        await settings.resolveDownloadLocation(automatic: true);
        return directory;
      });
      Get.put<ThemeController>(_TestThemeController());
      addTearDown(() async {
        Get.reset();
        PathProviderPlatform.instance = originalPaths;
        await Hive.close();
        await directory!.delete(recursive: true);
      });

      await tester.pumpWidget(
        GetMaterialApp(
          getPages: [
            GetPage(
              name: '/',
              page: () {
                final savedMode = Hive.box('AppPrefs').get('appMode');
                final movies =
                    savedMode == null ? isMovies : savedMode == 'movies';
                return Navigator(
                  onGenerateRoute: (_) => MaterialPageRoute<void>(
                    builder: (context) => Scaffold(
                      body: TextButton(
                        onPressed: () =>
                            SettingsScreen.open(context, isMovies: movies),
                        child:
                            Text(movies ? 'Movies browser' : 'Music browser'),
                      ),
                    ),
                  ),
                );
              },
            ),
          ],
        ),
      );

      final browser = find.text('$mode browser');
      await tester.tap(browser);
      await tester.pumpAndSettle();
      expect(browser, findsNothing);
      expect(find.byType(DraggableScrollableSheet), findsNothing);
      expect(find.text('Profile'), findsOneWidget);
      expect(find.text('My Zuno'), findsOneWidget);
      expect(find.text('Version 3.2.1 (47)'), findsOneWidget);
      expect(find.text('Movies & TV'), findsNothing);
      expect(
        Theme.of(tester.element(find.text('App Settings'))).brightness,
        Brightness.light,
      );

      final back = find.byTooltip('Back');
      await tester.tap(find.text('Manage Account'));
      await tester.pumpAndSettle();
      expect(find.text('Zuno account'), findsOneWidget);
      await tester.tap(back);
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Search settings'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'language');
      await tester.pumpAndSettle();
      expect(find.text('Appearance'), findsOneWidget);
      expect(find.text('download'), findsNothing);
      await tester.tap(back);
      await tester.pumpAndSettle();
      await tester.tap(find.text('About Zuno'));
      await tester.pumpAndSettle();
      expect(find.text('Latest release'), findsOneWidget);
      expect(find.text('Version 3.2.1 (47)'), findsOneWidget);
      await tester.tap(back);
      await tester.pumpAndSettle();
      await tester.tap(find.text('App Settings'));
      await tester.pumpAndSettle();
      expect(find.text('Profile'), findsNothing);

      await tester.tap(find.text('download'));
      await tester.pumpAndSettle();
      expect(find.text('Ask where to save'), findsOneWidget);
      expect(find.byType(DraggableScrollableSheet), findsNothing);
      await tester.tap(back);
      await tester.pumpAndSettle();
      expect(find.text('download'), findsOneWidget);

      await tester.tap(back);
      await tester.pumpAndSettle();
      expect(find.text('Profile'), findsOneWidget);

      await tester.tap(back);
      await tester.pumpAndSettle();
      expect(browser, findsOneWidget);

      await tester.tap(browser);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Profile'));
      await tester.pumpAndSettle();
      expect(find.text('Music'), findsOneWidget);
      expect(find.text('Movies & TV'), findsOneWidget);
      expect(find.text('Podcasts'), findsOneWidget);
      expect(find.text('ZunoTube'), findsOneWidget);
      await tester.runAsync(() async {
        await tester.tap(find.text(isMovies ? 'Music' : 'Movies & TV'));
        await Hive.box('AppPrefs').flush();
      });
      await tester.pumpAndSettle();
      expect(find.text(isMovies ? 'Music browser' : 'Movies browser'),
          findsOneWidget);
      expect(find.text('App Settings'), findsNothing);
    });
  }
}
