import 'package:flutter/material.dart';

/// رسالة موحّدة للميزات التي ستُبنى في مراحل لاحقة.
void showSoon(BuildContext context, String feature) {
  final messenger = ScaffoldMessenger.of(context);
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text('$feature: قريباً في المرحلة القادمة')));
}
