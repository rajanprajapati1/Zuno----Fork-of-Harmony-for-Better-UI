import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:get/get.dart';
import 'package:hive/hive.dart';
import 'package:zuno/models/anime_models.dart';
import 'package:zuno/services/anime_service.dart';

/// Persisted watch-history entry for an anime series.
class AnimeWatchHistoryEntry {
  final AnimeItem anime;
  final int episodeNumber;
  final String episodeTitle;
  final bool isDub;
  final int positionSeconds;
  final int durationSeconds;
  final int updatedAtMs;

  const AnimeWatchHistoryEntry({
    required this.anime,
    required this.episodeNumber,
    required this.episodeTitle,
    this.isDub = false,
    this.positionSeconds = 0,
    this.durationSeconds = 0,
    required this.updatedAtMs,
  });

  double get progress => durationSeconds > 0
      ? (positionSeconds / durationSeconds).clamp(0.0, 1.0)
      : 0.0;

  Map<String, dynamic> toJson() => {
        'anime': anime.toJson(),
        'episodeNumber': episodeNumber,
        'episodeTitle': episodeTitle,
        'isDub': isDub,
        'positionSeconds': positionSeconds,
        'durationSeconds': durationSeconds,
        'updatedAtMs': updatedAtMs,
      };

  factory AnimeWatchHistoryEntry.fromJson(Map<String, dynamic> json) {
    return AnimeWatchHistoryEntry(
      anime: AnimeItem.fromJson(
        json['anime'] is Map
            ? Map<String, dynamic>.from(json['anime'] as Map)
            : const <String, dynamic>{},
      ),
      episodeNumber: (json['episodeNumber'] as num?)?.toInt() ?? 1,
      episodeTitle: json['episodeTitle']?.toString() ?? 'Episode 1',
      isDub: json['isDub'] == true,
      positionSeconds: (json['positionSeconds'] as num?)?.toInt() ?? 0,
      durationSeconds: (json['durationSeconds'] as num?)?.toInt() ?? 0,
      updatedAtMs: (json['updatedAtMs'] as num?)?.toInt() ?? 0,
    );
  }
}

/// GetX controller for the Zuno Anime experience:
/// home feed, search, Hive-persisted watchlist & history, and episode downloads.
class AnimeHomeController extends GetxController {
  static const String _boxName = 'AnimePrefs';
  static const String _watchlistKey = 'watchlist';
  static const String _historyKey = 'watchHistory';
  static const String _downloadsKey = 'downloads';

  late final AnimeService _animeService = Get.isRegistered<AnimeService>()
      ? Get.find<AnimeService>()
      : Get.put(AnimeService());

  AnimeService get animeService => _animeService;

  final homeFeed = const AnimeHomeFeed().obs;
  final isLoading = true.obs;
  final errorMessage = RxnString();

  final searchQuery = ''.obs;
  final searchResults = <AnimeItem>[].obs;
  final isSearching = false.obs;
  final searchError = RxnString();
  int _searchRequestId = 0;

  final watchlist = <AnimeItem>[].obs;
  final watchHistory = <AnimeWatchHistoryEntry>[].obs;
  final downloads = <String, AnimeDownloadTask>{}.obs;

  final Map<String, CancelToken> _cancelTokens = {};
  Box? _box;
  bool _prefsLoaded = false;

  @override
  void onInit() {
    super.onInit();
    _initAndLoad();
  }

  Future<void> _initAndLoad() async {
    await ensurePrefsLoaded();
    await loadHomeFeed();
  }

  Future<Box> _getBox() async {
    if (_box != null && _box!.isOpen) return _box!;
    _box = Hive.isBoxOpen(_boxName)
        ? Hive.box(_boxName)
        : await Hive.openBox(_boxName);
    return _box!;
  }

  Future<void> ensurePrefsLoaded() async {
    if (_prefsLoaded) return;
    _prefsLoaded = true;
    try {
      final box = await _getBox();

      final rawWatchlist = box.get(_watchlistKey);
      if (rawWatchlist is String && rawWatchlist.isNotEmpty) {
        final decoded = jsonDecode(rawWatchlist);
        if (decoded is List) {
          watchlist.assignAll(
            decoded
                .whereType<Map>()
                .map((e) => AnimeItem.fromJson(Map<String, dynamic>.from(e))),
          );
        }
      }

      final rawHistory = box.get(_historyKey);
      if (rawHistory is String && rawHistory.isNotEmpty) {
        final decoded = jsonDecode(rawHistory);
        if (decoded is List) {
          watchHistory.assignAll(
            decoded.whereType<Map>().map(
                  (e) => AnimeWatchHistoryEntry.fromJson(
                    Map<String, dynamic>.from(e),
                  ),
                ),
          );
        }
      }

      final rawDownloads = box.get(_downloadsKey);
      if (rawDownloads is String && rawDownloads.isNotEmpty) {
        final decoded = jsonDecode(rawDownloads);
        if (decoded is List) {
          final restored = <String, AnimeDownloadTask>{};
          for (final item in decoded.whereType<Map>()) {
            var task = AnimeDownloadTask.fromJson(
              Map<String, dynamic>.from(item),
            );
            // Any in-flight task from a previous session cannot resume cleanly.
            if (task.status == AnimeDownloadStatus.downloading ||
                task.status == AnimeDownloadStatus.queued) {
              task = task.copyWith(
                status: AnimeDownloadStatus.failed,
                error: 'Interrupted',
              );
            }
            if (task.id.isNotEmpty) {
              restored[task.id] = task;
            }
          }
          downloads.assignAll(restored);
        }
      }
    } catch (_) {
      // Keep empty state if Hive storage is unavailable or corrupted.
    }
  }

