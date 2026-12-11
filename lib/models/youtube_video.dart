class YouTubeVideo {
  final String id;
  final String title;
  final String channelName;
  final String? channelId;
  final String thumbnailUrl;
  final String? durationText;
  final String? viewCountText;
  final String? publishedAt;

  const YouTubeVideo({
    required this.id,
    required this.title,
    required this.channelName,
    this.channelId,
    required this.thumbnailUrl,
    this.durationText,
    this.viewCountText,
    this.publishedAt,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'channelName': channelName,
        'channelId': channelId,
        'thumbnailUrl': thumbnailUrl,
        'durationText': durationText,
        'viewCountText': viewCountText,
        'publishedAt': publishedAt,
      };

  factory YouTubeVideo.fromJson(Map<dynamic, dynamic> json) => YouTubeVideo(
        id: (json['id'] ?? '').toString(),
        title: (json['title'] ?? 'Video').toString(),
        channelName: (json['channelName'] ?? 'YouTube').toString(),
        channelId: json['channelId']?.toString(),
        thumbnailUrl: (json['thumbnailUrl'] ?? '').toString(),
        durationText: json['durationText']?.toString(),
        viewCountText: json['viewCountText']?.toString(),
        publishedAt: json['publishedAt']?.toString(),
      );
}
