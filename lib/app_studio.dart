// ============================================================
//  app_studio.dart  —  استوديو التخصيص (ملف مستقل بلا مكتبات خارجية)
//  ضعه في: lib/app_studio.dart
//
//  الإعداد (3 خطوات):
//  1) أنشئ ملف assets/app_config.json بمحتوى {} وأضفه في pubspec.yaml:
//        flutter:
//          assets:
//            - assets/app_config.json
//     (الخطوط: مكتبة الخطوط في lib/core/theme/app_fonts.dart)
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
import 'dart:math' as math;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core/icons/app_icons.dart';
import 'core/services/live_notifications.dart';
import 'core/services/sound_service.dart';
import 'core/theme/app_colors.dart';
import 'core/theme/app_fonts.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/theme_x.dart';
import 'core/theme/theme_controller.dart';
import 'core/widgets/app_logo.dart';
import 'core/widgets/drop.dart';
import 'core/widgets/elastic.dart';
import 'core/widgets/theme_toggle.dart';
import 'data/models/app_notification.dart';
import 'data/models/app_user.dart';
import 'data/models/conversation.dart';
import 'data/models/post.dart';
import 'features/home/presentation/widgets/post_card.dart';
import 'features/messages/presentation/chat_widgets.dart';
import 'features/profile/presentation/profile_widgets.dart';

// تبويبات الاستوديو الجديدة (الإشعارات، الملف الشخصي، الرسائل، الحركة)
part 'app_studio_extra.dart';

/// المحرر يظهر أثناء التطوير (debug) فقط، ويختفي تلقائياً في نسخة
/// الإنتاج (flutter build apk). لا حاجة لتغيير أي شيء يدوياً.
// true = زر التخصيص ظاهر | false = مخفي (اجعله false قبل أي نشر للمستخدمين)
const bool kEnableStudio = true;

const String kConfigAsset = 'assets/app_config.json';

// الخطوط: انظر مكتبة الخطوط في core/theme/app_fonts.dart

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

/// عناصر الشريط العلوي القابلة للترتيب (قبل زر الإشعارات).
const List<String> kTopBarItems = ['requests', 'theme', 'search'];

/// أيقونات زر الطلبات المتاحة في الاستوديو.
const Map<String, IconData> kRequestIcons = {
  'people': Icons.people_outline_rounded,
  'person_add': Icons.person_add_alt_1_outlined,
  'group_add': Icons.group_add_outlined,
  'inbox': Icons.inbox_outlined,
};

