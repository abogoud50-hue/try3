import 'package:flutter/material.dart';

import '../../../core/theme/theme_x.dart';
import '../../../core/widgets/platform_drawer.dart';

/// مرسال: شاشة مبدئية الآن، وجاهزة للتطوير لاحقاً.
class MursalScreen extends StatelessWidget {
  const MursalScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('مرسال')),
      drawer: const PlatformDrawer(current: AppPlatform.mursal),
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.send_rounded, size: 56, color: context.colors.primary),
            const SizedBox(height: 12),
            Text('مرسال قريباً', style: context.textStyles.titleMedium),
          ],
        ),
      ),
    );
  }
}
