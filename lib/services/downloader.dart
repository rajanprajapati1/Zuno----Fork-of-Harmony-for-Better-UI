import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:dio/dio.dart';
import 'package:audiotags/audiotags.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:hive/hive.dart';

import '../ui/screens/Album/album_screen_controller.dart';
import '../ui/screens/Playlist/playlist_screen_controller.dart';
import 'package:zuno/services/stream_service.dart';
import 'package:zuno/services/webview_downloader.dart';
import '../ui/widgets/snackbar.dart';
import 'package:zuno/services/permission_service.dart';
import '../ui/screens/Settings/settings_screen_controller.dart';
import 'package:zuno/utils/helper.dart';
import 'package:zuno/models/media_Item_builder.dart';
import '../ui/screens/Library/library_controller.dart';
import 'music_service.dart';
//import '../models/thumbnail.dart' as th;

class Downloader extends GetxService {
  final _dio = Dio(BaseOptions(
      connectTimeout: const Duration(seconds: 8),
      receiveTimeout: const Duration(seconds: 15)));  
  MediaItem? currentSong;
  RxMap<String, List<MediaItem>> playlistQueue =
      <String, List<MediaItem>>{}.obs;
  final currentPlaylistId = "".obs;
  final songDownloadingProgress = 0.obs;
  final playlistDownloadingProgress = 0.obs;
  final isJobRunning = false.obs;

  RxList<MediaItem> songQueue = <MediaItem>[].obs;

  Future<bool> checkPermissionNDir({bool automatic = false}) async {
    final settingsScreenController = Get.find<SettingsScreenController>();

    // "Ask where to save": pick the folder for this download
    if (!automatic &&
        settingsScreenController.askDownloadLocation.isTrue &&
        !GetPlatform.isIOS &&
        !await settingsScreenController.setDownloadLocation()) {
      return false;
    }

    if (!settingsScreenController.isCurrentPathsupportDownDir &&
        !await PermissionService.getExtStoragePermission()) {
      return false;
    }

    final dirPath =
        Get.find<SettingsScreenController>().downloadLocationPath.string;
    final directory = Directory(dirPath);
    if (!await directory.exists()) {
      await directory.create(recursive: true);
    }
    return true;
  }

  Future<void> downloadPlaylist(
      String playlistId, List<MediaItem> songList) async {
    if (!(await checkPermissionNDir())) return;

    // for toggle between downloading request & cancelling
    if (playlistQueue.containsKey(playlistId)) {
      songQueue.removeWhere((element) => songList.contains(element));
      playlistQueue.remove(playlistId);
      return;
    }

    playlistQueue[playlistId] = songList;
    songQueue.addAll(songList);

    if (isJobRunning.isFalse) {
      await triggerDownloadingJob();
    }
  }

  /// [automatic] downloads (e.g. auto-download of liked songs) never ask for
  /// a folder; they use the saved download location.
  Future<void> download(MediaItem? song,
      {List<MediaItem>? songList, bool automatic = false}) async {
    if (!(await checkPermissionNDir(automatic: automatic))) return;
    if (songList != null) {
      songQueue.addAll(songList);
    } else {
      songQueue.add(song!);
    }
    if (isJobRunning.isFalse) {
      await triggerDownloadingJob();
    }
  }

  Future<void> triggerDownloadingJob() async {
    //check if playlist download in queue => download playlistsongs else download from general songs queue
    if (playlistQueue.isNotEmpty) {
      isJobRunning.value = true;
      for (String playlistId in playlistQueue.keys.toList()) {
        //checked in case download cancel request
        if (playlistQueue.containsKey(playlistId)) {
          currentPlaylistId.value = playlistId;
          final finished = await downloadSongList(
              (playlistQueue[playlistId]!).toList(),
              isPlaylist: true);
          if (Get.isRegistered<PlaylistScreenController>(
                  tag: Key(playlistId).hashCode.toString()) &&
              playlistQueue.containsKey(playlistId)) {
            Get.find<PlaylistScreenController>(
                    tag: Key(playlistId).hashCode.toString())
                .isDownloaded
                .value = finished;
          }
          // in case of album
          else if (Get.isRegistered<AlbumScreenController>(
                  tag: Key(playlistId).hashCode.toString()) &&
              playlistQueue.containsKey(playlistId)) {
            Get.find<AlbumScreenController>(
                    tag: Key(playlistId).hashCode.toString())
                .isDownloaded
                .value = finished;
          }
          playlistQueue.remove(playlistId);
        }
        currentPlaylistId.value = "";
        playlistDownloadingProgress.value = 0;
      }
    } else {
      isJobRunning.value = true;
      await downloadSongList(songQueue.toList());
    }

    if (songQueue.isNotEmpty) {
      await triggerDownloadingJob();
    } else {
      isJobRunning.value = false;
      currentSong = null;
    }
  }

