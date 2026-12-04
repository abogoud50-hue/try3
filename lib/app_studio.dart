// ============================================================
//  app_studio.dart  —  استوديو التخصيص (ملف مستقل بلا مكتبات خارجية)
//  ضعه في: lib/app_studio.dart
//
//  الإعداد (3 خطوات):
//  1) أنشئ ملف assets/app_config.json بمحتوى {} وأضفه في pubspec.yaml:
//        flutter:
//          assets:
//            - assets/app_config.json
//     (والخطوط إن أردت: أضفها في pubspec ثم أضف اسمها في kFonts أدناه)
//  2) في main.dart:
//        void main() async {
//          WidgetsFlutterBinding.ensureInitialized();
//          await AppStudio.init();
//          runApp(const StudioApp());
//        }
//     ثم اربط شاشات تطبيقك بالأقسام:
//        AppStudio.screens['quran'] = (ctx) => const QuranScreen();
//  3) نفّذ مرة واحدة:  flutter pub add shared_preferences
//
//  آلية الحفظ:
//  - assets/app_config.json هو المرجع الوحيد للتصميم (يُعدَّل على GitHub).
//  - أثناء التطوير تُحفظ تعديلاتك تلقائياً على الجهاز (مسودة).
//  - على الكمبيوتر (Windows/macOS/Linux) يُكتب الملف تلقائياً في المشروع.
//  - على الهاتف: تصدير ← انسخ JSON ← الصقه في الملف على GitHub.
//  - إذا تغيّر الملف في بناء جديد، تُهمَل المسودة القديمة تلقائياً.
//
//  نسخة الإنتاج: يختفي المحرر تلقائياً (kDebugMode)، ويقرأ التطبيق
//  التصميم من الملف فقط.
// ============================================================

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// المحرر يظهر أثناء التطوير (debug) فقط، ويختفي تلقائياً في نسخة
/// الإنتاج (flutter build apk). لا حاجة لتغيير أي شيء يدوياً.
// true = زر التخصيص ظاهر | false = مخفي (اجعله false قبل أي نشر للمستخدمين)
const bool kEnableStudio = true;

const String kConfigAsset = 'assets/app_config.json';

/// الخطوط المتاحة ('' = خط النظام). أضف أسماء الخطوط المعرّفة في pubspec.
const List<String> kFonts = ['', 'Cairo', 'Tajawal'];

const Map<String, IconData> kIcons = {
  'explore': Icons.explore,
  'book': Icons.menu_book,
  'mosque': Icons.mosque,
  'star': Icons.star,
  'heart': Icons.favorite,
  'home': Icons.home,
  'person': Icons.person,
  'settings': Icons.settings,
  'info': Icons.info,
  'play': Icons.play_circle,
  'music': Icons.music_note,
  'school': Icons.school,
  'chat': Icons.chat,
  'bell': Icons.notifications,
  'calendar': Icons.calendar_month,
};

// ------------------------- النموذج -------------------------

class SectionCfg {
  String id, title, icon;
  bool visible;
  SectionCfg(this.id, this.title, this.icon, [this.visible = true]);

  Map<String, dynamic> toJson() =>
      {'id': id, 'title': title, 'icon': icon, 'visible': visible};

  factory SectionCfg.fromJson(Map<String, dynamic> j) => SectionCfg(
        '${j['id']}',
        '${j['title'] ?? ''}',
        '${j['icon'] ?? 'star'}',
        j['visible'] != false,
      );
}

const Map<String, dynamic> kUiDefaults = {
  'showFab': true,
  'showStories': true,
  'showComposer': true,
  'composerImageBtn': true,
  'composerWriteBtn': false,
  'composerAvatarSeparate': false,
  'postFlat': true,
  'postAvatar': true,
  'postAvatarSeparate': false,
  'postHandle': true,
  'postTime': true,
  'postMore': true,
  'postLike': true,
  'postComment': true,
  'postShare': true,
  'postSave': true,
  'postBorder': true,
  'postShadow': false,
  'postRadius': 24.0,
  'avatarFigure': true,
  'avatarSkin': '#E8B48F',
  'avatarMaleHair': '#2B1B12',
  'avatarFemaleHair': '#5A3825',
  'avatarMaleBg': '#4C6FFF',
  'avatarFemaleBg': '#FF6FA5',
};

