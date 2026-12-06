import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zuno/ui/player/youtube_embed.dart';

void main() {
  const channel = MethodChannel('zuno/youtube_player');
  for (final result in YoutubeEmbedResult.values) {
    testWidgets('Linux player reports ${result.name} and honors early controls',
        (tester) async {
      final messenger = tester.binding.defaultBinaryMessenger;
      final open = Completer<String>();
      final commands = <String>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'open') return open.future;
        if (call.method == 'run') commands.add(call.arguments as String);
        if (call.method == 'close') open.complete('closed');
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      await tester.pumpWidget(const MaterialApp(home: SizedBox()));
      final embed = YoutubeEmbed();
      Duration? position;
      Duration? duration;
      bool? playing;
      var buffering = false;
      final outcome = embed.open(
        tester.element(find.byType(SizedBox).first),
        '5Eqb_-j3FDA',
        volume: 65,
        onPlaying: (value) => playing = value,
        onPosition: (value) => position = value,
        onDuration: (value) => duration = value,
        onBuffering: () => buffering = true,
      );
      Future<void> notify(String name, [Object? value]) =>
          messenger.handlePlatformMessage(channel.name,
              channel.codec.encodeMethodCall(MethodCall(name, value)), (_) {});
      await embed.run('pauseVideo');
      await embed.run('seekTo', 12);
      await embed.run('setVolume', 30);
      expect(commands, isEmpty);
      await notify('ready');
      expect(commands.join(' '), contains('pauseVideo'));
      expect(commands.join(' '), contains('seekTo", 12'));
      expect(commands.join(' '), contains('setVolume", 30'));
      await notify('playing', true);
      await notify('buffering');
      await notify('duration', 215000);
      await notify('position', 12000);
      expect(playing, isTrue);
      expect(buffering, isTrue);
      expect(duration, const Duration(seconds: 215));
      expect(position, const Duration(seconds: 12));
      if (result == YoutubeEmbedResult.closed) {
        await embed.close();
      } else {
        open.complete(result.name);
      }
      expect(await outcome, result);
    }, skip: !Platform.isLinux);
  }
  testWidgets('Linux startup expires when the iframe is ready but never plays',
      (tester) async {
    final messenger = tester.binding.defaultBinaryMessenger;
    final open = Completer<String>();
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'open') return open.future;
      if (call.method == 'close') open.complete('closed');
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await tester.pumpWidget(const MaterialApp(home: SizedBox()));
    final result = YoutubeEmbed().open(
      tester.element(find.byType(SizedBox).first),
      '5Eqb_-j3FDA',
      volume: 50,
      onPlaying: (_) {},
      onPosition: (_) {},
    );
    await messenger.handlePlatformMessage(
      channel.name,
      channel.codec.encodeMethodCall(const MethodCall('ready')),
      (_) {},
    );
    await tester.pump(const Duration(seconds: 16));
    expect(await result, YoutubeEmbedResult.unavailable);
  }, skip: !Platform.isLinux);

  testWidgets(
      'late controls from the previous Linux player leave the next track active',
      (tester) async {
    final messenger = tester.binding.defaultBinaryMessenger;
    final windows = <Completer<String>>[];
    var closeCount = 0;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'open') {
        windows.add(Completer<String>());
        return windows.last.future;
      }
      if (call.method == 'close') closeCount++;
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await tester.pumpWidget(const MaterialApp(home: SizedBox()));
    final context = tester.element(find.byType(SizedBox).first);
    final first = YoutubeEmbed();
    final second = YoutubeEmbed();
    final oldResult = first.open(context, '5Eqb_-j3FDA',
        volume: 50, onPosition: (_) {}, onPlaying: (_) {});
    var secondPlaying = false;
    final newResult = second.open(context, 'GX9x62kFsVU',
        volume: 50,
        onPosition: (_) {},
        onPlaying: (value) => secondPlaying = value);
    await tester.pump();
    windows.first.complete('closed');
    expect(await oldResult, YoutubeEmbedResult.closed);
    await first.close();
    expect(closeCount, 0);
    await messenger.handlePlatformMessage(
        channel.name,
        channel.codec.encodeMethodCall(const MethodCall('playing', true)),
        (_) {});
    expect(secondPlaying, isTrue);
    windows.last.complete('ended');
    expect(await newResult, YoutubeEmbedResult.ended);
  }, skip: !Platform.isLinux);
}
