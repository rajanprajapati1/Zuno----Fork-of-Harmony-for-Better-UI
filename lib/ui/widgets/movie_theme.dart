import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

const movieBackground = Colors.black;
const movieSurface = Color(0xFF191A20);
const moviePanel = Color(0xFF272931);
const movieAccent = Color(0xFF45B9FF);
const movieAccentDeep = Color(0xFF17637D);
const movieInk = Colors.white;
const movieMuted = Color(0xFFA6A7AF);
const movieOutline = Color(0x26FFFFFF);
const movieGutter = 18.0;
const movieTileRadius = 14.0;
const movieHeaderHeight = 68.0;
const movieHeroInk = Color(0xBD090A0E);

TextStyle movieDisplayTitle({required double size}) => GoogleFonts.figtree(
      fontWeight: FontWeight.w600,
      fontSize: size,
      height: 1.12,
      letterSpacing: -size * 0.022,
      color: movieInk,
    );

TextStyle movieTitle({double size = 38, Color? color}) => TextStyle(
      fontSize: size,
      height: 1.12,
      fontWeight: FontWeight.w600,
      letterSpacing: -size * 0.026,
      color: color ?? movieInk,
    );

TextStyle movieSectionTitle({double size = 22, Color? color}) => TextStyle(
      fontSize: size,
      height: 1.25,
      fontWeight: FontWeight.w600,
      letterSpacing: -size * 0.018,
      color: color ?? movieInk,
    );

/// Clears the floating glass dock when drawing behind it.
double movieScrollClearance(BuildContext context) =>
    86 + MediaQuery.paddingOf(context).bottom;