  Future<bool> downloadSongList(List<MediaItem> jobSongList,
      {bool isPlaylist = false}) async {
    var finished = true;
    for (MediaItem song in jobSongList) {
      // intrrupt downloading task in case of playlist download cancel request
      if (isPlaylist && !playlistQueue.containsKey(currentPlaylistId.value)) {
        currentPlaylistId.value = "";
        playlistDownloadingProgress.value = 0;
        return false;
      }

      final record = Hive.box("SongDownloads").get(song.id);
      final path = record is Map ? record["url"] : null;
      if (path is! String || !await File(path).exists()) {
        currentSong = song;
        songDownloadingProgress.value = 0;
        try {
          await writeFileStream(song);
        } catch (error) {
          finished = false;
          final context = Get.context;
          if (context != null) {
            ScaffoldMessenger.maybeOf(context)?.showSnackBar(snackbar(
              context,
              error is DioException && error.response?.statusCode == 403
                  ? 'YouTube refused the download for “${song.title}”.'
                  : 'Download failed for “${song.title}”.',
              duration: const Duration(seconds: 3),
            ));
          }
          printERROR('Download failed for ${song.id} (${error.runtimeType})');
        }
      }
      songQueue.remove(song);
      //for playlist downloading counter update
      if (isPlaylist) {
        playlistDownloadingProgress.value = jobSongList.indexOf(song) + 1;
      }
    }
    return finished;
  }

  Future<void> writeFileStream(MediaItem song) async {
    final settingsScreenController = Get.find<SettingsScreenController>();
    final preferred =
        settingsScreenController.downloadingFormat.string == 'opus'
            ? Codec.opus
            : Codec.mp4a;
    final dirPath = settingsScreenController.downloadLocationPath.string;
    final invalid = RegExp(r'[\x00-\x1f/\\:*?"<>|]');
    final title = song.title.replaceAll(invalid, '').trim();
    final artist = (song.artist ?? '').replaceAll(invalid, '').trim();
    final id = song.id.replaceAll(RegExp('[^a-zA-Z0-9_-]'), '_');
    final temp = await Directory(dirPath).createTemp('.zuno-');
    late String filePath;
    Audio? downloaded;
    DioException? transferError;
    try {
      final partial = File('${temp.path}/audio.part');
      await for (final audio
          in StreamProvider.downloadCandidates(song.id, preferred)) {
        try {
          await downloadAudioFile(_dio, audio, partial, (count, total) {
            if (total > 0)
              songDownloadingProgress.value =
                  ((count / total) * 100).toInt().clamp(0, 99);
          });
        } on DioException catch (error) {
          transferError = error;
          continue;
        } on FormatException {
          continue;
        }
        final extension = audio.audioCodec == Codec.opus ? 'opus' : 'm4a';
        filePath = '$dirPath/$title ($artist) [$id].$extension';
        await partial.rename(filePath);
        downloaded = audio;
        break;
      }
      if (downloaded == null &&
          (GetPlatform.isAndroid || GetPlatform.isIOS || GetPlatform.isMacOS) &&
          Get.context != null) {
        final ext = await downloadWithWebView(
          Get.context!,
          song.id,
          partial,
          onProgress: (count, total) {
            if (total > 0) {
              songDownloadingProgress.value =
                  ((count / total) * 100).toInt().clamp(0, 99);
            }
          },
        );
        if (ext != null) {
          filePath = '$dirPath/$title ($artist) [$id].$ext';
          await partial.rename(filePath);
          downloaded = Audio(
            itag: 0,
            audioCodec: ext == 'opus' ? Codec.opus : Codec.mp4a,
            bitrate: 0,
            duration: (song.duration ?? Duration.zero).inMilliseconds,
            loudnessDb: 0.0,
            url: filePath,
            size: await File(filePath).length(),
          );
        }
      }
    } finally {
      await temp.delete(recursive: true);
    }
    if (downloaded == null && GetPlatform.isDesktop) {
      final ytdlpFile = await _downloadWithYtDlp(song.id, dirPath);
      if (ytdlpFile != null) {
        final ext = ytdlpFile.path.split('.').last;
        filePath = '$dirPath/$title ($artist) [$id].$ext';
        await ytdlpFile.rename(filePath);
        downloaded = Audio(
          itag: 0,
          audioCodec: ext == 'opus' || ext == 'webm' ? Codec.opus : Codec.mp4a,
          bitrate: 0,
          duration: (song.duration ?? Duration.zero).inMilliseconds,
          loudnessDb: 0.0,
          url: filePath,
          size: await File(filePath).length(),
        );
      }
    }
    if (downloaded == null) {
      throw transferError ?? StateError('No complete YouTube audio stream');
    }
    final saved = song.copyWith(extras: {...?song.extras, 'url': filePath});
    final songJson = MediaItemBuilder.toJson(saved);
    songJson['streamInfo'] = [
      true,
      {...downloaded.toJson(), 'url': filePath}
    ];
    await Hive.box("SongDownloads").put(song.id, songJson);
    songDownloadingProgress.value = 100;
    if (Get.isRegistered<LibrarySongsController>()) {
      final songs = Get.find<LibrarySongsController>().librarySongsList;
      songs.removeWhere((item) => item.id == song.id);
      songs.add(saved);
    }
    String? year;
    try {
      if (song.extras?['year'] != null) {
        year = song.extras?['year'];
      } else {
        if (song.album != null) {
          final musicServ = Get.find<MusicServices>();
          year = await musicServ
              .getSongYear(song.id)
              .timeout(const Duration(seconds: 5));
        }
      }
    } catch (_) {}

    final pictures = <Picture>[];
    final artwork = song.artUri;
    if (artwork != null) {
      try {
        final thumbnail = File(
          '${settingsScreenController.supportDirPath}/thumbnails/$id.png',
        );
        await thumbnail.parent.create(recursive: true);
        final response = await _dio.downloadUri(artwork, thumbnail.path);
        pictures.add(Picture(
          bytes: await thumbnail.readAsBytes(),
          mimeType: response.headers
                      .value('content-type')
                      ?.startsWith('image/jpeg') ==
                  true
              ? MimeType.jpeg
              : MimeType.png,
          pictureType: PictureType.coverFront,
        ));
      } catch (_) {
        // Artwork is optional for offline playback.
      }
    }
    final trackDetails = (song.extras?['trackDetails'])?.split("/");
    final int? trackNumber = int.tryParse(trackDetails?[0] ?? "");
    final int? totalTracks = int.tryParse(
        trackDetails != null && trackDetails.length > 1 ? trackDetails[1] : "");

    try {
      Tag tag = Tag(
          title: song.title,
          trackArtist: song.artist,
          album: song.album,
          year: int.tryParse(year ?? ""),
          trackNumber: trackNumber,
          trackTotal: totalTracks,
          albumArtist: song.artist,
          genre: song.genre,
          pictures: pictures);

      await AudioTags.write(filePath, tag);
    } catch (e) {
      printERROR("$e");
    }
  }

