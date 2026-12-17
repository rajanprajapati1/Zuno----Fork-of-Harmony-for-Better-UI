import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:zuno/models/book.dart';
import 'package:zuno/services/books_service.dart';

class _StubAdapter implements HttpClientAdapter {
  final Future<ResponseBody> Function(RequestOptions options) handler;
  final List<RequestOptions> requests = [];

  _StubAdapter(this.handler);

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return handler(options);
  }
}

ResponseBody _jsonResponse(Object data, {int status = 200}) {
  return ResponseBody.fromString(
    jsonEncode(data),
    status,
    headers: {
      Headers.contentTypeHeader: ['application/json; charset=utf-8'],
    },
  );
}

ResponseBody _xmlResponse(String xml, {int status = 200}) {
  return ResponseBody.fromString(
    xml,
    status,
    headers: {
      Headers.contentTypeHeader: ['application/atom+xml; charset=utf-8'],
    },
  );
}

void main() {
  test('BooksService.parseEpubBytes extracts spine chapters cleanly', () {
    final archive = Archive();

    void addText(String path, String text) {
      final bytes = utf8.encode(text);
      archive.addFile(ArchiveFile(path, bytes.length, bytes));
    }

    addText(
      'META-INF/container.xml',
      '<?xml version="1.0"?><container><rootfiles><rootfile full-path="OEBPS/content.opf"/></rootfiles></container>',
    );
    addText(
      'OEBPS/content.opf',
      '''
      <package>
        <manifest>
          <item id="ch1" href="chapter1.xhtml" media-type="application/xhtml+xml"/>
        </manifest>
        <spine>
          <itemref idref="ch1"/>
        </spine>
      </package>
      ''',
    );
    addText(
      'OEBPS/chapter1.xhtml',
      '<html><body><h1>Chapter One</h1><p>First paragraph.</p><p>Second paragraph.</p></body></html>',
    );

    final bytes = ZipEncoder().encode(archive)!;
    final parsed = BooksService.parseEpubBytes(bytes, fallbackTitle: 'Sample');
    expect(parsed.title, 'Sample');
    expect(parsed.chapters.length, 1);
    expect(parsed.chapters.first.title, 'Chapter One');
    expect(
      parsed.chapters.first.paragraphs,
      ['Chapter One', 'First paragraph.', 'Second paragraph.'],
    );
  });

  test('Book.fromJson round-trips offline fields and defaults source to openlibrary', () {
    const book = Book(
      id: 'ol_works_OL1W',
      title: 'Test Book',
      authors: ['Author A'],
      source: 'openlibrary',
      epubUrl: 'https://archive.org/download/test/test.epub',
      localPath: '/tmp/1.epub',
      lastChapterIndex: 3,
      lastScrollOffset: 120.5,
      pageCount: 256,
    );
    final decoded = Book.fromJson(book.toJson());
    expect(decoded.id, 'ol_works_OL1W');
    expect(decoded.source, 'openlibrary');
    expect(decoded.isFreeReadable, isTrue);
    expect(decoded.isDownloaded, isTrue);
    expect(decoded.lastChapterIndex, 3);
    expect(decoded.lastScrollOffset, 120.5);
    expect(decoded.pageCount, 256);

    final minimal = Book.fromJson({'id': 'x', 'title': 'Minimal'});
    expect(minimal.source, 'openlibrary');
  });

  test('Open Library maps ia + public_scan_b to direct IA epubUrl and sends User-Agent + fields', () async {
    final adapter = _StubAdapter((options) async {
      return _jsonResponse({
        'docs': [
          {
            'key': '/works/OL123W',
            'title': 'Alice in Wonderland',
            'author_name': ['Lewis Carroll'],
            'cover_i': 999,
            'first_publish_year': 1865,
            'ia': ['aliceinwonderlan00carr'],
            'public_scan_b': true,
            'ebook_access': 'public',
            'subject': ['Fantasy', 'Classics'],
            'number_of_pages_median': 144,
          },
          {
            'key': '/works/OL456W',
            'title': 'Modern Borrowable Book',
            'author_name': ['Modern Author'],
            'ia': ['modernborrow00auth'],
            'public_scan_b': false,
            'ebook_access': 'borrowable',
          },
        ],
      });
    });
    final dio = Dio(BaseOptions(headers: {
      'User-Agent': 'ZunoReader/2.0 (Flutter; zuno@app.local)',
    }))
      ..httpClientAdapter = adapter;
    final service = BooksService(dio: dio);

    final results = await service.searchOpenLibrary('alice', limit: 10, page: 2);
    expect(adapter.requests.length, 1);
    final req = adapter.requests.first;
    expect(req.headers['User-Agent'], 'ZunoReader/2.0 (Flutter; zuno@app.local)');
    expect(req.queryParameters['offset'], 10);
    expect(req.queryParameters['page'], 2);
    expect(
      req.queryParameters['fields'],
      contains('public_scan_b'),
    );

    expect(results.length, 2);
    final alice = results[0];
    expect(alice.id, 'ol__works_OL123W');
    expect(alice.source, 'openlibrary');
    expect(
      alice.epubUrl,
      'https://archive.org/download/aliceinwonderlan00carr/aliceinwonderlan00carr.epub',
    );
    expect(
      alice.textUrl,
      'https://archive.org/download/aliceinwonderlan00carr/aliceinwonderlan00carr_djvu.txt',
    );
    expect(alice.isFreeReadable, isTrue);
    expect(alice.pageCount, 144);

    final borrowable = results[1];
    expect(borrowable.epubUrl, isNull);
    expect(borrowable.isFreeReadable, isFalse);
  });

  test('Internet Archive methods filter out restricted lending collections', () async {
    final adapter = _StubAdapter((options) async {
      return _jsonResponse({
        'response': {
          'docs': [
            {
              'identifier': 'prideprejudice00aust',
              'title': 'Pride and Prejudice',
              'creator': 'Jane Austen',
              'year': '1813',
              'downloads': 50000,
              'subject': ['Fiction', 'Romance'],
            },
          ],
        },
      });
    });
    final dio = Dio()..httpClientAdapter = adapter;
    final service = BooksService(dio: dio);

    final popular = await service.getPopularFreeBooks(page: 1);
    final topic = await service.getFreeBooksByTopic('science fiction', page: 2);
    final searched = await service.searchFreeBooks('pride');

    expect(popular.length, 1);
    expect(popular.first.id, 'ia_prideprejudice00aust');
    expect(popular.first.source, 'archive');
    expect(
      popular.first.epubUrl,
      'https://archive.org/download/prideprejudice00aust/prideprejudice00aust.epub',
    );
    expect(topic.length, 1);
    expect(searched.length, 1);

    for (final req in adapter.requests) {
      final q = req.queryParameters['q'] as String;
      expect(q, contains('format:(EPUB OR "Text")'));
      expect(q, contains('-collection:(inlibrary OR printdisabled OR lendinglibrary)'));
    }
  });

  test('Standard Ebooks parses Atom XML feed into Book list', () async {
    const atomXml = '''<?xml version="1.0" encoding="utf-8"?>
<feed xmlns="http://www.w3.org/2005/Atom">
  <title>Standard Ebooks - New Releases</title>
  <entry>
    <id>https://standardebooks.org/ebooks/h-g-wells/the-time-machine</id>
    <title>The Time Machine</title>
    <published>2024-05-01T00:00:00Z</published>
    <author><name>H. G. Wells</name></author>
    <summary>A Victorian scientist invents a machine to travel through time.</summary>
    <category term="Science fiction"/>
    <link rel="alternate" type="text/html" href="/ebooks/h-g-wells/the-time-machine"/>
    <link rel="http://opds-spec.org/acquisition/open-access" type="application/epub+zip" href="/ebooks/h-g-wells/the-time-machine/downloads/h-g-wells_the-time-machine.epub"/>
    <link rel="http://opds-spec.org/image" type="image/jpeg" href="/ebooks/h-g-wells/the-time-machine/downloads/cover.jpg"/>
  </entry>
</feed>''';

    final adapter = _StubAdapter((_) async => _xmlResponse(atomXml));
    final dio = Dio()..httpClientAdapter = adapter;
    final service = BooksService(dio: dio);

    final books = await service.getStandardEbooks(limit: 10);
    expect(books.length, 1);
    final b = books.first;
    expect(b.source, 'standardebooks');
    expect(b.title, 'The Time Machine');
    expect(b.authors, ['H. G. Wells']);
    expect(b.subjects, ['Science fiction']);
    expect(
      b.epubUrl,
      'https://standardebooks.org/ebooks/h-g-wells/the-time-machine/downloads/h-g-wells_the-time-machine.epub',
    );
    expect(
      b.coverUrl,
      'https://standardebooks.org/ebooks/h-g-wells/the-time-machine/downloads/cover.jpg',
    );
    expect(b.publishYear, 2024);
    expect(b.isFreeReadable, isTrue);
  });

  test('Google Books queries free-ebooks and maps downloadLink', () async {
    final adapter = _StubAdapter((options) async {
      return _jsonResponse({
        'items': [
          {
            'id': 'gb123',
            'volumeInfo': {
              'title': 'Moby Dick',
              'authors': ['Herman Melville'],
              'publishedDate': '1851-10-18',
              'pageCount': 635,
              'categories': ['Fiction'],
              'imageLinks': {
                'thumbnail': 'http://books.google.com/cover.jpg',
              },
              'infoLink': 'https://books.google.com/books?id=gb123',
            },
            'accessInfo': {
              'epub': {
                'isAvailable': true,
                'downloadLink': 'https://books.google.com/books/download/moby.epub',
              },
            },
          },
        ],
      });
    });
    final dio = Dio()..httpClientAdapter = adapter;
    final service = BooksService(dio: dio);

    final books = await service.getGoogleFreeBooks('moby dick', startIndex: 20);
    expect(adapter.requests.first.queryParameters['filter'], 'free-ebooks');
    expect(adapter.requests.first.queryParameters['startIndex'], 20);
    expect(books.length, 1);
    expect(books.first.id, 'gb_gb123');
    expect(books.first.source, 'google');
    expect(books.first.coverUrl, 'https://books.google.com/cover.jpg');
    expect(
      books.first.epubUrl,
      'https://books.google.com/books/download/moby.epub',
    );
    expect(books.first.pageCount, 635);
    expect(books.first.publishYear, 1851);
  });

  test('DOAB parses open access metadata and epub bitstreams', () async {
    final adapter = _StubAdapter((options) async {
      return _jsonResponse([
        {
          'uuid': 'doab-uuid-1',
          'handle': '20.500.12854/12345',
          'name': 'Open Science Handbook',
          'metadata': [
            {'key': 'dc.contributor.author', 'value': 'Jane Researcher'},
            {'key': 'dc.subject', 'value': 'Science'},
            {'key': 'dc.description.abstract', 'value': 'An open access book.'},
            {'key': 'dc.date.issued', 'value': '2023'},
          ],
          'bitstreams': [
            {
              'name': 'book.epub',
              'retrieveLink': '/bitstream/handle/20.500.12854/12345/book.epub',
            },
          ],
        },
      ]);
    });
    final dio = Dio()..httpClientAdapter = adapter;
    final service = BooksService(dio: dio);

    final books = await service.getDoabBooks('open science');
    expect(books.length, 1);
    final b = books.first;
    expect(b.id, 'doab_doab-uuid-1');
    expect(b.source, 'doab');
    expect(b.title, 'Open Science Handbook');
    expect(b.authors, ['Jane Researcher']);
    expect(
      b.epubUrl,
      'https://directory.doabooks.org/bitstream/handle/20.500.12854/12345/book.epub',
    );
    expect(b.publishYear, 2023);
  });

  test('Two-tier cache hits in-memory and Hive BooksCache box', () async {
    final tempDir = await Directory.systemTemp.createTemp('zuno_books_cache_');
    Hive.init(tempDir.path);
    await Hive.openBox('BooksCache');

    try {
      var networkCalls = 0;
      final adapter = _StubAdapter((_) async {
        networkCalls++;
        return _jsonResponse({
          'response': {
            'docs': [
              {
                'identifier': 'cachedbook1',
                'title': 'Cached Book',
                'creator': 'Cache Author',
              },
            ],
          },
        });
      });
      final dio = Dio()..httpClientAdapter = adapter;
      final service = BooksService(dio: dio);

      final first = await service.getTrendingFreeArchive(rows: 5);
      expect(first.length, 1);
      expect(networkCalls, 1);

      // In-memory cache hit
      final second = await service.getTrendingFreeArchive(rows: 5);
      expect(second.length, 1);
      expect(networkCalls, 1);

      // Clear in-memory cache -> should hit Hive BooksCache box
      service.clearCache();
      final third = await service.getTrendingFreeArchive(rows: 5);
      expect(third.length, 1);
      expect(third.first.title, 'Cached Book');
      expect(networkCalls, 1);
    } finally {
      await Hive.close();
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    }
  });
}
