import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:get/get.dart';
import 'package:hive/hive.dart';
import 'package:zuno/models/kdrama_models.dart';
import 'package:zuno/services/kdrama_service.dart';

class KdramaHistoryEntry {
  final KdramaItem item;
  final int season;
  final int episode;
  final String? episodeTitle;
  final DateTime watchedAt;

  const KdramaHistoryEntry({
    required this.item,
    this.season = 1,
    this.episode = 1,
    this.episodeTitle,
    required this.watchedAt,
  });

  factory KdramaHistoryEntry.fromJson(Map<String, dynamic> json) {
    return KdramaHistoryEntry(
      item: KdramaItem.fromJson(
        Map<String, dynamic>.from(json['item'] as Map? ?? const {}),
      ),
      season: (json['season'] as num?)?.toInt() ?? 1,
      episode: (json['episode'] as num?)?.toInt() ?? 1,
      episodeTitle: json['episodeTitle']?.toString(),
      watchedAt: DateTime.tryParse(json['watchedAt']?.toString() ?? '') ??
          DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() => {
        'item': item.toJson(),
        'season': season,
        'episode': episode,
        'episodeTitle': episodeTitle,
        'watchedAt': watchedAt.toIso8601String(),
      };
}

class KdramaDownloadRecord {
  final String key;
  final String dramaId;
  final String dramaTitle;
  final String? posterPath;
  final int season;
  final int episode;
  final String episodeTitle;
  final String filePath;
  final DateTime downloadedAt;

  const KdramaDownloadRecord({
    required this.key,
    required this.dramaId,
    required this.dramaTitle,
    this.posterPath,
    required this.season,
    required this.episode,
    required this.episodeTitle,
    required this.filePath,
    required this.downloadedAt,
  });

  factory KdramaDownloadRecord.fromJson(Map<String, dynamic> json) {
    return KdramaDownloadRecord(
      key: (json['key'] ?? '').toString(),
      dramaId: (json['dramaId'] ?? '').toString(),
      dramaTitle: (json['dramaTitle'] ?? '').toString(),
      posterPath: json['posterPath']?.toString(),
      season: (json['season'] as num?)?.toInt() ?? 1,
      episode: (json['episode'] as num?)?.toInt() ?? 1,
      episodeTitle: (json['episodeTitle'] ?? '').toString(),
      filePath: (json['filePath'] ?? '').toString(),
      downloadedAt: DateTime.tryParse(json['downloadedAt']?.toString() ?? '') ??
          DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() => {
        'key': key,
        'dramaId': dramaId,
        'dramaTitle': dramaTitle,
        'posterPath': posterPath,
        'season': season,
        'episode': episode,
        'episodeTitle': episodeTitle,
        'filePath': filePath,
        'downloadedAt': downloadedAt.toIso8601String(),
      };
}

class KdramaHomeController extends GetxController {
  static const String _boxName = 'KdramaBox';
  static const String _watchlistKey = 'watchlist';
  static const String _historyKey = 'history';
  static const String _downloadsKey = 'downloads';
  static const int _maxHistoryItems = 40;

  late final KdramaService _service = Get.isRegistered<KdramaService>()
      ? Get.find<KdramaService>()
      : Get.put(KdramaService());

  KdramaService get service => _service;

  final Rx<KdramaHomeFeed> feed = KdramaHomeFeed().obs;
  final RxBool isLoading = true.obs;
  final RxnString errorMessage = RxnString();

  final RxList<KdramaItem> searchResults = <KdramaItem>[].obs;
  final RxBool isSearching = false.obs;
  final RxString searchQuery = ''.obs;
  final RxnString selectedLanguage = RxnString();

  final RxList<KdramaItem> watchlist = <KdramaItem>[].obs;
  final RxList<KdramaHistoryEntry> history = <KdramaHistoryEntry>[].obs;
  final RxMap<String, double> downloadProgress = <String, double>{}.obs;
  final RxMap<String, KdramaDownloadRecord> downloads =
      <String, KdramaDownloadRecord>{}.obs;

  final Map<String, CancelToken> _cancelTokens = {};
  Box? _box;
  Future<void>? _initFuture;
  Timer? _searchDebounce;

  @override
  void onInit() {
    super.onInit();
    ensureInitialized();
    loadHomeFeed();
  }

  @override
  void onClose() {
    _searchDebounce?.cancel();
    for (final token in _cancelTokens.values) {
      if (!token.isCancelled) token.cancel('Controller disposed');
    }
    _cancelTokens.clear();
    super.onClose();
  }

  Future<void> ensureInitialized() {
    return _initFuture ??= _initHive();
  }

  Future<void> _initHive() async {
    try {
      _box = Hive.isBoxOpen(_boxName)
          ? Hive.box(_boxName)
          : await Hive.openBox(_boxName);

      watchlist.assignAll(_readItemList(_watchlistKey));
      history.assignAll(_readHistoryList(_historyKey));
      downloads.assignAll(_readDownloadsMap(_downloadsKey));
    } catch (e) {
      _initFuture = null;
      printError(info: 'Error initializing KdramaHomeController Hive: $e');
    }
  }

  List<KdramaItem> _readItemList(String key) {
    final raw = _box?.get(key);
    if (raw == null) return const [];
    try {
      final decoded = raw is String ? jsonDecode(raw) : raw;
      if (decoded is! List) return const [];
      return decoded
          .whereType<Map>()
          .map((e) => KdramaItem.fromJson(Map<String, dynamic>.from(e)))
          .where((e) => e.id.isNotEmpty)
          .toList();
    } catch (_) {
      return const [];
    }
  }

  List<KdramaHistoryEntry> _readHistoryList(String key) {
    final raw = _box?.get(key);
    if (raw == null) return const [];
    try {
      final decoded = raw is String ? jsonDecode(raw) : raw;
      if (decoded is! List) return const [];
      return decoded
          .whereType<Map>()
          .map((e) => KdramaHistoryEntry.fromJson(Map<String, dynamic>.from(e)))
          .where((e) => e.item.id.isNotEmpty)
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Map<String, KdramaDownloadRecord> _readDownloadsMap(String key) {
    final raw = _box?.get(key);
    if (raw == null) return const {};
    try {
      final decoded = raw is String ? jsonDecode(raw) : raw;
      if (decoded is! Map) return const {};
      final result = <String, KdramaDownloadRecord>{};
      decoded.forEach((k, v) {
        if (v is Map) {
          final record =
              KdramaDownloadRecord.fromJson(Map<String, dynamic>.from(v));
          if (record.key.isNotEmpty &&
              record.filePath.isNotEmpty &&
              File(record.filePath).existsSync()) {
            result[record.key] = record;
          }
        }
      });
      return result;
    } catch (_) {
      return const {};
    }
  }

  Future<void> _persistWatchlist() async {
    await ensureInitialized();
    await _box?.put(
      _watchlistKey,
      jsonEncode(watchlist.map((e) => e.toJson()).toList()),
    );
  }

  Future<void> _persistHistory() async {
    await ensureInitialized();
    await _box?.put(
      _historyKey,
      jsonEncode(history.map((e) => e.toJson()).toList()),
    );
  }

  Future<void> _persistDownloads() async {
    await ensureInitialized();
    final encoded = <String, dynamic>{};
    downloads.forEach((k, v) => encoded[k] = v.toJson());
    await _box?.put(_downloadsKey, jsonEncode(encoded));
  }

  Future<void> loadHomeFeed({bool forceRefresh = false}) async {
    if (!forceRefresh && !feed.value.isEmpty) {
      isLoading.value = false;
      return;
    }
    isLoading.value = true;
    errorMessage.value = null;
    try {
      final result = await _service.getHomeFeed();
      feed.value = result;
      if (result.isEmpty) {
        errorMessage.value =
            'Unable to load K-Dramas right now. Check your connection and try again.';
      }
    } catch (e) {
      errorMessage.value = 'Failed to load K-Dramas: $e';
    } finally {
      isLoading.value = false;
    }
  }

  void onSearchChanged(String query) {
    searchQuery.value = query;
    _searchDebounce?.cancel();
    if (query.trim().isEmpty) {
      searchResults.clear();
      isSearching.value = false;
      return;
    }
    _searchDebounce = Timer(const Duration(milliseconds: 400), () {
      search(query, language: selectedLanguage.value);
    });
  }

  Future<void> search(String query, {String? language}) async {
    final trimmed = query.trim();
    searchQuery.value = trimmed;
    if (trimmed.isEmpty) {
      searchResults.clear();
      isSearching.value = false;
      return;
    }
    isSearching.value = true;
    try {
      final results = await _service.searchDramas(
        trimmed,
        language: language ?? selectedLanguage.value,
      );
      if (searchQuery.value == trimmed) {
        searchResults.assignAll(results);
      }
    } catch (_) {
      if (searchQuery.value == trimmed) {
        searchResults.clear();
      }
    } finally {
      if (searchQuery.value == trimmed) {
        isSearching.value = false;
      }
    }
  }

  void setLanguageFilter(String? lang) {
    selectedLanguage.value = lang;
    if (searchQuery.value.trim().isNotEmpty) {
      search(searchQuery.value, language: lang);
    }
  }

  void clearSearch() {
    _searchDebounce?.cancel();
    searchQuery.value = '';
    searchResults.clear();
    isSearching.value = false;
  }

  bool isInWatchlist(String id) => watchlist.any((e) => e.id == id);

  Future<void> toggleWatchlist(KdramaItem item) async {
    await ensureInitialized();
    final idx = watchlist.indexWhere((e) => e.id == item.id);
    if (idx >= 0) {
      watchlist.removeAt(idx);
    } else {
      watchlist.insert(0, item);
    }
    await _persistWatchlist();
  }

  Future<void> recordWatch(
    KdramaItem item, {
    int season = 1,
    int episode = 1,
    String? episodeTitle,
  }) async {
    await ensureInitialized();
    history.removeWhere((e) => e.item.id == item.id);
    history.insert(
      0,
      KdramaHistoryEntry(
        item: item,
        season: season,
        episode: episode,
        episodeTitle: episodeTitle,
        watchedAt: DateTime.now(),
      ),
    );
    if (history.length > _maxHistoryItems) {
      history.removeRange(_maxHistoryItems, history.length);
    }
    await _persistHistory();
  }

  KdramaHistoryEntry? getHistoryFor(String dramaId) {
    for (final entry in history) {
      if (entry.item.id == dramaId) return entry;
    }
    return null;
  }

  Future<void> removeHistory(String dramaId) async {
    await ensureInitialized();
    history.removeWhere((e) => e.item.id == dramaId);
    await _persistHistory();
  }

  String downloadKey(String dramaId, int season, int episode) =>
      '${dramaId}_s${season}_e$episode';

  bool isDownloaded(String dramaId, int season, int episode) {
    final record = downloads[downloadKey(dramaId, season, episode)];
    if (record == null) return false;
    return File(record.filePath).existsSync();
  }

  String? getDownloadedPath(String dramaId, int season, int episode) {
    final record = downloads[downloadKey(dramaId, season, episode)];
    if (record == null) return null;
    if (File(record.filePath).existsSync()) return record.filePath;
    return null;
  }

  bool isDownloading(String dramaId, int season, int episode) =>
      downloadProgress.containsKey(downloadKey(dramaId, season, episode));

  Future<String?> downloadEpisode(
    KdramaItem drama,
    KdramaEpisode episode, {
    String? imdbId,
  }) async {
    final key = downloadKey(
      drama.id,
      episode.seasonNumber,
      episode.episodeNumber,
    );
    if (downloadProgress.containsKey(key)) return null;

    downloadProgress[key] = 0.0;
    final cancelToken = CancelToken();
    _cancelTokens[key] = cancelToken;

    try {
      final source = await _service.resolvePlayableStream(
        episodeId: episode.id,
        dramaId: drama.id,
        episodeUrl: episode.url,
        tmdbId: drama.tmdbId,
        imdbId: imdbId,
        season: episode.seasonNumber,
        episode: episode.episodeNumber,
        verifyReachability: true,
        includeEmbedFallbacks: false,
      );

      if (source == null || source.url.isEmpty) {
        throw Exception('No direct downloadable stream found for this episode.');
      }

      final ext = source.isM3u8 ? 'mp4' : 'mp4';
      final savePath = await _service.defaultDownloadPath(
        drama.title,
        episode.episodeNumber,
        extension: ext,
      );

      final file = await _service.downloadEpisode(
        source,
        savePath,
        cancelToken: cancelToken,
        onProgress: (received, total) {
          if (total > 0) {
            downloadProgress[key] = (received / total).clamp(0.0, 1.0);
          } else {
            downloadProgress[key] = 0.0;
          }
        },
      );

      final record = KdramaDownloadRecord(
        key: key,
        dramaId: drama.id,
        dramaTitle: drama.title,
        posterPath: drama.posterPath,
        season: episode.seasonNumber,
        episode: episode.episodeNumber,
        episodeTitle: episode.title,
        filePath: file.path,
        downloadedAt: DateTime.now(),
      );
      downloads[key] = record;
      await _persistDownloads();
      return file.path;
    } finally {
      _cancelTokens.remove(key);
      downloadProgress.remove(key);
    }
  }

  void cancelDownload(String dramaId, int season, int episode) {
    final key = downloadKey(dramaId, season, episode);
    final token = _cancelTokens[key];
    if (token != null && !token.isCancelled) {
      token.cancel('Cancelled by user');
    }
    _cancelTokens.remove(key);
    downloadProgress.remove(key);
  }

  Future<void> deleteDownload(String key) async {
    await ensureInitialized();
    final record = downloads.remove(key);
    if (record != null) {
      try {
        final file = File(record.filePath);
        if (await file.exists()) {
          await file.delete();
        }
      } catch (_) {}
    }
    await _persistDownloads();
  }
}