  Future<File?> _downloadWithYtDlp(String videoId, String dirPath) async {
    final cleanId =
        videoId.replaceFirst(RegExp(r'^MPED(?=[A-Za-z0-9_-]{11}$)'), '');
    if (!RegExp(r'^[A-Za-z0-9_-]{11}$').hasMatch(cleanId)) return null;
    final temp = await Directory(dirPath).createTemp('.zuno-ytdlp-');
    try {
      final home = Platform.environment['HOME'];
      final localBin = home == null ? null : '$home/.local/bin/yt-dlp';
      final executable = localBin != null && await File(localBin).exists()
          ? localBin
          : 'yt-dlp';
      final hasNode = await File('/usr/bin/node').exists();
      final result = await Process.run(executable, [
        '--no-playlist',
        if (hasNode) ...['--js-runtimes', 'node'],
        '-f',
        'bestaudio[ext=m4a]/bestaudio[ext=opus]/bestaudio',
        '-o',
        '${temp.path}/audio.%(ext)s',
        '--print',
        'after_move:filepath',
        'https://www.youtube.com/watch?v=$cleanId',
      ]).timeout(const Duration(seconds: 60));
      if (result.exitCode != 0) return null;
      final outPath = result.stdout
          .toString()
          .trim()
          .split('\n')
          .lastWhere((l) => l.trim().isNotEmpty, orElse: () => '');
      if (outPath.isEmpty) return null;
      final file = File(outPath.trim());
      if (!await file.exists() || await file.length() == 0) return null;
      final moved = File('$dirPath/.zuno-ytdlp-$cleanId.${outPath.split('.').last}');
      await file.rename(moved.path);
      return moved;
    } catch (_) {
      return null;
    } finally {
      if (await temp.exists()) await temp.delete(recursive: true);
    }
  }
}

Future<void> downloadAudioFile(Dio client, Audio audio, File destination,
    ProgressCallback progress) async {
  final result = await client.download(audio.url, destination.path,
      onReceiveProgress: progress);
  final bytes = await destination.length();
  final type = result.headers.value('content-type') ?? '';
  if (bytes == 0 ||
      (audio.size > 0 && bytes != audio.size) ||
      type.startsWith('text/') ||
      type.contains('json') ||
      (result.statusCode == 206 && audio.size <= 0)) {
    throw const FormatException('Incomplete audio response');
  }
}
