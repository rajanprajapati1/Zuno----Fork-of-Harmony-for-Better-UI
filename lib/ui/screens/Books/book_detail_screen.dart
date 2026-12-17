import 'dart:ui';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:zuno/models/book.dart';
import 'package:zuno/services/books_service.dart';
import 'package:zuno/ui/screens/Books/book_reader_screen.dart';
import 'package:zuno/ui/utils/brand.dart';
import 'package:zuno/ui/widgets/motion.dart';

class BookDetailScreen extends StatefulWidget {
  const BookDetailScreen({super.key, required this.book});
  final Book book;

  @override
  State<BookDetailScreen> createState() => _BookDetailScreenState();
}

class _BookDetailScreenState extends State<BookDetailScreen> {
  final _service = Get.find<BooksService>();
  late Book _book;
  String? _description;
  bool _downloading = false;
  double _progress = 0.0;

  @override
  void initState() {
    super.initState();
    _book = _service.getSaved(widget.book.id) ?? widget.book;
    _description = _book.description;
    _fetchDescription();
    _preResolveArchive();
  }

  Future<void> _preResolveArchive() async {
    if (!_book.id.startsWith('ia_')) return;
    final resolved = await _service.resolveArchiveFiles(_book);
    if (!mounted) return;
    setState(() {
      _book = resolved;
    });
  }

  Future<void> _fetchDescription() async {
    if (_description != null && _description!.isNotEmpty) return;
    final desc = await _service.getOpenLibraryDescription(_book);
    if (!mounted || desc == null) return;
    setState(() => _description = desc);
  }