/// أيقونات زر البحث المتاحة في الاستوديو.
const Map<String, IconData> kSearchIcons = {
  'search': Icons.search_rounded,
  'manage_search': Icons.manage_search_rounded,
  'travel_explore': Icons.travel_explore_rounded,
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
  'latinDigits': false,
  'showFab': true,
  'showStories': true,
  'showComposer': true,
  'composerImageBtn': true,
  'composerWriteBtn': false,
  'composerAvatarSeparate': false,
  'postFlat': true,
  'postDivider': true,
  'postAvatar': true,
  'postAvatarSeparate': false,
  'postHandle': true,
  'postTime': true,
  'postMore': true,
  'postLike': true,
  'postComment': true,
  'postShare': true,
  'postBorder': true,
  'postShadow': false,
  'postRadius': 24.0,
  // شكل المنشور (تبويب «المنشور» في الاستوديو)
  'postMarginH': 16.0, // المسافة الجانبية حول المنشور
  'postGap': 12.0, // المسافة بين منشور وآخر
  'postPadH': 14.0, // الحشو الداخلي أفقياً
  'postPadTop': 14.0,
  'postPadBottom': 6.0,
  'postBorderWidth': 1.0,
  'postTextScale': 1.0,
  'postAvatarSize': 22.0, // نصف قطر صورة الناشر
  'postActionIconSize': 22.0,
  'postImageRadius': 16.0,
  'avatarDefaultImage': true, // صورة افتراضية موحّدة لمن ليس لديه صورة
  'avatarFigure': true,
  'avatarSkin': '#E8B48F',
  'avatarMaleHair': '#2B1B12',
  'avatarFemaleHair': '#5A3825',
  'avatarMaleBg': '#4C6FFF',
  'avatarFemaleBg': '#FF6FA5',
  // الشعار (تبويب «الشعار» في الاستوديو)
  'logoScale': 1.0,
  'logoDx': 0.0,
  'logoDy': 0.0,
  'logoNameFont': '', // '' = نفس خط التطبيق
  'logoNameScale': 1.0,
  'logoNameDx': 0.0,
  'logoNameDy': 0.0,
  // ألوان الشعار المستقلة (لا تتأثر بألوان التطبيق عند تفعيلها)
  'logoCustomColors': false,
  'logoBgA': '#6A3DF0',
  'logoBgB': '#FF4F8B',
  'logoLetterColor': '#FFFFFF',
  'logoNameColor': '#17142B',
  'logoSubColor': '#6A3DF0',
  'logoDarkBgA': '#B9A3FF',
  'logoDarkBgB': '#FF4F8B',
  'logoDarkLetterColor': '#FFFFFF',
  'logoDarkNameColor': '#F2EFFF',
  'logoDarkSubColor': '#B9A3FF',
  // القصص والمحرر (تبويب «القصص والمحرر» في الاستوديو)
  'storyMoreLines': 8.0, // أسطر النص قبل «عرض المزيد» (قصة نصية)
  'storyMoreLinesImg': 4.0, // أسطر النص قبل «عرض المزيد» (قصة بصورة)
  'storyTextSize': 26.0,
  'storyTextSizeImg': 18.0,
  'storyExpandedHeight': 0.42, // ارتفاع صندوق التمرير (نسبة من الشاشة)
  'editorStoryFrame': '9:16', // إطار القص الافتراضي للقصة
  'editorBg': '#000000', // لون خلفية المحرر الافتراضي
  'editorBlurBgDefault': false, // خلفية ضبابية افتراضياً
  'privacyBlur': 8.0, // قوة ضبابية خلفية قائمة الخصوصية
  // الشريط العلوي (تبويب «الشريط العلوي» في الاستوديو)
  'showRequestsBtn': true,
  'showThemeBtn': true,
  'showSearchBtn': true,
  'requestsBadge': true,
  'topBarOrder': 'requests,theme,search',
  'requestsIcon': 'people',
  'searchIcon': 'search',
  'topIconSize': 28.0,
  'themeStyle': 'pill', // pill = شريحة شمس/قمر | icon = أيقونة
  'themeScale': 1.0,
  'sunColor': '#FFB300',
  'moonColor': '#F3F0FF',
  'dayTrack': '#6EC1FF',
  'nightTrack': '#241F52',
  // أقسام شاشة الطلبات
  'reqTabFollowers': true,
  'reqTabFriends': true,
  // نطاقات البحث الشامل
  'searchTabAll': true,
  'searchTabPeople': true,
  'searchTabCommunities': true,
  'searchTabPosts': true,
  'searchTabKeywords': true,

  // ===================== الإشعارات (لافتة الإشعار + أصواتها) =====================
  'nfEnabled': true, // إظهار لافتة الإشعار الحيّة
  'nfSoundOn': true,
  'nfSound': 'pop', // الصوت الافتراضي لكل الإشعارات
  'nfVolume': 0.8,
  'nfHaptic': true, // اهتزاز خفيف عند وصول إشعار
  'nfSound_like': 'default', // default = الصوت الافتراضي | none | أي صوت
  'nfSound_comment': 'default',
  'nfSound_reply': 'default',
  'nfSound_follow': 'default',
  'nfSound_mention': 'default',
  'nfSound_friendRequest': 'default',
  'nfSound_friendAccept': 'default',
  'nfSound_storyReaction': 'default',
  'nfSound_bawhMatch': 'default',
  'nfPosition': 'top', // top | center | bottom
  'nfOffset': 0.0, // مسافة إضافية عن الحافة
  'nfAnim': 'drop', // drop = قطرة | slide = انزلاق | fade = ظهور
  'nfDuration': 4.0, // ثواني بقاء اللافتة
  'nfColorMode': 'theme', // theme = لون الوضع | surface = لون السطح | custom
  'nfBg': '', // فارغ = تلقائي حسب الوضع
  'nfBgDark': '',
  'nfText': '',
  'nfTextDark': '',
  'nfIconColor': '',
  'nfIconColorDark': '',
  'nfFont': '', // '' = نفس خط التطبيق
  'nfTextSize': 14.0,
  'nfBold': true,
  'nfIconSize': 22.0,
  'nfShowIcon': true,
  'nfIconByType': true, // أيقونة بحسب نوع الإشعار بدل الجرس
  'nfMinHeight': 48.0, // ارتفاع اللافتة
  'nfMaxWidth': 420.0,
  'nfRadius': 26.0,
  'nfBorder': false,
  'nfShadow': true,
  'nfMaxLines': 2.0,
  'nfTapDismiss': true,
  // شاشة الإشعارات (القائمة)
  'nlAvatarRadius': 24.0,
  'nlBadgeSize': 12.0, // أيقونة نوع الإشعار فوق الصورة
  'nlShowBadge': true,
  'nlTitleSize': 14.0,
  'nlSubSize': 13.0,
  'nlShowPreview': true,
  'nlShowTime': true,
  'nlUnreadTint': 16.0, // شدّة تمييز غير المقروء (0 = بلا تمييز)
  'nlRowPadV': 4.0,
  'nlRowPadH': 20.0,
  'nlDivider': false,
  'nlLongPressDelete': true, // ضغط مطوّل على إشعار ← حذفه
  'nlMenuBtn': true, // زر الخيارات أعلى الشاشة (حذف الكل / تعليم كمقروء)
  'cmOwnerDelete': true, // صاحب المنشور يحذف تعليقات الآخرين على منشوره

  // ===================== الملف الشخصي (ملفي + ملف الآخرين) =====================
  'pfCoverHeight': 130.0,
  'pfCoverRadius': 22.0,
  'pfCoverMarginH': 12.0,
  'pfAvatarRadius': 44.0,
  'pfAvatarRing': 4.0, // سماكة الحلقة حول الصورة
  'pfNameSize': 24.0,
  'pfShowHandle': true, // يعمل فقط حين تُفعَّل ميزة اليوزر في features.dart
  'pfShowCounts': true,
  'pfShowFollowing': true,
  'pfShowFollowers': true,
  'pfShowFriends': true,
  'pfCountSize': 16.0,
  'pfCountGap': 18.0,
  'pfShowBio': true,
  'pfBioSize': 16.0,
  'pfShowChips': true,
  'pfShowBirth': true,
  'pfShowJoined': true,
  'pfShowLocation': true,
  'pfChipSize': 13.0,
  'pfBtnShare': true,
  'pfBtnEdit': true,
  'pfBtnMore': true,
  'pfBtnSize': 42.0,
  'pfBtnIconSize': 22.0,
  'pfBtnStyle': 'dark', // dark = شفاف داكن | theme = لون الوضع | light = فاتح
  'pfShowTabs': true,
  'pfTabImages': true, // تبويب «الصور»
  'pfTabAllLabel': 'الكل',
  'pfTabImagesLabel': 'الصور',
  'pfTabsHeight': 44.0,
  'pfTabsPillWidth': 92.0,
  'pfTabsTrack': true, // خلفية الشريط خلف الحبّة
  'pfGridGap': 6.0,
  'pfGridRadius': 12.0,
  'pfActionHeight': 44.0, // ارتفاع أزرار ملف الآخرين (إضافة صديق / متابعة)
  'pfShowMsgBtn': true,
  'pfShowFriendBtn': true,
  'pfGapAfterHeader': 16.0,

  // ===================== الرسائل: القائمة =====================
  'msShowNewBtn': true,
  'msNewIcon': 'edit', // edit | add | chat
  'msAvatarRadius': 26.0,
  'msNameSize': 16.0,
  'msPreviewSize': 14.0,
  'msTimeSize': 11.0,
  'msShowPreview': true,
  'msShowTime': true,
  'msDivider': true,
  'msRowPadV': 4.0,
  'msRowPadH': 20.0,
  'msUnreadBold': true,
  'msUnreadTint': 0.0, // تمييز صف المحادثة غير المقروءة
  'msBadgeColor': '', // فارغ = لون الوضع
  'msBadgeColorDark': '',
  'msBadgeSize': 11.0,
  'msEmptyText': 'لا توجد محادثات بعد',
  // ===================== الرسائل: المحادثة نفسها =====================
  'chBubbleRadius': 18.0,
  'chPadH': 14.0,
  'chPadV': 10.0,
  'chMaxWidth': 0.75, // نسبة من عرض الشاشة
  'chTextSize': 15.0,
  'chLineHeight': 1.4,
  'chBubbleGap': 4.0,
  'chListPad': 16.0,
  'chMineBg': '', // فارغ = لون الوضع
  'chMineBgDark': '',
  'chMineText': '',
  'chMineTextDark': '',
  'chOtherBg': '',
  'chOtherBgDark': '',
  'chOtherText': '',
  'chOtherTextDark': '',
  'chBg': '', // خلفية المحادثة (فارغ = خلفية التطبيق)
  'chBgDark': '',
  'chShowTime': false, // الوقت تحت كل رسالة
  'chTimeSize': 10.0,
  // صور الدردشة وإزاحة علامتي الصح
  'chImgRadius': 12.0,
  'chImgPad': 0.0, // حشو حول الصورة داخل الفقاعة
  'chImgMaxW': 230.0,
  'chImgMaxH': 280.0,
  'chImgMinW': 0.0, // 0 = بلا حد أدنى
  'chImgContain': false, // true = عرض كامل الصورة بدل القص
  'chImgFixedSize': false, // true = كل الصور بنفس العرض والارتفاع الأقصى
  'chImgBorder': 0.0, // سماكة إطار الصورة
  'chImgLoadSize': 160.0, // حجم مكان الصورة أثناء التحميل
  'chImgStripH': 22.0, // ارتفاع شريط الوقت أسفل الصورة
  'chShowAppBarAvatar': true,
  'chAppBarAvatar': 16.0,
  'chInputRadius': 16.0,
  'chInputHint': 'اكتب رسالة...',
  'chInputBg': '', // فارغ = تلقائي
  'chInputBgDark': '',
  'chSendIconSize': 22.0,
  'chSendIconColor': '',
  'chSendIconColorDark': '',
  'chMaxLength': 1000.0,
  'chShowTyping': true,
  'chTypingColor': '',
  'chTypingColorDark': '',
  'chEmptyText': 'ابدأ المحادثة',
  // أصوات الرسائل
  'msgSoundOn': true,
  'msgInSound': 'chime',
  'msgSendSound': 'sent',
  'msgVolume': 0.8,

  // ===================== الحركة (المطاطية + المتابعة) =====================
  'moElastic': 1.0, // قوة المطاطية للحبّات (التنقل / الملف / المتفاعلون)
  'moNavMs': 620.0,
  'moNavPillW': 64.0,
  'moNavPillH': 32.0,
  'moTabMs': 560.0,
  'moFollowMs': 700.0,
  'followText': 'متابعة',
  'followingText': 'أتابع',
  'followStyle': 'tonal', // tonal | outline | filled (حالة «أتابع»)

  // ===================== الأشكال الموحّدة (تتبعها الأزرار والحقول والأوراق) =====================
  'dsRadiusS': 14.0, // صغيرة: الإشعارات المنبثقة والأزرار المحدّدة
  'dsRadiusM': 16.0, // متوسطة: الحقول والأزرار الممتلئة
  'dsRadiusL': 28.0, // كبيرة: الأوراق السفلية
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

  /// لون مخصّص لوضع معيّن (المفتاح + Dark للداكن). الفارغ أو غير الصالح
  /// يعني «تلقائي» فيُعاد [auto].
  Color modeColor(String k, Brightness b, Color auto) {
    final key = b == Brightness.dark ? '${k}Dark' : k;
    final raw = '${ui[key] ?? kUiDefaults[key] ?? ''}'.replaceAll('#', '').trim();
    if (raw.length != 6) return auto;
    final v = int.tryParse(raw, radix: 16);
    return v == null ? auto : Color(0xFF000000 | v);
  }

  /// هل المفتاح (لهذا الوضع) مخصّص يدوياً؟
  bool hasModeColor(String k, bool dark) {
    final key = dark ? '${k}Dark' : k;
    final raw = '${ui[key] ?? kUiDefaults[key] ?? ''}'.replaceAll('#', '').trim();
    return raw.length == 6 && int.tryParse(raw, radix: 16) != null;
  }

  /// ترتيب أزرار الشريط العلوي (يُصلح القيم الناقصة أو غير المعروفة).
  List<String> get topBarOrder {
    final out = <String>[];
    for (final part in str('topBarOrder').split(',')) {
      final k = part.trim();
      if (kTopBarItems.contains(k) && !out.contains(k)) out.add(k);
    }
    for (final k in kTopBarItems) {
      if (!out.contains(k)) out.add(k);
    }
    return out;
  }
  String appName, appNameEn, welcomeTitle, welcomeSubtitle, startText, font, homeStyle;
  Color primary, secondary, background, text;

  /// ألوان الوضع الداكن المستقلة. null = تلقائي (مشتق من ألوان الوضع الفاتح).
  Color? darkPrimary, darkSecondary, darkBackground, darkText;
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
    this.darkPrimary,
    this.darkSecondary,
    this.darkBackground,
    this.darkText,
  }) : ui = ui ?? {};

  // ---- ألوان الوضع الداكن (الفعلية) ----
  Color get autoDarkPrimary => primary == AppColors.violet
      ? AppColors.violetSoft
      : Color.lerp(primary, Colors.white, 0.5)!;
  Color get effDarkPrimary => darkPrimary ?? autoDarkPrimary;
  Color get effDarkSecondary => darkSecondary ?? secondary;
  Color get effDarkBackground => darkBackground ?? AppColors.night;
  Color get effDarkText => darkText ?? const Color(0xFFF2EFFF);

  /// لونا العلامة (الشعار/التدرجات) حسب الوضع الحالي.
  Color brandPrimary(Brightness b) =>
      b == Brightness.dark ? (darkPrimary ?? primary) : primary;
  Color brandSecondary(Brightness b) =>
      b == Brightness.dark ? (darkSecondary ?? secondary) : secondary;

  /// القيم الافتراضية (عدّلها لتناسب أقسام تطبيقك).
  factory AppCfg.defaults() => AppCfg(
        appName: 'نديم',
        appNameEn: 'NADIM',
        welcomeTitle: 'نديم، مجتمعك المثمر',
        welcomeSubtitle: 'تواصل، شارك، وابنِ دائرتك بأسلوب عصري يشبهك.',
        startText: 'ابدأ الآن',
        font: AppFonts.plexKey,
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
        if (darkPrimary != null) 'darkPrimary': _hex(darkPrimary!),
        if (darkSecondary != null) 'darkSecondary': _hex(darkSecondary!),
        if (darkBackground != null) 'darkBackground': _hex(darkBackground!),
        if (darkText != null) 'darkText': _hex(darkText!),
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

    Color? colOrNull(String k) {
      final v = int.tryParse('${j[k] ?? ''}'.replaceAll('#', ''), radix: 16);
      return v == null ? null : Color(0xFF000000 | v);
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
      darkPrimary: colOrNull('darkPrimary'),
      darkSecondary: colOrNull('darkSecondary'),
      darkBackground: colOrNull('darkBackground'),
      darkText: colOrNull('darkText'),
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
    final fam = AppFonts.embeddedFamily(font);
    return ThemeData(
      useMaterial3: true,
      fontFamily: fam,
      colorScheme: ColorScheme.fromSeed(
        seedColor: primary,
        primary: primary,
        secondary: secondary,
      ),
      scaffoldBackgroundColor: background,
      textTheme: AppFonts.textTheme(font, ThemeData.light().textTheme)
          .apply(bodyColor: text, displayColor: text)
          .apply(fontSizeFactor: bodySize / 14),
      appBarTheme: AppBarTheme(
        backgroundColor: primary,
        foregroundColor: Colors.white,
        titleTextStyle: AppFonts.style(
          font,
          TextStyle(
            fontSize: titleSize,
            fontWeight: FontWeight.bold,
            color: Colors.white,
          ),
        ),
      ),
    );
  }
}

