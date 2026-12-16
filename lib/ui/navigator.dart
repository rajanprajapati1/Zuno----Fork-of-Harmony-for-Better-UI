import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:zuno/models/album.dart';
import 'package:zuno/models/artist.dart';

import 'package:zuno/ui/screens/Artists/artist_screen.dart';
import 'package:zuno/ui/screens/Home/home_screen.dart';

import 'widgets/music_page.dart';
import 'screens/Album/album_screen.dart';
import 'screens/Explore/explore_screen.dart';
import 'screens/Playlist/playlist_screen.dart';
import 'screens/Search/search_result_screen.dart';
import 'screens/Search/search_screen.dart';

class ScreenNavigationSetup {
  ScreenNavigationSetup._();

  static const id = 1;
  static const homeScreen = '/homeScreen';
  static const searchScreen = '/searchScreen';
  static const searchResultScreen = '/searchResultScreen';
  static const artistScreen = '/artistScreen';
  static const albumScreen = '/albumScreen';
  static const playlistScreen = '/playlistScreen';
  static const exploreScreen = '/exploreScreen';
  static const browseSectionScreen = '/browseSectionScreen';
}

class ScreenNavigation extends StatelessWidget {
  const ScreenNavigation({super.key});

  @override
  Widget build(BuildContext context) {
    return Navigator(
        key: Get.nestedKey(ScreenNavigationSetup.id),
        initialRoute: '/homeScreen',
        onGenerateRoute: (settings) {
          Get.routing.args = settings.arguments;
          switch (settings.name) {

            case ScreenNavigationSetup.homeScreen:
              return GetPageRoute(
                  page: () => const HomeScreen(), settings: settings);
            
            case ScreenNavigationSetup.albumScreen:
              final args = settings.arguments;
              final id = args is List ? args[1] as String : (args as (Album?, String)).$2;
              return _musicRoute(
                  page: () => AlbumScreen(
                        key: Key(id),
                      ),
                  settings: settings);
            
            case ScreenNavigationSetup.playlistScreen:
             final id = (settings.arguments as List)[1] as String;
              return _musicRoute(
                  page: () => PlaylistScreen(
                        key: Key(id),
                      ),
                  settings: settings);
            
            case ScreenNavigationSetup.searchScreen:
              return _musicRoute(
                  page: () => const SearchScreen(), settings: settings);
            
            case ScreenNavigationSetup.searchResultScreen:
              return _musicRoute(
                  page: () => const SearchResultScreen(), settings: settings);
            
            case ScreenNavigationSetup.artistScreen:
              final args = settings.arguments as List;
              final id = args[0] ? args[1] : (args[1] as Artist).browseId;
              return _musicRoute(
                  page: () => ArtistScreen(
                        key: Key(id),
                      ),
                  settings: settings);

            case ScreenNavigationSetup.exploreScreen:
              final initialTab = settings.arguments is int
                  ? settings.arguments as int
                  : 0;
              return _musicRoute(
                  page: () => ExploreScreen(initialTab: initialTab),
                  settings: settings);

            case ScreenNavigationSetup.browseSectionScreen:
              final args = settings.arguments as Map<String, dynamic>? ?? {};
              return _musicRoute(
                  page: () => BrowseSectionScreen(
                        title: (args['title'] ?? 'Browse').toString(),
                        browseId: (args['browseId'] ?? '').toString(),
                        params: args['params']?.toString(),
                      ),
                  settings: settings);
            
            default:
              return null;
          }
        });
  }

  GetPageRoute _musicRoute({
    required RouteSettings settings,
    required Widget Function() page,
  }) => GetPageRoute(
    settings: settings,
    page: () => MusicPage(child: page()),
  );
}
