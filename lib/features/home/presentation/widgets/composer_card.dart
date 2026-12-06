import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app_studio.dart';
import '../../../../core/theme/theme_x.dart';
import '../../../../core/widgets/user_avatar.dart';
import '../../../../data/providers.dart';
import 'composer_sheet.dart';
import '../../../../core/icons/app_icons.dart';

class ComposerCard extends ConsumerWidget {
  const ComposerCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(currentUserProvider);

    return ValueListenableBuilder<AppCfg>(
      valueListenable: AppStudio.config,
      builder: (context, cfg, _) {
        if (!cfg.flag('showComposer')) return const SizedBox.shrink();
        final sepAvatar = cfg.flag('composerAvatarSeparate');
        final sepWrite = cfg.flag('composerWriteBtn');

        final bubble = Container(
          decoration: BoxDecoration(
            color: context.colors.surface,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: context.hairline),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(24),
            onTap: sepWrite ? null : () => showComposerSheet(context),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  if (!sepAvatar) ...[
                    UserAvatar(user: me, openProfile: true),
                    const SizedBox(width: 12),
                  ],
                  Expanded(
                    child: Text(
                      'شاركنا ما يدور في خاطرك…',
                      style: context.textStyles.bodyMedium
                          ?.copyWith(color: context.muted),
                    ),
                  ),
                  if (sepWrite)
                    IconButton(
                      onPressed: () => showComposerSheet(context),
                      icon: AppIcon(Icons.edit_rounded, color: cfg.primary),
                    ),
                ],
              ),
            ),
          ),
        );

        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
          child: Row(
            children: [
              if (sepAvatar) ...[
                UserAvatar(user: me, openProfile: true),
                const SizedBox(width: 10),
              ],
              Expanded(child: bubble),
            ],
          ),
        );
      },
    );
  }
}