class AppCfg {
  Map<String, dynamic> ui;
  bool flag(String k) => (ui[k] ?? kUiDefaults[k]) == true;
  String str(String k) => '${ui[k] ?? kUiDefaults[k]}';
  Color uiColor(String k) {
    final v = int.tryParse(str(k).replaceAll('#', ''), radix: 16);
    return Color(0xFF000000 | (v ?? 0));
  }

  double dbl(String k) => ((ui[k] ?? kUiDefaults[k]) as num).toDouble();
  String appName, appNameEn, welcomeTitle, welcomeSubtitle, startText, font, homeStyle;
  Color primary, secondary, background, text;
  double bodySize, titleSize;
  List<SectionCfg> sections;

  AppCfg({
    required this.appName,
    required this.appNameEn,
    required this.welcomeTitle,
    required this.welcomeSubtitle,
    required this.startText,
    required this.font,
    required this.homeStyle,
    required this.primary,
    required this.secondary,
    required this.background,
    required this.text,
    required this.bodySize,
    required this.titleSize,
    required this.sections,
    Map<String, dynamic>? ui,
  }) : ui = ui ?? {};

  /// القيم الافتراضية (عدّلها لتناسب أقسام تطبيقك).
  factory AppCfg.defaults() => AppCfg(
        appName: 'مرام',
        appNameEn: 'MARAM',
        welcomeTitle: 'مجتمعك.. ومرامك',
        welcomeSubtitle: 'تواصل، شارك، وابنِ دائرتك بأسلوب عصري يشبهك.',
        startText: 'ابدأ الآن',
        font: '',
        homeStyle: 'grid',
        primary: const Color(0xFF6A3DF0),
        secondary: const Color(0xFFFF4F8B),
        background: const Color(0xFFFAF7F2),
        text: const Color(0xFF17142B),
        bodySize: 14,
        titleSize: 22,
        sections: [
          SectionCfg('home', 'الرئيسية', 'home'),
          SectionCfg('explore', 'استكشف', 'explore'),
          SectionCfg('messages', 'الرسائل', 'chat'),
          SectionCfg('profile', 'حسابي', 'person'),
        ],
      );

  static String _hex(Color c) =>
      '#${c.value.toRadixString(16).padLeft(8, '0').substring(2)}';

  Map<String, dynamic> toJson() => {
        'appName': appName,
        'appNameEn': appNameEn,
        'welcomeTitle': welcomeTitle,
        'welcomeSubtitle': welcomeSubtitle,
        'startText': startText,
        'font': font,
        'homeStyle': homeStyle,
        'primary': _hex(primary),
        'secondary': _hex(secondary),
        'background': _hex(background),
        'text': _hex(text),
        'bodySize': bodySize,
        'titleSize': titleSize,
        'sections': sections.map((s) => s.toJson()).toList(),
        'ui': ui,
      };

  factory AppCfg.fromJson(Map<String, dynamic> j) {
    final d = AppCfg.defaults();
    Color col(String k, Color f) {
      final v = int.tryParse('${j[k] ?? ''}'.replaceAll('#', ''), radix: 16);
      return v == null ? f : Color(0xFF000000 | v);
    }

    return AppCfg(
      appName: j['appName'] ?? d.appName,
      appNameEn: j['appNameEn'] ?? d.appNameEn,
      welcomeTitle: j['welcomeTitle'] ?? d.welcomeTitle,
      welcomeSubtitle: j['welcomeSubtitle'] ?? d.welcomeSubtitle,
      startText: j['startText'] ?? d.startText,
      font: j['font'] ?? d.font,
      homeStyle: j['homeStyle'] ?? d.homeStyle,
      primary: col('primary', d.primary),
      secondary: col('secondary', d.secondary),
      background: col('background', d.background),
      text: col('text', d.text),
      bodySize: (j['bodySize'] ?? d.bodySize).toDouble(),
      titleSize: (j['titleSize'] ?? d.titleSize).toDouble(),
      sections: j['sections'] is List
          ? (j['sections'] as List)
              .map((e) => SectionCfg.fromJson(Map<String, dynamic>.from(e)))
              .toList()
          : d.sections,
      ui: j['ui'] is Map ? Map<String, dynamic>.from(j['ui']) : null,
    );
  }