  Future<void> _download() async {
    if (_downloading) return;
    setState(() {
      _downloading = true;
      _progress = 0.0;
    });
    try {
      final updated = await _service.downloadBook(
        _book,
        onProgress: (p) {
          if (mounted) setState(() => _progress = p);
        },
      );
      if (!mounted) return;
      setState(() {
        _book = updated;
        _downloading = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Book downloaded for offline reading')),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _downloading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Download failed: $e')),
      );
    }
  }

  String _sourceLabel(Book book) {
    final src = book.source.toLowerCase();
    if (book.audioListenUrl != null && book.audioListenUrl!.isNotEmpty) {
      return 'Free Audiobook';
    }
    if (src.contains('standard')) return 'Standard Ebooks';
    if (src.contains('google')) return 'Google Free E-Book';
    if (src.contains('doab')) return 'DOAB Open Access';
    if (src.contains('archive') || book.id.startsWith('ia_')) {
      return 'Internet Archive';
    }
    if (book.isFreeReadable) return 'Free E-Book';
    return 'Open Library';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: CustomScrollView(
        physics: const BouncingScrollPhysics(),
        slivers: [
          SliverAppBar(
            expandedHeight: 330,
            pinned: true,
            backgroundColor: Colors.white.withValues(alpha: 0.72),
            surfaceTintColor: Colors.transparent,
            leading: Padding(
              padding: const EdgeInsets.all(8),
              child: ClipOval(
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.68),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: kInk.withValues(alpha: 0.08),
                      ),
                    ),
                    child: IconButton(
                      icon: const Icon(Icons.arrow_back_rounded, color: kInk),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ),
                ),
              ),
            ),
            flexibleSpace: FlexibleSpaceBar(
              background: Stack(
                fit: StackFit.expand,
                children: [
                  if (_book.coverUrl != null)
                    CachedNetworkImage(
                      imageUrl: _book.coverUrl!,
                      fit: BoxFit.cover,
                    ),
                  BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 28, sigmaY: 28),
                    child: Container(
                      color: Colors.white.withValues(alpha: 0.72),
                    ),
                  ),
                  Center(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 52, bottom: 16),
                      child: Hero(
                        tag: 'book_${_book.id}',
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(14),
                          child: _book.coverUrl != null
                              ? CachedNetworkImage(
                                  imageUrl: _book.coverUrl!,
                                  height: 215,
                                  width: 146,
                                  fit: BoxFit.cover,
                                )
                              : Container(
                                  height: 215,
                                  width: 146,
                                  color: Colors.black12,
                                  child: const Icon(
                                    Icons.menu_book_rounded,
                                    size: 52,
                                    color: kAccent,
                                  ),
                                ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 60),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _book.title,
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w600,
                      color: kInk,
                    ),
                  ).appear(),
                  const SizedBox(height: 6),
                  Text(
                    _book.authorText,
                    style: TextStyle(
                      fontSize: 15,
                      color: kInk.withValues(alpha: 0.72),
                    ),
                  ).appear(index: 1),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _MetaChip(
                        label: _sourceLabel(_book),
                        accent: _book.isFreeReadable,
                      ),
                      if (_book.publishYear != null)
                        _MetaChip(label: '${_book.publishYear}'),
                      if (_book.downloadCount > 0)
                        _MetaChip(label: '${_book.downloadCount} downloads'),
                    ],
                  ).appear(index: 2),
                  const SizedBox(height: 20),

                  // Primary action buttons (always in-app — zero external browser)
                  Row(
                    children: [
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: () {
                            Get.to(() => BookReaderScreen(book: _book));
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: kAccent,
                            foregroundColor: kInk,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          icon: const Icon(Icons.menu_book_rounded),
                          label: Text(
                            _book.lastChapterIndex > 0
                                ? 'Continue Reading'
                                : 'Read Now',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      IconButton.filledTonal(
                        onPressed: _book.isDownloaded ? null : _download,
                        style: IconButton.styleFrom(
                          backgroundColor: kInk.withValues(alpha: 0.1),
                          padding: const EdgeInsets.all(14),
                        ),
                        icon: _downloading
                            ? SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  value: _progress > 0 ? _progress : null,
                                  strokeWidth: 2,
                                  color: kAccent,
                                ),
                              )
                            : Icon(
                                _book.isDownloaded
                                    ? Icons.download_done_rounded
                                    : Icons.download_rounded,
                                color: _book.isDownloaded
                                    ? Colors.greenAccent
                                    : kInk,
                              ),
                      ),
                      const SizedBox(width: 8),
                      Obx(() {
                        final saved = _service.isSaved(_book.id);
                        return IconButton.filledTonal(
                          onPressed: () {
                            if (saved) {
                              _service.removeFromLibrary(_book.id);
                            } else {
                              _service.saveToLibrary(_book);
                            }
                          },
                          style: IconButton.styleFrom(
                            backgroundColor: kInk.withValues(alpha: 0.1),
                            padding: const EdgeInsets.all(14),
                          ),
                          icon: Icon(
                            saved
                                ? Icons.bookmark_rounded
                                : Icons.bookmark_border_rounded,
                            color: saved ? kAccent : kInk,
                          ),
                        );
                      }),
                    ],
                  ).appear(index: 3),

                  if (_description != null && _description!.isNotEmpty) ...[
                    const SizedBox(height: 24),
                    const Text(
                      'About this book',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: kInk,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _description!,
                      style: TextStyle(
                        fontSize: 14.5,
                        height: 1.55,
                        color: kInk.withValues(alpha: 0.78),
                      ),
                    ),
                  ],

                  // Openreads-inspired Reading Status, Rating, Notes & Quotes
                  const SizedBox(height: 24),
                  Obx(() {
                    final current = _service.getSaved(_book.id) ?? _book;
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Reading Status & Rating',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: kInk,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          children: [
                            for (final entry in const {
                              'to_read': 'Want to Read',
                              'reading': 'Reading',
                              'finished': 'Finished',
                            }.entries)
                              ChoiceChip(
                                label: Text(entry.value),
                                selected: current.readingStatus == entry.key,
                                selectedColor: kAccent,
                                onSelected: (_) => _service.updateBookMeta(
                                  current,
                                  readingStatus: entry.key,
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 2,
                          runSpacing: 4,
                          children: [
                            for (var star = 1; star <= 5; star++)
                              IconButton(
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints(
                                  minWidth: 32,
                                  minHeight: 34,
                                ),
                                icon: Icon(
                                  current.rating >= star
                                      ? Icons.star_rounded
                                      : Icons.star_outline_rounded,
                                  color: current.rating >= star
                                      ? const Color(0xFFF3C307)
                                      : Colors.black38,
                                  size: 24,
                                ),
                                onPressed: () => _service.updateBookMeta(
                                  current,
                                  rating: star.toDouble(),
                                ),
                              ),
                            const SizedBox(width: 6),
                            TextButton.icon(
                              onPressed: () => _addNoteOrQuote(context, current,
                                  isQuote: false),
                              icon: const Icon(Icons.note_add_outlined, size: 17),
                              label: const Text('Note'),
                            ),
                            TextButton.icon(
                              onPressed: () => _addNoteOrQuote(context, current,
                                  isQuote: true),
                              icon: const Icon(Icons.format_quote_rounded,
                                  size: 18),
                              label: const Text('Quote'),
                            ),
                          ],
                        ),
                        if (current.quotes.isNotEmpty) ...[
                          const SizedBox(height: 14),
                          const Text(
                            'Saved Quotes',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: kInk,
                            ),
                          ),
                          const SizedBox(height: 8),
                          for (final q in current.quotes)
                            Container(
                              width: double.infinity,
                              margin: const EdgeInsets.only(bottom: 8),
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: kInk.withValues(alpha: 0.06),
                                borderRadius: BorderRadius.circular(12),
                                border: const Border(
                                  left: BorderSide(color: kAccent, width: 3),
                                ),
                              ),
                              child: Text(
                                '“$q”',
                                style: const TextStyle(
                                  fontStyle: FontStyle.italic,
                                  color: Colors.black87,
                                ),
                              ),
                            ),
                        ],
                        if (current.notes.isNotEmpty) ...[
                          const SizedBox(height: 14),
                          const Text(
                            'Notes',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: kInk,
                            ),
                          ),
                          const SizedBox(height: 8),
                          for (final n in current.notes)
                            Container(
                              width: double.infinity,
                              margin: const EdgeInsets.only(bottom: 8),
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: kInk.withValues(alpha: 0.06),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(
                                n,
                                style: const TextStyle(color: Colors.black87),
                              ),
                            ),
                        ],
                      ],
                    );
                  }),

                  if (_book.subjects.isNotEmpty) ...[
                    const SizedBox(height: 22),
                    const Text(
                      'Subjects',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: kInk,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: _book.subjects
                          .map((s) => _MetaChip(label: s))
                          .toList(),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _addNoteOrQuote(BuildContext context, Book book, {required bool isQuote}) {
    final ctrl = TextEditingController();
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: kGrouped,
        title: Text(isQuote ? 'Save Quote' : 'Add Note'),
        content: TextField(
          controller: ctrl,
          maxLines: 4,
          decoration: InputDecoration(
            hintText: isQuote ? 'Paste or type a quote…' : 'Write your note…',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              final text = ctrl.text.trim();
              if (text.isNotEmpty) {
                _service.updateBookMeta(
                  book,
                  addNote: isQuote ? null : text,
                  addQuote: isQuote ? text : null,
                );
              }
              Navigator.pop(context);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }
}

class _MetaChip extends StatelessWidget {
  const _MetaChip({required this.label, this.accent = false});
  final String label;
  final bool accent;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: accent
            ? kAccent.withValues(alpha: 0.18)
            : kInk.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(100),
        border: Border.all(
          color: accent
              ? kAccent.withValues(alpha: 0.6)
              : kInk.withValues(alpha: 0.12),
        ),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: accent ? kAccentDeep : Colors.black87,
        ),
      ),
    );
  }
}
