import 'package:zuno/models/title_extras.dart';
import 'package:dio/dio.dart';
import 'package:zuno/models/movie.dart';
import 'package:zuno/models/tv_show.dart';

class TmdbService {
  static const String _primaryBaseUrl = 'https://api.themoviedb.org/3';
  static const String _mirrorBaseUrl = 'https://api.tmdb.org/3';
  static const String _cinemetaBaseUrl = 'https://v3-cinemeta.strem.io';
  static const String _tvmazeBaseUrl = 'https://api.tvmaze.com';

  static const String _bearerToken =
      'eyJhbGciOiJIUzI1NiJ9.eyJhdWQiOiIwMTFmMGY4MjYxMTAzMDk1MTRiM2U5MjMxODY3NjE0ZSIsInN1YiI6IjY0ZDM1ZDZhMDM3MjY0MDBmZmZjN2M3ZCIsInNjb3BlcyI6WyJhcGlfcmVhZCJdLCJ2ZXJzaW9uIjoxfQ.TpzrrzlL_IEwa7uovSoSWI_8fwByw8FbP0aCbMk_2Y0';

  late final Dio _dio;
  late final Dio _mirrorDio;
  late final Dio _fallbackDio;

  /// Maps synthetic numeric IDs -> IMDb IDs when items come from Cinemeta.
  final Map<int, String> _movieImdbMap = {};
  final Map<int, String> _tvImdbMap = {};

  /// Caches Cinemeta TV episodes per (tvId, seasonNumber) so getSeasonEpisodes
  /// works seamlessly without TMDB.
  final Map<int, Map<int, List<Episode>>> _cinemetaEpisodesCache = {};

  static final List<Genre> _defaultGenres = [
    Genre(id: 28, name: 'Action'),
    Genre(id: 12, name: 'Adventure'),
    Genre(id: 16, name: 'Animation'),
    Genre(id: 35, name: 'Comedy'),
    Genre(id: 80, name: 'Crime'),
    Genre(id: 99, name: 'Documentary'),
    Genre(id: 18, name: 'Drama'),
    Genre(id: 10751, name: 'Family'),
    Genre(id: 14, name: 'Fantasy'),
    Genre(id: 36, name: 'History'),
    Genre(id: 27, name: 'Horror'),
    Genre(id: 10402, name: 'Music'),
    Genre(id: 9648, name: 'Mystery'),
    Genre(id: 10749, name: 'Romance'),
    Genre(id: 878, name: 'Science Fiction'),
    Genre(id: 53, name: 'Thriller'),
    Genre(id: 10752, name: 'War'),
    Genre(id: 37, name: 'Western'),
  ];

  TmdbService() {
    final headers = {
      'Authorization': 'Bearer $_bearerToken',
      'Content-Type': 'application/json',
    };
    const connectTimeout = Duration(seconds: 7);
    const receiveTimeout = Duration(seconds: 10);

    _dio = Dio(BaseOptions(
      baseUrl: _primaryBaseUrl,
      connectTimeout: connectTimeout,
      receiveTimeout: receiveTimeout,
      headers: headers,
    ));

    _mirrorDio = Dio(BaseOptions(
      baseUrl: _mirrorBaseUrl,
      connectTimeout: connectTimeout,
      receiveTimeout: receiveTimeout,
      headers: headers,
    ));

    _fallbackDio = Dio(BaseOptions(
      connectTimeout: const Duration(seconds: 8),
      receiveTimeout: const Duration(seconds: 12),
    ));
  }

  Future<Response<dynamic>> _tmdbGet(
    String path, {
    Map<String, dynamic>? queryParameters,
  }) async {
    try {
      return await _dio.get(path, queryParameters: queryParameters);
    } catch (_) {
      return await _mirrorDio.get(path, queryParameters: queryParameters);
    }
  }

  // ==================== MOVIES ====================

