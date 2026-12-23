import 'package:flutter/material.dart';

/// One colour theme: every colour the app draws with, in one place.
class MedQPalette {
  final String id;
  final String name;
  final Color indigo;
  final Color indigoSoft;
  final Color indigoDeep;
  final Color sidebarTop;
  final Color sidebarBottom;
  final Color sidebarItem;
  final Color canvas;
  final Color card;
  final Color border;
  final Color borderSoft;
  final Color ink;
  final Color inkSoft;
  final Color muted;
  final Color faint;
  final Color green;
  final Color greenSoft;
  final Color amber;
  final Color amberSoft;
  final Color red;
  final Color redSoft;
  final Color teal;
  final Color tealSoft;

  const MedQPalette({
    required this.id,
    required this.name,
    required this.indigo,
    required this.indigoSoft,
    required this.indigoDeep,
    required this.sidebarTop,
    required this.sidebarBottom,
    required this.sidebarItem,
    required this.canvas,
    required this.card,
    required this.border,
    required this.borderSoft,
    required this.ink,
    required this.inkSoft,
    required this.muted,
    required this.faint,
    required this.green,
    required this.greenSoft,
    required this.amber,
    required this.amberSoft,
    required this.red,
    required this.redSoft,
    required this.teal,
    required this.tealSoft,
  });
}

/// Sand: the look MedQ has had from the start. Warm, paper-like, brown and gold.
const sandPalette = MedQPalette(
  id: 'sand',
  name: 'Sand',
  indigo: Color(0xFF8C5A2B),
  indigoSoft: Color(0xFFF3E7D3),
  indigoDeep: Color(0xFF6E4520),
  sidebarTop: Color(0xFF3B2A18),
  sidebarBottom: Color(0xFF2A1E11),
  sidebarItem: Color(0xFF4B3620),
  canvas: Color(0xFFFBF7F0),
  card: Color(0xFFFFFDF9),
  border: Color(0xFFE8DFD2),
  borderSoft: Color(0xFFF1EADE),
  ink: Color(0xFF2B2A26),
  inkSoft: Color(0xFF4A4438),
  muted: Color(0xFF7A7367),
  faint: Color(0xFFB9B1A3),
  green: Color(0xFF4B6B4A),
  greenSoft: Color(0xFFE7EFE4),
  amber: Color(0xFFC98A2E),
  amberSoft: Color(0xFFF9EEDB),
  red: Color(0xFFB4552F),
  redSoft: Color(0xFFF7E3DA),
  teal: Color(0xFF5F7A6A),
  tealSoft: Color(0xFFE8EFEA),
);

/// Clinical: teal on white, the calmest of the five and the closest to a
/// hospital chart.
const clinicalPalette = MedQPalette(
  id: 'clinical',
  name: 'Clinical',
  indigo: Color(0xFF0F766E),
  indigoSoft: Color(0xFFDDF1EE),
  indigoDeep: Color(0xFF0B5751),
  sidebarTop: Color(0xFF12403C),
  sidebarBottom: Color(0xFF0B2A27),
  sidebarItem: Color(0xFF1C4F4A),
  canvas: Color(0xFFF6FAF9),
  card: Color(0xFFFFFFFF),
  border: Color(0xFFDCE7E4),
  borderSoft: Color(0xFFEAF2F0),
  ink: Color(0xFF12211F),
  inkSoft: Color(0xFF33443F),
  muted: Color(0xFF6B7C77),
  faint: Color(0xFFAEBDB8),
  green: Color(0xFF2F7D5C),
  greenSoft: Color(0xFFE3F2EA),
  amber: Color(0xFFB9822B),
  amberSoft: Color(0xFFF9EFDC),
  red: Color(0xFFB3452F),
  redSoft: Color(0xFFF8E4DE),
  teal: Color(0xFF0F766E),
  tealSoft: Color(0xFFDDF1EE),
);

