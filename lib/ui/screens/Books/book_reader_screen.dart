import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:get/get.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:zuno/models/book.dart';
import 'package:zuno/services/books_service.dart';
import 'package:zuno/ui/utils/brand.dart';

enum _ReaderTheme { dark, sepia, light }

class BookReaderScreen extends StatefulWidget {
  const BookReaderScreen({super.key, required this.book});
  final Book book;

  @override
  State<BookReaderScreen> createState() => _BookReaderScreenState();
}

class _BookReaderScreenState extends State<BookReaderScreen> {
  final _service = Get.find<BooksService>();
  final _scrollController = ScrollController();

  bool _loading = true;
  double _progress = 0.0;
  String? _error;
  EpubBookData? _data;
  int _chapterIndex = 0;
  double _fontSize = 17.5;
  _ReaderTheme _theme = _ReaderTheme.light;
  bool _showControls = true;

  @override
  void initState() {
    super.initState();
    _chapterIndex = widget.book.lastChapterIndex;
    _load();
  }

  @override
  void dispose() {
    _saveProgress();
    _scrollController.dispose();
    super.dispose();
  }

  void _saveProgress() {
    final offset =
        _scrollController.hasClients ? _scrollController.offset : 0.0;
    _service.updateReadingProgress(widget.book.id, _chapterIndex, offset);
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _progress = 0.0;
      _error = null;
    });
    try {
      final data = await _service.loadBookContent(
        widget.book,
        onProgress: (p) {
          if (mounted) setState(() => _progress = p);
        },
      );
      if (!mounted) return;
      final clampedChapter =
          _chapterIndex.clamp(0, data.chapters.length - 1);
      setState(() {
        _data = data;
        _chapterIndex = clampedChapter;
        _loading = false;
      });
      if (widget.book.lastScrollOffset > 0) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (_scrollController.hasClients) {
            final max = _scrollController.position.maxScrollExtent;
            _scrollController.jumpTo(
              widget.book.lastScrollOffset.clamp(0.0, max),
            );
          }
        });
      }
    } catch (e) {
      if (!mounted) return;
      final msg = e.toString().toLowerCase();
      final friendly = (msg.contains('timeout') || msg.contains('socketexception'))
          ? 'The book server took too long to respond. Please check your connection and tap Retry.'
          : msg.contains('no free downloadable')
              ? 'No readable EPUB or text file was found for this book.'
              : e.toString();
      setState(() {
        _error = friendly;
        _loading = false;
      });
    }
  }

  void _goToChapter(int index) {
    final data = _data;
    if (data == null || index < 0 || index >= data.chapters.length) return;
    setState(() => _chapterIndex = index);
    if (_scrollController.hasClients) {
      _scrollController.jumpTo(0);
    }
    _service.updateReadingProgress(widget.book.id, index, 0.0);
  }

  Color get _bgColor => switch (_theme) {
        _ReaderTheme.dark => const Color(0xFF111114),
        _ReaderTheme.sepia => const Color(0xFFF4ECD8),
        _ReaderTheme.light => const Color(0xFFFAFAFA),
      };

  Color get _fgColor => switch (_theme) {
        _ReaderTheme.dark => const Color(0xFFE6E6EB),
        _ReaderTheme.sepia => const Color(0xFF433422),
        _ReaderTheme.light => const Color(0xFF1C1C1E),
      };

  @override
  Widget build(BuildContext context) {
    final chapters = _data?.chapters ?? const <EpubChapter>[];
    final current =
        chapters.isNotEmpty ? chapters[_chapterIndex] : null;

    return Theme(
      data: _theme == _ReaderTheme.dark
          ? ThemeData.light()
          : ThemeData.light(),
      child: Scaffold(
        backgroundColor: _bgColor,
        appBar: _showControls
            ? AppBar(
                backgroundColor: _bgColor.withValues(alpha: 0.94),
                foregroundColor: _fgColor,
                elevation: 0,
                title: Text(
                  current?.title ?? widget.book.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w600),
                ),
                actions: [
                  if (chapters.isNotEmpty)
                    IconButton(
                      tooltip: 'Chapters',
                      icon: const Icon(Icons.toc_rounded),
                      onPressed: () => _openChaptersSheet(chapters),
                    ),
                  IconButton(
                    tooltip: 'Display settings',
                    icon: const Icon(Icons.text_fields_rounded),
                    onPressed: _openTypographySheet,
                  ),
                ],
              )
            : null,
        body: _loading
            ? Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircularProgressIndicator(
                      value: _progress > 0 ? _progress : null,
                      color: kAccent,
                    ),
                    const SizedBox(height: 14),
                    Text(
                      _progress > 0
                          ? 'Preparing book… ${(_progress * 100).round()}%'
                          : 'Preparing book…',
                      style: TextStyle(color: _fgColor.withValues(alpha: 0.7)),
                    ),
                  ],
                ),
              )
            : _error != null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'Unable to open book',
                            style: TextStyle(
                              color: _fgColor,
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            _error!,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: _fgColor.withValues(alpha: 0.65),
                              fontSize: 13,
                            ),
                          ),
                          const SizedBox(height: 16),
                          ElevatedButton(
                            onPressed: _load,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: kAccent,
                              foregroundColor: kInk,
                            ),
                            child: const Text('Retry'),
                          ),
                        ],
                      ),
                    ),
                  )
                : GestureDetector(
                    onTap: () =>
                        setState(() => _showControls = !_showControls),
                    child: ListView(
                      controller: _scrollController,
                      padding: EdgeInsets.fromLTRB(
                        22,
                        _showControls ? 12 : MediaQuery.of(context).padding.top + 18,
                        22,
                        60,
                      ),
                      children: [
                        Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 720),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (current != null) ...[
                                  Text(
                                    current.title,
                                    style: GoogleFonts.merriweather(
                                      fontSize: _fontSize + 5,
                                      fontWeight: FontWeight.w700,
                                      color: _fgColor,
                                    ),
                                  ).animate().fadeIn(duration: 240.ms),
                                  const SizedBox(height: 18),
                                  for (final p in current.paragraphs)
                                    Padding(
                                      padding: const EdgeInsets.only(bottom: 14),
                                      child: SelectableText(
                                        p,
                                        style: GoogleFonts.merriweather(
                                          fontSize: _fontSize,
                                          height: 1.68,
                                          color: _fgColor.withValues(alpha: 0.92),
                                        ),
                                      ),
                                    ),
                                  const SizedBox(height: 24),
                                  Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      if (_chapterIndex > 0)
                                        OutlinedButton.icon(
                                          onPressed: () =>
                                              _goToChapter(_chapterIndex - 1),
                                          icon: const Icon(
                                              Icons.chevron_left_rounded),
                                          label: const Text('Previous'),
                                        )
                                      else
                                        const SizedBox.shrink(),
                                      Text(
                                        '${_chapterIndex + 1} / ${chapters.length}',
                                        style: TextStyle(
                                          color: _fgColor.withValues(alpha: 0.5),
                                          fontSize: 13,
                                        ),
                                      ),
                                      if (_chapterIndex < chapters.length - 1)
                                        ElevatedButton.icon(
                                          onPressed: () =>
                                              _goToChapter(_chapterIndex + 1),
                                          style: ElevatedButton.styleFrom(
                                            backgroundColor: kAccent,
                                            foregroundColor: kInk,
                                          ),
                                          icon: const Icon(
                                              Icons.chevron_right_rounded),
                                          label: const Text('Next'),
                                        )
                                      else
                                        const SizedBox.shrink(),
                                    ],
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
      ),
    );
  }

  void _openChaptersSheet(List<EpubChapter> chapters) {
    showModalBottomSheet(
      context: context,
      backgroundColor: kSheetSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => ListView.builder(
        padding: const EdgeInsets.symmetric(vertical: 12),
        itemCount: chapters.length,
        itemBuilder: (context, idx) {
          final active = idx == _chapterIndex;
          return ListTile(
            leading: Text(
              '${idx + 1}',
              style: TextStyle(
                color: active ? kAccent : Colors.black54,
                fontWeight: FontWeight.w700,
              ),
            ),
            title: Text(
              chapters[idx].title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: active ? kAccent : kInk,
                fontWeight: active ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
            onTap: () {
              Navigator.pop(context);
              _goToChapter(idx);
            },
          );
        },
      ),
    );
  }

  void _openTypographySheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: kSheetSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => StatefulBuilder(
        builder: (context, setSheetState) => Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Reading Theme',
                style: TextStyle(
                  color: kInk,
                  fontWeight: FontWeight.w700,
                  fontSize: 16,
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  _ThemeChip(
                    label: 'Dark',
                    bg: const Color(0xFF111114),
                    fg: Colors.white,
                    selected: _theme == _ReaderTheme.dark,
                    onTap: () {
                      setState(() => _theme = _ReaderTheme.dark);
                      setSheetState(() {});
                    },
                  ),
                  const SizedBox(width: 10),
                  _ThemeChip(
                    label: 'Sepia',
                    bg: const Color(0xFFF4ECD8),
                    fg: const Color(0xFF433422),
                    selected: _theme == _ReaderTheme.sepia,
                    onTap: () {
                      setState(() => _theme = _ReaderTheme.sepia);
                      setSheetState(() {});
                    },
                  ),
                  const SizedBox(width: 10),
                  _ThemeChip(
                    label: 'Light',
                    bg: Colors.white,
                    fg: Colors.black,
                    selected: _theme == _ReaderTheme.light,
                    onTap: () {
                      setState(() => _theme = _ReaderTheme.light);
                      setSheetState(() {});
                    },
                  ),
                ],
              ),
              const SizedBox(height: 20),
              Text(
                'Font Size (${_fontSize.round()} px)',
                style: const TextStyle(
                  color: kInk,
                  fontWeight: FontWeight.w700,
                  fontSize: 16,
                ),
              ),
              Slider(
                min: 14,
                max: 26,
                divisions: 12,
                activeColor: kAccent,
                value: _fontSize,
                onChanged: (v) {
                  setState(() => _fontSize = v);
                  setSheetState(() {});
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ThemeChip extends StatelessWidget {
  const _ThemeChip({
    required this.label,
    required this.bg,
    required this.fg,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final Color bg;
  final Color fg;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected ? kAccent : Colors.black26,
              width: selected ? 2 : 1,
            ),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(color: fg, fontWeight: FontWeight.w700),
          ),
        ),
      ),
    );
  }
}
