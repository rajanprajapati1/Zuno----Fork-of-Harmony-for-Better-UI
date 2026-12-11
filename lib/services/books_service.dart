import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:archive/archive.dart';
import 'package:dio/dio.dart';
import 'package:get/get.dart';
import 'package:hive/hive.dart';
import 'package:html/parser.dart' as html_parser;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:zuno/models/book.dart';

class BooksService extends GetxService {
  static const _boxName = 'BookLibrary';

  final Dio _dio = Dio(BaseOptions(
    connectTimeout: const Duration(seconds: 15),
    receiveTimeout: const Duration(seconds: 30),
    headers: {
      'User-Agent': 'ZunoReader/2.0 (Flutter book reader)',
      'Accept': 'application/json',
    },
  ));

  final savedBooks = <Book>[].obs;
  final readingGoal = 12.obs;

  Future<Box> _openBox() async {
    if (Hive.isBoxOpen(_boxName)) return Hive.box(_boxName);
    return Hive.openBox(_boxName);
  }

  @override
  void onInit() {
    super.onInit();
    if (Hive.isBoxOpen('AppPrefs')) {
      readingGoal.value =
          (Hive.box('AppPrefs').get('booksReadingGoal') as num?)?.toInt() ?? 12;
    }
    loadSavedBooks();
  }

  Future<void> setReadingGoal(int goal) async {
    final safe = goal.clamp(1, 365);
    readingGoal.value = safe;
    if (Hive.isBoxOpen('AppPrefs')) {
      await Hive.box('AppPrefs').put('booksReadingGoal', safe);
    }
  }

  Future<void> updateBookMeta(
    Book book, {
    String? readingStatus,
    double? rating,
    String? addNote,
    String? addQuote,
  }) async {
    final existing = getSaved(book.id) ?? book;
    final notes = [...existing.notes];
    if (addNote != null && addNote.trim().isNotEmpty) {
      notes.insert(0, addNote.trim());
    }
    final quotes = [...existing.quotes];
    if (addQuote != null && addQuote.trim().isNotEmpty) {
      quotes.insert(0, addQuote.trim());
    }
    final updated = existing.copyWith(
      readingStatus: readingStatus,
      rating: rating,
      notes: notes,
      quotes: quotes,
    );
    await saveToLibrary(updated);
  }

  Future<void> loadSavedBooks() async {
    final box = await _openBox();
    final list = <Book>[];
    for (final val in box.values) {
      if (val is Map) {
        final b = Book.fromJson(val);
        if (b.localPath != null && !File(b.localPath!).existsSync()) {
          list.add(Book.fromJson({...val, 'localPath': null}));
        } else {
          list.add(b);
        }
      }
    }
    savedBooks.assignAll(list.reversed.toList());
  }

  bool isSaved(String id) => savedBooks.any((b) => b.id == id);

  Book? getSaved(String id) =>
      savedBooks.firstWhereOrNull((b) => b.id == id);

  Future<void> saveToLibrary(Book book) async {
    final box = await _openBox();
    await box.put(book.id, book.toJson());
    await loadSavedBooks();
  }

  Future<void> removeFromLibrary(String id) async {
    final box = await _openBox();
    final existing = box.get(id);
    if (existing is Map) {
      final path = existing['localPath']?.toString();
      if (path != null && path.isNotEmpty) {
        final file = File(path);
        if (await file.exists()) await file.delete();
      }
    }
    await box.delete(id);
    await loadSavedBooks();
  }

  Future<void> updateReadingProgress(
    String id,
    int chapterIndex,
    double scrollOffset,
  ) async {
    final box = await _openBox();
    final raw = box.get(id);
    if (raw is Map) {
      final updated = Book.fromJson(raw).copyWith(
        lastChapterIndex: chapterIndex,
        lastScrollOffset: scrollOffset,
      );
      await box.put(id, updated.toJson());
      await loadSavedBooks();
    }
  }

  // ── Gutendex (Free Public-Domain EPUBs & Text) ──────────────────────────