/// Sea: a deep blue accent on a cool grey canvas.
const seaPalette = MedQPalette(
  id: 'sea',
  name: 'Sea',
  indigo: Color(0xFF1D4ED8),
  indigoSoft: Color(0xFFE0E8FF),
  indigoDeep: Color(0xFF163BB0),
  sidebarTop: Color(0xFF1B2B4B),
  sidebarBottom: Color(0xFF101B30),
  sidebarItem: Color(0xFF26395C),
  canvas: Color(0xFFF6F8FD),
  card: Color(0xFFFFFFFF),
  border: Color(0xFFDEE4F0),
  borderSoft: Color(0xFFEDF0F8),
  ink: Color(0xFF131A28),
  inkSoft: Color(0xFF36415A),
  muted: Color(0xFF6E788E),
  faint: Color(0xFFB2B9C8),
  green: Color(0xFF2F7D5C),
  greenSoft: Color(0xFFE3F2EA),
  amber: Color(0xFFB9822B),
  amberSoft: Color(0xFFF9EFDC),
  red: Color(0xFFB3452F),
  redSoft: Color(0xFFF8E4DE),
  teal: Color(0xFF0F766E),
  tealSoft: Color(0xFFDDF1EE),
);

/// Plum: a purple accent on a lavender-tinted canvas.
const plumPalette = MedQPalette(
  id: 'plum',
  name: 'Plum',
  indigo: Color(0xFF6D28D9),
  indigoSoft: Color(0xFFEDE4FB),
  indigoDeep: Color(0xFF521FA8),
  sidebarTop: Color(0xFF33224A),
  sidebarBottom: Color(0xFF201430),
  sidebarItem: Color(0xFF422C5E),
  canvas: Color(0xFFFAF7FE),
  card: Color(0xFFFFFFFF),
  border: Color(0xFFE6DFF2),
  borderSoft: Color(0xFFF2EDFA),
  ink: Color(0xFF1F1828),
  inkSoft: Color(0xFF443A54),
  muted: Color(0xFF7A6F8B),
  faint: Color(0xFFBCB2CB),
  green: Color(0xFF3F7D5C),
  greenSoft: Color(0xFFE4F2EA),
  amber: Color(0xFFB9822B),
  amberSoft: Color(0xFFF9EFDC),
  red: Color(0xFFB3452F),
  redSoft: Color(0xFFF8E4DE),
  teal: Color(0xFF0F766E),
  tealSoft: Color(0xFFDDF1EE),
);

/// Olive: a green accent on a warm sage canvas.
const olivePalette = MedQPalette(
  id: 'olive',
  name: 'Olive',
  indigo: Color(0xFF4D7C0F),
  indigoSoft: Color(0xFFE8F0D6),
  indigoDeep: Color(0xFF3A5C0B),
  sidebarTop: Color(0xFF2F3A1B),
  sidebarBottom: Color(0xFF1F270F),
  sidebarItem: Color(0xFF3D4A22),
  canvas: Color(0xFFF8FAF2),
  card: Color(0xFFFFFFFF),
  border: Color(0xFFE2E8D4),
  borderSoft: Color(0xFFEFF3E5),
  ink: Color(0xFF1F2415),
  inkSoft: Color(0xFF414A33),
  muted: Color(0xFF74806A),
  faint: Color(0xFFB4BDA8),
  green: Color(0xFF3F7D4A),
  greenSoft: Color(0xFFE4F2E6),
  amber: Color(0xFFB9822B),
  amberSoft: Color(0xFFF9EFDC),
  red: Color(0xFFB3452F),
  redSoft: Color(0xFFF8E4DE),
  teal: Color(0xFF0F766E),
  tealSoft: Color(0xFFDDF1EE),
);

const medqPalettes = <MedQPalette>[sandPalette, clinicalPalette, seaPalette, plumPalette, olivePalette];

MedQPalette paletteById(String? id) {
  for (final p in medqPalettes) {
    if (p.id == id) return p;
  }
  return sandPalette;
}

/// The colours every screen draws with. They read from the chosen palette, so
/// switching the theme repaints the whole app.
class T {
  static MedQPalette _active = sandPalette;
  static MedQPalette get palette => _active;
  static void use(MedQPalette p) => _active = p;

