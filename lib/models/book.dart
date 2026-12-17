class Book {
  final String id;
  final String title;
  final List<String> authors;
  final String? coverUrl;
  final String? description;
  final List<String> subjects;
  final String source; // 'openlibrary' | 'archive' | 'standardebooks' | 'google' | 'doab' | 'librivox'
  final String? epubUrl;
  final String? textUrl;
  final String? htmlUrl;
  final String? webUrl;
  final String? audioListenUrl;
  final int downloadCount;
  final int? publishYear;
  final int? pageCount;
  final String? localPath;
  final int lastChapterIndex;
  final double lastScrollOffset;
  final String readingStatus; // 'none' | 'want' | 'reading' | 'finished'
  final double rating; // 0.0 - 5.0
  final List<String> notes;
  final List<String> quotes;

  const Book({
    required this.id,
    required this.title,
    required this.authors,
    this.coverUrl,
    this.description,
    this.subjects = const [],
    required this.source,
    this.epubUrl,
    this.textUrl,
    this.htmlUrl,
    this.webUrl,
    this.audioListenUrl,
    this.downloadCount = 0,
    this.publishYear,
    this.pageCount,
    this.localPath,
    this.lastChapterIndex = 0,
    this.lastScrollOffset = 0.0,
    this.readingStatus = 'none',
    this.rating = 0.0,
    this.notes = const [],
    this.quotes = const [],
  });

  bool get isFreeReadable =>
      (epubUrl != null && epubUrl!.isNotEmpty) ||
      (textUrl != null && textUrl!.isNotEmpty) ||
      (localPath != null && localPath!.isNotEmpty);

  bool get isDownloaded => localPath != null && localPath!.isNotEmpty;

  String get authorText =>
      authors.isEmpty ? 'Unknown Author' : authors.join(', ');

  Book copyWith({
    String? description,
    String? epubUrl,
    String? textUrl,
    String? localPath,
    int? lastChapterIndex,
    double? lastScrollOffset,
    String? readingStatus,
    double? rating,
    List<String>? notes,
    List<String>? quotes,
    String? audioListenUrl,
  }) {
    return Book(
      id: id,
      title: title,
      authors: authors,
      coverUrl: coverUrl,
      description: description ?? this.description,
      subjects: subjects,
      source: source,
      epubUrl: epubUrl ?? this.epubUrl,
      textUrl: textUrl ?? this.textUrl,
      htmlUrl: htmlUrl,
      webUrl: webUrl,
      audioListenUrl: audioListenUrl ?? this.audioListenUrl,
      downloadCount: downloadCount,
      publishYear: publishYear,
      pageCount: pageCount,
      localPath: localPath ?? this.localPath,
      lastChapterIndex: lastChapterIndex ?? this.lastChapterIndex,
      lastScrollOffset: lastScrollOffset ?? this.lastScrollOffset,
      readingStatus: readingStatus ?? this.readingStatus,
      rating: rating ?? this.rating,
      notes: notes ?? this.notes,
      quotes: quotes ?? this.quotes,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'authors': authors,
        'coverUrl': coverUrl,
        'description': description,
        'subjects': subjects,
        'source': source,
        'epubUrl': epubUrl,
        'textUrl': textUrl,
        'htmlUrl': htmlUrl,
        'webUrl': webUrl,
        'audioListenUrl': audioListenUrl,
        'downloadCount': downloadCount,
        'publishYear': publishYear,
        'pageCount': pageCount,
        'localPath': localPath,
        'lastChapterIndex': lastChapterIndex,
        'lastScrollOffset': lastScrollOffset,
        'readingStatus': readingStatus,
        'rating': rating,
        'notes': notes,
        'quotes': quotes,
      };

  factory Book.fromJson(Map<dynamic, dynamic> json) {
    return Book(
      id: (json['id'] ?? '').toString(),
      title: (json['title'] ?? 'Untitled').toString(),
      authors: (json['authors'] as List?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      coverUrl: json['coverUrl']?.toString(),
      description: json['description']?.toString(),
      subjects: (json['subjects'] as List?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      source: (json['source'] ?? 'openlibrary').toString(),
      epubUrl: json['epubUrl']?.toString(),
      textUrl: json['textUrl']?.toString(),
      htmlUrl: json['htmlUrl']?.toString(),
      webUrl: json['webUrl']?.toString(),
      audioListenUrl: json['audioListenUrl']?.toString(),
      downloadCount: (json['downloadCount'] as num?)?.toInt() ?? 0,
      publishYear: (json['publishYear'] as num?)?.toInt(),
      pageCount: (json['pageCount'] as num?)?.toInt(),
      localPath: json['localPath']?.toString(),
      lastChapterIndex: (json['lastChapterIndex'] as num?)?.toInt() ?? 0,
      lastScrollOffset: (json['lastScrollOffset'] as num?)?.toDouble() ?? 0.0,
      readingStatus: (json['readingStatus'] ?? 'none').toString(),
      rating: (json['rating'] as num?)?.toDouble() ?? 0.0,
      notes: (json['notes'] as List?)?.map((e) => e.toString()).toList() ??
          const [],
      quotes: (json['quotes'] as List?)?.map((e) => e.toString()).toList() ??
          const [],
    );
  }
}

class EpubChapter {
  final String title;
  final List<String> paragraphs;

  const EpubChapter({required this.title, required this.paragraphs});
}

class EpubBookData {
  final String title;
  final List<EpubChapter> chapters;

  const EpubBookData({required this.title, required this.chapters});
}
