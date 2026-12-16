import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

const kInk = Color(0xFF18181C);
const kGrouped = Color(0xFFF3F3F7);
const kAccent = Color(0xFFD8EB00);

/// High-contrast companion for text on white and pale lime surfaces.
const kAccentDeep = Color(0xFF535C00);

/// Surface for sheets such as the queue.
const kSheetSurface = Color(0xFFFAFAFC);

TextStyle headerFont({double size = 31, Color? color}) => GoogleFonts.figtree(
    fontWeight: FontWeight.w600,
    fontSize: size,
    height: 1.05,
    letterSpacing: -0.75,
    color: color);

/// Section-heading font ("Recently played", "Quick Picks", "Popular", ...).
TextStyle sectionFont({double size = 21, Color? color}) => GoogleFonts.figtree(
    fontSize: size,
    height: 1.15,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.4,
    color: color);
