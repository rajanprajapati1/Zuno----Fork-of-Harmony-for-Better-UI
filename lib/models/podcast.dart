class PodcastShow {
  final String id;
  final String title;
  final String author;
  final String? artworkUrl;
  final String? feedUrl;
  final String? browseId;
  final String? description;
  final List<String> genres;
  final String source; // 'itunes' | 'youtube'

  const PodcastShow({
    required this.id,
    required this.title,
    required this.author,
    this.artworkUrl,
    this.feedUrl,
    this.browseId,
    this.description,
    this.genres = const [],
    required this.source,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'author': author,
        'artworkUrl': artworkUrl,
        'feedUrl': feedUrl,
        'browseId': browseId,
        'description': description,
        'genres': genres,
        'source': source,
      };

  factory PodcastShow.fromJson(Map<dynamic, dynamic> json) => PodcastShow(
        id: (json['id'] ?? '').toString(),
        title: (json['title'] ?? 'Podcast').toString(),
        author: (json['author'] ?? 'Unknown').toString(),
        artworkUrl: json['artworkUrl']?.toString(),
        feedUrl: json['feedUrl']?.toString(),
        browseId: json['browseId']?.toString(),
        description: json['description']?.toString(),
        genres: (json['genres'] as List?)
                ?.map((e) => e.toString())
                .toList() ??
            const [],
        source: (json['source'] ?? 'itunes').toString(),
      );
}

class PodcastEpisode {
  final String id;
  final String showId;
  final String showTitle;
  final String title;
  final String? description;
  final String? audioUrl;
  final String? videoId;
  final String? artworkUrl;
  final String? durationText;
  final String? publishedAt;

  const PodcastEpisode({
    required this.id,
    required this.showId,
    required this.showTitle,
    required this.title,
    this.description,
    this.audioUrl,
    this.videoId,
    this.artworkUrl,
    this.durationText,
    this.publishedAt,
  });

  bool get isVideo => videoId != null && videoId!.isNotEmpty;
}