// ------------------------- أدوات مساعدة -------------------------

/// يعيد بناء الواجهة كلما تغيّر التصميم في الاستوديو.
class StudioBuilder extends StatelessWidget {
  const StudioBuilder({super.key, required this.builder});

  final Widget Function(BuildContext context, AppCfg cfg) builder;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<AppCfg>(
        valueListenable: AppStudio.config,
        builder: (ctx, c, _) => builder(ctx, c),
      );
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
    Navigator.of(ctx, rootNavigator: true).push(
      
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
              onPressed: () => Navigator.of(context, rootNavigator: true).push(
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
                  AppIcon(kIcons[s.icon] ?? Icons.star,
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
                  leading: AppIcon(kIcons[s.icon] ?? Icons.star,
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
        length: 14,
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
              const TabBar(isScrollable: true, tabs: [
                Tab(text: 'الألوان'),
                Tab(text: 'الخطوط'),
                Tab(text: 'الشعار'),
                Tab(text: 'الشريط العلوي'),
                Tab(text: 'الأيقونات'),
                Tab(text: 'المنشور'),
                Tab(text: 'القصص والمحرر'),
                Tab(text: 'الأقسام'),
                Tab(text: 'الرئيسية'),
                Tab(text: 'الواجهة'),
                Tab(text: 'الإشعارات'),
                Tab(text: 'الملف الشخصي'),
                Tab(text: 'الرسائل'),
                Tab(text: 'الحركة'),
              ]),
              Expanded(
                child: TabBarView(children: [
                  _ColorsTab(c),
                  _FontsTab(c),
                  _LogoTab(c),
                  _TopBarTab(c),
                  IconsTab(c),
                  _PostTab(c),
                  _StoryTab(c),
                  _SectionsTab(c),
                  _HomeTab(c),
                  _UiTab(c),
                  _NotifTab(c),
                  _ProfileSettingsTab(c),
                  _MessagesTab(c),
                  _MotionTab(c),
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
class _ColorsTab extends StatefulWidget {
  final AppCfg c;
  const _ColorsTab(this.c);
  @override
  State<_ColorsTab> createState() => _ColorsTabState();
}

class _ColorsTabState extends State<_ColorsTab> {
  static const _labels = [
    'اللون الأساسي',
    'اللون الثانوي',
    'الخلفية',
    'لون النص',
  ];
  static const _palette = [
    0xFF6A3DF0, 0xFFFF4F8B, 0xFF1565C0, 0xFF00897B, 0xFF2E7D32,
    0xFFEF6C00, 0xFFC62828, 0xFF37474F, 0xFF000000, 0xFFFFFFFF,
    0xFFFAF7F2, 0xFF17142B, 0xFF0E0C1B, 0xFFF2EFFF,
  ];

  int _sel = 0;
  int _rev = 0; // يتغير عند التحريك/الاختيار ليُحدّث حقل HEX

  /// أي وضع نعدّل ألوانه الآن: الفاتح أم الداكن (لكل وضع ألوان مستقلة).
  bool _dark = ThemeController.mode.value == ThemeMode.dark;
  HSVColor _hsv = HSVColor.fromColor(const Color(0xFF6A3DF0));

  Color _get(AppCfg c, int i) => _dark
      ? [c.effDarkPrimary, c.effDarkSecondary, c.effDarkBackground,
          c.effDarkText][i]
      : [c.primary, c.secondary, c.background, c.text][i];

  void _set(int i, Color v) => AppStudio.update((x) {
        if (_dark) {
          switch (i) {
            case 0:
              x.darkPrimary = v;
            case 1:
              x.darkSecondary = v;
            case 2:
              x.darkBackground = v;
            default:
              x.darkText = v;
          }
          return;
        }
        switch (i) {
          case 0:
            x.primary = v;
          case 1:
            x.secondary = v;
          case 2:
            x.background = v;
          default:
            x.text = v;
        }
      });

  @override
  Widget build(BuildContext context) {
    final c = widget.c;
    final cur = _get(c, _sel);
    // إن تغيّر اللون من خارج العجلة (HEX/لوحة جاهزة) نعيد حساب HSV
    if (_hsv.toColor().value != cur.value) _hsv = HSVColor.fromColor(cur);

    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        const Text('المظهر', style: TextStyle(fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        ValueListenableBuilder<ThemeMode>(
          valueListenable: ThemeController.mode,
          builder: (_, m, __) => SegmentedButton<ThemeMode>(
            showSelectedIcon: false,
            segments: [
              for (final t in ThemeMode.values)
                ButtonSegment(
                  value: t,
                  label: Text(ThemeController.label(t)),
                  icon: Icon(ThemeController.icon(t)),
                ),
            ],
            selected: {m},
            onSelectionChanged: (s) => ThemeController.set(s.first),
          ),
        ),
        const SizedBox(height: 22),
        const Text('ألوان أي وضع تريد تخصيصها؟',
            style: TextStyle(fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        SegmentedButton<bool>(
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(
                value: false,
                label: Text('الوضع الفاتح'),
                icon: Icon(Icons.light_mode_rounded)),
            ButtonSegment(
                value: true,
                label: Text('الوضع الداكن'),
                icon: Icon(Icons.dark_mode_rounded)),
          ],
          selected: {_dark},
          onSelectionChanged: (v) {
            setState(() {
              _dark = v.first;
              _rev++;
            });
            // نُبدّل مظهر التطبيق ليظهر أثر التعديل مباشرة
            ThemeController.set(_dark ? ThemeMode.dark : ThemeMode.light);
          },
        ),
        if (_dark &&
            (c.darkPrimary != null ||
                c.darkSecondary != null ||
                c.darkBackground != null ||
                c.darkText != null))
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              onPressed: () {
                AppStudio.update((x) {
                  x.darkPrimary = null;
                  x.darkSecondary = null;
                  x.darkBackground = null;
                  x.darkText = null;
                });
                setState(() => _rev++);
              },
              icon: const Icon(Icons.restart_alt_rounded, size: 18),
              label: const Text('إرجاع ألوان الوضع الداكن للتلقائي'),
            ),
          ),
        const SizedBox(height: 14),
        Text(
            _dark
                ? 'اختر اللون ثم حرّك العجلة (الوضع الداكن)'
                : 'اختر اللون ثم حرّك العجلة (الوضع الفاتح)',
            style: const TextStyle(fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (var i = 0; i < _labels.length; i++)
              ChoiceChip(
                avatar: CircleAvatar(
                  radius: 9,
                  backgroundColor: _get(c, i),
                  child: Container(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.black26),
                    ),
                  ),
                ),
                label: Text(_labels[i]),
                selected: _sel == i,
                onSelected: (_) => setState(() {
                  _sel = i;
                  _rev++;
                }),
              ),
          ],
        ),
        const SizedBox(height: 16),
        Center(
          child: ColorWheel(
            hsv: _hsv,
            size: 240,
            onChanged: (h) {
              setState(() {
                _hsv = h;
                _rev++;
              });
              _set(_sel, h.toColor());
            },
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            const Icon(Icons.brightness_low, size: 20),
            Expanded(
              child: Slider(
                value: _hsv.value,
                onChanged: (v) {
                  final h = _hsv.withValue(v);
                  setState(() {
                    _hsv = h;
                    _rev++;
                  });
                  _set(_sel, h.toColor());
                },
              ),
            ),
            const Icon(Icons.brightness_high, size: 20),
          ],
        ),
        TextFormField(
          key: ValueKey('hex-$_sel-$_rev'),
          initialValue: AppCfg._hex(cur).substring(1),
          textDirection: TextDirection.ltr,
          maxLength: 6,
          decoration: const InputDecoration(
              prefixText: '#', labelText: 'كود اللون (HEX)', counterText: ''),
          onChanged: (t) {
            final v = int.tryParse(t, radix: 16);
            if (t.length == 6 && v != null) {
              _set(_sel, Color(0xFF000000 | v));
            }
          },
        ),
        const SizedBox(height: 16),
        const Text('ألوان جاهزة'),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final v in _palette)
              GestureDetector(
                onTap: () {
                  setState(() => _rev++);
                  _set(_sel, Color(v));
                },
                child: Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: Color(v),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: cur.value == v ? Colors.orange : Colors.black26,
                      width: cur.value == v ? 3 : 1,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

/// عجلة ألوان حقيقية: الزاوية = درجة اللون (Hue)، والبعد عن المركز = التشبّع.
class ColorWheel extends StatelessWidget {
  final HSVColor hsv;
  final ValueChanged<HSVColor> onChanged;
  final double size;
  const ColorWheel({
    super.key,
    required this.hsv,
    required this.onChanged,
    this.size = 240,
  });

  void _update(Offset p) {
    final r = size / 2;
    final d = p - Offset(r, r);
    var hue = math.atan2(d.dy, d.dx) * 180 / math.pi;
    if (hue < 0) hue += 360;
    final sat = (d.distance / r).clamp(0.0, 1.0);
    onChanged(hsv.withHue(hue % 360).withSaturation(sat));
  }

  @override
  Widget build(BuildContext context) => SizedBox(
        width: size,
        height: size,
        child: GestureDetector(
          onPanDown: (d) => _update(d.localPosition),
          onPanUpdate: (d) => _update(d.localPosition),
          child: CustomPaint(painter: _WheelPainter(hsv)),
        ),
      );
}

class _WheelPainter extends CustomPainter {
  final HSVColor hsv;
  _WheelPainter(this.hsv);

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final center = rect.center;
    final radius = size.width / 2;

    // درجات اللون حول الدائرة
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..shader = SweepGradient(colors: [
          for (var h = 0; h <= 360; h += 30)
            HSVColor.fromAHSV(1, h.toDouble() % 360, 1, 1).toColor(),
        ]).createShader(rect),
    );
    // التشبّع: أبيض في المركز يتلاشى نحو الحافة
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..shader = RadialGradient(
          colors: [Colors.white, Colors.white.withAlpha(0)],
        ).createShader(Rect.fromCircle(center: center, radius: radius)),
    );
    // السطوع: تعتيم بحسب القيمة
    canvas.drawCircle(
      center,
      radius,
      Paint()..color = Colors.black.withAlpha(((1 - hsv.value) * 255).round()),
    );
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = Colors.black26,
    );

    // المؤشر القابل للتحريك
    final a = hsv.hue * math.pi / 180;
    final pos = center +
        Offset(math.cos(a), math.sin(a)) * (hsv.saturation * radius);
    canvas.drawCircle(
        pos, 15, Paint()..color = Colors.black.withAlpha(60)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3));
    canvas.drawCircle(pos, 13, Paint()..color = Colors.white);
    canvas.drawCircle(pos, 10, Paint()..color = hsv.toColor());
  }

  @override
  bool shouldRepaint(_WheelPainter old) => old.hsv != hsv;
}

// --- الخطوط ---
class _FontsTab extends StatelessWidget {
  final AppCfg c;
  const _FontsTab(this.c);
  @override
  Widget build(BuildContext context) {
    final cur = AppFonts.normalize(c.font);
    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        const Text('مكتبة الخطوط',
            style: TextStyle(fontWeight: FontWeight.bold)),
        const SizedBox(height: 4),
        const Text(
          'IBM Plex Sans Arabic مُضمَّن داخل التطبيق بترخيص SIL OFL، '
          'ويُطبَّق الخط المختار على جميع الواجهات.',
          style: TextStyle(fontSize: 12),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: AppFonts.library
              .map((f) => ChoiceChip(
                    label: Text(f.label),
                    selected: cur == f.key,
                    onSelected: (_) => AppStudio.update((x) => x.font = f.key),
                  ))
              .toList(),
        ),
        const SizedBox(height: 14),
        for (final w in const [300, 400, 500, 600, 700])
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Text(
              'تجربة الخط بوزن $w  Aa 123',
              style: AppFonts.style(
                cur,
                TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.values[w ~/ 100 - 1],
                ),
              ),
            ),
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
}

// --- الشعار (قائمة مستقلة) ---
class _LogoTab extends StatelessWidget {
  final AppCfg c;
  const _LogoTab(this.c);

  static const _keys = [
    'logoScale', 'logoDx', 'logoDy', 'logoNameFont',
    'logoNameScale', 'logoNameDx', 'logoNameDy',
    'logoCustomColors', 'logoBgA', 'logoBgB', 'logoLetterColor',
    'logoNameColor', 'logoSubColor', 'logoDarkBgA', 'logoDarkBgB',
    'logoDarkLetterColor', 'logoDarkNameColor', 'logoDarkSubColor',
  ];

  Widget _slider(String label, String k, double min, double max,
      {String unit = ''}) {
    final v = c.dbl(k).clamp(min, max).toDouble();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('$label: ${v.toStringAsFixed(unit == '×' ? 2 : 0)}$unit'),
        Slider(
          value: v,
          min: min,
          max: max,
          onChanged: (x) => AppStudio.update((u) => u.ui[k] = x),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final nameFont = c.str('logoNameFont');
    Widget box(Widget child, {Gradient? g, Color? color}) => Expanded(
          child: Container(
            height: 150,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              gradient: g,
              color: color,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.black12),
            ),
            child: child,
          ),
        );
    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        Row(
          children: [
            box(const AppLogo(size: 54, light: true),
                g: LinearGradient(colors: [c.primary, c.secondary])),
            const SizedBox(width: 10),
            box(const AppLogo(size: 54), color: c.background),
          ],
        ),
        const SizedBox(height: 4),
        const Text(
          'تنطبق هذه الإعدادات على الشعار في كل الواجهات '
          '(الترحيب، تسجيل الدخول، الرئيسية).',
          style: TextStyle(fontSize: 12),
        ),
        const SizedBox(height: 14),
        const Text('الشعار (الأيقونة)',
            style: TextStyle(fontWeight: FontWeight.bold)),
        _slider('الحجم', 'logoScale', 0.5, 2.0, unit: '×'),
        _slider('الموضع أفقياً (يسار/يمين)', 'logoDx', -80, 80),
        _slider('الموضع عمودياً (أعلى/أسفل)', 'logoDy', -60, 60),
        const Divider(height: 28),
        const Text('اسم الشعار',
            style: TextStyle(fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            ChoiceChip(
              label: const Text('مثل خط التطبيق'),
              selected: nameFont.isEmpty,
              onSelected: (_) =>
                  AppStudio.update((x) => x.ui['logoNameFont'] = ''),
            ),
            for (final f in AppFonts.library)
              ChoiceChip(
                label: Text(f.label),
                selected: nameFont == f.key,
                onSelected: (_) =>
                    AppStudio.update((x) => x.ui['logoNameFont'] = f.key),
              ),
          ],
        ),
        _slider('حجم الاسم', 'logoNameScale', 0.5, 2.0, unit: '×'),
        _slider('الموضع أفقياً (يسار/يمين)', 'logoNameDx', -80, 80),
        _slider('الموضع عمودياً (أعلى/أسفل)', 'logoNameDy', -40, 40),
        const Divider(height: 28),
        const Text('ألوان الشعار',
            style: TextStyle(fontWeight: FontWeight.bold)),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('ألوان مستقلة للشعار'),
          subtitle: const Text('عند التفعيل لا يتأثر الشعار بألوان التطبيق'),
          value: c.flag('logoCustomColors'),
          onChanged: (v) =>
              AppStudio.update((x) => x.ui['logoCustomColors'] = v),
        ),
        if (c.flag('logoCustomColors')) ...[
          const Text('الوضع الفاتح',
              style: TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          _LogoColorPick(c, 'logoBgA', 'خلفية الأيقونة (بداية التدرج)'),
          _LogoColorPick(c, 'logoBgB', 'خلفية الأيقونة (نهاية التدرج)'),
          _LogoColorPick(c, 'logoLetterColor', 'لون الحرف'),
          _LogoColorPick(c, 'logoNameColor', 'لون الاسم'),
          _LogoColorPick(c, 'logoSubColor', 'لون الاسم الإنجليزي'),
          const Divider(height: 24),
          const Text('الوضع الداكن',
              style: TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          _LogoColorPick(c, 'logoDarkBgA', 'خلفية الأيقونة (بداية التدرج)'),
          _LogoColorPick(c, 'logoDarkBgB', 'خلفية الأيقونة (نهاية التدرج)'),
          _LogoColorPick(c, 'logoDarkLetterColor', 'لون الحرف'),
          _LogoColorPick(c, 'logoDarkNameColor', 'لون الاسم'),
          _LogoColorPick(c, 'logoDarkSubColor', 'لون الاسم الإنجليزي'),
        ],
        const SizedBox(height: 8),
        OutlinedButton.icon(
          icon: const Icon(Icons.restore),
          label: const Text('إعادة ضبط الشعار'),
          onPressed: () => AppStudio.update((x) {
            for (final k in _keys) {
              x.ui.remove(k);
            }
          }),
        ),
      ],
    );
  }
}

/// اختيار لون للشعار: ألوان جاهزة + إدخال HEX يدوي.
class _LogoColorPick extends StatelessWidget {
  final AppCfg c;
  final String k, label;
  const _LogoColorPick(this.c, this.k, this.label);

  static const _palette = [
    '#6A3DF0', '#FF4F8B', '#B9A3FF', '#FFB300', '#291B17', '#3C504A',
    '#17142B', '#F2EFFF', '#FFFFFF', '#000000', '#4C6FFF', '#2E7D32',
  ];

  @override
  Widget build(BuildContext context) {
    final cur = c.str(k);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (final h in _palette)
                GestureDetector(
                  onTap: () => AppStudio.update((x) => x.ui[k] = h),
                  child: Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      color: Color(
                          0xFF000000 | int.parse(h.substring(1), radix: 16)),
                      shape: BoxShape.circle,
                      border: Border.all(
                        width: 3,
                        color: cur.toLowerCase() == h.toLowerCase()
                            ? Colors.black
                            : Colors.black26,
                      ),
                    ),
                  ),
                ),
              SizedBox(
                width: 96,
                child: TextFormField(
                  key: ValueKey('$k$cur'),
                  initialValue: cur,
                  maxLength: 7,
                  textDirection: TextDirection.ltr,
                  decoration: const InputDecoration(
                    isDense: true,
                    counterText: '',
                    labelText: 'HEX',
                  ),
                  onFieldSubmitted: (v) {
                    final t = v.startsWith('#') ? v : '#$v';
                    if (RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(t)) {
                      AppStudio.update((x) => x.ui[k] = t.toUpperCase());
                    }
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// --- القصص والمحرر ---
class _StoryTab extends StatelessWidget {
  final AppCfg c;
  const _StoryTab(this.c);

  static const _keys = [
    'storyMoreLines', 'storyMoreLinesImg', 'storyTextSize',
    'storyTextSizeImg', 'storyExpandedHeight', 'editorStoryFrame',
    'editorBg', 'editorBlurBgDefault', 'privacyBlur',
  ];

  Widget _slider(String label, String k, double min, double max,
      {int digits = 0, int? div}) {
    final v = c.dbl(k).clamp(min, max).toDouble();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('$label: ${v.toStringAsFixed(digits)}'),
        Slider(
          value: v,
          min: min,
          max: max,
          divisions: div,
          onChanged: (x) => AppStudio.update((u) => u.ui[k] = x),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final frame = c.str('editorStoryFrame');
    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        const Text('نص القصة («عرض المزيد»)',
            style: TextStyle(fontWeight: FontWeight.bold)),
        const Text(
          'النص الطويل يتمدّد في مكانه ويُمرَّر داخل صندوق بدل الشاشة المنبثقة.',
          style: TextStyle(fontSize: 12),
        ),
        _slider('أسطر قبل «عرض المزيد» (نص فقط)', 'storyMoreLines', 3, 14,
            div: 11),
        _slider('أسطر قبل «عرض المزيد» (مع صورة)', 'storyMoreLinesImg', 2, 8,
            div: 6),
        _slider('حجم الخط (نص فقط)', 'storyTextSize', 16, 40, div: 24),
        _slider('حجم الخط (مع صورة)', 'storyTextSizeImg', 12, 28, div: 16),
        _slider('ارتفاع صندوق التمرير', 'storyExpandedHeight', 0.25, 0.7,
            digits: 2),
        const Divider(height: 28),
        const Text('محرر الصور (قصة + منشور)',
            style: TextStyle(fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        const Text('إطار القص الافتراضي للقصة'),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          children: [
            for (final e in const {
              'original': 'الأصلي',
              '1:1': '1:1',
              '4:5': '4:5',
              '16:9': '16:9',
              '9:16': '9:16',
            }.entries)
              ChoiceChip(
                label: Text(e.value),
                selected: frame == e.key,
                onSelected: (_) =>
                    AppStudio.update((x) => x.ui['editorStoryFrame'] = e.key),
              ),
          ],
        ),
        const SizedBox(height: 12),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('خلفية ضبابية افتراضياً'),
          value: c.flag('editorBlurBgDefault'),
          onChanged: (v) =>
              AppStudio.update((x) => x.ui['editorBlurBgDefault'] = v),
        ),
        _Swatches(c, 'editorBg', 'لون خلفية المحرر الافتراضي',
            ['#000000', '#FFFFFF', '#1A1A1A', '#6A3DF0', '#FF4F8B', '#291B17']),
        const Divider(height: 28),
        const Text('قائمة الخصوصية (للجميع / الأصدقاء)',
            style: TextStyle(fontWeight: FontWeight.bold)),
        _slider('قوة ضبابية الخلفية', 'privacyBlur', 0, 20, div: 20),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          icon: const Icon(Icons.restore),
          label: const Text('إعادة ضبط القصص والمحرر'),
          onPressed: () => AppStudio.update((x) {
            for (final k in _keys) {
              x.ui.remove(k);
            }
          }),
        ),
      ],
    );
  }
}

// --- الشريط العلوي (الطلبات + المظهر + البحث) ---
class _TopBarTab extends StatelessWidget {
  final AppCfg c;
  const _TopBarTab(this.c);

  static const _flagOf = {
    'requests': 'showRequestsBtn',
    'theme': 'showThemeBtn',
    'search': 'showSearchBtn',
  };
  static const _labelOf = {
    'requests': 'زر الطلبات',
    'theme': 'زر المظهر (شمس / قمر)',
    'search': 'زر البحث الشامل',
  };
  static const _iconOf = {
    'requests': Icons.people_outline_rounded,
    'theme': Icons.brightness_6_rounded,
    'search': Icons.search_rounded,
  };
  static const _requestTabs = [
    ['reqTabFollowers', 'قسم المتابعات (رد المتابعة)'],
    ['reqTabFriends', 'قسم طلبات الصداقة (قبول / رفض)'],
  ];
  static const _searchTabs = [
    ['searchTabAll', 'الكل'],
    ['searchTabPeople', 'الأشخاص'],
    ['searchTabCommunities', 'المجتمعات'],
    ['searchTabPosts', 'المنشورات'],
    ['searchTabKeywords', 'الكلمات المفتاحية'],
  ];
  static const _keys = [
    'showRequestsBtn', 'showThemeBtn', 'showSearchBtn', 'requestsBadge',
    'topBarOrder', 'requestsIcon', 'searchIcon', 'topIconSize',
    'themeStyle', 'themeScale', 'sunColor', 'moonColor', 'dayTrack',
    'nightTrack', 'reqTabFollowers', 'reqTabFriends', 'searchTabAll',
    'searchTabPeople', 'searchTabCommunities', 'searchTabPosts',
    'searchTabKeywords',
  ];

  Widget _preview(BuildContext context) {
    final size = c.dbl('topIconSize');
    const pad = EdgeInsets.all(8);
    final items = <Widget>[];
    for (final id in c.topBarOrder) {
      if (!c.flag(_flagOf[id]!)) continue;
      switch (id) {
        case 'requests':
          items.add(Padding(
            padding: pad,
            child: Badge(
              isLabelVisible: c.flag('requestsBadge'),
              label: const Text('٢'),
              child: AppIcon(
                  kRequestIcons[c.str('requestsIcon')] ??
                      Icons.people_outline_rounded,
                  size: size),
            ),
          ));
        case 'theme':
          items.add(ThemeToggle(cfg: c));
        case 'search':
          items.add(Padding(
            padding: pad,
            child: AppIcon(
                kSearchIcons[c.str('searchIcon')] ?? Icons.search_rounded,
                size: size),
          ));
      }
    }
    items.add(Padding(
      padding: pad,
      child: AppIcon(Icons.notifications_none_rounded, size: size),
    ));
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 6),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        border: Border.all(color: Colors.black12),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: items,
      ),
    );
  }

