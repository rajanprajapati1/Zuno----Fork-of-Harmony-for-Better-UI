import 'package:flutter_test/flutter_test.dart';
import 'package:zuno/services/stream_service.dart';
import 'package:zuno/services/utils.dart';

void main() {
  test('isExpired handles expire in middle, at end, and malformed values', () {
    final futureEpoch = DateTime.now().millisecondsSinceEpoch ~/ 1000 + 7200;
    final pastEpoch = DateTime.now().millisecondsSinceEpoch ~/ 1000 - 60;

    expect(
      isExpired(url: 'https://example.com/audio?itag=140&expire=$futureEpoch&sparams=expire'),
      isFalse,
    );
    expect(
      isExpired(url: 'https://example.com/audio?itag=140&expire=$futureEpoch'),
      isFalse,
    );
    expect(
      isExpired(url: 'https://example.com/audio?itag=140&expire=$pastEpoch'),
      isTrue,
    );
    expect(
      isExpired(url: 'https://example.com/audio?itag=140&expire=&sparams=expire'),
      isTrue,
    );
    expect(
      isExpired(url: 'https://example.com/audio?itag=140&expire=notanumber'),
      isTrue,
    );
    expect(isExpired(epoch: futureEpoch), isFalse);
    expect(isExpired(epoch: pastEpoch), isTrue);
  });

  test('StreamProvider getters return null on empty formats and pick preferred itags', () {
    final empty = StreamProvider(playable: true, audioFormats: []);
    expect(empty.highestQualityAudio, isNull);
    expect(empty.lowQualityAudio, isNull);
    expect(empty.highestBitrateMp4aAudio, isNull);
    expect(empty.highestBitrateOpusAudio, isNull);

    final low = Audio(
      itag: 249,
      audioCodec: Codec.opus,
      bitrate: 50000,
      duration: 180000,
      loudnessDb: -4.0,
      url: 'https://example.com/249',
      size: 1000,
    );
    final high = Audio(
      itag: 251,
      audioCodec: Codec.opus,
      bitrate: 160000,
      duration: 180000,
      loudnessDb: -4.0,
      url: 'https://example.com/251',
      size: 3000,
    );
    final extra = Audio(
      itag: 999,
      audioCodec: Codec.mp4a,
      bitrate: 256000,
      duration: 180000,
      loudnessDb: -4.0,
      url: 'https://example.com/999',
      size: 4000,
    );
    final provider = StreamProvider(playable: true, audioFormats: [low, high, extra]);
    expect(provider.lowQualityAudio?.itag, 249);
    expect(provider.highestQualityAudio?.itag, 251);
  });

  test('Audio.fromJson round-trips and handles optional fields', () {
    final audio = Audio.fromJson({
      'itag': 140,
      'audioCodec': 'Codec.mp4a',
      'url': 'https://example.com/140',
    });
    expect(audio.audioCodec, Codec.mp4a);
    expect(audio.bitrate, 0);
    expect(audio.duration, 0);
    expect(audio.size, 0);
    expect(audio.loudnessDb, 0.0);

    final roundTrip = Audio.fromJson(audio.toJson());
    expect(roundTrip.itag, 140);
    expect(roundTrip.audioCodec, Codec.mp4a);
    expect(roundTrip.url, 'https://example.com/140');
  });
}
