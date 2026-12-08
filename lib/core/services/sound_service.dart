import 'package:audioplayers/audioplayers.dart';

/// أصوات التطبيق (ملفات قصيرة داخل assets/sounds). كل ما يخص الصوت يمرّ من هنا
/// ليتحكم به الاستوديو: التشغيل/الإيقاف، مستوى الصوت، واختيار النغمة.
class AppSounds {
  const AppSounds._();

  /// المعرّف → الاسم الظاهر في الاستوديو. 'none' = بدون صوت.
  static const Map<String, String> labels = {
    'pop': 'فقاعة',
    'chime': 'رنين',
    'bell': 'جرس',
    'drop': 'قطرة',
    'ding': 'دِنغ',
    'soft': 'ناعم',
    'swoosh': 'همسة',
    'tick': 'نقرة',
    'sent': 'إرسال',
    'none': 'بدون صوت',
  };

  static AudioPlayer? _player;

  /// يشغّل صوتاً بمعرّفه. أي فشل (ويب/جهاز بلا صوت) يُتجاهل بصمت.
  static Future<void> play(String id, {double volume = 1}) async {
    if (id == 'none' || !labels.containsKey(id)) return;
    try {
      final p = _player ??= AudioPlayer()..setReleaseMode(ReleaseMode.stop);
      await p.stop();
      await p.setVolume(volume.clamp(0.0, 1.0).toDouble());
      await p.play(AssetSource('sounds/$id.wav'));
    } catch (_) {}
  }
}
