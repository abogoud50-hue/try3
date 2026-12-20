تفعيل إشعارات الهاتف (FCM) والإيميل
===================================
1) Firebase: أنشئ مشروعاً، أضف تطبيق Android بالحزمة com.nadim.nadim، وانسخ القيم الأربع
   (apiKey, appId, messagingSenderId, projectId) إلى lib/core/config/firebase_config.dart.
2) Firebase > Project settings > Service accounts > Generate new private key (ملف JSON).
3) في Supabase (Terminal أو Dashboard > Edge Functions > Secrets):
     supabase secrets set FCM_SERVICE_ACCOUNT='{...محتوى ملف JSON كاملاً...}'
     supabase secrets set RESEND_API_KEY=... MAIL_FROM="Nadim <bawh@نطاقك>" APP_URL=https://...   (اختياري للإيميل)
4) انشر الدالة:   supabase functions deploy send-push --no-verify-jwt
5) Supabase Dashboard > Database > Webhooks > Create:
     Table: notifications | Events: Insert | Type: Supabase Edge Functions | Function: send-push
6) نفّذ update38.sql ثم update39.sql في SQL Editor.
ملاحظة: على الويب (GitHub Pages) لا تعمل إشعارات FCM لأنها تحتاج ملف service worker في جذر النطاق؛
زوار الويب يصلهم التنبيه عبر الإيميل (الخيار عند الإرسال).