  Future<List<Book>> getPopularFreeBooks({int page = 1}) async {
    final res = await _dio.get(
      'https://gutendex.com/books/',
      queryParameters: {'page': page, 'sort': 'popular'},
    );
    return _parseGutendexList(res.data);
  }

  Future<List<Book>> getFreeBooksByTopic(String topic, {int page = 1}) async {
    final res = await _dio.get(
      'https://gutendex.com/books/',
      queryParameters: {'topic': topic, 'page': page},
    );
    return _parseGutendexList(res.data);
  }

  Future<List<Book>> searchFreeBooks(String query) async {
    final res = await _dio.get(
      'https://gutendex.com/books/',
      queryParameters: {'search': query},
    );
    return _parseGutendexList(res.data);
  }

  List<Book> _parseGutendexList(dynamic data) {
    final results = data is Map ? data['results'] : null;
    if (results is! List) return [];
    final books = <Book>[];
    for (final raw in results) {
      if (raw is! Map) continue;
      final id = 'gutenberg_${raw['id']}';
      final title = (raw['title'] ?? 'Untitled').toString();
      final authors = (raw['authors'] as List?)
              ?.map((a) => (a is Map ? a['name'] : a)?.toString() ?? '')
              .where((s) => s.isNotEmpty)
              .toList() ??
          const <String>[];
      final formats =
          raw['formats'] is Map ? Map<String, dynamic>.from(raw['formats']) : {};
      final coverUrl = formats['image/jpeg']?.toString();
      final epubUrl = (formats['application/epub+zip'] ??
              formats['application/epub'])
          ?.toString();
      final textUrl = (formats['text/plain; charset=utf-8'] ??
              formats['text/plain; charset=us-ascii'] ??
              formats['text/plain'])
          ?.toString();
      final htmlUrl = (formats['text/html'] ??
              formats['text/html; charset=utf-8'])
          ?.toString();
      final subjects = (raw['subjects'] as List?)
              ?.map((s) => s.toString())
              .take(5)
              .toList() ??
          const <String>[];

      books.add(Book(
        id: id,
        title: title,
        authors: authors,
        coverUrl: coverUrl,
        subjects: subjects,
        source: 'gutendex',
        epubUrl: epubUrl,
        textUrl: textUrl,
        htmlUrl: htmlUrl,
        webUrl: 'https://www.gutenberg.org/ebooks/${raw['id']}',
        downloadCount: (raw['download_count'] as num?)?.toInt() ?? 0,
      ));
    }
    return books;
  }

  // ── Open Library (Millions of Modern, Paid & Borrowable Books) ──────────

  Future<List<Book>> getOpenLibrarySubject(String subject,
      {int limit = 20}) async {
    final slug = subject.toLowerCase().replaceAll(' ', '_');
    final res = await _dio.get(
      'https://openlibrary.org/subjects/$slug.json',
      queryParameters: {'limit': limit},
    );
    final works = res.data is Map ? res.data['works'] : null;
    if (works is! List) return [];
    final out = <Book>[];
    for (final w in works) {
      if (w is! Map) continue;
      final key = (w['key'] ?? '').toString();
      final coverId = w['cover_id'];
      final authors = (w['authors'] as List?)
              ?.map((a) => (a is Map ? a['name'] : a)?.toString() ?? '')
              .where((s) => s.isNotEmpty)
              .toList() ??
          const <String>[];
      final ia = (w['ia'] ?? '').toString();
      out.add(Book(
        id: 'ol_${key.replaceAll('/', '_')}',
        title: (w['title'] ?? 'Untitled').toString(),
        authors: authors,
        coverUrl: coverId != null
            ? 'https://covers.openlibrary.org/b/id/$coverId-L.jpg'
            : null,
        subjects: (w['subject'] as List?)
                ?.map((s) => s.toString())
                .take(4)
                .toList() ??
            const [],
        source: 'openlibrary',
        webUrl: ia.isNotEmpty
            ? 'https://archive.org/details/$ia'
            : 'https://openlibrary.org$key',
        publishYear: (w['first_publish_year'] as num?)?.toInt(),
      ));
    }
    return out;
  }

