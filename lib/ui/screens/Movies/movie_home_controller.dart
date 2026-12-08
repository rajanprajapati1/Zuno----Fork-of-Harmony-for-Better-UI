import 'package:get/get.dart';
import 'package:zuno/models/movie.dart';
import 'package:zuno/models/tv_show.dart';
import 'package:zuno/services/movie_stream_service.dart';
import 'package:zuno/services/tmdb_service.dart';

class MovieHomeController extends GetxController {
  final TmdbService _tmdbService = Get.find<TmdbService>();

  final trendingMovies = <Movie>[].obs;
  final featuredSeries = <TvShow>[].obs;
  final popularMovies = <Movie>[].obs;
  final topRatedMovies = <Movie>[].obs;
  final nowPlayingMovies = <Movie>[].obs;
  final upcomingMovies = <Movie>[].obs;
  final indianMovies = <Movie>[].obs;
  final genres = <Genre>[].obs;

  final selectedGenreId = RxnInt();
  final genreMovies = <Movie>[].obs;
  final isLoadingGenre = false.obs;

  final isLoading = true.obs;
  final selectedTabIndex = 0.obs;

  @override
  void onInit() {
    super.onInit();
    if (!Get.isRegistered<MovieStreamService>()) {
      Get.put(MovieStreamService());
    }
    Get.find<MovieStreamService>().ensureInitialized();
    refresh();
  }

  Future<void> loadContent() async {
    isLoading.value = true;
    try {
      await Future.wait([
        _loadTrending(),
        _loadPopular(),
        _loadTopRated(),
        _loadNowPlaying(),
        _loadUpcoming(),
        _loadIndian(),
        _loadGenres(),
      ]);
    } catch (e) {
      printError(info: 'Error loading movie content: $e');
    } finally {
      isLoading.value = false;
    }
  }

  Future<void> selectGenre(int? genreId) async {
    if (genreId == null) {
      selectedGenreId.value = null;
      genreMovies.clear();
      isLoadingGenre.value = false;
      return;
    }

    selectedGenreId.value = genreId;
    isLoadingGenre.value = true;
    try {
      final movies = await _tmdbService.getMoviesByGenre(genreId);
      if (selectedGenreId.value == genreId) {
        genreMovies.value = movies;
      }
    } catch (e) {
      printError(info: 'Error loading movies for genre $genreId: $e');
      if (selectedGenreId.value == genreId) {
        genreMovies.clear();
      }
    } finally {
      if (selectedGenreId.value == genreId || selectedGenreId.value == null) {
        isLoadingGenre.value = false;
      }
    }
  }

  Future<void> _loadTrending() async {
    trendingMovies.value = await _tmdbService.getTrending();
  }

  Future<void> _loadFeaturedSeries() async {
    try {
      featuredSeries.value = await _tmdbService.getTrendingTv();
    } catch (error) {
      printError(info: 'Error loading featured series: $error');
    }
  }

  Future<void> _loadPopular() async {
    popularMovies.value = await _tmdbService.getPopular();
  }

  Future<void> _loadTopRated() async {
    topRatedMovies.value = await _tmdbService.getTopRated();
  }

  Future<void> _loadNowPlaying() async {
    nowPlayingMovies.value = await _tmdbService.getNowPlaying();
  }

  Future<void> _loadUpcoming() async {
    upcomingMovies.value = await _tmdbService.getUpcoming();
  }

  Future<void> _loadIndian() async {
    indianMovies.value = await _tmdbService.discoverMovies();
  }

  Future<void> _loadGenres() async {
    genres.value = await _tmdbService.getGenres();
  }

  Future<void> refresh() async {
    await Future.wait([loadContent(), _loadFeaturedSeries()]);
  }
}