  Widget _flags(List<List<String>> flags) => Column(
        children: [
          for (final f in flags)
            SwitchListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              title: Text(f[1]),
              value: c.flag(f[0]),
              onChanged: (v) => AppStudio.update((x) => x.ui[f[0]] = v),
            ),
        ],
      );

  @override
  Widget build(BuildContext context) {
    final order = c.topBarOrder;
    final themeStyle = c.str('themeStyle') == 'icon' ? 'icon' : 'pill';
    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        _preview(context),
        const SizedBox(height: 4),
        const Text(
          'معاينة مباشرة. اضغط زر المظهر لتجربة الحالتين. '
          'التعديلات تنطبق على الشريط العلوي في الصفحة الرئيسية.',
          style: TextStyle(fontSize: 12),
        ),
        const SizedBox(height: 14),
        const Text('الأزرار (الترتيب والإظهار)',
            style: TextStyle(fontWeight: FontWeight.bold)),
        const SizedBox(height: 6),
        ReorderableListView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          buildDefaultDragHandles: false,
          itemCount: order.length,
          onReorder: (o, n) => AppStudio.update((x) {
            final list = x.topBarOrder;
            if (n > o) n--;
            list.insert(n, list.removeAt(o));
            x.ui['topBarOrder'] = list.join(',');
          }),
          itemBuilder: (_, i) {
            final id = order[i];
            return Card(
              key: ValueKey(id),
              child: ListTile(
                dense: true,
                leading: Icon(_iconOf[id]),
                title: Text(_labelOf[id]!),
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  Switch(
                    value: c.flag(_flagOf[id]!),
                    onChanged: (v) =>
                        AppStudio.update((x) => x.ui[_flagOf[id]!] = v),
                  ),
                  ReorderableDragStartListener(
                      index: i, child: const Icon(Icons.drag_handle)),
                ]),
              ),
            );
          },
        ),
        Text('حجم الأيقونات: ${c.dbl('topIconSize').toStringAsFixed(0)}'),
        Slider(
          value: c.dbl('topIconSize').clamp(20.0, 36.0).toDouble(),
          min: 20,
          max: 36,
          divisions: 16,
          onChanged: (v) => AppStudio.update((x) => x.ui['topIconSize'] = v),
        ),
        const Divider(height: 28),
        const Text('أيقونة الطلبات',
            style: TextStyle(fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final e in kRequestIcons.entries)
              ChoiceChip(
                label: AppIcon(e.value, size: 20),
                selected: c.str('requestsIcon') == e.key,
                onSelected: (_) =>
                    AppStudio.update((x) => x.ui['requestsIcon'] = e.key),
              ),
          ],
        ),
        SwitchListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          title: const Text('عدّاد الطلبات الجديدة'),
          value: c.flag('requestsBadge'),
          onChanged: (v) => AppStudio.update((x) => x.ui['requestsBadge'] = v),
        ),
        const SizedBox(height: 6),
        const Text('أقسام شاشة الطلبات',
            style: TextStyle(fontWeight: FontWeight.bold)),
        _flags(_requestTabs),
        const Divider(height: 28),
        const Text('زر المظهر',
            style: TextStyle(fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        SegmentedButton<String>(
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(
                value: 'pill',
                label: Text('شمس / قمر'),
                icon: Icon(Icons.toggle_on_outlined)),
            ButtonSegment(
                value: 'icon',
                label: Text('أيقونة'),
                icon: Icon(Icons.wb_sunny_outlined)),
          ],
          selected: {themeStyle},
          onSelectionChanged: (s) =>
              AppStudio.update((x) => x.ui['themeStyle'] = s.first),
        ),
        const SizedBox(height: 8),
        Text('حجم الزر: ${c.dbl('themeScale').toStringAsFixed(2)}×'),
        Slider(
          value: c.dbl('themeScale').clamp(0.8, 1.4).toDouble(),
          min: 0.8,
          max: 1.4,
          onChanged: (v) => AppStudio.update((x) => x.ui['themeScale'] = v),
        ),
        _Swatches(c, 'sunColor', 'لون الشمس',
            ['#FFB300', '#FF9800', '#FFC93C', '#FF7043', '#FFD54F']),
        _Swatches(c, 'moonColor', 'لون القمر',
            ['#F3F0FF', '#E0E0E0', '#FFF3C4', '#B9A3FF', '#CFD8DC']),
        if (themeStyle == 'pill') ...[
          _Swatches(c, 'dayTrack', 'خلفية النهار',
              ['#6EC1FF', '#4FC3F7', '#81D4FA', '#FFCC80', '#A5D6A7']),
          _Swatches(c, 'nightTrack', 'خلفية الليل',
              ['#241F52', '#0E0C1B', '#1A237E', '#311B92', '#263238']),
        ],
        const Divider(height: 20),
        const Text('أيقونة البحث',
            style: TextStyle(fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final e in kSearchIcons.entries)
              ChoiceChip(
                label: AppIcon(e.value, size: 20),
                selected: c.str('searchIcon') == e.key,
                onSelected: (_) =>
                    AppStudio.update((x) => x.ui['searchIcon'] = e.key),
              ),
          ],
        ),
        const SizedBox(height: 10),
        const Text('نطاقات البحث',
            style: TextStyle(fontWeight: FontWeight.bold)),
        _flags(_searchTabs),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          icon: const Icon(Icons.restore),
          label: const Text('إعادة ضبط الشريط العلوي'),
          onPressed: () => AppStudio.update((x) {
            for (final k in _keys) {
              x.ui.remove(k);
            }
          }),
        ),
      ],
    );
  }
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
                            label: AppIcon(e.value, size: 20),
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
              leading: AppIcon(kIcons[s.icon] ?? Icons.star),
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
    'الأرقام': [
      ['latinDigits', 'أرقام إنكليزية (1 2 3) بدل العربية (١ ٢ ٣)'],
    ],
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
      ['postDivider', 'خط فاصل بين المنشورات (غير المسطّح)'],
      ['postAvatar', 'صورة الملف الشخصي'],
      ['postAvatarSeparate', 'صورة الملف منفصلة عن الفقاعة'],
      ['postHandle', 'المعرّف @'],
      ['postTime', 'وقت النشر'],
      ['postMore', 'زر الخيارات'],
      ['postLike', 'زر الإعجاب'],
      ['postComment', 'زر التعليق'],
      ['postShare', 'زر المشاركة'],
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
            title: const Text('صورة افتراضية موحّدة لمن بلا صورة'),
            subtitle: const Text('تتقدّم على الخيارين التاليين'),
            value: c.flag('avatarDefaultImage'),
            onChanged: (v) =>
                AppStudio.update((x) => x.ui['avatarDefaultImage'] = v),
          ),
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
          const Text(
              'شكل المنشور (الاستدارة، الحجم، المسافات): تبويب «المنشور».',
              style: TextStyle(fontSize: 12)),
        ],
      );
}