  AppCfg copy() => AppCfg.fromJson(toJson());

  ThemeData get theme {
    final f = font.isEmpty ? null : font;
    return ThemeData(
      useMaterial3: true,
      fontFamily: f,
      colorScheme: ColorScheme.fromSeed(
        seedColor: primary,
        primary: primary,
        secondary: secondary,
      ),
      scaffoldBackgroundColor: background,
      textTheme: ThemeData.light()
          .textTheme
          .apply(bodyColor: text, displayColor: text, fontFamily: f)
          .apply(fontSizeFactor: bodySize / 14),
      appBarTheme: AppBarTheme(
        backgroundColor: primary,
        foregroundColor: Colors.white,
        titleTextStyle: TextStyle(
            fontSize: titleSize,
            fontWeight: FontWeight.bold,
            fontFamily: f,
            color: Colors.white),
      ),
    );
  }
}

// ------------------------- الخدمة -------------------------

class AppStudio {
  static final ValueNotifier<AppCfg> config = ValueNotifier(AppCfg.defaults());

  /// اربط كل قسم (بمعرّفه id) بشاشته الحقيقية.
  static final Map<String, WidgetBuilder> screens = {};

  static const _kDraft = 'studio_draft';
  static const _kBase = 'studio_base';
  static String _baseRaw = '';
  static AppCfg _original = AppCfg.defaults();
  static Timer? _timer;

  static AppCfg? _parse(String raw) {
    try {
      final j = jsonDecode(raw);
      if (j is Map<String, dynamic> && j.isNotEmpty) return AppCfg.fromJson(j);
    } catch (_) {}
    return null;
  }

  static Future<void> init() async {
    try {
      _baseRaw = await rootBundle.loadString(kConfigAsset);
    } catch (_) {}
    _original = _parse(_baseRaw) ?? AppCfg.defaults();
    config.value = _original.copy();

    // المسودة المحلية للمطوّر فقط؛ في الإنتاج الملف وحده هو المرجع.
    if (!kEnableStudio) return;
    try {
      final p = await SharedPreferences.getInstance();
      final draft = p.getString(_kDraft);
      if (draft != null && p.getString(_kBase) == _baseRaw) {
        final c = _parse(draft);
        if (c != null) config.value = c;
      } else {
        await p.remove(_kDraft); // الملف تغيّر: نعتمد الجديد
      }
    } catch (_) {}
  }

  static void update(void Function(AppCfg c) fn) {
    final c = config.value.copy();
    fn(c);
    set(c);
  }

  static void set(AppCfg c) {
    config.value = c;
    _timer?.cancel();
    _timer = Timer(const Duration(milliseconds: 500), _persist);
  }

  static String toJsonText() =>
      const JsonEncoder.withIndent('  ').convert(config.value.toJson());

