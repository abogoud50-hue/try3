import 'dart:async';
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart' show XFile;
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import '../../../../core/icons/app_icons.dart';
import '../../../../core/utils/arabic_numbers.dart';
import '../../../../data/providers.dart';

const _maxSeconds = 30;

/// صفحة كاملة لإضافة قصة: نص أو صوت (حتى 30 ثانية).
Future<void> showStoryComposer(BuildContext context) {
  return Navigator.of(context).push(
    MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (_) => const StoryComposerScreen(),
    ),
  );
}

class StoryComposerScreen extends ConsumerStatefulWidget {
  const StoryComposerScreen({super.key});

  @override
  ConsumerState<StoryComposerScreen> createState() =>
      _StoryComposerScreenState();
}

class _StoryComposerScreenState extends ConsumerState<StoryComposerScreen> {
  final _text = TextEditingController();
  final _caption = TextEditingController();
  final _rec = AudioRecorder();
  final _player = AudioPlayer();
  final _sw = Stopwatch();
  StreamSubscription<void>? _completeSub;
  Timer? _tick;

  int _mode = 0; // 0 نص، 1 صوت
  bool _recording = false;
  bool _playing = false;
  bool _busy = false;
  Duration _elapsed = Duration.zero;
  String? _audioPath;
  int _audioSecs = 0;
  String _mime = 'audio/webm';

  @override
  void initState() {
    super.initState();
    _completeSub = _player.onPlayerComplete.listen((_) {
      if (mounted) setState(() => _playing = false);
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    _completeSub?.cancel();
    _text.dispose();
    _caption.dispose();
    _rec.dispose();
    _player.dispose();
    super.dispose();
  }

  void _toast(String msg) => ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: Text(msg)));

  // ── التسجيل ──
  Future<void> _startRec() async {
    if (_recording || _busy) return;
    try {
      if (!await _rec.hasPermission()) {
        _toast('اسمح للتطبيق باستخدام الميكروفون أولاً');
        return;
      }
      await _discardAudio();
      var path = '';
      if (!kIsWeb) {
        final dir = await getTemporaryDirectory();
        path =
            '${dir.path}/story_${DateTime.now().millisecondsSinceEpoch}.m4a';
      }
      if (kIsWeb) {
        try {
          await _rec.start(const RecordConfig(encoder: AudioEncoder.opus),
              path: path);
          _mime = 'audio/webm';
        } catch (_) {
          // متصفحات لا تدعم opus (مثل سفاري)
          await _rec.start(const RecordConfig(encoder: AudioEncoder.aacLc),
              path: path);
          _mime = 'audio/mp4';
        }
      } else {
        await _rec.start(const RecordConfig(encoder: AudioEncoder.aacLc),
            path: path);
        _mime = 'audio/mp4';
      }
      _sw
        ..reset()
        ..start();
      setState(() {
        _recording = true;
        _elapsed = Duration.zero;
      });
      _tick = Timer.periodic(const Duration(milliseconds: 200), (_) {
        if (!mounted) return;
        setState(() => _elapsed = _sw.elapsed);
        if (_sw.elapsed >= const Duration(seconds: _maxSeconds)) _stopRec();
      });
    } catch (_) {
      _toast('تعذّر بدء التسجيل');
    }
  }

