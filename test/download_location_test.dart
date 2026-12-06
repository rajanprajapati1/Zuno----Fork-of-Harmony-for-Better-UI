import 'dart:async';
import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive/hive.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:zuno/services/downloader.dart';
import 'package:zuno/ui/screens/Settings/settings_screen_controller.dart';

class _TestPaths extends PathProviderPlatform {
  _TestPaths(this.root);

  final String root;

  @override
  Future<String?> getApplicationSupportPath() async => root;
}

class _FolderPicker extends FilePicker {
  String? selection;

  @override
  Future<String?> getDirectoryPath({
    String? dialogTitle,
    bool lockParentWindow = false,
    String? initialDirectory,
  }) async =>
      selection;
}

class _RecordingDownloader extends Downloader {
  final destinations = <String, String>{};
  final finishFirst = Completer<void>();

  @override
  Future<void> writeFileStream(MediaItem song, {required String directory}) {
    destinations[song.id] = directory;
    if (destinations.length == 1) {
      return finishFirst.future;
    }
    return Future.value();
  }
}

void main() {
  testWidgets('folder choice stays with each queued download', (tester) async {
    final originalPaths = PathProviderPlatform.instance;
    final picker = _FolderPicker();
    final downloader = _RecordingDownloader();
    late Directory root;
    late Directory firstFolder;
    late Directory secondFolder;
    late SettingsScreenController settings;

    await tester.runAsync(() async {
      root = await Directory.systemTemp.createTemp('zuno-download-locations-');
      firstFolder = await root.createTemp('first-');
      secondFolder = await root.createTemp('second-');
      PathProviderPlatform.instance = _TestPaths(root.path);
      FilePicker.platform = picker;
      Hive.init(root.path);
      await Hive.openBox('SongDownloads');
      final prefs = await Hive.openBox('AppPrefs');
      await prefs.put('streamingQuality', 1);
      settings = Get.put(SettingsScreenController());
      await settings.resolveDownloadLocation(automatic: true);
    });
    addTearDown(() async {
      Get.reset();
      PathProviderPlatform.instance = originalPaths;
      await Hive.close();
      await root.delete(recursive: true);
    });

    await tester.pumpWidget(const GetMaterialApp(home: Scaffold()));
    const first = MediaItem(id: 'first', title: 'First');
    const second = MediaItem(id: 'second', title: 'Second');

    Future<void> waitFor(bool Function() condition) async {
      for (var attempt = 0; attempt < 30 && !condition(); attempt++) {
        await tester.pump();
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
      }
      expect(condition(), isTrue);
    }

    final browse = find.text('Choose folder…');
    final prompt = find.text('Save downloads to');

    unawaited(downloader.download(first));
    await waitFor(() => prompt.evaluate().isNotEmpty);
    await tester.pumpAndSettle();
    picker.selection = firstFolder.path;
    await tester.tap(browse);
    await tester.pumpAndSettle();
    await waitFor(() => downloader.destinations.containsKey('first'));
    expect(downloader.destinations, {'first': firstFolder.path});

    unawaited(downloader.downloadPlaylist('playlist', [second]));
    await waitFor(() => prompt.evaluate().isNotEmpty);
    await tester.pumpAndSettle();
    picker.selection = secondFolder.path;
    await tester.tap(browse);
    await tester.pumpAndSettle();
    await waitFor(() => downloader.playlistQueue.containsKey('playlist'));

    await downloader.downloadPlaylist('playlist', [second]);
    await tester.pumpAndSettle();
    expect(prompt, findsNothing);
    expect(downloader.songQueue.map((song) => song.id), ['first']);

    unawaited(downloader.download(second));
    await waitFor(() => prompt.evaluate().isNotEmpty);
    await tester.pumpAndSettle();
    await tester.tap(browse);
    await tester.pumpAndSettle();
    await waitFor(() => downloader.songQueue.contains(second));
    await tester.runAsync(settings.resetDownloadLocation);
    downloader.finishFirst.complete();
    await waitFor(() => downloader.isJobRunning.isFalse);

    expect(downloader.destinations, {
      'first': firstFolder.path,
      'second': secondFolder.path,
    });
    expect(downloader.songQueue, isEmpty);

    const automatic = MediaItem(id: 'automatic', title: 'Automatic');
    await tester
        .runAsync(() => downloader.download(automatic, automatic: true));
    await tester.pumpAndSettle();
    expect(prompt, findsNothing);
    expect(downloader.destinations['automatic'],
        '${root.path}${Platform.pathSeparator}Music');
  });
}