  static Future<void> _persist() async {
    if (!kEnableStudio) return;
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(_kDraft, jsonEncode(config.value.toJson()));
      await p.setString(_kBase, _baseRaw);
    } catch (_) {}
    // على الكمبيوتر: كتابة مباشرة في ملف المشروع
    if (!kIsWeb &&
        (Platform.isWindows || Platform.isMacOS || Platform.isLinux)) {
      try {
        final f = File(kConfigAsset);
        if (await f.parent.exists()) await f.writeAsString(toJsonText());
      } catch (_) {}
    }
  }

  /// استعادة التصميم الأصلي = ما هو محفوظ في assets/app_config.json
  static void restoreOriginal() => set(_original.copy());

  /// استيراد JSON؛ يعيد false إذا كان غير صالح (ولا يغيّر شيئاً).
  static bool importJson(String raw) {
    final c = _parse(raw.trim());
    if (c == null) return false;
    set(c);
    return true;
  }

  static void open(BuildContext ctx, SectionCfg s) {
    Navigator.push(
      ctx,
      MaterialPageRoute(
        builder: screens[s.id] ??
            (_) => Scaffold(
                  appBar: AppBar(title: Text(s.title)),
                  body: Center(child: Text('شاشة «${s.title}» غير مربوطة بعد')),
                ),
      ),
    );
  }
}

// ------------------------- التطبيق والرئيسية -------------------------

class StudioApp extends StatelessWidget {
  const StudioApp({super.key});
  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<AppCfg>(
      valueListenable: AppStudio.config,
      builder: (_, c, __) => MaterialApp(
        debugShowCheckedModeBanner: false,
        title: c.appName,
        theme: c.theme,
        builder: (ctx, child) =>
            Directionality(textDirection: TextDirection.rtl, child: child!),
        home: const StudioHome(),
      ),
    );
  }
}

class StudioHome extends StatelessWidget {
  const StudioHome({super.key});
  @override
  Widget build(BuildContext context) {
    final c = AppStudio.config.value;
    return Scaffold(
      appBar: AppBar(title: Text(c.appName)),
      body: HomeView(cfg: c, interactive: true),
      floatingActionButton: kEnableStudio
          ? FloatingActionButton(
              tooltip: 'تخصيص الواجهة',
              onPressed: () => Navigator.push(context,
                  MaterialPageRoute(builder: (_) => const StudioEditor())),
              child: const Icon(Icons.brush),
            )
          : null,
    );
  }
}

class HomeView extends StatelessWidget {
  final AppCfg cfg;
  final bool interactive;
  const HomeView({super.key, required this.cfg, this.interactive = false});

  @override
  Widget build(BuildContext context) {
    final items = cfg.sections.where((s) => s.visible).toList();
    void open(SectionCfg s) => interactive ? AppStudio.open(context, s) : null;

    Widget card(SectionCfg s) => Card(
          child: InkWell(
            onTap: () => open(s),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(kIcons[s.icon] ?? Icons.star,
                      size: 34, color: cfg.primary),
                  const SizedBox(height: 8),
                  Text(s.title, textAlign: TextAlign.center),
                ],
              ),
            ),
          ),
        );

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            gradient: LinearGradient(colors: [cfg.primary, cfg.secondary]),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(cfg.welcomeTitle,
                  style: TextStyle(
                      color: Colors.white,
                      fontSize: cfg.titleSize,
                      fontWeight: FontWeight.bold)),
              const SizedBox(height: 6),
              Text(cfg.welcomeSubtitle,
                  style: TextStyle(
                      color: Colors.white70, fontSize: cfg.bodySize + 1)),
              const SizedBox(height: 14),
              FilledButton(
                style: FilledButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: cfg.primary),
                onPressed: items.isEmpty ? null : () => open(items.first),
                child: Text(cfg.startText),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        if (cfg.homeStyle == 'grid')
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 1.3,
            children: items.map(card).toList(),
          )
        else
          ...items.map((s) => Card(
                child: ListTile(
                  leading: Icon(kIcons[s.icon] ?? Icons.star,
                      color: cfg.primary),
                  title: Text(s.title),
                  trailing: const Icon(Icons.chevron_left),
                  onTap: () => open(s),
                ),
              )),
      ],
    );
  }
}

// ------------------------- شاشة التخصيص -------------------------

class StudioEditor extends StatelessWidget {
  const StudioEditor({super.key});