  Future<void> _saveWatchlist() async {
    try {
      final box = await _getBox();
      await box.put(
        _watchlistKey,
        jsonEncode(watchlist.map((e) => e.toJson()).toList()),
      );
    } catch (_) {}
  }

  Future<void> _saveHistory() async {
    try {
      final box = await _getBox();
      await box.put(
        _historyKey,
        jsonEncode(watchHistory.map((e) => e.toJson()).toList()),
      );
    } catch (_) {}
  }

  Future<void> _saveDownloads() async {
    try {
      final box = await _getBox();
      await box.put(
        _downloadsKey,
        jsonEncode(downloads.values.map((e) => e.toJson()).toList()),
      );
    } catch (_) {}
  }

  // ---------------------------------------------------------------------------
  // Home Feed & Search
  // ---------------------------------------------------------------------------

  Future<void> loadHomeFeed({bool showSpinner = true}) async {
    if (showSpinner) isLoading.value = true;
    errorMessage.value = null;
    try {
      final feed = await _animeService.fetchHomeFeed(perPage: 15);
      if (feed.isEmpty) {
        errorMessage.value = 'No anime found. Please try again.';
      } else {
        homeFeed.value = feed;
      }
    } catch (e) {
      errorMessage.value = 'Could not load anime feed: $e';
    } finally {
      isLoading.value = false;
    }
  }

  Future<void> searchAnime(String query) async {
    final trimmed = query.trim();
    searchQuery.value = trimmed;
    final requestId = ++_searchRequestId;

    if (trimmed.isEmpty) {
      searchResults.clear();
      searchError.value = null;
      isSearching.value = false;
      return;
    }

    isSearching.value = true;
    searchError.value = null;
    try {
      final results = await _animeService.searchAnime(trimmed);
      if (requestId != _searchRequestId) return;
      searchResults.assignAll(results);
    } catch (e) {
      if (requestId != _searchRequestId) return;
      searchError.value = 'Search failed: $e';
      searchResults.clear();
    } finally {
      if (requestId == _searchRequestId) {
        isSearching.value = false;
      }
    }
  }

  void clearSearch() {
    _searchRequestId++;
    searchQuery.value = '';
    searchResults.clear();
    searchError.value = null;
    isSearching.value = false;
  }

  // ---------------------------------------------------------------------------
  // Watchlist & Watch History
  // ---------------------------------------------------------------------------

  bool isInWatchlist(int animeId) {
    return watchlist.any((e) => e.id == animeId);
  }

  Future<void> toggleWatchlist(AnimeItem item) async {
    await ensurePrefsLoaded();
    final idx = watchlist.indexWhere((e) => e.id == item.id);
    if (idx >= 0) {
      watchlist.removeAt(idx);
    } else {
      watchlist.insert(0, item);
    }
    await _saveWatchlist();
  }

  AnimeWatchHistoryEntry? historyEntryFor(int animeId) {
    return watchHistory.firstWhereOrNull((e) => e.anime.id == animeId);
  }

  Future<void> recordWatchHistory({
    required AnimeItem anime,
    required int episodeNumber,
    required String episodeTitle,
    bool isDub = false,
    int positionSeconds = 0,
    int durationSeconds = 0,
  }) async {
    await ensurePrefsLoaded();
    watchHistory.removeWhere((e) => e.anime.id == anime.id);
    watchHistory.insert(
      0,
      AnimeWatchHistoryEntry(
        anime: anime,
        episodeNumber: episodeNumber,
        episodeTitle: episodeTitle,
        isDub: isDub,
        positionSeconds: positionSeconds,
        durationSeconds: durationSeconds,
        updatedAtMs: DateTime.now().millisecondsSinceEpoch,
      ),
    );
    if (watchHistory.length > 40) {
      watchHistory.removeRange(40, watchHistory.length);
    }
    await _saveHistory();
  }

  Future<void> removeFromHistory(int animeId) async {
    watchHistory.removeWhere((e) => e.anime.id == animeId);
    await _saveHistory();
  }

  // ---------------------------------------------------------------------------
  // Episode Downloads
  // ---------------------------------------------------------------------------

  static String downloadTaskId(int animeId, int episodeNumber, bool isDub) =>
      '${animeId}_ep_${episodeNumber}_${isDub ? 'dub' : 'sub'}';

