import 'dart:io';
import 'package:youtube_explode_dart/youtube_explode_dart.dart';

Future<int> rangeGet(String url, int start, int end) async {
  final c = HttpClient();
  try {
    final req = await c.getUrl(Uri.parse(url));
    req.headers.set('Range', 'bytes=$start-$end');
    final res = await req.close();
    await res.drain();
    return res.statusCode;
  } catch (e) { return -1; } finally { c.close(force: true); }
}

void main() async {
  final yt = YoutubeExplode();
  const id = 'lGO21pNVLK8';
  // 1) chunked sequential on android
  final m = await yt.videos.streamsClient.getManifest(id, ytClients: [YoutubeApiClient.android], requireWatchPage: false);
  final a = m.audioOnly.withHighestBitrate();
  final url = a.url.toString();
  final codes = <String>[];
  for (var s = 0; s < 3000000 && s < a.size.totalBytes; s += 250000) {
    codes.add('${s ~/ 1000}k:${await rangeGet(url, s, s + 249999)}');
  }
  print('android chunked: ${codes.join(' ')}');
  print('android via &range= param: ${await rangeGet(url + "&range=1500000-1599999", 0, 99999)}');
  // 2) androidMusic
  for (final id2 in ['lGO21pNVLK8', 'kJQP7kiw5Fk']) {
    try {
      final m2 = await yt.videos.streamsClient.getManifest(id2, ytClients: [YoutubeApiClient.androidMusic], requireWatchPage: false);
      final b = m2.audioOnly.withHighestBitrate(); final sz = b.size.totalBytes;
      print('androidMusic $id2 mid=${await rangeGet(b.url.toString(), sz ~/ 2, sz ~/ 2 + 1023)}');
    } catch (e) { print('androidMusic $id2 ERR ${e.toString().split("\n").first}'); }
  }
  // 3) fresh android manifests 8x
  var ok = 0;
  for (var i = 0; i < 8; i++) {
    final m3 = await yt.videos.streamsClient.getManifest(id, ytClients: [YoutubeApiClient.android], requireWatchPage: false);
    final b = m3.audioOnly.withHighestBitrate(); final sz = b.size.totalBytes;
    if (await rangeGet(b.url.toString(), sz - 1024, sz - 1) == 206) ok++;
  }
  print('android fresh manifests good: $ok/8');
  yt.close(); exit(0);
}
