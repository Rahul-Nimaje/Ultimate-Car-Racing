import 'package:flutter/material.dart';

/// Colours sampled from the game's harbour at night.
abstract final class Palette {
  static const night = Color(0xFF090A1C);
  static const harbour = Color(0xFF161A33);
  static const steel = Color(0xFF2A3052);
  static const line = Color(0xFFF1EFE9);
  static const muted = Color(0xFFA9B0CC);
  static const sodium = Color(0xFFFFB020);
  static const danger = Color(0xFFFF7A6B);
}

/// Road-sign lettering, for names, times and numbers that should be read at speed.
TextStyle speedType(double size, {Color color = Palette.line}) => TextStyle(
      fontFamily: 'Barlow Condensed',
      fontWeight: FontWeight.w800,
      fontStyle: FontStyle.italic,
      fontSize: size,
      height: 0.95,
      color: color,
      fontFeatures: const [FontFeature.tabularFigures()],
    );

/// Shape leaning at the angle of the lettering.
class Slant extends OutlinedBorder {
  const Slant({super.side, this.lean = 0.2});

  /// Horizontal shift per unit of height.
  final double lean;

  @override
  OutlinedBorder copyWith({BorderSide? side}) =>
      Slant(side: side ?? this.side, lean: lean);

  @override
  ShapeBorder scale(double t) => Slant(side: side.scale(t), lean: lean);

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) {
    final shift = rect.height * lean;
    const r = Radius.circular(5);
    // Rounded, then sheared about the middle and narrowed to stay inside the box.
    final box = Rect.fromCenter(
        center: Offset.zero, width: rect.width - shift, height: rect.height);
    final shear = Matrix4.identity()
      ..setEntry(0, 1, -lean)
      ..setEntry(0, 3, rect.center.dx)
      ..setEntry(1, 3, rect.center.dy);
    return (Path()..addRRect(RRect.fromRectAndRadius(box, r)))
        .transform(shear.storage);
  }

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) =>
      getOuterPath(rect.deflate(side.width));

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {
    if (side.style == BorderStyle.none) return;
    canvas.drawPath(getOuterPath(rect.deflate(side.width / 2)), side.toPaint());
  }
}

ThemeData buildTheme() {
  const scheme = ColorScheme.dark(
    surface: Palette.night,
    onSurface: Palette.line,
    surfaceContainerHigh: Palette.harbour,
    surfaceContainerHighest: Palette.harbour,
    primary: Palette.sodium,
    onPrimary: Palette.night,
    error: Palette.danger,
  );
  const label = TextStyle(
      fontFamily: 'Barlow', fontWeight: FontWeight.w600, fontSize: 16);
  return ThemeData(
    colorScheme: scheme,
    fontFamily: 'Barlow',
    scaffoldBackgroundColor: Palette.night,
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.transparent,
      scrolledUnderElevation: 0,
      centerTitle: false,
    ),
    textTheme: TextTheme(
      displaySmall: speedType(44),
      headlineSmall: speedType(30),
      titleMedium: speedType(24),
      bodyMedium: const TextStyle(fontSize: 15, height: 1.35),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        shape: const Slant(),
        minimumSize: const Size(64, 58),
        textStyle: speedType(24),
        disabledBackgroundColor: Palette.steel.withValues(alpha: 0.7),
        disabledForegroundColor: Palette.muted,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        shape: const Slant(),
        side: const BorderSide(color: Palette.sodium, width: 1.5),
        backgroundColor: Palette.night.withValues(alpha: 0.88),
        minimumSize: const Size(64, 46),
        padding: const EdgeInsets.symmetric(horizontal: 22),
        textStyle: label,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style:
          TextButton.styleFrom(foregroundColor: Palette.line, textStyle: label),
    ),
    snackBarTheme: const SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: Palette.steel,
      contentTextStyle:
          TextStyle(fontFamily: 'Barlow', fontSize: 15, color: Palette.line),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: Palette.harbour,
      titleTextStyle: speedType(30),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Palette.night.withValues(alpha: 0.62),
      labelStyle: const TextStyle(color: Palette.muted),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(6),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(6),
        borderSide: const BorderSide(color: Palette.sodium, width: 1.5),
      ),
    ),
  );
}

String formatRaceTime(int ms) {
  String pad(int n, int width) => '$n'.padLeft(width, '0');
  return '${ms ~/ 60000}:${pad(ms ~/ 1000 % 60, 2)}.${pad(ms % 1000, 3)}';
}

Color paintColor(String hex) =>
    Color(0xFF000000 | int.parse(hex.substring(1), radix: 16));
