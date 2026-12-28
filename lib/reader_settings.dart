import 'db/dao.dart';

/// How the reader looks: the text size and whether it is night. Kept in the
/// app's settings so it survives a restart and travels in a backup.
class ReaderSettings {
  static const _fontKey = 'reader_font_scale';
  static const _nightKey = 'reader_night';

  static Future<double> fontScale() async {
    final raw = await Dao.setting(_fontKey);
    final v = raw == null ? null : double.tryParse(raw);
    return (v ?? 1.0).clamp(0.85, 1.35);
  }

  static Future<void> setFontScale(double v) =>
      Dao.setSetting(_fontKey, v.clamp(0.85, 1.35).toStringAsFixed(2));

  static Future<bool> night() async => (await Dao.setting(_nightKey)) == '1';

  static Future<void> setNight(bool v) => Dao.setSetting(_nightKey, v ? '1' : '0');
}

/// The colours the reading page uses, day or night.
class ReaderTheme {
  final bool night;

  const ReaderTheme(this.night);

  int get paper => night ? 0xFF1C1917 : 0xFFFBF7F0;
  int get ink => night ? 0xFFEDE4D6 : 0xFF3B362F;
  int get muted => night ? 0xFFA79C8C : 0xFF8A8378;
}
