import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zuno/models/book.dart';
import 'package:zuno/services/books_service.dart';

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

  test('Book.fromJson round-trips offline fields', () {
    const book = Book(
      id: 'gutenberg_1',
      title: 'Test Book',
      authors: ['Author A'],
      source: 'gutendex',
      epubUrl: 'https://example.com/1.epub',
      localPath: '/tmp/1.epub',
      lastChapterIndex: 3,
      lastScrollOffset: 120.5,
    );
    final decoded = Book.fromJson(book.toJson());
    expect(decoded.id, 'gutenberg_1');
    expect(decoded.isFreeReadable, isTrue);
    expect(decoded.isDownloaded, isTrue);
    expect(decoded.lastChapterIndex, 3);
    expect(decoded.lastScrollOffset, 120.5);
  });
}
