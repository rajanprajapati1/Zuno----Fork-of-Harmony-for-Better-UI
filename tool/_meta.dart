import 'dart:io';
import 'package:youtube_explode_dart/youtube_explode_dart.dart';
void main() async {
  final yt = YoutubeExplode();
  for (final id in ['lGO21pNVLK8', 'kJQP7kiw5Fk']) {
    try { final v = await yt.videos.get(id); print('$id | ${v.title} | ${v.author} | ${v.duration}'); }
    catch (e) { print('$id ERR $e'); }
  }
  exit(0);
}
