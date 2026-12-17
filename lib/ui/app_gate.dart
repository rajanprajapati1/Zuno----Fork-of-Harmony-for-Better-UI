import 'package:flutter/material.dart';
import 'package:hive/hive.dart';

import 'home.dart';
import 'screens/Anime/anime_home.dart';
import 'screens/Auth/login_screen.dart';
import 'screens/Books/books_home.dart';
import 'screens/KDrama/kdrama_home.dart';
import 'screens/Movies/movie_home.dart';
import 'screens/Podcasts/podcasts_home.dart';
import 'screens/ZunoTube/zunotube_home.dart';

/// Entry route ('/'). Picks the first screen from the saved session:
///   not logged in            -> LoginScreen
///   appMode == 'movies'      -> MovieHome
///   otherwise (music or none) -> music Home
///
/// Login, mode selection and "switch mode" all finish with
/// `Get.offAllNamed('/')`, which rebuilds this gate with the new state.
class AppGate extends StatelessWidget {
  const AppGate({super.key});

  @override
  Widget build(BuildContext context) {
    final prefs = Hive.box('AppPrefs');
    if (prefs.get('isLoggedIn') != true) return const LoginScreen();
    return switch (prefs.get('appMode')) {
      'movies' => const MovieHome(),
      'anime' => const AnimeHome(),
      'kdrama' => const KdramaHome(),
      'books' => const BooksHome(),
      'podcasts' => const PodcastsHome(),
      'zunotube' => const ZunoTubeHome(),
      // no mode picked yet: open Music (Movies/Books/Podcasts/ZunoTube one tap away)
      _ => const Home(),
    };
  }
}