  AnimeDownloadTask? getDownloadTask(
    int animeId,
    int episodeNumber, {
    bool isDub = false,
  }) {
    return downloads[downloadTaskId(animeId, episodeNumber, isDub)];
  }

  List<AnimeDownloadTask> get sortedDownloads {
    final list = downloads.values.toList();
    list.sort((a, b) {
      int rank(AnimeDownloadStatus s) => switch (s) {
            AnimeDownloadStatus.downloading => 0,
            AnimeDownloadStatus.queued => 1,
            AnimeDownloadStatus.failed => 2,
            AnimeDownloadStatus.completed => 3,
            AnimeDownloadStatus.cancelled => 4,
          };
      return rank(a.status).compareTo(rank(b.status));
    });
    return list;
  }

  Future<void> downloadEpisode({
    required AnimeItem anime,
    required AnimeEpisode episode,
    required bool isDub,
  }) async {
    await ensurePrefsLoaded();
    final taskId = downloadTaskId(anime.id, episode.number, isDub);
    final existing = downloads[taskId];
    if (existing != null &&
        (existing.status == AnimeDownloadStatus.downloading ||
            existing.status == AnimeDownloadStatus.queued)) {
      return;
    }

    final cancelToken = CancelToken();
    _cancelTokens[taskId] = cancelToken;

    final savePath = await _animeService.defaultDownloadPath(
      anime.title,
      episode.number,
      isDub: isDub,
    );

    const placeholderSource = AnimeStreamSource(
      url: '',
      quality: 'Auto',
      serverName: 'Resolving...',
    );

    downloads[taskId] = AnimeDownloadTask(
      id: taskId,
      animeTitle: anime.title,
      episodeNumber: episode.number,
      savePath: savePath,
      source: placeholderSource,
      status: AnimeDownloadStatus.queued,
    );
    downloads.refresh();

    try {
      final resolved = await _animeService.resolvePlayableStream(
        animeTitle: anime.title,
        episodeNumber: episode.number,
        dub: isDub,
        alternativeTitles: anime.titleVariants,
      );

      if (cancelToken.isCancelled) {
        downloads[taskId] = downloads[taskId]!.copyWith(
          status: AnimeDownloadStatus.cancelled,
          error: 'Cancelled',
        );
        downloads.refresh();
        await _saveDownloads();
        return;
      }

      if (resolved == null || resolved.url.isEmpty) {
        downloads[taskId] = downloads[taskId]!.copyWith(
          status: AnimeDownloadStatus.failed,
          error: 'No downloadable stream found.',
        );
        downloads.refresh();
        await _saveDownloads();
        return;
      }

      downloads[taskId] = AnimeDownloadTask(
        id: taskId,
        animeTitle: anime.title,
        episodeNumber: episode.number,
        savePath: savePath,
        source: resolved,
        status: AnimeDownloadStatus.downloading,
      );
      downloads.refresh();

      await _animeService.downloadEpisode(
        resolved,
        savePath,
        cancelToken: cancelToken,
        onProgress: (received, total) {
          final current = downloads[taskId];
          if (current == null ||
              current.status != AnimeDownloadStatus.downloading) {
            return;
          }
          downloads[taskId] = current.copyWith(
            receivedBytes: received,
            totalBytes: total > 0 ? total : received,
          );
          downloads.refresh();
        },
      );

      final finalTask = downloads[taskId];
      if (finalTask != null) {
        final fileSize = File(savePath).existsSync()
            ? File(savePath).lengthSync()
            : finalTask.totalBytes;
        downloads[taskId] = finalTask.copyWith(
          status: AnimeDownloadStatus.completed,
          receivedBytes: fileSize,
          totalBytes: fileSize,
        );
        downloads.refresh();
        await _saveDownloads();
      }
    } catch (e) {
      final current = downloads[taskId];
      if (current != null) {
        final isCancelled = cancelToken.isCancelled;
        downloads[taskId] = current.copyWith(
          status: isCancelled
              ? AnimeDownloadStatus.cancelled
              : AnimeDownloadStatus.failed,
          error: isCancelled ? 'Cancelled' : e.toString(),
        );
        downloads.refresh();
        await _saveDownloads();
      }
    } finally {
      _cancelTokens.remove(taskId);
    }
  }

  void cancelDownload(String taskId) {
    final token = _cancelTokens[taskId];
    if (token != null && !token.isCancelled) {
      token.cancel('Cancelled by user');
    }
    final current = downloads[taskId];
    if (current != null) {
      downloads[taskId] = current.copyWith(
        status: AnimeDownloadStatus.cancelled,
        error: 'Cancelled',
      );
      downloads.refresh();
      _saveDownloads();
    }
  }

  Future<void> removeDownload(String taskId) async {
    final token = _cancelTokens.remove(taskId);
    if (token != null && !token.isCancelled) {
      token.cancel('Removed by user');
    }
    final task = downloads.remove(taskId);
    downloads.refresh();
    if (task != null) {
      try {
        final f = File(task.savePath);
        if (f.existsSync()) f.deleteSync();
      } catch (_) {}
    }
    await _saveDownloads();
  }
}
