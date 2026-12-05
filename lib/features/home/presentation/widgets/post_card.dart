import 'package:flutter/material.dart';

import '../../../../app_studio.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/theme_x.dart';
import '../../../../core/utils/arabic_numbers.dart';
import '../../../../core/utils/time_ago.dart';
import '../../../../core/utils/ui.dart';
import '../../../../core/widgets/open_profile.dart';
import '../../../../core/widgets/post_content.dart';
import '../../../../core/widgets/user_avatar.dart';
import '../../../../data/models/post.dart';
import 'comments_sheet.dart';
import 'likers_sheet.dart';
import '../../../../core/icons/app_icons.dart';

class PostCard extends StatelessWidget {
  const PostCard({super.key, required this.post, required this.onLike});

  final Post post;
  final VoidCallback onLike;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<AppCfg>(
        valueListenable: AppStudio.config,
        builder: (context, cfg, _) => _scaled(context, cfg, _body(context, cfg)),
      );

  /// حجم نص المنشور من الاستوديو (يُضرب في حجم خط النظام).
  Widget _scaled(BuildContext context, AppCfg cfg, Widget child) {
    final s = cfg.dbl('postTextScale');
    if (s == 1.0) return child;
    final mq = MediaQuery.of(context);
    return MediaQuery(
      data: mq.copyWith(
        textScaler: TextScaler.linear(mq.textScaler.scale(1) * s),
      ),
      child: child,
    );
  }