  Future<List<Movie>> discoverMovies({int page = 1}) async {
    try {
      final response = await _tmdbGet('/discover/movie', queryParameters: {
        'language': 'en-US',
        'region': 'IN',
        'with_original_language': 'hi',
        'sort_by': 'popularity.desc',
        'page': page,
      });
      return _parseMovieList(response.data);
    } catch (_) {
      return _cinemetaSearchMovies('hindi');
    }
  }

  Future<List<Movie>> getTrending({String timeWindow = 'week'}) async {
    try {
      final response =
          await _tmdbGet('/trending/movie/$timeWindow', queryParameters: {
        'language': 'en-US',
      });
      return _parseMovieList(response.data);
    } catch (_) {
      return _cinemetaCatalogMovies('top');
    }
  }

  Future<List<Movie>> getTopRated({int page = 1}) async {
    try {
      final response = await _tmdbGet('/movie/top_rated', queryParameters: {
        'language': 'en-US',
        'region': 'IN',
        'page': page,
      });
      return _parseMovieList(response.data);
    } catch (_) {
      return _cinemetaCatalogMovies('imdbRating');
    }
  }

  Future<List<Movie>> getNowPlaying({int page = 1}) async {
    try {
      final response = await _tmdbGet('/movie/now_playing', queryParameters: {
        'language': 'en-US',
        'region': 'IN',
        'page': page,
      });
      return _parseMovieList(response.data);
    } catch (_) {
      return _cinemetaCatalogMovies('top');
    }
  }

  Future<List<Movie>> getUpcoming({int page = 1}) async {
    try {
      final response = await _tmdbGet('/movie/upcoming', queryParameters: {
        'language': 'en-US',
        'region': 'IN',
        'page': page,
      });
      return _parseMovieList(response.data);
    } catch (_) {
      return _cinemetaCatalogMovies('year');
    }
  }

  Future<List<Movie>> getPopular({int page = 1}) async {
    try {
      final response = await _tmdbGet('/movie/popular', queryParameters: {
        'language': 'en-US',
        'region': 'IN',
        'page': page,
      });
      return _parseMovieList(response.data);
    } catch (_) {
      return _cinemetaCatalogMovies('top');
    }
  }

  Future<List<Movie>> searchMovies(String query, {int page = 1}) async {
    try {
      final response = await _tmdbGet('/search/movie', queryParameters: {
        'query': query,
        'language': 'en-US',
        'page': page,
        'include_adult': false,
      });
      return _parseMovieList(response.data);
    } catch (_) {
      return _cinemetaSearchMovies(query);
    }
  }

  Future<MovieDetail> getMovieDetails(int movieId) async {
    final mappedImdb = _movieImdbMap[movieId];
    if (mappedImdb != null) {
      return _cinemetaMovieDetail(movieId, mappedImdb);
    }

    try {
      final response = await _tmdbGet('/movie/$movieId', queryParameters: {
        'language': 'en-US',
        'append_to_response':
            'credits,videos,similar,external_ids,images,release_dates',
        'include_image_language': 'en,null',
      });

      final data = response.data;
      final movie = Movie.fromJson(data);

      final genres =
          (data['genres'] as List?)?.map((g) => Genre.fromJson(g)).toList() ??
              [];

      final cast = (data['credits']?['cast'] as List?)
              ?.take(20)
              .map((c) => CastMember.fromJson(c))
              .toList() ??
          [];

      final trailers = (data['videos']?['results'] as List?)
              ?.map((v) => MovieTrailer.fromJson(v))
              .toList() ??
          [];

      final similar = (data['similar']?['results'] as List?)
              ?.map((m) => Movie.fromJson(m))
              .toList() ??
          [];

      return MovieDetail(
        extras: TitleExtras.fromTmdb(data),
        movie: movie,
        runtime: data['runtime'],
        genres: genres,
        cast: cast,
        trailers: trailers,
        similar: similar,
        tagline: data['tagline'],
        imdbId: data['imdb_id'] ?? data['external_ids']?['imdb_id'],
      );
    } catch (e) {
      if (mappedImdb != null) {
        return _cinemetaMovieDetail(movieId, mappedImdb);
      }
      rethrow;
    }
  }

