import 'package:zuno/ui/utils/brand.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

const movieBackground = Colors.white;
const movieSurface = kGrouped;
const moviePanel = Color(0xFFE8E8EE);
const movieAccent = kAccent;
const movieAccentDeep = kAccentDeep;
const movieInk = Colors.white;
const movieMuted = Color(0xFF65656D);
const movieOutline = Color(0x2218181C);
const movieTileRadius = 12.0;

TextStyle movieDisplayTitle({required double size}) => GoogleFonts.figtree(
      fontWeight: FontWeight.w600,
      fontSize: size,
      height: 1.12,
      letterSpacing: -size * 0.022,
      color: kInk,
    );

TextStyle movieTitle({double size = 38, Color? color}) => TextStyle(
      fontSize: size,
      height: 1.12,
      fontWeight: FontWeight.w600,
      letterSpacing: -size * 0.026,
      color: color ?? kInk,
    );

TextStyle movieSectionTitle({double size = 22, Color? color}) => TextStyle(
      fontSize: size,
      height: 1.25,
      fontWeight: FontWeight.w600,
      letterSpacing: -size * 0.018,
      color: color ?? kInk,
    );

/// Clears the docked 50dp glass navigation bar when drawing behind it.
double movieScrollClearance(BuildContext context) =>
    68 + MediaQuery.paddingOf(context).bottom;