  Future<List<Book>> searchOpenLibrary(String query, {int limit = 24}) async {
    final res = await _dio.get(
      'https://openlibrary.org/search.json',
      queryParameters: {
        'q': query,
        'limit': limit,
        'fields':
            'key,title,author_name,cover_i,first_publish_year,subject,ia',
      },
    );
    final docs = res.data is Map ? res.data['docs'] : null;
    if (docs is! List) return [];
    final out = <Book>[];
    for (final d in docs) {
      if (d is! Map) continue;
      final key = (d['key'] ?? '').toString();
      final coverId = d['cover_i'];
      final iaList = d['ia'];
      final iaId = (iaList is List && iaList.isNotEmpty)
          ? iaList.first.toString()
          : null;
      out.add(Book(
        id: 'ol_${key.replaceAll('/', '_')}',
        title: (d['title'] ?? 'Untitled').toString(),
        authors: (d['author_name'] as List?)
                ?.map((e) => e.toString())
                .toList() ??
            const [],
        coverUrl: coverId != null
            ? 'https://covers.openlibrary.org/b/id/$coverId-L.jpg'
            : null,
        subjects: (d['subject'] as List?)
                ?.map((e) => e.toString())
                .take(4)
                .toList() ??
            const [],
        source: 'openlibrary',
        webUrl: iaId != null
            ? 'https://archive.org/details/$iaId'
            : 'https://openlibrary.org$key',
        publishYear: (d['first_publish_year'] as num?)?.toInt(),
      ));
    }
    return out;
  }

  Future<List<Book>> getTrendingBooks({int limit = 20}) async {
    final res = await _dio.get(
      'https://openlibrary.org/trending/daily.json',
      queryParameters: {'limit': limit},
    );
    final works = res.data is Map ? res.data['works'] : null;
    if (works is! List) return [];
    final out = <Book>[];
    for (final w in works) {
      if (w is! Map) continue;
      final key = (w['key'] ?? '').toString();
      if (key.isEmpty) continue;
      final coverId = w['cover_i'];
      final iaList = w['ia'];
      final iaId = (iaList is List && iaList.isNotEmpty)
          ? iaList.first.toString()
          : null;
      out.add(Book(
        id: 'ol_${key.replaceAll('/', '_')}',
        title: (w['title'] ?? 'Untitled').toString(),
        authors: (w['author_name'] as List?)
                ?.map((e) => e.toString())
                .toList() ??
            const [],
        coverUrl: coverId != null
            ? 'https://covers.openlibrary.org/b/id/$coverId-L.jpg'
            : null,
        source: 'openlibrary',
        webUrl: iaId != null
            ? 'https://archive.org/details/$iaId'
            : 'https://openlibrary.org$key',
        publishYear: (w['first_publish_year'] as num?)?.toInt(),
      ));
    }
    return out;
  }

  Future<List<Book>> getSimilarBooks(Book book) async {
    final query = book.subjects.isNotEmpty
        ? book.subjects.first
        : (book.authors.isNotEmpty ? book.authors.first : book.title);
    final results = book.source == 'gutendex'
        ? await searchFreeBooks(query).catchError((_) => <Book>[])
        : await searchOpenLibrary(query, limit: 12).catchError((_) => <Book>[]);
    return results.where((b) => b.id != book.id).take(10).toList();
  }

  Future<String?> getOpenLibraryDescription(Book book) async {
    if (book.source != 'openlibrary') return book.description;
    if (book.description != null && book.description!.isNotEmpty) {
      return book.description;
    }
    try {
      final rawKey = book.id.replaceFirst('ol_', '').replaceAll('_', '/');
      final workPath = rawKey.startsWith('/') ? rawKey : '/$rawKey';
      final res = await _dio.get('https://openlibrary.org$workPath.json');
      final desc = res.data is Map ? res.data['description'] : null;
      if (desc is String) return desc;
      if (desc is Map && desc['value'] is String) return desc['value'];
    } catch (_) {}
    return null;
  }

