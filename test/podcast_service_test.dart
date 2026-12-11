import 'package:flutter_test/flutter_test.dart';
import 'package:zuno/models/podcast.dart';
import 'package:zuno/services/podcast_service.dart';

void main() {
  test('PodcastService.parseRssEpisodes parses RSS items with audio enclosures',
      () {
    const rss = '''
    <rss version="2.0" xmlns:itunes="http://www.itunes.com/dtds/podcast-1.0.dtd">
      <channel>
        <item>
          <title>Episode 1: Pilot</title>
          <guid>ep-1</guid>
          <pubDate>Mon, 01 Dec 2026 10:00:00 GMT</pubDate>
          <description>&lt;p&gt;Hello world!&lt;/p&gt;</description>
          <enclosure url="https://example.com/ep1.mp3" type="audio/mpeg"/>
          <itunes:duration>42:10</itunes:duration>
        </item>
      </channel>
    </rss>
    ''';

    const show = PodcastShow(
      id: 'itunes_1',
      title: 'Tech Show',
      author: 'Host',
      source: 'itunes',
    );
    final eps = PodcastService.parseRssEpisodes(rss, show);
    expect(eps.length, 1);
    expect(eps.first.title, 'Episode 1: Pilot');
    expect(eps.first.audioUrl, 'https://example.com/ep1.mp3');
    expect(eps.first.durationText, '42:10');
    expect(eps.first.description, 'Hello world!');
  });

  test('PodcastShow.fromJson round-trips cleanly', () {
    const show = PodcastShow(
      id: 'itunes_99',
      title: 'Daily Tech',
      author: 'Alice',
      feedUrl: 'https://example.com/feed.xml',
      source: 'itunes',
    );
    final decoded = PodcastShow.fromJson(show.toJson());
    expect(decoded.id, 'itunes_99');
    expect(decoded.feedUrl, 'https://example.com/feed.xml');
  });
}
