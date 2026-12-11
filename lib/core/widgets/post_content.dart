import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import 'open_profile.dart';
import '../icons/app_icons.dart';

final _mentionRe = RegExp(r'@[A-Za-z0-9]{3,20}');

/// نص يلوّن الذكر (@يوزر)، والضغط عليه يفتح ملف صاحبه.
class MentionText extends StatefulWidget {
  const MentionText(this.text, {super.key, this.style, this.maxLines});

  final String text;
  final TextStyle? style;
  final int? maxLines;

  @override
  State<MentionText> createState() => _MentionTextState();
}

class _MentionTextState extends State<MentionText> {
  final List<TapGestureRecognizer> _recognizers = [];

  void _disposeRecognizers() {
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();
  }

  @override
  void dispose() {
    _disposeRecognizers();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _disposeRecognizers();
    final color = Theme.of(context).colorScheme.primary;
    final text = widget.text;
    final spans = <InlineSpan>[];
    var last = 0;
    for (final m in _mentionRe.allMatches(text)) {
      if (m.start > last) {
        spans.add(TextSpan(text: text.substring(last, m.start)));
      }
      final tag = m.group(0)!;
      final rec = TapGestureRecognizer()
        ..onTap = () => openProfileByHandle(context, tag);
      _recognizers.add(rec);
      spans.add(TextSpan(
        text: tag,
        recognizer: rec,
        style: TextStyle(color: color, fontWeight: FontWeight.w700),
      ));
      last = m.end;
    }
    if (last < text.length) spans.add(TextSpan(text: text.substring(last)));
    return Text.rich(
      TextSpan(children: spans, style: widget.style),
      maxLines: widget.maxLines,
      overflow: widget.maxLines == null ? null : TextOverflow.ellipsis,
    );
  }
}

/// نص منشور يُختصر إذا زاد عن [maxLines] سطر، مع زر «عرض المزيد».
class ExpandableMentionText extends StatefulWidget {
  const ExpandableMentionText(this.text,
      {super.key, this.style, this.maxLines = 5});

  final String text;
  final TextStyle? style;
  final int maxLines;

  @override
  State<ExpandableMentionText> createState() => _ExpandableMentionTextState();
}

class _ExpandableMentionTextState extends State<ExpandableMentionText> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final base = DefaultTextStyle.of(context).style.merge(widget.style);
      final painter = TextPainter(
        text: TextSpan(text: widget.text, style: base),
        maxLines: widget.maxLines,
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
      )..layout(maxWidth: c.maxWidth);
      final overflows = painter.didExceedMaxLines;
      painter.dispose();

      if (!overflows) return MentionText(widget.text, style: widget.style);

      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          MentionText(widget.text,
              style: widget.style,
              maxLines: _expanded ? null : widget.maxLines),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => setState(() => _expanded = !_expanded),
            child: Padding(
              padding: const EdgeInsets.only(top: 4, bottom: 2),
              child: Text(
                _expanded ? 'عرض أقل' : 'عرض المزيد',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.primary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],
      );
    });
  }
}

/// نسب عرض الصورة التي يختارها الناشر.
const kImageRatios = <String, String>{
  'auto': 'تلقائي',
  'square': 'مربع',
  'wide': 'عريض',
  'tall': 'طولي',
};

double? imageAspect(String ratio) => switch (ratio) {
      'square' => 1.0,
      'wide' => 16 / 9,
      'tall' => 4 / 5,
      _ => null,
    };

class PostImage extends StatelessWidget {
  const PostImage(this.url,
      {super.key, this.ratio = 'auto', this.radius = 16});

  final String url;
  final String ratio;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final aspect = imageAspect(ratio);

    Widget image = Image(image: CachedNetworkImageProvider(url),
      width: double.infinity,
      height: aspect != null ? double.infinity : null,
      fit: BoxFit.cover,
      loadingBuilder: (c, child, p) => p == null
          ? child
          : const SizedBox(
              height: 180,
              child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
            ),
      errorBuilder: (c, e, s) => const SizedBox.shrink(),
    );

    image = aspect != null
        ? AspectRatio(aspectRatio: aspect, child: image)
        : ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 380),
            child: image,
          );

    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: GestureDetector(
        onTap: () => showImageViewer(context, url),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(radius),
          child: image,
        ),
      ),
    );
  }
}

/// عرض الصورة كاملة (تكبير وتحريك).
void showImageViewer(BuildContext context, String url) {
  showDialog<void>(
    context: context,
    barrierColor: Colors.black,
    builder: (ctx) => Dialog.fullscreen(
      backgroundColor: Colors.black,
      child: Stack(
        children: [
          Positioned.fill(
            child: InteractiveViewer(
              minScale: 1,
              maxScale: 5,
              child: Center(child: Image(image: CachedNetworkImageProvider(url), fit: BoxFit.contain)),
            ),
          ),
          PositionedDirectional(
            top: MediaQuery.of(ctx).padding.top + 8,
            end: 12,
            child: IconButton(
              color: Colors.white,
              icon: const AppIcon(Icons.close_rounded),
              onPressed: () => Navigator.pop(ctx),
            ),
          ),
        ],
      ),
    ),
  );
}