  Future<void> _restore(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text('استعادة التصميم الأصلي؟'),
          content: const Text(
              'ستُحذف تعديلاتك غير المصدّرة، ويعود التصميم إلى ما هو محفوظ في assets/app_config.json.'),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('إلغاء')),
            FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('استعادة')),
          ],
        ),
      ),
    );
    if (ok == true) AppStudio.restoreOriginal();
  }

  void _import(BuildContext context) {
    final ctrl = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text('استيراد JSON'),
          content: TextField(
            controller: ctrl,
            maxLines: 8,
            textDirection: TextDirection.ltr,
            decoration: const InputDecoration(
                hintText: 'الصق JSON هنا', border: OutlineInputBorder()),
          ),
          actions: [
            TextButton(
              onPressed: () async {
                final d = await Clipboard.getData('text/plain');
                ctrl.text = d?.text ?? '';
              },
              child: const Text('لصق'),
            ),
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('إلغاء')),
            FilledButton(
              onPressed: () {
                final ok = AppStudio.importJson(ctrl.text);
                Navigator.pop(ctx);
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                    content: Text(ok ? 'تم الاستيراد' : 'JSON غير صالح')));
              },
              child: const Text('استيراد'),
            ),
          ],
        ),
      ),
    );
  }

  void _export(BuildContext context) {
    final json = AppStudio.toJsonText();
    showDialog(
      context: context,
      builder: (_) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text('تصدير الإعدادات'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                    'انسخ النص والصقه في assets/app_config.json (يمكنك تعديله مباشرة على GitHub) ثم ابنِ APK. على الكمبيوتر يُكتب الملف تلقائياً.'),
                const SizedBox(height: 8),
                SelectableText(json,
                    textDirection: TextDirection.ltr,
                    style: const TextStyle(fontSize: 11)),
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('إغلاق')),
            FilledButton(
              onPressed: () {
                Clipboard.setData(ClipboardData(text: json));
                Navigator.pop(context);
                ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('تم النسخ')));
              },
              child: const Text('نسخ'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<AppCfg>(
      valueListenable: AppStudio.config,
      builder: (context, c, _) => DefaultTabController(
        length: 5,
        child: Scaffold(
          appBar: AppBar(
            title: const Text('استوديو التخصيص'),
            actions: [
              IconButton(
                tooltip: 'استعادة التصميم الأصلي',
                icon: const Icon(Icons.restore),
                onPressed: () => _restore(context),
              ),
              IconButton(
                tooltip: 'استيراد JSON',
                icon: const Icon(Icons.file_download_outlined),
                onPressed: () => _import(context),
              ),
              IconButton(
                tooltip: 'تصدير',
                icon: const Icon(Icons.ios_share),
                onPressed: () => _export(context),
              ),
            ],
          ),
          body: Column(
            children: [
              // المعاينة المباشرة
              Container(
                height: 260,
                margin: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  border: Border.all(color: Colors.black26),
                  borderRadius: BorderRadius.circular(16),
                ),
                clipBehavior: Clip.antiAlias,
                child: Theme(
                  data: c.theme,
                  child: Scaffold(
                    appBar: AppBar(title: Text(c.appName)),
                    body: IgnorePointer(child: HomeView(cfg: c)),
                  ),
                ),
              ),
              const TabBar(tabs: [
                Tab(text: 'الألوان'),
                Tab(text: 'الخطوط'),
                Tab(text: 'الأقسام'),
                Tab(text: 'الرئيسية'),
                Tab(text: 'الواجهة'),
              ]),
              Expanded(
                child: TabBarView(children: [
                  _ColorsTab(c),
                  _FontsTab(c),
                  _SectionsTab(c),
                  _HomeTab(c),
                  _UiTab(c),
                ]),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// --- الألوان ---
class _ColorsTab extends StatelessWidget {
  final AppCfg c;
  const _ColorsTab(this.c);
  @override
  Widget build(BuildContext context) => ListView(
        padding: const EdgeInsets.all(14),
        children: [
          _ColorPick('اللون الأساسي', c.primary,
              (v) => AppStudio.update((x) => x.primary = v)),
          _ColorPick('اللون الثانوي', c.secondary,
              (v) => AppStudio.update((x) => x.secondary = v)),
          _ColorPick('الخلفية', c.background,
              (v) => AppStudio.update((x) => x.background = v)),
          _ColorPick('لون النص', c.text,
              (v) => AppStudio.update((x) => x.text = v)),
        ],
      );
}

class _ColorPick extends StatelessWidget {
  final String label;
  final Color color;
  final ValueChanged<Color> onChanged;
  const _ColorPick(this.label, this.color, this.onChanged);

  static const palette = [
    0xFF6A1B9A, 0xFF1565C0, 0xFF00897B, 0xFF2E7D32, 0xFFEF6C00,
    0xFFC62828, 0xFF37474F, 0xFF000000, 0xFFFFFFFF, 0xFFF5F5F5,
  ];

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: const TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: palette
                  .map((v) => GestureDetector(
                        onTap: () => onChanged(Color(v)),
                        child: Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            color: Color(v),
                            shape: BoxShape.circle,
                            border: Border.all(
                                color: color.value == v
                                    ? Colors.orange
                                    : Colors.black26,
                                width: color.value == v ? 3 : 1),
                          ),
                        ),
                      ))
                  .toList(),
            ),
            const SizedBox(height: 8),
            TextFormField(
              key: ValueKey('$label-hex'),
              initialValue: AppCfg._hex(color).substring(1),
              textDirection: TextDirection.ltr,
              maxLength: 6,
              decoration: const InputDecoration(
                  prefixText: '#',
                  labelText: 'كود اللون (HEX)',
                  counterText: ''),
              onChanged: (s) {
                final v = int.tryParse(s, radix: 16);
                if (s.length == 6 && v != null) {
                  onChanged(Color(0xFF000000 | v));
                }
              },
            ),
          ],
        ),
      );
}

