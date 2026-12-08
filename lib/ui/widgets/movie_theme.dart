import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

const movieBackground = Color(0xFF090909);
const movieSurface = Color(0xFF171717);
const moviePanel = Color(0xFF282828);
const movieAccent = Color(0xFFF6F3ED);
const movieAccentDeep = Color(0xFFC7C3BB);
const movieInk = Color(0xFF111111);
const movieMuted = Color(0xFFB9B8B5);
const movieOutline = Color(0x2BFFFFFF);
const movieTileRadius = 6.0;

TextStyle movieDisplayTitle({required double size}) => GoogleFonts.anton(
      fontSize: size,
      height: 1.12,
      letterSpacing: -size * 0.022,
      color: Colors.white,
    );

TextStyle movieTitle({double size = 38, Color? color}) => TextStyle(
      fontSize: size,
      height: 1.12,
      fontWeight: FontWeight.w700,
      letterSpacing: -size * 0.026,
      color: color ?? Colors.white,
    );

TextStyle movieSectionTitle({double size = 22, Color? color}) => TextStyle(
      fontSize: size,
      height: 1.25,
      fontWeight: FontWeight.w700,
      letterSpacing: -size * 0.018,
      color: color ?? Colors.white,
    );

/// Clears the floating navigation when drawing behind it on compact screens.
double movieScrollClearance(BuildContext context) =>
    16 + MediaQuery.paddingOf(context).bottom;