  Future<List<Book>> getTrendingOpenLibrary({int limit = 20}) async {
    final res = await _dio.get(
      'https://openlibrary.org/trending/daily.json',
      queryParameters: {'limit': limit},
    );
    final works = res.data is Map ? res.data['works'] : null;
    if (works is! List) return [];
    final out = <Book>[];
    for (final w in works) {
      if (w is! Map) continue;
      final key = (w['key'] ?? '').toString();
      final coverId = w['cover_i'] ?? w['cover_id'];
      final iaList = w['ia'];
      final iaId = (iaList is List && iaList.isNotEmpty)
          ? iaList.first.toString()
          : (w['ia'] is String ? w['ia'].toString() : null);
      out.add(Book(
        id: 'ol_${key.replaceAll('/', '_')}',
        title: (w['title'] ?? 'Untitled').toString(),
        authors: (w['author_name'] as List?)
                ?.map((e) => e.toString())
                .toList() ??
            const [],
        coverUrl: coverId != null
            ? 'https://covers.openlibrary.org/b/id/$coverId-L.jpg'
            : null,
        source: 'openlibrary',
        webUrl: (iaId != null && iaId.isNotEmpty)
            ? 'https://archive.org/details/$iaId'
            : 'https://openlibrary.org$key',
        publishYear: (w['first_publish_year'] as num?)?.toInt(),
      ));
    }
    return out;
  }

  Future<List<Book>> getFreeAudiobooks({int limit = 15}) async {
    final res = await _dio.get(
      'https://librivox.org/api/feed/audiobooks/',
      queryParameters: {'format': 'json', 'limit': limit},
    );
    final rawBooks = res.data is Map ? res.data['books'] : null;
    if (rawBooks is! List) return [];
    final out = <Book>[];
    for (final b in rawBooks) {
      if (b is! Map) continue;
      final id = 'librivox_${b['id']}';
      final authors = (b['authors'] as List?)
              ?.map((a) => a is Map
                  ? '${a['first_name'] ?? ''} ${a['last_name'] ?? ''}'.trim()
                  : a.toString())
              .where((s) => s.isNotEmpty)
              .toList() ??
          const <String>[];
      final iaId = (b['url_iarchive'] ?? '').toString().split('/').last;
      out.add(Book(
        id: id,
        title: (b['title'] ?? 'Audiobook').toString(),
        authors: authors,
        description: (b['description'] ?? '')
            .toString()
            .replaceAll(RegExp(r'<[^>]*>'), '')
            .trim(),
        coverUrl: iaId.isNotEmpty
            ? 'https://archive.org/services/img/$iaId'
            : null,
        source: 'openlibrary',
        webUrl: b['url_librivox']?.toString(),
        audioListenUrl: b['url_librivox']?.toString(),
      ));
    }
    return out;
  }

  Future<List<Book>> getTrendingFreeArchive({int rows = 16}) async {
    final res = await _dio.get(
      'https://archive.org/advancedsearch.php',
      queryParameters: {
        'q':
            'mediatype:texts AND format:(EPUB OR "Text") AND -collection:(inlibrary OR printdisabled OR lendinglibrary)',
        'fl[]': const [
          'identifier',
          'title',
          'creator',
          'year',
          'downloads',
        ],
        'sort[]': 'downloads desc',
        'rows': rows,
        'page': 1,
        'output': 'json',
      },
    );
    final docs = (res.data is Map && res.data['response'] is Map)
        ? res.data['response']['docs']
        : null;
    if (docs is! List) return [];
    final out = <Book>[];
    for (final d in docs) {
      if (d is! Map) continue;
      final id = (d['identifier'] ?? '').toString();
      if (id.isEmpty) continue;
      final creator = d['creator'];
      final authors = creator is List
          ? creator.map((e) => e.toString()).toList()
          : creator != null
              ? [creator.toString()]
              : const <String>[];
      out.add(Book(
        id: 'ia_$id',
        title: (d['title'] ?? 'Untitled').toString(),
        authors: authors,
        coverUrl: 'https://archive.org/services/img/$id',
        source: 'archive',
        epubUrl: 'https://archive.org/download/$id/${Uri.encodeComponent(id)}.epub',
        webUrl: 'https://archive.org/details/$id',
        downloadCount: (d['downloads'] as num?)?.toInt() ?? 0,
        publishYear: int.tryParse('${d['year'] ?? ''}'),
      ));
    }
    return out;
  }