  Future<List<Genre>> getGenres() async {
    try {
      final response = await _tmdbGet('/genre/movie/list', queryParameters: {
        'language': 'en',
      });
      return (response.data['genres'] as List)
          .map((g) => Genre.fromJson(g))
          .toList();
    } catch (_) {
      return _defaultGenres;
    }
  }

  Future<List<Movie>> getMoviesByGenre(int genreId, {int page = 1}) async {
    try {
      final response = await _tmdbGet('/discover/movie', queryParameters: {
        'language': 'en-US',
        'with_genres': genreId,
        'sort_by': 'popularity.desc',
        'page': page,
      });
      return _parseMovieList(response.data);
    } catch (_) {
      final genreName = _defaultGenres
          .where((g) => g.id == genreId)
          .map((g) => g.name)
          .firstOrNull;
      if (genreName != null) {
        return _cinemetaCatalogMovies('top', genre: genreName);
      }
      return _cinemetaCatalogMovies('top');
    }
  }

  // ==================== TV SHOWS ====================

  Future<List<TvShow>> discoverTvShows({int page = 1}) async {
    try {
      final response = await _tmdbGet('/discover/tv', queryParameters: {
        'language': 'en-US',
        'region': 'IN',
        'with_original_language': 'hi',
        'sort_by': 'popularity.desc',
        'page': page,
      });
      return _parseTvList(response.data);
    } catch (_) {
      return _cinemetaSearchTv('hindi');
    }
  }

  Future<List<TvShow>> getTrendingTv({String timeWindow = 'week'}) async {
    try {
      final response =
          await _tmdbGet('/trending/tv/$timeWindow', queryParameters: {
        'language': 'en-US',
      });
      return _parseTvList(response.data);
    } catch (_) {
      return _cinemetaCatalogTv('top');
    }
  }

  Future<List<TvShow>> getPopularTv({int page = 1}) async {
    try {
      final response = await _tmdbGet('/tv/popular', queryParameters: {
        'language': 'en-US',
        'page': page,
      });
      return _parseTvList(response.data);
    } catch (_) {
      return _cinemetaCatalogTv('top');
    }
  }

  Future<List<TvShow>> getTopRatedTv({int page = 1}) async {
    try {
      final response = await _tmdbGet('/tv/top_rated', queryParameters: {
        'language': 'en-US',
        'page': page,
      });
      return _parseTvList(response.data);
    } catch (_) {
      return _cinemetaCatalogTv('imdbRating');
    }
  }

  Future<List<TvShow>> searchTvShows(String query, {int page = 1}) async {
    try {
      final response = await _tmdbGet('/search/tv', queryParameters: {
        'query': query,
        'language': 'en-US',
        'page': page,
      });
      return _parseTvList(response.data);
    } catch (_) {
      final cinemeta = await _cinemetaSearchTv(query);
      if (cinemeta.isNotEmpty) return cinemeta;
      return _tvmazeSearchTv(query);
    }
  }

  Future<TvShowDetail> getTvShowDetails(int tvId) async {
    final mappedImdb = _tvImdbMap[tvId];
    if (mappedImdb != null) {
      return _cinemetaTvDetail(tvId, mappedImdb);
    }

    try {
      final response = await _tmdbGet('/tv/$tvId', queryParameters: {
        'language': 'en-US',
        'append_to_response':
            'credits,videos,similar,external_ids,images,content_ratings',
        'include_image_language': 'en,null',
      });

      final data = response.data;
      final show = TvShow.fromJson(data);

      final seasons = (data['seasons'] as List?)
              ?.map((s) => Season.fromJson(s))
              .where((s) => s.seasonNumber > 0)
              .toList() ??
          [];

      final genres =
          (data['genres'] as List?)?.map((g) => Genre.fromJson(g)).toList() ??
              [];

      final cast = (data['credits']?['cast'] as List?)
              ?.take(20)
              .map((c) => CastMember.fromJson(c))
              .toList() ??
          [];

      final trailers = (data['videos']?['results'] as List?)
              ?.map((v) => MovieTrailer.fromJson(v))
              .toList() ??
          [];

      final similar = (data['similar']?['results'] as List?)
              ?.map((m) => TvShow.fromJson(m))
              .toList() ??
          [];

      return TvShowDetail(
        extras: TitleExtras.fromTmdb(data),
        show: show,
        numberOfSeasons: data['number_of_seasons'],
        numberOfEpisodes: data['number_of_episodes'],
        seasons: seasons,
        genres: genres,
        cast: cast,
        trailers: trailers,
        similar: similar,
        tagline: data['tagline'],
        imdbId: data['external_ids']?['imdb_id'],
      );
    } catch (e) {
      if (mappedImdb != null) {
        return _cinemetaTvDetail(tvId, mappedImdb);
      }
      rethrow;
    }
  }

