import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

/// تخزين الرسائل الصوتية على القرص: تُنزَّل مرة واحدة ثم تُشغَّل من الملف المحلي،
/// فيصبح التشغيل فورياً والتقديم/الإرجاع دقيقاً بلا تقطيع أو إعادة تحميل.
class VoiceCache {
  VoiceCache._();

  static final Map<String, Future<File?>> _files = {};

  static String _hash(String s) {
    // FNV-1a 32 بت مرتين (بذرتين) لتقليل التصادم؛ ثابت بين التشغيلات.
    var a = 0x811c9dc5, b = 0x12345679;
    for (final c in s.codeUnits) {
      a = ((a ^ c) * 0x01000193) & 0xffffffff;
      b = ((b ^ c) * 0x01000193) & 0xffffffff;
    }
    return '${a.toRadixString(16)}${b.toRadixString(16)}';
  }

  static String _ext(String url) {
    final seg = Uri.tryParse(url)?.pathSegments.lastOrNull ?? '';
    final i = seg.lastIndexOf('.');
    final e = i < 0 ? '' : seg.substring(i + 1).toLowerCase();
    return RegExp(r'^[a-z0-9]{2,4}$').hasMatch(e) ? e : 'm4a';
  }

  static Future<File?> _download(String url) async {
    if (kIsWeb || url.isEmpty) return null;
    try {
      final dir = await getTemporaryDirectory();
      final f = File('${dir.path}/voice_${_hash(url)}.${_ext(url)}');
      if (await f.exists() && await f.length() > 0) return f;
      final r = await http.get(Uri.parse(url)).timeout(const Duration(seconds: 40));
      if (r.statusCode != 200 || r.bodyBytes.isEmpty) return null;
      final tmp = File('${f.path}.part');
      await tmp.writeAsBytes(r.bodyBytes, flush: true);
      await tmp.rename(f.path);
      return f;
    } catch (_) {
      return null;
    }
  }

  /// الملف المحلي للرابط (يبدأ التنزيل إن لم يكن موجوداً)، أو null عند الفشل / على الويب.
  static Future<File?> file(String url) {
    final f = _files[url] ??= _download(url);
    return f.then((v) {
      if (v == null) _files.remove(url); // اسمح بإعادة المحاولة لاحقاً
      return v;
    });
  }

  /// بدء التنزيل مسبقاً دون انتظار.
  static void prefetch(String url) {
    if (kIsWeb || url.isEmpty) return;
    file(url);
  }

  /// أفضل مصدر للتشغيل: الملف المحلي إن توفّر وإلا البثّ المباشر.
  static Future<Source> source(String url) async {
    final f = await file(url);
    return f != null ? DeviceFileSource(f.path) : UrlSource(url);
  }
}