  /// Resolves the exact downloadable `.epub` or `.txt` URL for an Internet
  /// Archive item using `/metadata/{id}` (ported from BulBul).
  Future<Book> resolveArchiveFiles(Book book) async {
    if (!book.id.startsWith('ia_')) return book;
    final identifier = book.id.substring(3);
    try {
      final res = await _dio.get('https://archive.org/metadata/$identifier');
      final data = res.data;
      if (data is! Map) return book;
      final files = (data['files'] as List?) ?? const [];
      String? epubName;
      String? txtName;
      for (final f in files) {
        if (f is! Map) continue;
        final name = (f['name'] ?? '').toString();
        final lower = name.toLowerCase();
        if (epubName == null && lower.endsWith('.epub')) {
          epubName = name;
        } else if (txtName == null &&
            lower.endsWith('.txt') &&
            !lower.endsWith('_meta.txt') &&
            !lower.endsWith('_files.txt')) {
          txtName = name;
        }
      }
      return Book(
        id: book.id,
        title: book.title,
        authors: book.authors,
        coverUrl: book.coverUrl,
        description: book.description,
        subjects: book.subjects,
        source: book.source,
        epubUrl: epubName != null
            ? 'https://archive.org/download/$identifier/${Uri.encodeComponent(epubName)}'
            : book.epubUrl,
        textUrl: txtName != null
            ? 'https://archive.org/download/$identifier/${Uri.encodeComponent(txtName)}'
            : book.textUrl,
        htmlUrl: book.htmlUrl,
        webUrl: book.webUrl,
        downloadCount: book.downloadCount,
        publishYear: book.publishYear,
        localPath: book.localPath,
        lastChapterIndex: book.lastChapterIndex,
        lastScrollOffset: book.lastScrollOffset,
        readingStatus: book.readingStatus,
        rating: book.rating,
        notes: book.notes,
        quotes: book.quotes,
        audioListenUrl: book.audioListenUrl,
      );
    } catch (_) {
      return book;
    }
  }

  Future<List<Book>> searchArchiveBooks(String query, {int rows = 15}) async {
    final clean = query.replaceAll(RegExp(r'[^\w\s]'), ' ').trim();
    if (clean.isEmpty) return [];
    final res = await _dio.get(
      'https://archive.org/advancedsearch.php',
      queryParameters: {
        'q': 'title:($clean) AND mediatype:texts',
        'fl[]': const [
          'identifier',
          'title',
          'creator',
          'year',
          'downloads',
          'access-restricted-item',
        ],
        'sort[]': 'downloads desc',
        'rows': rows,
        'page': 1,
        'output': 'json',
      },
    );
    final docs = (res.data is Map && res.data['response'] is Map)
        ? res.data['response']['docs']
        : null;
    if (docs is! List) return [];
    final out = <Book>[];
    for (final d in docs) {
      if (d is! Map) continue;
      final id = (d['identifier'] ?? '').toString();
      if (id.isEmpty) continue;
      final restricted = d['access-restricted-item'] == true ||
          d['access-restricted-item']?.toString().toLowerCase() == 'true';
      final creator = d['creator'];
      final authors = creator is List
          ? creator.map((e) => e.toString()).toList()
          : creator != null
              ? [creator.toString()]
              : const <String>[];
      out.add(Book(
        id: 'ia_$id',
        title: (d['title'] ?? 'Untitled').toString(),
        authors: authors,
        coverUrl: 'https://archive.org/services/img/$id',
        source: 'openlibrary',
        epubUrl: restricted
            ? null
            : 'https://archive.org/download/$id/${Uri.encodeComponent(id)}.epub',
        webUrl: 'https://archive.org/details/$id',
        downloadCount: (d['downloads'] as num?)?.toInt() ?? 0,
        publishYear: int.tryParse('${d['year'] ?? ''}'),
      ));
    }
    return out;
  }