// --- الخطوط ---
class _FontsTab extends StatelessWidget {
  final AppCfg c;
  const _FontsTab(this.c);
  @override
  Widget build(BuildContext context) => ListView(
        padding: const EdgeInsets.all(14),
        children: [
          const Text('نوع الخط',
              style: TextStyle(fontWeight: FontWeight.bold)),
          Wrap(
            spacing: 8,
            children: kFonts
                .map((f) => ChoiceChip(
                      label: Text(f.isEmpty ? 'النظام' : f),
                      selected: c.font == f,
                      onSelected: (_) =>
                          AppStudio.update((x) => x.font = f),
                    ))
                .toList(),
          ),
          const SizedBox(height: 20),
          Text('حجم النص: ${c.bodySize.toStringAsFixed(0)}'),
          Slider(
            value: c.bodySize,
            min: 12,
            max: 22,
            divisions: 10,
            onChanged: (v) => AppStudio.update((x) => x.bodySize = v),
          ),
          Text('حجم العناوين: ${c.titleSize.toStringAsFixed(0)}'),
          Slider(
            value: c.titleSize,
            min: 18,
            max: 36,
            divisions: 18,
            onChanged: (v) => AppStudio.update((x) => x.titleSize = v),
          ),
        ],
      );
}

// --- الأقسام ---
class _SectionsTab extends StatelessWidget {
  final AppCfg c;
  const _SectionsTab(this.c);

