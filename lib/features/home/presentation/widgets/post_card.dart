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

class PostCard extends StatelessWidget {
  const PostCard({super.key, required this.post, required this.onLike});

  final Post post;
  final VoidCallback onLike;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<AppCfg>(
        valueListenable: AppStudio.config,
        builder: (context, cfg, _) => _body(context, cfg),
      );

  Widget _flat(BuildContext context, AppCfg cfg) {
    final text = context.textStyles;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
      decoration: BoxDecoration(
        color: context.colors.surface,
        border: Border(bottom: BorderSide(color: context.hairline)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (cfg.flag('postAvatar')) ...[
            UserAvatar(user: post.author, radius: 22, openProfile: true),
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
                        icon: Icon(Icons.more_vert_rounded,
                            size: 20, color: context.muted),
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                MentionText(post.text,
                    style: text.bodyLarge?.copyWith(height: 1.6)),
                if (post.imageUrl != null) PostImage(post.imageUrl!, ratio: post.imageRatio),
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
                        icon: Icon(
                          post.isLiked
                              ? Icons.favorite_rounded
                              : Icons.favorite_border_rounded,
                          size: 22,
                          color: post.isLiked ? AppColors.rose : context.muted,
                        ),
                      ),
                    if (cfg.flag('postComment'))
                      _ActionButton(
                        onTap: () => showCommentsSheet(context, post),
                        count: post.comments,
                        color: context.muted,
                        icon: Icon(Icons.chat_bubble_outline_rounded,
                            size: 21, color: context.muted),
                      ),
                    if (cfg.flag('postShare'))
                      _ActionButton(
                        onTap: () => showSoon(context, 'المشاركة'),
                        color: context.muted,
                        icon: Icon(Icons.share_outlined,
                            size: 21, color: context.muted),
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

    final card = Container(
      margin: sepAvatar ? EdgeInsets.zero : const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.fromLTRB(16, 14, 12, 6),
      decoration: BoxDecoration(
        color: context.colors.surface,
        borderRadius: BorderRadius.circular(cfg.dbl('postRadius')),
        border: cfg.flag('postBorder') ? Border.all(color: context.hairline) : null,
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
            height: 48,
            child: Row(
              children: [
                if (cfg.flag('postAvatar') && !sepAvatar) ...[
                  UserAvatar(user: post.author, openProfile: true),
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
                    icon: Icon(Icons.more_vert_rounded, color: context.muted),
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
                if (post.imageUrl != null) PostImage(post.imageUrl!, ratio: post.imageRatio),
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
                  child: Icon(
                    post.isLiked
                        ? Icons.favorite_rounded
                        : Icons.favorite_border_rounded,
                    key: ValueKey(post.isLiked),
                    size: 22,
                    color: post.isLiked ? AppColors.rose : context.muted,
                  ),
                ),
              ),
              if (cfg.flag('postComment'))
              _ActionButton(
                onTap: () => showCommentsSheet(context, post),
                count: post.comments,
                color: context.muted,
                icon: Icon(Icons.chat_bubble_outline_rounded,
                    size: 21, color: context.muted),
              ),
              if (cfg.flag('postShare'))
              _ActionButton(
                onTap: () => showSoon(context, 'المشاركة'),
                color: context.muted,
                icon: Icon(Icons.ios_share_rounded,
                    size: 21, color: context.muted),
              ),
              const Spacer(),
              if (cfg.flag('postSave'))
              IconButton(
                onPressed: () => showSoon(context, 'الحفظ'),
                icon: Icon(Icons.bookmark_border_rounded, color: context.muted),
              ),
            ],
          ),
        ],
      ),
    );

    if (!sepAvatar) return card;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: UserAvatar(user: post.author, openProfile: true),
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
