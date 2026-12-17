import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:archive/archive.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:get/get.dart';
import 'package:hive/hive.dart';
import 'package:html/parser.dart' as html_parser;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:xml/xml.dart';
import 'package:zuno/models/book.dart';

class _CacheEntry {
  final DateTime timestamp;
  final List<Book> books;

  const _CacheEntry(this.timestamp, this.books);
}

class BooksService extends GetxService {
  static const _boxName = 'BookLibrary';
  static const _cacheBoxName = 'BooksCache';
  static const _cacheTtl = Duration(minutes: 15);
  static const _userAgent = 'ZunoReader/2.0 (Flutter; zuno@app.local)';
  static const _olFields =
      'key,title,author_name,cover_i,first_publish_year,ia,public_scan_b,ebook_access,subject,number_of_pages_median';
  static const _iaFreeFilter =
      'mediatype:texts AND format:(EPUB OR "Text") AND -collection:(inlibrary OR printdisabled OR lendinglibrary)';

  final Dio _dio;
  final Map<String, _CacheEntry> _memoryCache = {};
  final Map<String, Book> _resolvedArchiveCache = {};

  BooksService({Dio? dio})
      : _dio = dio ??
            Dio(BaseOptions(
              connectTimeout: const Duration(seconds: 15),
              receiveTimeout: const Duration(seconds: 30),
              headers: const {
                'User-Agent': _userAgent,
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

  @visibleForTesting
  void clearCache() {
    _memoryCache.clear();
  }

  Future<List<Book>> _cachedFetch(
    String key,
    Future<List<Book>> Function() fetcher,
  ) async {
    final now = DateTime.now();
    final mem = _memoryCache[key];
    if (mem != null && now.difference(mem.timestamp) < _cacheTtl) {
      return mem.books;
    }

    if (Hive.isBoxOpen(_cacheBoxName)) {
      final cacheBox = Hive.box(_cacheBoxName);
      final raw = cacheBox.get(key);
      if (raw is Map) {
        final ts = (raw['ts'] as num?)?.toInt();
        final items = raw['items'];
        if (ts != null &&
            items is List &&
            now.millisecondsSinceEpoch - ts < _cacheTtl.inMilliseconds) {
          final books = items
              .whereType<Map>()
              .map((m) => Book.fromJson(m))
              .toList();
          _memoryCache[key] = _CacheEntry(now, books);
          return books;
        }
      }
    }

    final books = await fetcher();
    _memoryCache[key] = _CacheEntry(now, books);
    if (Hive.isBoxOpen(_cacheBoxName)) {
      await Hive.box(_cacheBoxName).put(key, {
        'ts': now.millisecondsSinceEpoch,
        'items': books.map((b) => b.toJson()).toList(),
      });
    }
    return books;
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
        if (b.localPath != null && !await File(b.localPath!).exists()) {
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

  // ── Internet Archive (Fast, Free Public-Domain EPUBs & Text) ─────────────

  Future<List<Book>> getPopularFreeBooks({int page = 1, int rows = 20}) {
    return _cachedFetch('ia_popular_${page}_$rows', () async {
      final res = await _dio.get(
        'https://archive.org/advancedsearch.php',
        queryParameters: {
          'q': _iaFreeFilter,
          'fl[]': const [
            'identifier',
            'title',
            'creator',
            'year',
            'downloads',
            'subject',
          ],
          'sort[]': 'downloads desc',
          'rows': rows,
          'page': page,
          'output': 'json',
        },
      );
      return _parseArchiveDocs(res.data);
    });
  }

  Future<List<Book>> getFreeBooksByTopic(
    String topic, {
    int page = 1,
    int rows = 20,
  }) {
    final clean = topic.replaceAll(RegExp(r'[^\w\s-]'), ' ').trim();
    if (clean.isEmpty) return Future.value(const []);
    return _cachedFetch('ia_topic_${clean}_${page}_$rows', () async {
      final res = await _dio.get(
        'https://archive.org/advancedsearch.php',
        queryParameters: {
          'q': 'subject:("$clean") AND $_iaFreeFilter',
          'fl[]': const [
            'identifier',
            'title',
            'creator',
            'year',
            'downloads',
            'subject',
          ],
          'sort[]': 'downloads desc',
          'rows': rows,
          'page': page,
          'output': 'json',
        },
      );
      return _parseArchiveDocs(res.data);
    });
  }

  Future<List<Book>> searchFreeBooks(
    String query, {
    int page = 1,
    int rows = 20,
  }) {
    final clean = query.replaceAll(RegExp(r'[^\w\s]'), ' ').trim();
    if (clean.isEmpty) return Future.value(const []);
    return _cachedFetch('ia_free_search_${clean}_${page}_$rows', () async {
      final res = await _dio.get(
        'https://archive.org/advancedsearch.php',
        queryParameters: {
          'q': '($clean) AND $_iaFreeFilter',
          'fl[]': const [
            'identifier',
            'title',
            'creator',
            'year',
            'downloads',
            'subject',
          ],
          'sort[]': 'downloads desc',
          'rows': rows,
          'page': page,
          'output': 'json',
        },
      );
      return _parseArchiveDocs(res.data);
    });
  }

  Future<List<Book>> getTrendingFreeArchive({int rows = 16, int page = 1}) {
    return _cachedFetch('ia_trending_${page}_$rows', () async {
      final res = await _dio.get(
        'https://archive.org/advancedsearch.php',
        queryParameters: {
          'q': _iaFreeFilter,
          'fl[]': const [
            'identifier',
            'title',
            'creator',
            'year',
            'downloads',
            'subject',
          ],
          'sort[]': 'downloads desc',
          'rows': rows,
          'page': page,
          'output': 'json',
        },
      );
      return _parseArchiveDocs(res.data);
    });
  }

  Future<List<Book>> searchArchiveBooks(
    String query, {
    int rows = 15,
    int page = 1,
  }) {
    final clean = query.replaceAll(RegExp(r'[^\w\s]'), ' ').trim();
    if (clean.isEmpty) return Future.value(const []);
    return _cachedFetch('ia_search_${clean}_${page}_$rows', () async {
      final res = await _dio.get(
        'https://archive.org/advancedsearch.php',
        queryParameters: {
          'q': 'title:($clean) AND $_iaFreeFilter',
          'fl[]': const [
            'identifier',
            'title',
            'creator',
            'year',
            'downloads',
            'subject',
          ],
          'sort[]': 'downloads desc',
          'rows': rows,
          'page': page,
          'output': 'json',
        },
      );
      return _parseArchiveDocs(res.data);
    });
  }

  List<Book> _parseArchiveDocs(dynamic data) {
    final docs = (data is Map && data['response'] is Map)
        ? data['response']['docs']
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
      final rawSubjects = d['subject'];
      final subjects = rawSubjects is List
          ? rawSubjects.map((e) => e.toString()).take(5).toList()
          : rawSubjects != null
              ? [rawSubjects.toString()]
              : const <String>[];
      final encodedId = Uri.encodeComponent(id);
      out.add(Book(
        id: 'ia_$id',
        title: (d['title'] ?? 'Untitled').toString(),
        authors: authors,
        coverUrl: 'https://archive.org/services/img/$id',
        subjects: subjects,
        source: 'archive',
        epubUrl: 'https://archive.org/download/$id/$encodedId.epub',
        textUrl: 'https://archive.org/download/$id/${encodedId}_djvu.txt',
        webUrl: 'https://archive.org/details/$id',
        downloadCount: (d['downloads'] as num?)?.toInt() ?? 0,
        publishYear: int.tryParse('${d['year'] ?? ''}'),
      ));
    }
    return out;
  }

  // ── Open Library (Metadata + Direct IA Free Scan Mapping) ────────────────

  Future<List<Book>> getOpenLibrarySubject(
    String subject, {
    int limit = 20,
    int page = 1,
    int? offset,
  }) {
    final slug = subject.toLowerCase().replaceAll(' ', '_');
    final resolvedOffset = offset ?? ((page - 1) * limit);
    return _cachedFetch('ol_subject_${slug}_${limit}_$resolvedOffset', () async {
      final res = await _dio.get(
        'https://openlibrary.org/subjects/$slug.json',
        queryParameters: {
          'limit': limit,
          'offset': resolvedOffset,
          'fields': _olFields,
        },
        options: Options(headers: const {'User-Agent': _userAgent}),
      );
      final works = res.data is Map ? res.data['works'] : null;
      if (works is! List) return [];
      return works
          .whereType<Map>()
          .map(_parseOpenLibraryItem)
          .where((b) => b.id != 'ol_')
          .toList();
    });
  }

  Future<List<Book>> searchOpenLibrary(
    String query, {
    int limit = 24,
    int page = 1,
    int? offset,
  }) {
    final clean = query.trim();
    if (clean.isEmpty) return Future.value(const []);
    final resolvedOffset = offset ?? ((page - 1) * limit);
    return _cachedFetch('ol_search_${clean}_${limit}_$resolvedOffset', () async {
      final res = await _dio.get(
        'https://openlibrary.org/search.json',
        queryParameters: {
          'q': clean,
          'limit': limit,
          'offset': resolvedOffset,
          'page': page,
          'fields': _olFields,
        },
        options: Options(headers: const {'User-Agent': _userAgent}),
      );
      final docs = res.data is Map ? res.data['docs'] : null;
      if (docs is! List) return [];
      return docs
          .whereType<Map>()
          .map(_parseOpenLibraryItem)
          .where((b) => b.id != 'ol_')
          .toList();
    });
  }

  Future<List<Book>> getTrendingBooks({int limit = 20, int page = 1}) {
    return _cachedFetch('ol_trending_${limit}_$page', () async {
      final res = await _dio.get(
        'https://openlibrary.org/trending/daily.json',
        queryParameters: {
          'limit': limit,
          'page': page,
          'fields': _olFields,
        },
        options: Options(headers: const {'User-Agent': _userAgent}),
      );
      final works = res.data is Map ? res.data['works'] : null;
      if (works is! List) return [];
      return works
          .whereType<Map>()
          .map(_parseOpenLibraryItem)
          .where((b) => b.id != 'ol_')
          .toList();
    });
  }

  Future<List<Book>> getTrendingOpenLibrary({int limit = 20, int page = 1}) =>
      getTrendingBooks(limit: limit, page: page);

  Book _parseOpenLibraryItem(Map<dynamic, dynamic> raw) {
    final key = (raw['key'] ?? '').toString();
    final coverId = raw['cover_i'] ?? raw['cover_id'];

    final authorNames = (raw['author_name'] as List?)
            ?.map((e) => e.toString())
            .where((s) => s.isNotEmpty)
            .toList() ??
        (raw['authors'] as List?)
            ?.map((a) => (a is Map ? a['name'] : a)?.toString() ?? '')
            .where((s) => s.isNotEmpty)
            .toList() ??
        const <String>[];

    final rawIa = raw['ia'];
    String? iaId;
    if (rawIa is List && rawIa.isNotEmpty) {
      final first = rawIa.first?.toString().trim();
      if (first != null && first.isNotEmpty) iaId = first;
    } else if (rawIa is String && rawIa.trim().isNotEmpty) {
      iaId = rawIa.trim();
    }

    final ebookAccess = raw['ebook_access']?.toString();
    final hasPublicScan = raw['public_scan_b'] == true ||
        raw['public_scan'] == true ||
        ebookAccess == 'public';
    final isRestricted = raw['public_scan_b'] == false ||
        ebookAccess == 'borrowable' ||
        ebookAccess == 'printdisabled';
    final canDirectDownload =
        iaId != null && iaId.isNotEmpty && (hasPublicScan || !isRestricted);

    String? epubUrl;
    String? textUrl;
    if (canDirectDownload) {
      final encodedIa = Uri.encodeComponent(iaId);
      epubUrl = 'https://archive.org/download/$iaId/$encodedIa.epub';
      textUrl = 'https://archive.org/download/$iaId/${encodedIa}_djvu.txt';
    }

    return Book(
      id: 'ol_${key.replaceAll('/', '_')}',
      title: (raw['title'] ?? 'Untitled').toString(),
      authors: authorNames,
      coverUrl: coverId != null
          ? 'https://covers.openlibrary.org/b/id/$coverId-L.jpg'
          : null,
      subjects: (raw['subject'] as List?)
              ?.map((e) => e.toString())
              .take(4)
              .toList() ??
          const [],
      source: 'openlibrary',
      epubUrl: epubUrl,
      textUrl: textUrl,
      webUrl: iaId != null
          ? 'https://archive.org/details/$iaId'
          : 'https://openlibrary.org$key',
      publishYear: (raw['first_publish_year'] as num?)?.toInt(),
      pageCount: (raw['number_of_pages_median'] as num?)?.toInt(),
    );
  }

  Future<List<Book>> getSimilarBooks(Book book) async {
    final query = book.subjects.isNotEmpty
        ? book.subjects.first
        : (book.authors.isNotEmpty ? book.authors.first : book.title);
    final results = (book.source == 'archive' || book.source == 'standardebooks')
        ? await searchFreeBooks(query).catchError((_) => <Book>[])
        : await searchOpenLibrary(query, limit: 12)
            .catchError((_) => <Book>[]);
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
      final res = await _dio.get(
        'https://openlibrary.org$workPath.json',
        options: Options(headers: const {'User-Agent': _userAgent}),
      );
      final desc = res.data is Map ? res.data['description'] : null;
      if (desc is String) return desc;
      if (desc is Map && desc['value'] is String) return desc['value'];
    } catch (_) {}
    return null;
  }

  // ── Standard Ebooks (Curated Public-Domain EPUBs via Atom XML) ──────────

  Future<List<Book>> getStandardEbooks({int limit = 20}) {
    return _cachedFetch('se_new_releases_$limit', () async {
      final res = await _dio.get<String>(
        'https://standardebooks.org/feeds/atom/new-releases',
        options: Options(
          responseType: ResponseType.plain,
          headers: const {
            'User-Agent': _userAgent,
            'Accept': 'application/atom+xml, application/xml, text/xml',
          },
        ),
      );
      final xmlText = res.data;
      if (xmlText == null || xmlText.trim().isEmpty) return [];
      return _parseStandardEbooksAtom(xmlText, limit: limit);
    });
  }

  List<Book> _parseStandardEbooksAtom(String xmlText, {int limit = 20}) {
    final doc = XmlDocument.parse(xmlText);
    final entries = doc.findAllElements('entry');
    final out = <Book>[];
    for (final entry in entries) {
      if (out.length >= limit) break;
      final rawId = entry.getElement('id')?.innerText.trim() ?? '';
      final title = entry.getElement('title')?.innerText.trim() ?? 'Untitled';
      final authors = entry
          .findElements('author')
          .map((a) => a.getElement('name')?.innerText.trim() ?? '')
          .where((s) => s.isNotEmpty)
          .toList();

      final summary = (entry.getElement('summary')?.innerText ??
              entry.getElement('content')?.innerText ??
              '')
          .replaceAll(RegExp(r'<[^>]*>'), '')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();

      final subjects = entry
          .findElements('category')
          .map((c) => c.getAttribute('term') ?? c.getAttribute('label') ?? '')
          .where((s) => s.isNotEmpty)
          .take(5)
          .toList();

      String? epubUrl;
      String? coverUrl;
      String? webUrl;
      for (final link in entry.findElements('link')) {
        final rel = link.getAttribute('rel') ?? '';
        final type = link.getAttribute('type') ?? '';
        final href = link.getAttribute('href') ?? '';
        if (href.isEmpty) continue;
        final fullHref = href.startsWith('http')
            ? href
            : 'https://standardebooks.org$href';
        if (type.contains('epub') || href.endsWith('.epub')) {
          epubUrl ??= fullHref;
        } else if (rel.contains('image') || type.startsWith('image/')) {
          coverUrl ??= fullHref;
        } else if (rel == 'alternate' || type.contains('html')) {
          webUrl ??= fullHref;
        }
      }

      if (coverUrl == null) {
        final mediaThumb = entry
            .findAllElements('thumbnail')
            .firstOrNull
            ?.getAttribute('url');
        if (mediaThumb != null && mediaThumb.isNotEmpty) {
          coverUrl = mediaThumb.startsWith('http')
              ? mediaThumb
              : 'https://standardebooks.org$mediaThumb';
        }
      }

      final published = entry.getElement('published')?.innerText ?? '';
      final yearMatch = RegExp(r'^(\d{4})').firstMatch(published);
      final slug = rawId.isNotEmpty
          ? rawId.replaceAll(RegExp(r'https?://[^/]+/'), '').replaceAll('/', '_')
          : title.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '_');

      out.add(Book(
        id: 'se_$slug',
        title: title,
        authors: authors,
        coverUrl: coverUrl,
        description: summary.isNotEmpty ? summary : null,
        subjects: subjects,
        source: 'standardebooks',
        epubUrl: epubUrl,
        webUrl: webUrl ?? (rawId.startsWith('http') ? rawId : null),
        publishYear:
            yearMatch != null ? int.tryParse(yearMatch.group(1)!) : null,
      ));
    }
    return out;
  }

  // ── Google Books Free Ebooks ─────────────────────────────────────────────

  Future<List<Book>> getGoogleFreeBooks(String query, {int startIndex = 0}) {
    final clean = query.trim();
    if (clean.isEmpty) return Future.value(const []);
    return _cachedFetch('gb_${clean}_$startIndex', () async {
      final res = await _dio.get(
        'https://www.googleapis.com/books/v1/volumes',
        queryParameters: {
          'q': clean,
          'filter': 'free-ebooks',
          'maxResults': 20,
          'startIndex': startIndex,
        },
      );
      final items = res.data is Map ? res.data['items'] : null;
      if (items is! List) return [];
      final out = <Book>[];
      for (final item in items) {
        if (item is! Map) continue;
        final id = (item['id'] ?? '').toString();
        if (id.isEmpty) continue;
        final info = item['volumeInfo'] is Map
            ? item['volumeInfo'] as Map
            : const <dynamic, dynamic>{};
        final access = item['accessInfo'] is Map
            ? item['accessInfo'] as Map
            : const <dynamic, dynamic>{};
        final imageLinks = info['imageLinks'] is Map
            ? info['imageLinks'] as Map
            : const <dynamic, dynamic>{};

        var coverUrl =
            (imageLinks['thumbnail'] ?? imageLinks['smallThumbnail'])?.toString();
        if (coverUrl != null && coverUrl.startsWith('http://')) {
          coverUrl = 'https://${coverUrl.substring(7)}';
        }

        final epubInfo = access['epub'] is Map ? access['epub'] as Map : null;
        final epubAvailable = epubInfo?['isAvailable'] == true;
        final epubDownload = epubInfo?['downloadLink']?.toString();
        final epubUrl =
            (epubAvailable && epubDownload != null && epubDownload.isNotEmpty)
                ? epubDownload
                : null;

        final publishedDate = (info['publishedDate'] ?? '').toString();
        final yearMatch = RegExp(r'^(\d{4})').firstMatch(publishedDate);

        out.add(Book(
          id: 'gb_$id',
          title: (info['title'] ?? 'Untitled').toString(),
          authors: (info['authors'] as List?)
                  ?.map((e) => e.toString())
                  .toList() ??
              const [],
          coverUrl: coverUrl,
          description: info['description']?.toString(),
          subjects: (info['categories'] as List?)
                  ?.map((e) => e.toString())
                  .take(5)
                  .toList() ??
              const [],
          source: 'google',
          epubUrl: epubUrl,
          webUrl: (info['infoLink'] ??
                  info['previewLink'] ??
                  access['webReaderLink'])
              ?.toString(),
          publishYear:
              yearMatch != null ? int.tryParse(yearMatch.group(1)!) : null,
          pageCount: (info['pageCount'] as num?)?.toInt(),
        ));
      }
      return out;
    });
  }

  // ── DOAB Open Access Books ───────────────────────────────────────────────

  Future<List<Book>> getDoabBooks(String query, {int limit = 20}) {
    final clean = query.trim();
    if (clean.isEmpty) return Future.value(const []);
    return _cachedFetch('doab_${clean}_$limit', () async {
      final res = await _dio.get(
        'https://directory.doabooks.org/rest/search',
        queryParameters: {
          'query': clean,
          'limit': limit,
          'expand': 'metadata,bitstreams',
        },
      );
      final rawItems = res.data is List
          ? res.data as List
          : (res.data is Map
              ? (res.data['items'] ?? res.data['results'])
              : null);
      if (rawItems is! List) return [];
      final out = <Book>[];
      for (final item in rawItems) {
        if (item is! Map) continue;
        final rawId =
            (item['uuid'] ?? item['id'] ?? item['handle'] ?? '').toString();
        if (rawId.isEmpty) continue;

        final metadata = item['metadata'] as List? ?? const [];
        String? title = item['name']?.toString();
        final authors = <String>[];
        final subjects = <String>[];
        String? description;
        int? publishYear;

        for (final m in metadata) {
          if (m is! Map) continue;
          final key = (m['key'] ?? '').toString();
          final val = (m['value'] ?? '').toString().trim();
          if (val.isEmpty) continue;
          if (key == 'dc.title' && (title == null || title.isEmpty)) {
            title = val;
          } else if (key == 'dc.contributor.author' || key == 'dc.creator') {
            authors.add(val);
          } else if (key == 'dc.subject') {
            if (subjects.length < 5) subjects.add(val);
          } else if (key == 'dc.description.abstract' ||
              key == 'dc.description') {
            description ??= val;
          } else if (key == 'dc.date.issued') {
            final ym = RegExp(r'(\d{4})').firstMatch(val);
            if (ym != null) publishYear ??= int.tryParse(ym.group(1)!);
          }
        }

        String? epubUrl;
        String? textUrl;
        final bitstreams = item['bitstreams'] as List? ?? const [];
        for (final b in bitstreams) {
          if (b is! Map) continue;
          final name = (b['name'] ?? '').toString().toLowerCase();
          final retrieveLink = (b['retrieveLink'] ?? '').toString();
          if (retrieveLink.isEmpty) continue;
          final fullUrl = retrieveLink.startsWith('http')
              ? retrieveLink
              : 'https://directory.doabooks.org$retrieveLink';
          if (epubUrl == null && name.endsWith('.epub')) {
            epubUrl = fullUrl;
          } else if (textUrl == null && name.endsWith('.txt')) {
            textUrl = fullUrl;
          }
        }

        final handle = item['handle']?.toString();
        out.add(Book(
          id: 'doab_$rawId',
          title: (title == null || title.isEmpty) ? 'Untitled' : title,
          authors: authors,
          description: description,
          subjects: subjects,
          source: 'doab',
          epubUrl: epubUrl,
          textUrl: textUrl,
          webUrl: handle != null && handle.isNotEmpty
              ? 'https://directory.doabooks.org/handle/$handle'
              : null,
          publishYear: publishYear,
        ));
      }
      return out;
    });
  }

  // ── Free Audiobooks (LibriVox) ───────────────────────────────────────────

  Future<List<Book>> getFreeAudiobooks({int limit = 15}) {
    return _cachedFetch('librivox_$limit', () async {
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
          source: 'librivox',
          webUrl: b['url_librivox']?.toString(),
          audioListenUrl: b['url_librivox']?.toString(),
        ));
      }
      return out;
    });
  }

  /// Resolves the exact downloadable `.epub` or `.txt` URL for an Internet
  /// Archive item using `/metadata/{id}`.
  Future<Book> resolveArchiveFiles(Book book) async {
    if (!book.id.startsWith('ia_')) return book;
    final cached = _resolvedArchiveCache[book.id];
    if (cached != null) {
      return book.copyWith(
        epubUrl: cached.epubUrl ?? book.epubUrl,
        textUrl: cached.textUrl ?? book.textUrl,
      );
    }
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
      final resolved = Book(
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
        pageCount: book.pageCount,
        localPath: book.localPath,
        lastChapterIndex: book.lastChapterIndex,
        lastScrollOffset: book.lastScrollOffset,
        readingStatus: book.readingStatus,
        rating: book.rating,
        notes: book.notes,
        quotes: book.quotes,
        audioListenUrl: book.audioListenUrl,
      );
      _resolvedArchiveCache[book.id] = resolved;
      return resolved;
    } catch (_) {
      return book;
    }
  }

  // ── Offline Download & Pure-Dart EPUB / Text Reader Loader ──────────────

  Future<Book> downloadBook(
    Book book, {
    bool preferText = false,
    void Function(double progress)? onProgress,
  }) async {
    var resolved = book;
    if (resolved.id.startsWith('ia_') &&
        (resolved.textUrl == null || resolved.textUrl!.isEmpty)) {
      resolved = await resolveArchiveFiles(resolved);
    }
    if (!resolved.isFreeReadable) {
      final matches = await searchFreeBooks(resolved.title)
          .catchError((_) => const <Book>[]);
      final readable = matches.firstWhereOrNull((b) => b.isFreeReadable);
      if (readable != null) {
        final enriched = readable.id.startsWith('ia_')
            ? await resolveArchiveFiles(readable)
            : readable;
        resolved = resolved.copyWith(
          epubUrl: enriched.epubUrl,
          textUrl: enriched.textUrl,
        );
      }
    }
    final hasEpub = resolved.epubUrl != null && resolved.epubUrl!.isNotEmpty;
    final hasText = resolved.textUrl != null && resolved.textUrl!.isNotEmpty;
    final candidates = <String>[
      if (preferText) ...[
        if (hasText) resolved.textUrl!,
        if (hasEpub) resolved.epubUrl!,
      ] else ...[
        if (hasEpub) resolved.epubUrl!,
        if (hasText) resolved.textUrl!,
      ],
    ];
    if (candidates.isEmpty) {
      throw StateError('No free downloadable file available for this title.');
    }

    final dir = await getApplicationSupportDirectory();
    final booksDir = Directory(p.join(dir.path, 'books'));
    if (!await booksDir.exists()) await booksDir.create(recursive: true);

    final safeId = resolved.id.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    Object? lastError;
    for (final url in candidates) {
      final isEpub = url == resolved.epubUrl;
      final filePath =
          p.join(booksDir.path, '$safeId.${isEpub ? 'epub' : 'txt'}');
      final tmpPath = '$filePath.part';
      try {
        await _dio.download(
          url,
          tmpPath,
          options: Options(
            receiveTimeout: const Duration(minutes: 3),
            sendTimeout: const Duration(seconds: 30),
            followRedirects: true,
            maxRedirects: 5,
            headers: const {'Accept': '*/*'},
          ),
          onReceiveProgress: (received, total) {
            if (total > 0 && onProgress != null) {
              onProgress((received / total).clamp(0.0, 1.0));
            }
          },
        );
        final tmpFile = File(tmpPath);
        if (isEpub) {
          final raf = await tmpFile.open();
          final header = await raf.read(2);
          await raf.close();
          if (header.length < 2 || header[0] != 0x50 || header[1] != 0x4B) {
            throw const FormatException('Downloaded file is not a valid EPUB.');
          }
        }
        await tmpFile.rename(filePath);
        final updated = resolved.copyWith(localPath: filePath);
        await saveToLibrary(updated);
        return updated;
      } catch (e) {
        lastError = e;
        final part = File(tmpPath);
        if (await part.exists()) {
          await part.delete().catchError((_) => part);
        }
      }
    }
    throw lastError ?? StateError('Failed to download book.');
  }

  /// Load and parse chapters from local file (if downloaded) or fetch the
  /// lightweight text/EPUB edition first and parse in a background isolate.
  Future<EpubBookData> loadBookContent(
    Book book, {
    void Function(double progress)? onProgress,
  }) async {
    var target = getSaved(book.id) ?? book;
    if (target.localPath == null || !await File(target.localPath!).exists()) {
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