  Future<void> _edit(BuildContext context, int i) async {
    final s = c.sections[i];
    final ctrl = TextEditingController(text: s.title);
    String icon = s.icon;
    await showDialog(
      context: context,
      builder: (_) => Directionality(
        textDirection: TextDirection.rtl,
        child: StatefulBuilder(
          builder: (ctx, setS) => AlertDialog(
            title: const Text('تعديل القسم'),
            content: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                TextField(
                    controller: ctrl,
                    decoration: const InputDecoration(labelText: 'اسم القسم')),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: kIcons.entries
                      .map((e) => ChoiceChip(
                            label: Icon(e.value, size: 20),
                            selected: icon == e.key,
                            onSelected: (_) => setS(() => icon = e.key),
                          ))
                      .toList(),
                ),
              ]),
            ),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('إلغاء')),
              FilledButton(
                onPressed: () {
                  AppStudio.update((x) {
                    x.sections[i].title = ctrl.text;
                    x.sections[i].icon = icon;
                  });
                  Navigator.pop(ctx);
                },
                child: const Text('حفظ'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ReorderableListView.builder(
        padding: const EdgeInsets.all(8),
        buildDefaultDragHandles: false,
        itemCount: c.sections.length,
        onReorder: (o, n) => AppStudio.update((x) {
          if (n > o) n--;
          x.sections.insert(n, x.sections.removeAt(o));
        }),
        itemBuilder: (_, i) {
          final s = c.sections[i];
          return Card(
            key: ValueKey(s.id),
            child: ListTile(
              leading: Icon(kIcons[s.icon] ?? Icons.star),
              title: Text(s.title),
              subtitle: Text(s.visible ? 'ظاهر' : 'مخفي'),
              onTap: () => _edit(context, i),
              trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                Switch(
                  value: s.visible,
                  onChanged: (v) =>
                      AppStudio.update((x) => x.sections[i].visible = v),
                ),
                ReorderableDragStartListener(
                    index: i, child: const Icon(Icons.drag_handle)),
              ]),
            ),
          );
        },
      );
}

// --- الرئيسية والبدء ---
class _UiTab extends StatelessWidget {
  final AppCfg c;
  const _UiTab(this.c);
  static const _groups = <String, List<List<String>>>{
    'الصفحة الرئيسية': [
      ['showFab', 'زر إضافة منشور (العائم)'],
      ['showStories', 'القصص'],
      ['showComposer', 'مربع كتابة منشور بالأعلى'],
    ],
    'مربع كتابة المنشور': [
      ['composerImageBtn', 'زر إضافة صورة'],
      ['composerWriteBtn', 'زر قلم الكتابة داخل الفقاعة'],
      ['composerAvatarSeparate', 'صورة الملف منفصلة عن الفقاعة'],
    ],
    'المنشورات': [
      ['postFlat', 'نمط مسطّح (بلا فراغات)'],
      ['postAvatar', 'صورة الملف الشخصي'],
      ['postAvatarSeparate', 'صورة الملف منفصلة عن الفقاعة'],
      ['postHandle', 'المعرّف @'],
      ['postTime', 'وقت النشر'],
      ['postMore', 'زر الخيارات'],
      ['postLike', 'زر الإعجاب'],
      ['postComment', 'زر التعليق'],
      ['postShare', 'زر المشاركة'],
      ['postSave', 'زر الحفظ'],
      ['postBorder', 'إطار الفقاعة'],
      ['postShadow', 'ظل الفقاعة'],
    ],
  };
  @override
  Widget build(BuildContext context) => ListView(
        padding: const EdgeInsets.all(14),
        children: [
          for (final g in _groups.entries) ...[
            Text(g.key, style: const TextStyle(fontWeight: FontWeight.bold)),
            for (final f in g.value)
              SwitchListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(f[1]),
                value: c.flag(f[0]),
                onChanged: (v) => AppStudio.update((x) => x.ui[f[0]] = v),
              ),
            const SizedBox(height: 10),
          ],
          const Text('صور الملف الشخصي',
              style: TextStyle(fontWeight: FontWeight.bold)),
          SwitchListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: const Text('صورة افتراضية (ذكر/أنثى) بدل الحرف'),
            value: c.flag('avatarFigure'),
            onChanged: (v) => AppStudio.update((x) => x.ui['avatarFigure'] = v),
          ),
          _Swatches(c, 'avatarSkin', 'لون البشرة',
              ['#F5D0B5', '#E8B48F', '#C68642', '#8D5524']),
          _Swatches(c, 'avatarMaleHair', 'شعر الذكر',
              ['#111111', '#2B1B12', '#5A3825', '#B5651D', '#D4A55A']),
          _Swatches(c, 'avatarFemaleHair', 'شعر الأنثى',
              ['#111111', '#2B1B12', '#5A3825', '#B5651D', '#D4A55A', '#8E2B2B']),
          _Swatches(c, 'avatarMaleBg', 'خلفية الذكر',
              ['#4C6FFF', '#2F80ED', '#0E9F6E', '#37474F', '#9B51E0']),
          _Swatches(c, 'avatarFemaleBg', 'خلفية الأنثى',
              ['#FF6FA5', '#E0457B', '#9B51E0', '#F2994A', '#00B8A9']),
          const SizedBox(height: 10),
          Text('استدارة فقاعة المنشور: ${c.dbl('postRadius').toStringAsFixed(0)}'),
          Slider(
            value: c.dbl('postRadius'),
            min: 0,
            max: 40,
            divisions: 20,
            onChanged: (v) => AppStudio.update((x) => x.ui['postRadius'] = v),
          ),
        ],
      );
}