  // ── Offline Download & Pure-Dart EPUB / Text Reader Loader ──────────────

  Future<Book> downloadBook(
    Book book, {
    bool preferText = false,
    void Function(double progress)? onProgress,
  }) async {
    var resolved = book;
    if (resolved.id.startsWith('ia_')) {
      resolved = await resolveArchiveFiles(resolved);
    }
    if (!resolved.isFreeReadable) {
      final matches = await searchFreeBooks(resolved.title);
      final readable = matches.firstWhereOrNull((b) => b.isFreeReadable);
      if (readable != null) {
        resolved = resolved.copyWith(
          epubUrl: readable.epubUrl,
          textUrl: readable.textUrl,
        );
      }
    }
    final hasEpub = resolved.epubUrl != null && resolved.epubUrl!.isNotEmpty;
    final hasText = resolved.textUrl != null && resolved.textUrl!.isNotEmpty;
    final url = preferText
        ? (hasText ? resolved.textUrl : resolved.epubUrl)
        : (hasEpub ? resolved.epubUrl : resolved.textUrl);
    if (url == null || url.isEmpty) {
      throw StateError('No free downloadable file available for this title.');
    }
    final isEpub = url == resolved.epubUrl;
    final dir = await getApplicationSupportDirectory();
    final booksDir = Directory(p.join(dir.path, 'books'));
    if (!await booksDir.exists()) await booksDir.create(recursive: true);

    final safeId = resolved.id.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    final filePath = p.join(booksDir.path, '$safeId.${isEpub ? 'epub' : 'txt'}');
    final tmpPath = '$filePath.part';

    await _dio.download(
      url,
      tmpPath,
      options: Options(followRedirects: true, maxRedirects: 5),
      onReceiveProgress: (received, total) {
        if (total > 0 && onProgress != null) {
          onProgress((received / total).clamp(0.0, 1.0));
        }
      },
    );
    await File(tmpPath).rename(filePath);

    final updated = resolved.copyWith(localPath: filePath);
    await saveToLibrary(updated);
    return updated;
  }

  /// Load and parse chapters from local file (if downloaded) or fetch the
  /// lightweight text/EPUB edition first and parse in a background isolate.
  Future<EpubBookData> loadBookContent(
    Book book, {
    void Function(double progress)? onProgress,
  }) async {
    var target = getSaved(book.id) ?? book;
    if (target.localPath == null || !File(target.localPath!).existsSync()) {
      // Prefer plain text when opening for fast streaming (<1s vs multi-MB
      // illustrated EPUB), while explicit Download saves the full EPUB.
      target = await downloadBook(
        target,
        preferText: true,
        onProgress: onProgress,
      );
    }
    final path = target.localPath!;
    final title = target.title;
    final bytes = await File(path).readAsBytes();
    if (path.endsWith('.txt')) {
      return Isolate.run(() {
        final text = utf8.decode(bytes, allowMalformed: true);
        return EpubBookData(
          title: title,
          chapters: _splitPlainTextIntoChapters(text),
        );
      });
    }
    return Isolate.run(() => parseEpubBytes(bytes, fallbackTitle: title));
  }

