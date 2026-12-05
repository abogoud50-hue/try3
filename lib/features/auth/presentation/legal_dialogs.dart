import 'package:flutter/material.dart';

const _privacyText = '''
نحترم خصوصيتك. نجمع الحد الأدنى من البيانات اللازمة لتشغيل التطبيق: الاسم، اسم المستخدم، البريد الإلكتروني، تاريخ الميلاد، وما تنشره من منشورات وصور ورسائل.

• تاريخ ميلادك وبريدك لا يظهران لغيرك.
• نستخدم بياناتك لتشغيل حسابك وتحسين الخدمة وحماية المستخدمين، ولا نبيعها لأي جهة.
• الحد الأدنى للعمر لاستخدام التطبيق هو 15 عاماً.
• يمكنك طلب تعديل بياناتك أو حذف حسابك في أي وقت.
''';

const _termsText = '''
باستخدامك التطبيق فإنك توافق على ما يلي:

• أن عمرك 15 عاماً أو أكثر، وأن بيانات التسجيل التي أدخلتها صحيحة.
• أنت مسؤول عن حسابك وكلمة مرورك وعن كل ما تنشره.
• يُمنع نشر محتوى مسيء أو مخالف للقانون أو ينتهك حقوق الآخرين، أو انتحال شخصية غيرك.
• يحق لنا إيقاف أي حساب يخالف هذه الشروط.
• قد نحدّث هذه الشروط، واستمرارك في الاستخدام يعني موافقتك على التحديث.
''';

void showPrivacyDialog(BuildContext context) =>
    _show(context, 'سياسة الخصوصية', _privacyText);

void showTermsDialog(BuildContext context) =>
    _show(context, 'شروط الاستخدام', _termsText);

void _show(BuildContext context, String title, String body) {
  showDialog<void>(
    context: context,
    builder: (_) => AlertDialog(
      title: Text(title),
      content: SingleChildScrollView(child: Text(body.trim())),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('حسناً'),
        ),
      ],
    ),
  );
}