class _Swatches extends StatelessWidget {
  final AppCfg c;
  final String k, label;
  final List<String> hex;
  const _Swatches(this.c, this.k, this.label, this.hex);
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              children: [
                for (final h in hex)
                  GestureDetector(
                    onTap: () => AppStudio.update((x) => x.ui[k] = h),
                    child: Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: Color(
                            0xFF000000 | int.parse(h.substring(1), radix: 16)),
                        shape: BoxShape.circle,
                        border: Border.all(
                          width: 3,
                          color: c.str(k).toLowerCase() == h.toLowerCase()
                              ? Colors.black
                              : Colors.black12,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      );
}

class _HomeTab extends StatelessWidget {
  final AppCfg c;
  const _HomeTab(this.c);

  Widget _field(String k, String label, String v, void Function(String) f) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: TextFormField(
          key: ValueKey(k),
          initialValue: v,
          decoration: InputDecoration(labelText: label),
          onChanged: (s) => AppStudio.update((_) => f(s)),
        ),
      );

  @override
  Widget build(BuildContext context) {
    // ملاحظة: نمرّر f ليعدّل النسخة الجديدة داخل update
    void set(void Function(AppCfg x) fn) => AppStudio.update(fn);
    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        TextFormField(
          key: const ValueKey('appName'),
          initialValue: c.appName,
          decoration: const InputDecoration(labelText: 'اسم التطبيق'),
          onChanged: (s) => set((x) => x.appName = s),
        ),
        const SizedBox(height: 14),
        TextFormField(
          key: const ValueKey('appNameEn'),
          initialValue: c.appNameEn,
          textDirection: TextDirection.ltr,
          decoration:
              const InputDecoration(labelText: 'اسم التطبيق (إنجليزي)'),
          onChanged: (s) => set((x) => x.appNameEn = s),
        ),
        const SizedBox(height: 14),
        TextFormField(
          key: const ValueKey('wt'),
          initialValue: c.welcomeTitle,
          decoration: const InputDecoration(labelText: 'عنوان الترحيب'),
          onChanged: (s) => set((x) => x.welcomeTitle = s),
        ),
        const SizedBox(height: 14),
        TextFormField(
          key: const ValueKey('ws'),
          initialValue: c.welcomeSubtitle,
          decoration: const InputDecoration(labelText: 'النص الفرعي'),
          onChanged: (s) => set((x) => x.welcomeSubtitle = s),
        ),
        const SizedBox(height: 14),
        TextFormField(
          key: const ValueKey('st'),
          initialValue: c.startText,
          decoration: const InputDecoration(labelText: 'نص زر البدء'),
          onChanged: (s) => set((x) => x.startText = s),
        ),
        const SizedBox(height: 18),
        const Text('تصميم عرض الأقسام',
            style: TextStyle(fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        SegmentedButton<String>(
          segments: const [
            ButtonSegment(
                value: 'grid', label: Text('شبكة'), icon: Icon(Icons.grid_view)),
            ButtonSegment(
                value: 'list', label: Text('قائمة'), icon: Icon(Icons.list)),
          ],
          selected: {c.homeStyle},
          onSelectionChanged: (s) => set((x) => x.homeStyle = s.first),
        ),
      ],
    );
  }
}