  static Color get indigo => _active.indigo;
  static Color get indigoSoft => _active.indigoSoft;
  static Color get indigoDeep => _active.indigoDeep;
  static Color get sidebarTop => _active.sidebarTop;
  static Color get sidebarBottom => _active.sidebarBottom;
  static Color get sidebarItem => _active.sidebarItem;
  static Color get canvas => _active.canvas;
  static Color get card => _active.card;
  static Color get border => _active.border;
  static Color get borderSoft => _active.borderSoft;
  static Color get ink => _active.ink;
  static Color get inkSoft => _active.inkSoft;
  static Color get muted => _active.muted;
  static Color get faint => _active.faint;
  static Color get green => _active.green;
  static Color get greenSoft => _active.greenSoft;
  static Color get amber => _active.amber;
  static Color get amberSoft => _active.amberSoft;
  static Color get red => _active.red;
  static Color get redSoft => _active.redSoft;
  static Color get teal => _active.teal;
  static Color get tealSoft => _active.tealSoft;

  static const r = Radius.circular(14);
  static const cardRadius = BorderRadius.all(Radius.circular(16));

  static List<BoxShadow> get cardShadow => const [
        BoxShadow(color: Color(0x0A101828), blurRadius: 10, offset: Offset(0, 2)),
      ];
}

ThemeData buildTheme() {
  final base = ThemeData(
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(
      seedColor: T.indigo,
      primary: T.indigo,
      surface: T.card,
    ),
    scaffoldBackgroundColor: T.canvas,
    canvasColor: T.canvas,
    fontFamily: 'Georgia',
    // Comfortable but compact: a phone screen fits a full card and its actions.
    visualDensity: VisualDensity.compact,
    materialTapTargetSize: MaterialTapTargetSize.padded,
  );
  return base.copyWith(
    textTheme: base.textTheme.apply(bodyColor: T.ink, displayColor: T.ink).copyWith(
          headlineMedium: TextStyle(
              fontFamily: 'Georgia', fontSize: 26, fontWeight: FontWeight.w700, color: T.ink, letterSpacing: -0.2),
          headlineSmall: TextStyle(
              fontFamily: 'Georgia', fontSize: 21, fontWeight: FontWeight.w700, color: T.ink, letterSpacing: -0.1),
          titleMedium: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: T.ink),
          titleSmall: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: T.ink),
          bodyMedium: TextStyle(fontSize: 13.5, color: T.inkSoft, height: 1.45),
          bodySmall: TextStyle(fontSize: 12.5, color: T.muted, height: 1.4),
          labelSmall: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: T.muted, letterSpacing: 0.4),
        ),
    dividerTheme: DividerThemeData(color: T.borderSoft, thickness: 1, space: 1),
    inputDecorationTheme: InputDecorationTheme(
      isDense: true,
      filled: true,
      fillColor: const Color(0xFFF7F8FC),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      hintStyle: TextStyle(color: T.faint, fontSize: 13),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: T.border)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: T.border)),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: T.indigo, width: 1.4)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: T.indigo,
        foregroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        minimumSize: const Size(0, 38),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
        textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: T.inkSoft,
        backgroundColor: Colors.white,
        side: BorderSide(color: T.border),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        minimumSize: const Size(0, 38),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
        textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: T.indigo,
        textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
      ),
    ),
    checkboxTheme: CheckboxThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
      side: const BorderSide(color: Color(0xFFCBD0DE), width: 1.4),
      fillColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? T.indigo : Colors.white),
    ),
    chipTheme: base.chipTheme.copyWith(
      backgroundColor: T.indigoSoft,
      side: BorderSide.none,
      labelStyle: TextStyle(color: T.indigo, fontSize: 12, fontWeight: FontWeight.w600),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(color: T.ink, borderRadius: BorderRadius.circular(6)),
      textStyle: const TextStyle(color: Colors.white, fontSize: 12),
      waitDuration: const Duration(milliseconds: 400),
    ),
  );
}