  Widget _flat(BuildContext context, AppCfg cfg) {
    final text = context.textStyles;
    final padH = cfg.dbl('postPadH');
    final iconSize = cfg.dbl('postActionIconSize');
    final avatarR = cfg.dbl('postAvatarSize');
    return Container(
      padding: EdgeInsets.fromLTRB(
        padH,
        (cfg.dbl('postPadTop') - 2).clamp(0.0, 60.0).toDouble(),
        padH,
        (cfg.dbl('postPadBottom') - 6).clamp(0.0, 60.0).toDouble(),
      ),
      decoration: BoxDecoration(
        color: context.colors.surface,
        border: Border(
          bottom: BorderSide(
            color: context.hairline,
            width: cfg.dbl('postBorderWidth'),
          ),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (cfg.flag('postAvatar')) ...[
            UserAvatar(user: post.author, radius: avatarR, openProfile: true),
            const SizedBox(width: 10),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: GestureDetector(
                                  onTap: () =>
                                      openUserProfile(context, post.author),
                                  child: Text(
                                    post.author.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: text.titleMedium?.copyWith(
                                        fontWeight: FontWeight.w800),
                                  ),
                                ),
                              ),
                              if (cfg.flag('postTime'))
                                Text(
                                  '  •  ${timeAgoAr(post.createdAt)}',
                                  style: text.labelMedium
                                      ?.copyWith(color: context.muted),
                                ),
                            ],
                          ),
                          if (cfg.flag('postHandle'))
                            GestureDetector(
                              onTap: () =>
                                  openUserProfile(context, post.author),
                              child: Text(
                                '@${post.author.handle}',
                                textDirection: TextDirection.ltr,
                                style: text.labelMedium
                                    ?.copyWith(color: context.muted),
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (cfg.flag('postMore'))
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                        onPressed: () => showSoon(context, 'خيارات المنشور'),
                        icon: AppIcon(Icons.more_vert_rounded,
                            size: iconSize, color: context.muted),
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                MentionText(post.text,
                    style: text.bodyLarge?.copyWith(height: 1.6)),
                if (post.imageUrl != null)
                  PostImage(post.imageUrl!,
                      ratio: post.imageRatio,
                      radius: cfg.dbl('postImageRadius')),
                const SizedBox(height: 2),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    if (cfg.flag('postLike'))
                      _ActionButton(
                        onTap: onLike,
                        onLongPress: () => showLikersSheet(context, post.id),
                        onCountTap: () => showLikersSheet(context, post.id),
                        count: post.likes,
                        color: post.isLiked ? AppColors.rose : context.muted,
                        icon: AppIcon(
                          post.isLiked
                              ? Icons.favorite_rounded
                              : Icons.favorite_border_rounded,
                          size: iconSize,
                          color: post.isLiked ? AppColors.rose : context.muted,
                        ),
                      ),
                    if (cfg.flag('postComment'))
                      _ActionButton(
                        onTap: () => showCommentsSheet(context, post),
                        count: post.comments,
                        color: context.muted,
                        icon: AppIcon(Icons.chat_bubble_outline_rounded,
                            size: iconSize, color: context.muted),
                      ),
                    if (cfg.flag('postShare'))
                      _ActionButton(
                        onTap: () => showSoon(context, 'المشاركة'),
                        color: context.muted,
                        icon: AppIcon(Icons.share_outlined,
                            size: iconSize, color: context.muted),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _body(BuildContext context, AppCfg cfg) {
    if (cfg.flag('postFlat')) return _flat(context, cfg);
    final text = context.textStyles;
    final sepAvatar = cfg.flag('postAvatar') && cfg.flag('postAvatarSeparate');
    final marginH = cfg.dbl('postMarginH');
    final padH = cfg.dbl('postPadH');
    final iconSize = cfg.dbl('postActionIconSize');
    final avatarR = cfg.dbl('postAvatarSize');

    final card = Container(
      margin: sepAvatar ? EdgeInsets.zero : EdgeInsets.symmetric(horizontal: marginH),
      padding: EdgeInsets.fromLTRB(
        padH,
        cfg.dbl('postPadTop'),
        padH,
        cfg.dbl('postPadBottom'),
      ),
      decoration: BoxDecoration(
        color: context.colors.surface,
        borderRadius: BorderRadius.circular(cfg.dbl('postRadius')),
        border: cfg.flag('postBorder')
            ? Border.all(color: context.hairline, width: cfg.dbl('postBorderWidth'))
            : null,
        boxShadow: cfg.flag('postShadow')
            ? [
                BoxShadow(
                  color: Colors.black.withAlpha(25),
                  blurRadius: 14,
                  offset: const Offset(0, 6),
                ),
              ]
            : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // الصورة والاسم ووقت النشر على سطر واحد متوازٍ (ارتفاع ثابت ليتطابق
          // مركز الصورة الخارجية مع مركز الاسم)
          SizedBox(
            height: (avatarR * 2) < 48 ? 48 : avatarR * 2,
            child: Row(
              children: [
                if (cfg.flag('postAvatar') && !sepAvatar) ...[
                  UserAvatar(user: post.author, radius: avatarR, openProfile: true),
                  const SizedBox(width: 12),
                ],
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: GestureDetector(
                              onTap: () =>
                                  openUserProfile(context, post.author),
                              child: Text(
                                post.author.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: text.titleSmall
                                    ?.copyWith(fontWeight: FontWeight.w800),
                              ),
                            ),
                          ),
                          if (cfg.flag('postTime'))
                            Text(
                              '  •  ${timeAgoAr(post.createdAt)}',
                              style: text.labelSmall
                                  ?.copyWith(color: context.muted),
                            ),
                        ],
                      ),
                      if (cfg.flag('postHandle'))
                        GestureDetector(
                          onTap: () => openUserProfile(context, post.author),
                          child: Text(
                            '@${post.author.handle}',
                            textDirection: TextDirection.ltr,
                            style: text.labelSmall
                                ?.copyWith(color: context.muted),
                          ),
                        ),
                    ],
                  ),
                ),
                if (cfg.flag('postMore'))
                  IconButton(
                    onPressed: () => showSoon(context, 'خيارات المنشور'),
                    icon: AppIcon(Icons.more_vert_rounded,
                        size: iconSize, color: context.muted),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                MentionText(post.text,
                    style: text.bodyLarge?.copyWith(height: 1.8)),
                if (post.imageUrl != null)
                  PostImage(post.imageUrl!,
                      ratio: post.imageRatio,
                      radius: cfg.dbl('postImageRadius')),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              if (cfg.flag('postLike'))
              _ActionButton(
                onTap: onLike,
                        onLongPress: () => showLikersSheet(context, post.id),
                        onCountTap: () => showLikersSheet(context, post.id),
                count: post.likes,
                color: post.isLiked ? AppColors.rose : context.muted,
                icon: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 220),
                  transitionBuilder: (child, anim) =>
                      ScaleTransition(scale: anim, child: child),
                  child: AppIcon(
                    post.isLiked
                        ? Icons.favorite_rounded
                        : Icons.favorite_border_rounded,
                    key: ValueKey(post.isLiked),
                    size: iconSize,
                    color: post.isLiked ? AppColors.rose : context.muted,
                  ),
                ),
              ),
              if (cfg.flag('postComment'))
              _ActionButton(
                onTap: () => showCommentsSheet(context, post),
                count: post.comments,
                color: context.muted,
                icon: AppIcon(Icons.chat_bubble_outline_rounded,
                    size: iconSize, color: context.muted),
              ),
              if (cfg.flag('postShare'))
              _ActionButton(
                onTap: () => showSoon(context, 'المشاركة'),
                color: context.muted,
                icon: AppIcon(Icons.ios_share_rounded,
                    size: iconSize, color: context.muted),
              ),
              const Spacer(),
              if (cfg.flag('postSave'))
              IconButton(
                onPressed: () => showSoon(context, 'الحفظ'),
                icon: AppIcon(Icons.bookmark_border_rounded,
                    size: iconSize, color: context.muted),
              ),
            ],
          ),
        ],
      ),
    );

    if (!sepAvatar) return card;
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: marginH),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: UserAvatar(user: post.author, radius: avatarR, openProfile: true),
          ),
          const SizedBox(width: 10),
          Expanded(child: card),
        ],
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.icon,
    required this.onTap,
    required this.color,
    this.count,
    this.onLongPress,
    this.onCountTap,
  });

  final Widget icon;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final VoidCallback? onCountTap;
  final Color color;
  final int? count;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: onTap,
      onLongPress: onLongPress,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            icon,
            if (count != null) ...[
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onCountTap,
                child: Padding(
                  padding: const EdgeInsets.only(left: 6, right: 6),
                  child: Text(
                    compactCount(count!),
                    style: context.textStyles.labelMedium?.copyWith(
                      color: color,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
