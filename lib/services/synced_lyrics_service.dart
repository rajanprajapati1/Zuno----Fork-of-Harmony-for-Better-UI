import 'package:audio_service/audio_service.dart';
import 'package:dio/dio.dart';
import 'package:hive/hive.dart';
import 'package:zuno/utils/helper.dart';

class SyncedLyricsService {
  static final _dio = Dio(BaseOptions(
    connectTimeout: const Duration(seconds: 5),
    receiveTimeout: const Duration(seconds: 7),
  ));

  static String _cleanTitle(String raw) => raw
      .replaceAll(
          RegExp(r'\s*[\(\[][^)\]]*(official|video|audio|lyrics?|hd|4k|mv)[^)\]]*[\)\]]',
              caseSensitive: false),
          '')
      .trim();

  static String _primaryArtist(String? raw) {
    if (raw == null || raw.trim().isEmpty) return '';
    return raw.split(RegExp(r'\s*(?:,|&|feat\.|ft\.)\s*', caseSensitive: false)).first.trim();
  }

  static Future<Map<String, dynamic>?> getSyncedLyrics(
      MediaItem song, int durInSec) async {
    final lyricsBox = await Hive.openBox("lyrics");
    try {
      if (lyricsBox.containsKey(song.id)) {
        return Map<String, dynamic>.from(await lyricsBox.get(song.id));
      }

      final dur = song.duration?.inSeconds ?? durInSec;
      final track = _cleanTitle(song.title);
      final artist = (song.artist ?? '').trim();
      final album = (song.album ?? '').trim();

      final getUri = Uri.https('lrclib.net', '/api/get', {
        'track_name': track,
        if (artist.isNotEmpty) 'artist_name': artist,
        if (album.isNotEmpty) 'album_name': album,
        if (dur > 0) 'duration': '$dur',
      });

      Map<String, dynamic>? found;
      try {
        final response = (await _dio.getUri(getUri)).data;
        if (response is Map) {
          final synced = response['syncedLyrics']?.toString() ?? '';
          final plain = response['plainLyrics']?.toString() ?? '';
          if (synced.isNotEmpty || plain.isNotEmpty) {
            found = {'synced': synced, 'plainLyrics': plain};
          }
        }
      } on DioException catch (e) {
        if (e.response?.statusCode != 404) {
          printERROR(e.response);
        }
      }

      if (found == null) {
        final primary = _primaryArtist(artist);
        final searchUri = Uri.https('lrclib.net', '/api/search', {
          'track_name': track,
          if (primary.isNotEmpty) 'artist_name': primary,
        });
        try {
          final results = (await _dio.getUri(searchUri)).data;
          if (results is List && results.isNotEmpty) {
            Map? best;
            for (final item in results) {
              if (item is! Map) continue;
              final hasSynced =
                  (item['syncedLyrics']?.toString() ?? '').isNotEmpty;
              final hasPlain =
                  (item['plainLyrics']?.toString() ?? '').isNotEmpty;
              if (!hasSynced && !hasPlain) continue;
              if (best == null ||
                  (hasSynced &&
                      (best['syncedLyrics']?.toString() ?? '').isEmpty)) {
                best = item;
              }
            }
            if (best != null) {
              found = {
                'synced': best['syncedLyrics']?.toString() ?? '',
                'plainLyrics': best['plainLyrics']?.toString() ?? '',
              };
            }
          }
        } on DioException catch (e) {
          printERROR(e.response);
        }
      }

      if (found != null) {
        printINFO("Synced/Plain Lyrics Available");
        await lyricsBox.put(song.id, found);
        return found;
      }
      return null;
    } finally {
      await lyricsBox.close();
    }
  }
}