  Future<List<Episode>> getSeasonEpisodes(int tvId, int seasonNumber) async {
    final cached = _cinemetaEpisodesCache[tvId]?[seasonNumber];
    if (cached != null) return cached;

    try {
      final response =
          await _tmdbGet('/tv/$tvId/season/$seasonNumber', queryParameters: {
        'language': 'en-US',
      });
      return (response.data['episodes'] as List?)
              ?.map((e) => Episode.fromJson(e))
              .toList() ??
          [];
    } catch (_) {
      return _cinemetaEpisodesCache[tvId]?[seasonNumber] ?? [];
    }
  }

  // ==================== CINEMETA / TVMAZE FALLBACKS ====================

  int _syntheticIdFromImdb(String imdbId) {
    final digits = int.tryParse(imdbId.replaceAll(RegExp(r'[^0-9]'), ''));
    if (digits != null && digits > 0) {
      return -digits;
    }
    return -imdbId.hashCode.abs();
  }

  Movie _movieFromCinemetaMeta(Map<String, dynamic> meta) {
    final imdbId = (meta['imdb_id'] ?? meta['id'] ?? '').toString();
    final syntheticId = _syntheticIdFromImdb(imdbId);
    if (imdbId.startsWith('tt')) {
      _movieImdbMap[syntheticId] = imdbId;
    }
    final rating = double.tryParse(meta['imdbRating']?.toString() ?? '') ?? 0.0;
    final releaseInfo = meta['releaseInfo']?.toString() ?? '';
    final year = releaseInfo.length >= 4 ? releaseInfo.substring(0, 4) : '';

    return Movie(
      id: syntheticId,
      title: meta['name']?.toString() ?? '',
      overview: meta['description']?.toString(),
      posterPath: meta['poster']?.toString(),
      backdropPath:
          meta['background']?.toString() ?? meta['poster']?.toString(),
      releaseDate: year.isNotEmpty ? '$year-01-01' : null,
      voteAverage: rating,
      imdbId: imdbId.startsWith('tt') ? imdbId : null,
    );
  }

  TvShow _tvFromCinemetaMeta(Map<String, dynamic> meta) {
    final imdbId = (meta['imdb_id'] ?? meta['id'] ?? '').toString();
    final syntheticId = _syntheticIdFromImdb(imdbId);
    if (imdbId.startsWith('tt')) {
      _tvImdbMap[syntheticId] = imdbId;
    }
    final rating = double.tryParse(meta['imdbRating']?.toString() ?? '') ?? 0.0;
    final releaseInfo = meta['releaseInfo']?.toString() ?? '';
    final year = releaseInfo.length >= 4 ? releaseInfo.substring(0, 4) : '';

    return TvShow(
      id: syntheticId,
      name: meta['name']?.toString() ?? '',
      overview: meta['description']?.toString(),
      posterPath: meta['poster']?.toString(),
      backdropPath:
          meta['background']?.toString() ?? meta['poster']?.toString(),
      firstAirDate: year.isNotEmpty ? '$year-01-01' : null,
      voteAverage: rating,
      imdbId: imdbId.startsWith('tt') ? imdbId : null,
    );
  }