  Future<void> _stopRec() async {
    if (!_recording) return;
    _recording = false;
    _tick?.cancel();
    _sw.stop();
    final secs =
        (_sw.elapsedMilliseconds / 1000).ceil().clamp(1, _maxSeconds);
    String? path;
    try {
      path = await _rec.stop();
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      if (path != null && path.isNotEmpty) {
        _audioPath = path;
        _audioSecs = secs;
      }
    });
    if (path == null || path.isEmpty) _toast('تعذّر حفظ التسجيل');
  }

  Future<void> _discardAudio() async {
    try {
      await _player.stop();
    } catch (_) {}
    if (mounted) {
      setState(() {
        _audioPath = null;
        _audioSecs = 0;
        _playing = false;
      });
    }
  }

  Future<void> _togglePlay() async {
    final path = _audioPath;
    if (path == null) return;
    try {
      if (_playing) {
        await _player.pause();
        setState(() => _playing = false);
      } else {
        await _player
            .play(kIsWeb ? UrlSource(path) : DeviceFileSource(path));
        setState(() => _playing = true);
      }
    } catch (_) {
      _toast('تعذّر تشغيل التسجيل');
    }
  }

  // ── النشر ──
  bool get _canPublish {
    if (_busy || _recording) return false;
    return _mode == 0
        ? _text.text.trim().isNotEmpty
        : _audioPath != null;
  }

  Future<void> _publish() async {
    if (!_canPublish) return;
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      try {
        await _player.stop();
      } catch (_) {}
      Uint8List? bytes;
      if (_mode == 1) {
        bytes = await XFile(_audioPath!).readAsBytes();
      }
      await ref.read(socialRepositoryProvider).addStory(
            (_mode == 0 ? _text.text : _caption.text).trim(),
            audioBytes: bytes,
            audioMime: _mime,
            audioSeconds: _audioSecs,
          );
      ref.invalidate(storiesProvider);
      navigator.pop();
      messenger.showSnackBar(const SnackBar(content: Text('تمت إضافة قصتك')));
    } catch (_) {
      if (mounted) setState(() => _busy = false);
      messenger.showSnackBar(const SnackBar(
          content: Text('تعذّر نشر القصة. تأكد من تشغيل update10.sql')));
    }
  }

  String _clock(Duration d) {
    final s = d.inSeconds.clamp(0, _maxSeconds);
    final mm = (s ~/ 60).toString().padLeft(2, '0');
    final ss = (s % 60).toString().padLeft(2, '0');
    return toArabicDigits('$mm:$ss');
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(currentUserProvider);
    final base = Color(me.colorValue);

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        foregroundColor: Colors.white,
        leading: IconButton(
          icon: const AppIcon(Icons.close_rounded, color: Colors.white),
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
        ),
        title: const Text('قصة جديدة',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
        actions: [
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 12),
            child: FilledButton(
              style: FilledButton.styleFrom(
                minimumSize: const Size(84, 40),
                backgroundColor: Colors.white,
                foregroundColor: Colors.black87,
                disabledBackgroundColor: Colors.white24,
                disabledForegroundColor: Colors.white54,
              ),
              onPressed: _canPublish ? _publish : null,
              child: _busy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('نشر'),
            ),
          ),
        ],
      ),
      body: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [base, Colors.black87],
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              const SizedBox(height: 8),
              _modeSwitch(),
              Expanded(child: _mode == 0 ? _textBody() : _voiceBody()),
            ],
          ),
        ),
      ),
    );
  }

  Widget _modeSwitch() {
    final locked = _recording || _busy;
    Widget chip(int i, IconData icon, String label) {
      final on = _mode == i;
      return Expanded(
        child: GestureDetector(
          onTap: locked ? null : () => setState(() => _mode = i),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(
              color: on ? Colors.white : Colors.transparent,
              borderRadius: BorderRadius.circular(24),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                AppIcon(icon,
                    size: 20, color: on ? Colors.black87 : Colors.white),
                const SizedBox(width: 6),
                Text(label,
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      color: on ? Colors.black87 : Colors.white,
                    )),
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 24),
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Colors.white24,
        borderRadius: BorderRadius.circular(28),
      ),
      child: Row(
        children: [
          chip(0, Icons.text_fields_rounded, 'نص'),
          chip(1, Icons.mic_rounded, 'صوت'),
        ],
      ),
    );
  }

  Widget _textBody() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
      child: Center(
        child: TextField(
          controller: _text,
          autofocus: true,
          onChanged: (_) => setState(() {}),
          textAlign: TextAlign.center,
          minLines: 1,
          maxLines: 8,
          maxLength: 200,
          cursorColor: Colors.white,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 26,
            fontWeight: FontWeight.w800,
            height: 1.5,
          ),
          decoration: const InputDecoration(
            filled: false,
            border: InputBorder.none,
            enabledBorder: InputBorder.none,
            focusedBorder: InputBorder.none,
            hintText: 'اكتب قصتك… تظهر 24 ساعة',
            hintStyle: TextStyle(color: Colors.white54, fontSize: 24),
            counterStyle: TextStyle(color: Colors.white70),
          ),
        ),
      ),
    );
  }

  Widget _voiceBody() {
    final hasAudio = _audioPath != null;
    final progress =
        (_elapsed.inMilliseconds / (_maxSeconds * 1000)).clamp(0.0, 1.0);

    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 16),
      child: Column(
        children: [
          Expanded(
            child: Center(
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (!hasAudio) ...[
                      GestureDetector(
                        onTap: _busy
                            ? null
                            : (_recording ? _stopRec : _startRec),
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            SizedBox(
                              width: 148,
                              height: 148,
                              child: CircularProgressIndicator(
                                value: _recording ? progress : 0,
                                strokeWidth: 5,
                                color: Colors.white,
                                backgroundColor: Colors.white24,
                              ),
                            ),
                            Container(
                              width: 112,
                              height: 112,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: _recording
                                    ? Colors.redAccent
                                    : Colors.white,
                              ),
                              child: AppIcon(
                                _recording
                                    ? Icons.stop_rounded
                                    : Icons.mic_rounded,
                                size: 52,
                                color: _recording
                                    ? Colors.white
                                    : Colors.black87,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),
                      Text(
                        _recording
                            ? '${_clock(_elapsed)} / ${_clock(const Duration(seconds: _maxSeconds))}'
                            : 'اضغط للتسجيل (حتى ٣٠ ثانية)',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      if (_recording)
                        const Padding(
                          padding: EdgeInsets.only(top: 6),
                          child: Text('اضغط مرة أخرى للإيقاف',
                              style: TextStyle(color: Colors.white70)),
                        ),
                    ] else ...[
                      GestureDetector(
                        onTap: _togglePlay,
                        child: Container(
                          width: 112,
                          height: 112,
                          decoration: const BoxDecoration(
                            shape: BoxShape.circle,
                            color: Colors.white,
                          ),
                          child: AppIcon(
                            _playing
                                ? Icons.pause_rounded
                                : Icons.play_arrow_rounded,
                            size: 60,
                            color: Colors.black87,
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'تسجيل صوتي · ${toArabicDigits(_audioSecs)} ث',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextButton.icon(
                        style: TextButton.styleFrom(
                            foregroundColor: Colors.white),
                        onPressed: _busy ? null : _discardAudio,
                        icon: const AppIcon(Icons.delete_outline_rounded,
                            color: Colors.white),
                        label: const Text('حذف وإعادة التسجيل'),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
          if (hasAudio)
            TextField(
              controller: _caption,
              maxLength: 200,
              maxLines: 2,
              minLines: 1,
              style: const TextStyle(color: Colors.white),
              cursorColor: Colors.white,
              decoration: const InputDecoration(
                fillColor: Colors.white12,
                hintText: 'أضف نصاً مع الصوت (اختياري)',
                hintStyle: TextStyle(color: Colors.white54),
                counterStyle: TextStyle(color: Colors.white70),
              ),
            ),
        ],
      ),
    );
  }
}
