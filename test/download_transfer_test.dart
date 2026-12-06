import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zuno/services/downloader.dart';
import 'package:zuno/services/stream_service.dart';

void main() {
  test('a download requests the full file and rejects a truncated response',
      () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final directory =
        await Directory.systemTemp.createTemp('zuno-transfer-test');
    final client = Dio();
    addTearDown(() async {
      client.close(force: true);
      await server.close(force: true);
      await directory.delete(recursive: true);
    });
    final output = File('${directory.path}/song.part');
    final body = List.generate(256, (i) => i);
    var truncate = false;
    server.listen((request) async {
      expect(request.headers.value('range'), isNull);
      request.response.headers.contentType = ContentType('audio', 'mp4');
      request.response.add(truncate ? body.sublist(0, 12) : body);
      await request.response.close();
    });
    final audio = Audio(
        itag: 140,
        audioCodec: Codec.mp4a,
        bitrate: 128000,
        duration: 0,
        loudnessDb: 0,
        url: 'http://127.0.0.1:${server.port}/track',
        size: body.length);
    await downloadAudioFile(client, audio, output, (_, __) {});
    expect(await output.readAsBytes(), body);
    truncate = true;
    await expectLater(downloadAudioFile(client, audio, output, (_, __) {}),
        throwsFormatException);
  });
}
