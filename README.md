# نديم – NADIM

تطبيق اجتماعي عربي (RTL) لنظام Android، مبني بـ Flutter.

## التقنيات (كلها مجانية)

| الغرض | الاختيار |
|---|---|
| التطبيق | Flutter + Dart |
| إدارة الحالة | Riverpod |
| التنقل | go_router |
| الخط | Cairo (Google Fonts) |
| البناء | GitHub Actions (APK + AAB) |
| لاحقاً | Firebase (Auth, Firestore, Storage, FCM) + AdMob |

## هيكل المشروع

```
lib/
├─ main.dart / app.dart / bootstrap.dart   نقطة التشغيل والتهيئة
├─ core/
│  ├─ constants/   ثوابت التطبيق
│  ├─ theme/       الألوان والثيم (فاتح/داكن)
│  ├─ router/      المسارات (go_router)
│  ├─ utils/       أرقام عربية، الوقت، رسائل
│  ├─ widgets/     عناصر مشتركة (الشعار، الصورة الرمزية)
│  └─ services/    واجهات الإعلانات والإشعارات (فارغة الآن)
├─ data/
│  ├─ models/        النماذج
│  ├─ repositories/  العقود (واجهات abstract)
│  ├─ mock/          بيانات تجريبية مؤقتة
│  └─ providers.dart نقطة تبديل التنفيذ (Mock ← Firebase)
└─ features/
   ├─ welcome/  شاشة الترحيب
   ├─ shell/    الشريط السفلي
   ├─ home/     الرئيسية (قصص، منشورات، نشر)
   ├─ explore/  استكشف
   ├─ messages/ الرسائل (واجهة فقط)
   ├─ notifications/ الإشعارات (واجهة فقط)
   └─ profile/  الملف الشخصي
```

**قاعدة التوسّع:** الشاشات لا تعرف مصدر البيانات؛ تقرأ من `providers.dart` فقط.
عند إضافة Firebase تكتب تنفيذاً جديداً لواجهات `repositories.dart` وتبدّله في `providers.dart` دون لمس الشاشات.

## البناء من الهاتف (بدون حاسوب)

1. ارفع المشروع إلى GitHub (فرع `main`).
2. تبويب **Actions** ← **Android Build** يعمل تلقائياً (أو **Run workflow** يدوياً).
3. بعد انتهائه (٥–١٠ دقائق) افتح التشغيل ونزّل من **Artifacts**:
   - `app-apk` ← ثبّته على هاتفك للتجربة.
   - `app-aab` ← للنشر على Google Play (يحتاج توقيعاً، مرحلة لاحقة).

أول تشغيل يولّد مجلد `android/` تلقائياً داخل الـ Action.

## قبل النشر على Google Play

- غيّر `APP_ORG` في `.github/workflows/android-build.yml` قبل أول نشر (اسم الحزمة لا يتغير بعده).
- ملف AAB الحالي موقّع بمفتاح تجريبي؛ مرحلة النشر تضيف مفتاح رفع (keystore) في GitHub Secrets.
- الخط يُحمَّل من الإنترنت أول تشغيل؛ يمكن تضمينه في الحزمة لاحقاً للعمل دون اتصال.

## القصص الصوتية (update10.sql)
- شغّل `supabase/update9.sql` ثم `supabase/update10.sql` في Supabase SQL Editor.
- الحزم الجديدة: `record` و `audioplayers` و `path_provider` (شغّل `flutter pub get`).
- الويب: التسجيل يحتاج HTTPS (GitHub Pages مناسب) وإذن الميكروفون من المتصفح.
- أندرويد: أضف في `AndroidManifest.xml` الإذن `android.permission.RECORD_AUDIO`، وتأكد أن `minSdkVersion` لا يقل عن 23.

## توقيع APK (GitHub Secrets)

يعتمد `.github/workflows/android-build.yml` على أربعة أسرار في Settings ← Secrets and variables ← Actions:
`ANDROID_KEYSTORE_BASE64` · `ANDROID_KEYSTORE_PASSWORD` · `ANDROID_KEY_ALIAS` · `ANDROID_KEY_PASSWORD`.
لا يُحفظ ملف المفتاح داخل المشروع أبداً (`*.jks` و`*.keystore` في `.gitignore`). كل بناء ينشر Release جديداً `apk-build-N` ولا يحذف السابق.