// --- شكل المنشور ---
class _UiSlider extends StatelessWidget {
  final AppCfg c;
  final String k, label;
  final double min, max;
  final int? divisions;
  final int decimals;
  final String unit;
  const _UiSlider(this.c, this.k, this.label, this.min, this.max,
      {this.divisions, this.decimals = 0, this.unit = ''});

  @override
  Widget build(BuildContext context) {
    final v = c.dbl(k).clamp(min, max).toDouble();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('$label: ${v.toStringAsFixed(decimals)}$unit'),
        Slider(
          value: v,
          min: min,
          max: max,
          divisions: divisions,
          onChanged: (x) => AppStudio.update((u) => u.ui[k] = x),
        ),
      ],
    );
  }
}

class _PostTab extends StatelessWidget {
  final AppCfg c;
  const _PostTab(this.c);

  static const _keys = [
    'postFlat', 'postDivider', 'postBorder', 'postShadow', 'postRadius',
    'postMarginH', 'postGap', 'postPadH', 'postPadTop', 'postPadBottom',
    'postBorderWidth', 'postTextScale', 'postAvatarSize',
    'postActionIconSize', 'postImageRadius',
  ];

  Widget _switch(String k, String label) => SwitchListTile(
        dense: true,
        contentPadding: EdgeInsets.zero,
        title: Text(label),
        value: c.flag(k),
        onChanged: (v) => AppStudio.update((x) => x.ui[k] = v),
      );