  Future<List<Movie>> _cinemetaCatalogMovies(
    String catalog, {
    String? genre,
  }) async {
    try {
      final path = genre != null
          ? '$_cinemetaBaseUrl/catalog/movie/$catalog/genre=${Uri.encodeComponent(genre)}.json'
          : '$_cinemetaBaseUrl/catalog/movie/$catalog.json';
      final response = await _fallbackDio.get(path);
      final metas = response.data['metas'] as List?;
      if (metas == null) return [];
      return metas
          .whereType<Map>()
          .map((m) => _movieFromCinemetaMeta(Map<String, dynamic>.from(m)))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<List<Movie>> _cinemetaSearchMovies(String query) async {
    try {
      final path =
          '$_cinemetaBaseUrl/catalog/movie/top/search=${Uri.encodeComponent(query)}.json';
      final response = await _fallbackDio.get(path);
      final metas = response.data['metas'] as List?;
      if (metas == null) return [];
      return metas
          .whereType<Map>()
          .map((m) => _movieFromCinemetaMeta(Map<String, dynamic>.from(m)))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<List<TvShow>> _cinemetaCatalogTv(String catalog) async {
    try {
      final path = '$_cinemetaBaseUrl/catalog/series/$catalog.json';
      final response = await _fallbackDio.get(path);
      final metas = response.data['metas'] as List?;
      if (metas == null) return [];
      return metas
          .whereType<Map>()
          .map((m) => _tvFromCinemetaMeta(Map<String, dynamic>.from(m)))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<List<TvShow>> _cinemetaSearchTv(String query) async {
    try {
      final path =
          '$_cinemetaBaseUrl/catalog/series/top/search=${Uri.encodeComponent(query)}.json';
      final response = await _fallbackDio.get(path);
      final metas = response.data['metas'] as List?;
      if (metas == null) return [];
      return metas
          .whereType<Map>()
          .map((m) => _tvFromCinemetaMeta(Map<String, dynamic>.from(m)))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<List<TvShow>> _tvmazeSearchTv(String query) async {
    try {
      final response = await _fallbackDio.get(
        '$_tvmazeBaseUrl/search/shows',
        queryParameters: {'q': query},
      );
      final list = response.data as List?;
      if (list == null) return [];
      return list.whereType<Map>().map((entry) {
        final show = Map<String, dynamic>.from(entry['show'] ?? {});
        final imdb = show['externals']?['imdb']?.toString();
        final id = imdb != null && imdb.startsWith('tt')
            ? _syntheticIdFromImdb(imdb)
            : -(show['id'] as int? ?? 1);
        if (imdb != null && imdb.startsWith('tt')) {
          _tvImdbMap[id] = imdb;
        }
        final image = show['image'] as Map?;
        final summary = (show['summary']?.toString() ?? '')
            .replaceAll(RegExp(r'<[^>]*>'), '');
        return TvShow(
          id: id,
          name: show['name']?.toString() ?? '',
          overview: summary,
          posterPath: image?['medium']?.toString(),
          backdropPath: image?['original']?.toString(),
          firstAirDate: show['premiered']?.toString(),
          voteAverage: (show['rating']?['average'] as num?)?.toDouble() ?? 0.0,
          imdbId: imdb,
        );
      }).toList();
    } catch (_) {
      return [];
    }
  }

  Future<MovieDetail> _cinemetaMovieDetail(
      int syntheticId, String imdbId) async {
    final response =
        await _fallbackDio.get('$_cinemetaBaseUrl/meta/movie/$imdbId.json');
    final meta = Map<String, dynamic>.from(response.data['meta'] ?? {});
    final movie = _movieFromCinemetaMeta(meta);

    final runtimeStr = meta['runtime']?.toString() ?? '';
    final runtime = int.tryParse(runtimeStr.replaceAll(RegExp(r'[^0-9]'), ''));

    final genres = (meta['genres'] as List?)
            ?.asMap()
            .entries
            .map((e) => Genre(id: e.key + 1, name: e.value.toString()))
            .toList() ??
        [];

    final cast = (meta['cast'] as List?)
            ?.asMap()
            .entries
            .map((e) => CastMember(id: e.key + 1, name: e.value.toString()))
            .toList() ??
        [];

    final trailers = (meta['trailers'] as List?)
            ?.whereType<Map>()
            .map((t) => MovieTrailer(
                  key: t['source']?.toString() ?? '',
                  name: 'Trailer',
                  site: 'YouTube',
                  type: t['type']?.toString() ?? 'Trailer',
                ))
            .where((t) => t.key.isNotEmpty)
            .toList() ??
        [];

    return MovieDetail(
      extras: TitleExtras.fromCinemeta(meta),
      movie: movie,
      runtime: runtime,
      genres: genres,
      cast: cast,
      trailers: trailers,
      imdbId: imdbId,
    );
  }

  Future<TvShowDetail> _cinemetaTvDetail(int syntheticId, String imdbId) async {
    final response =
        await _fallbackDio.get('$_cinemetaBaseUrl/meta/series/$imdbId.json');
    final meta = Map<String, dynamic>.from(response.data['meta'] ?? {});
    final show = _tvFromCinemetaMeta(meta);

    final videos = (meta['videos'] as List?)?.whereType<Map>().toList() ?? [];
    final Map<int, List<Episode>> seasonMap = {};
    for (final v in videos) {
      final sNum = (v['season'] as num?)?.toInt() ?? 0;
      final eNum = (v['episode'] as num?)?.toInt() ?? 0;
      if (sNum <= 0 || eNum <= 0) continue;
      seasonMap.putIfAbsent(sNum, () => []).add(Episode(
            id: sNum * 1000 + eNum,
            episodeNumber: eNum,
            seasonNumber: sNum,
            name: v['name']?.toString() ?? v['title']?.toString(),
            overview: v['overview']?.toString(),
            stillPath: v['thumbnail']?.toString(),
            airDate: v['released']?.toString(),
          ));
    }

    _cinemetaEpisodesCache[syntheticId] = seasonMap;

    final sortedSeasonNums = seasonMap.keys.toList()..sort();
    final seasons = sortedSeasonNums
        .map((sNum) => Season(
              id: sNum,
              seasonNumber: sNum,
              name: 'Season $sNum',
              episodeCount: seasonMap[sNum]!.length,
            ))
        .toList();

    final genres = (meta['genres'] as List?)
            ?.asMap()
            .entries
            .map((e) => Genre(id: e.key + 1, name: e.value.toString()))
            .toList() ??
        [];

    final cast = (meta['cast'] as List?)
            ?.asMap()
            .entries
            .map((e) => CastMember(id: e.key + 1, name: e.value.toString()))
            .toList() ??
        [];

    final trailers = (meta['trailers'] as List?)
            ?.whereType<Map>()
            .map((t) => MovieTrailer(
                  key: t['source']?.toString() ?? '',
                  name: 'Trailer',
                  site: 'YouTube',
                  type: t['type']?.toString() ?? 'Trailer',
                ))
            .where((t) => t.key.isNotEmpty)
            .toList() ??
        [];

    return TvShowDetail(
      extras: TitleExtras.fromCinemeta(meta),
      show: show,
      numberOfSeasons: seasons.length,
      numberOfEpisodes: videos.length,
      seasons: seasons,
      genres: genres,
      cast: cast,
      trailers: trailers,
      imdbId: imdbId,
    );
  }

  // ==================== HELPERS ====================

  List<Movie> _parseMovieList(Map<String, dynamic> data) {
    return (data['results'] as List?)?.map((m) => Movie.fromJson(m)).toList() ??
        [];
  }

  List<TvShow> _parseTvList(Map<String, dynamic> data) {
    return (data['results'] as List?)
            ?.map((m) => TvShow.fromJson(m))
            .toList() ??
        [];
  }
}
