import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:zuno/ui/navigator.dart';
import 'package:zuno/ui/widgets/music_page.dart';

void main() {
  testWidgets('music detail routes keep the shared dock and route arguments',
      (tester) async {
    addTearDown(Get.reset);
    // Inspect the nested route factory without starting network-backed pages.
    await tester.pumpWidget(const MaterialApp(home: SizedBox.shrink()));
    final context = tester.element(find.byType(SizedBox).last);
    final navigator = const ScreenNavigation().build(context) as Navigator;
    for (final entry in const <String, Object?>{
      ScreenNavigationSetup.playlistScreen: [null, 'playlist'],
      ScreenNavigationSetup.artistScreen: [true, 'artist'],
      ScreenNavigationSetup.albumScreen: [null, 'album'],
      ScreenNavigationSetup.searchScreen: null,
      ScreenNavigationSetup.searchResultScreen: 'query',
      ScreenNavigationSetup.exploreScreen: 0,
      ScreenNavigationSetup.browseSectionScreen: {'title': 'Music'},
    }.entries) {
      final settings = RouteSettings(name: entry.key, arguments: entry.value);
      final route = navigator.onGenerateRoute!(settings) as GetPageRoute;
      expect(route.page!(), isA<MusicPage>(), reason: entry.key);
      expect(route.settings.arguments, entry.value);
      route.dispose();
    }
  });
}