  static EpubBookData parseEpubBytes(
    List<int> bytes, {
    String fallbackTitle = 'Book',
  }) {
    final archive = ZipDecoder().decodeBytes(bytes);
    final byPath = <String, ArchiveFile>{};
    for (final f in archive.files) {
      if (f.isFile) {
        byPath[f.name.replaceAll('\\', '/')] = f;
      }
    }

    String? opfPath;
    final container = byPath['META-INF/container.xml'];
    if (container != null) {
      final xml = utf8.decode(container.content as List<int>, allowMalformed: true);
      final m = RegExp(r'full-path="([^"]+)"').firstMatch(xml);
      opfPath = m?.group(1);
    }

    final spinePaths = <String>[];
    if (opfPath != null && byPath.containsKey(opfPath)) {
      final opfDir = p.posix.dirname(opfPath);
      final opfXml = utf8.decode(
          byPath[opfPath]!.content as List<int>, allowMalformed: true);
      final doc = html_parser.parse(opfXml);
      final manifest = <String, String>{};
      for (final item in doc.querySelectorAll('item')) {
        final id = item.attributes['id'];
        final href = item.attributes['href'];
        final media = item.attributes['media-type'] ?? '';
        if (id != null &&
            href != null &&
            (media.contains('html') ||
                href.endsWith('.xhtml') ||
                href.endsWith('.html') ||
                href.endsWith('.htm'))) {
          final resolved =
              opfDir == '.' ? href : p.posix.normalize(p.posix.join(opfDir, href));
          manifest[id] = resolved;
        }
      }
      for (final itemref in doc.querySelectorAll('itemref')) {
        final idref = itemref.attributes['idref'];
        final resolved = idref != null ? manifest[idref] : null;
        if (resolved != null && byPath.containsKey(resolved)) {
          spinePaths.add(resolved);
        }
      }
    }

    if (spinePaths.isEmpty) {
      spinePaths.addAll(
        byPath.keys.where((k) =>
            k.endsWith('.xhtml') || k.endsWith('.html') || k.endsWith('.htm')),
      );
      spinePaths.sort();
    }

    final chapters = <EpubChapter>[];
    for (var i = 0; i < spinePaths.length; i++) {
      final f = byPath[spinePaths[i]];
      if (f == null) continue;
      final rawHtml = utf8.decode(f.content as List<int>, allowMalformed: true);
      final doc = html_parser.parse(rawHtml);
      doc.querySelectorAll('script, style, svg').forEach((e) => e.remove());

      final heading = doc
          .querySelector('h1, h2, h3, title')
          ?.text
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();

      final paragraphs = <String>[];
      final blocks = doc.querySelectorAll('p, h1, h2, h3, h4, li, blockquote');
      if (blocks.isNotEmpty) {
        for (final el in blocks) {
          final text = el.text.replaceAll(RegExp(r'\s+'), ' ').trim();
          if (text.isNotEmpty) paragraphs.add(text);
        }
      } else {
        final bodyText = doc.body?.text ?? '';
        for (final line in bodyText.split('\n')) {
          final t = line.trim();
          if (t.isNotEmpty) paragraphs.add(t);
        }
      }

      if (paragraphs.isEmpty) continue;
      final title = (heading != null && heading.isNotEmpty)
          ? heading
          : 'Chapter ${chapters.length + 1}';
      chapters.add(EpubChapter(title: title, paragraphs: paragraphs));
    }

    if (chapters.isEmpty) {
      chapters.add(const EpubChapter(
        title: 'Book',
        paragraphs: ['No readable text found in this EPUB file.'],
      ));
    }
    return EpubBookData(title: fallbackTitle, chapters: chapters);
  }

  static List<EpubChapter> _splitPlainTextIntoChapters(String text) {
    final normalized = text.replaceAll('\r\n', '\n');
    final paras = normalized
        .split(RegExp(r'\n\s*\n'))
        .map((s) => s.replaceAll(RegExp(r'\s+'), ' ').trim())
        .where((s) => s.isNotEmpty)
        .toList();
    const perChapter = 60;
    final chapters = <EpubChapter>[];
    for (var i = 0; i < paras.length; i += perChapter) {
      final end = (i + perChapter < paras.length) ? i + perChapter : paras.length;
      chapters.add(EpubChapter(
        title: 'Part ${chapters.length + 1}',
        paragraphs: paras.sublist(i, end),
      ));
    }
    return chapters.isEmpty
        ? const [EpubChapter(title: 'Book', paragraphs: ['Empty text file.'])]
        : chapters;
  }
}