  Widget _title(String t) => Padding(
        padding: const EdgeInsets.only(top: 14, bottom: 4),
        child: Text(t, style: const TextStyle(fontWeight: FontWeight.bold)),
      );

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    const author = AppUser(
      id: 'studio-demo',
      name: 'سارة العتيبي',
      handle: 'sara',
      colorValue: 0xFFE0457B,
    );
    final posts = [
      Post(
        id: 'studio-demo-1',
        author: author,
        text: 'بدأت اليوم أول خطوة في مشروعي الذي أحلم به منذ سنتين 🌱',
        createdAt: now.subtract(const Duration(minutes: 12)),
        likes: 248,
        comments: 31,
      ),
      Post(
        id: 'studio-demo-2',
        author: author,
        text: 'قهوة الصباح، دفتر الملاحظات، وخطة اليوم ☕',
        createdAt: now.subtract(const Duration(hours: 3)),
        likes: 87,
        comments: 9,
        myReaction: 'heart',
      ),
    ];
    final flat = c.flag('postFlat');
    Widget gap() {
      if (flat) return const SizedBox.shrink();
      if (!c.flag('postDivider')) return SizedBox(height: c.dbl('postGap'));
      return Padding(
        padding: EdgeInsets.symmetric(vertical: c.dbl('postGap') / 2),
        child: const Divider(height: 1, thickness: 1),
      );
    }

    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: Theme.of(context).scaffoldBackgroundColor,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.black12),
          ),
          child: Column(
            children: [
              IgnorePointer(child: PostCard(post: posts[0], onReact: (_, __) {})),
              gap(),
              IgnorePointer(child: PostCard(post: posts[1], onReact: (_, __) {})),
            ],
          ),
        ),
        const SizedBox(height: 4),
        const Text('معاينة مباشرة بنفس شكل المنشورات في الصفحة الرئيسية.',
            style: TextStyle(fontSize: 12)),
        _title('النمط'),
        _switch('postFlat', 'نمط مسطّح (بلا فقاعة)'),
        if (flat)
          const Text(
            'في النمط المسطّح لا تنطبق: الاستدارة، المسافة الجانبية، '
            'المسافة بين المنشورات، الظل.',
            style: TextStyle(fontSize: 12),
          ),
        _switch('postBorder', 'إطار حول المنشور'),
        _switch('postShadow', 'ظل خفيف'),
        _switch('postDivider', 'خط فاصل بين المنشورات (بدل الفراغ)'),
        _title('الحواف'),
        _UiSlider(c, 'postRadius', 'استدارة حواف المنشور', 0, 48,
            divisions: 24),
        _UiSlider(c, 'postBorderWidth', 'سمك الإطار', 0.5, 4,
            divisions: 7, decimals: 1),
        _UiSlider(c, 'postImageRadius', 'استدارة صورة المنشور', 0, 40,
            divisions: 20),
        _title('الحجم'),
        _UiSlider(c, 'postTextScale', 'حجم نص المنشور', 0.8, 1.4,
            divisions: 12, decimals: 2, unit: '×'),
        _UiSlider(c, 'postAvatarSize', 'حجم صورة الناشر', 14, 34,
            divisions: 20),
        _UiSlider(
            c, 'postActionIconSize', 'حجم أيقونات الإعجاب والتعليق', 16, 32,
            divisions: 16),
        _title('المسافات'),
        _UiSlider(c, 'postMarginH', 'المسافة الجانبية حول المنشور', 0, 32,
            divisions: 16),
        _UiSlider(c, 'postGap', 'المسافة بين المنشورات', 0, 40,
            divisions: 20),
        _UiSlider(c, 'postPadH', 'الحشو الداخلي (يمين ويسار)', 6, 30,
            divisions: 24),
        _UiSlider(c, 'postPadTop', 'الحشو الداخلي (أعلى)', 6, 30,
            divisions: 24),
        _UiSlider(c, 'postPadBottom', 'الحشو الداخلي (أسفل)', 0, 24,
            divisions: 24),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          icon: const Icon(Icons.restore),
          label: const Text('إعادة ضبط شكل المنشور'),
          onPressed: () => AppStudio.update((x) {
            for (final k in _keys) {
              x.ui.remove(k);
            }
          }),
        ),
      ],
    );
  }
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
