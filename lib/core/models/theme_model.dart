// lib/core/models/theme_model.dart
//
// Board skins. Every skin is a dark glass board with a luminous line; they
// differ in the light colour and the tint of the tiles. The default skin
// takes its colours from the current campaign region.
import 'package:flutter/material.dart';

class MazeTheme {
  final String id;
  final String name;
  final String nameEn;

  /// Kept for older call sites; skins are previewed with colour swatches.
  final String emoji;

  /// Second colour of the line gradient and the head glow.
  final Color primary;

  /// Main colour of the line.
  final Color pathColor;

  /// Tile face.
  final Color cellEmpty;

  /// Empty slots (walls).
  final Color cellWall;
  final Color cellStart;

  /// Colour of the goal beacon.
  final Color cellEnd;

  /// The board plate under the tiles.
  final Color background;
  final bool isPremium;

  /// When true the line uses the current region's colours.
  final bool followsRegion;

  const MazeTheme({
    required this.id,
    required this.name,
    this.nameEn = '',
    this.emoji = '',
    required this.primary,
    required this.pathColor,
    required this.cellEmpty,
    required this.cellWall,
    required this.cellStart,
    required this.cellEnd,
    required this.background,
    this.isPremium = false,
    this.followsRegion = false,
  });

  String label(bool tr) => tr || nameEn.isEmpty ? name : nameEn;

  /// The same skin with a different line colour pair.
  MazeTheme withLight(Color main, Color second) => MazeTheme(
        id: id,
        name: name,
        nameEn: nameEn,
        emoji: emoji,
        primary: second,
        pathColor: main,
        cellEmpty: cellEmpty,
        cellWall: cellWall,
        cellStart: cellStart,
        cellEnd: cellEnd,
        background: background,
        isPremium: isPremium,
        followsRegion: followsRegion,
      );
}

class AppThemes {
  static const classic = MazeTheme(
    id: 'classic',
    name: 'Bölge Işığı',
    nameEn: 'Region Light',
    primary: Color(0xFF5B7CFF),
    pathColor: Color(0xFF3BE3FF),
    cellEmpty: Color(0xFF141C32),
    cellWall: Color(0xFF070B16),
    cellStart: Color(0xFF3BE3FF),
    cellEnd: Color(0xFFFFC94D),
    background: Color(0xFF0A1022),
    followsRegion: true,
  );

  static const ocean = MazeTheme(
    id: 'ocean',
    name: 'Okyanus',
    nameEn: 'Ocean',
    primary: Color(0xFF2F8CFF),
    pathColor: Color(0xFF2FE6D6),
    cellEmpty: Color(0xFF0F1F2E),
    cellWall: Color(0xFF050D16),
    cellStart: Color(0xFF2FE6D6),
    cellEnd: Color(0xFFFFD166),
    background: Color(0xFF07131F),
  );

  static const forest = MazeTheme(
    id: 'forest',
    name: 'Zümrüt',
    nameEn: 'Emerald',
    isPremium: true,
    primary: Color(0xFF14C2A3),
    pathColor: Color(0xFF52F59A),
    cellEmpty: Color(0xFF11211D),
    cellWall: Color(0xFF050E0B),
    cellStart: Color(0xFF52F59A),
    cellEnd: Color(0xFFFFD166),
    background: Color(0xFF08140F),
  );

  static const midnight = MazeTheme(
    id: 'midnight',
    name: 'Gece Yarısı',
    nameEn: 'Midnight',
    isPremium: true,
    primary: Color(0xFF5B6CFF),
    pathColor: Color(0xFFB08CFF),
    cellEmpty: Color(0xFF18152D),
    cellWall: Color(0xFF07060F),
    cellStart: Color(0xFFB08CFF),
    cellEnd: Color(0xFFFFD166),
    background: Color(0xFF0C0A19),
  );

  static const sunset = MazeTheme(
    id: 'sunset',
    name: 'Gün Batımı',
    nameEn: 'Sunset',
    isPremium: true,
    primary: Color(0xFFFF4F7B),
    pathColor: Color(0xFFFFB547),
    cellEmpty: Color(0xFF23171F),
    cellWall: Color(0xFF0E070B),
    cellStart: Color(0xFFFFB547),
    cellEnd: Color(0xFFFFF0B3),
    background: Color(0xFF150B12),
  );

  static const neon = MazeTheme(
    id: 'neon',
    name: 'Neon',
    nameEn: 'Neon',
    isPremium: true,
    primary: Color(0xFF3BE3FF),
    pathColor: Color(0xFFFF4DB8),
    cellEmpty: Color(0xFF171029),
    cellWall: Color(0xFF070410),
    cellStart: Color(0xFFFF4DB8),
    cellEnd: Color(0xFFFFE066),
    background: Color(0xFF0B0617),
  );

  static const List<MazeTheme> all = [
    classic,
    ocean,
    forest,
    midnight,
    sunset,
    neon,
  ];
}
