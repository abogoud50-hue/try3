import 'dart:async';
import 'dart:convert';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

/// أول رابط في النص، أو null.
String? firstUrlIn(String text) {
  final m = RegExp(r'https?://[^\s]+', caseSensitive: false).firstMatch(text);
  if (m == null) return null;
  return m.group(0)!.replaceAll(RegExp(r'[)\]}.,;!؟،]+$'), '');
}

class _Meta {
  const _Meta(this.title, this.desc, this.image);
  final String? title, desc, image;
}

final Map<String, Future<_Meta?>> _cache = {};

Future<_Meta?> _fetch(String url) async {
  try {
    final r = await http
        .get(Uri.parse(url), headers: {
          'User-Agent': 'Mozilla/5.0 (compatible; NadimBot/1.0)',
          'Accept': 'text/html',
        })
        .timeout(const Duration(seconds: 6));
    if (r.statusCode != 200) return null;
    final html = utf8.decode(
        r.bodyBytes.length > 120000 ? r.bodyBytes.sublist(0, 120000) : r.bodyBytes,
        allowMalformed: true);
    String? meta(String prop) {
      final a = RegExp(
              '<meta[^>]+(?:property|name)=["\']$prop["\'][^>]*content=["\']([^"\']*)["\']',
              caseSensitive: false)
          .firstMatch(html);
      final b = RegExp(
              '<meta[^>]+content=["\']([^"\']*)["\'][^>]*(?:property|name)=["\']$prop["\']',
              caseSensitive: false)
          .firstMatch(html);
      return (a ?? b)?.group(1);
    }

    final title = meta('og:title') ??
        RegExp(r'<title[^>]*>([^<]*)</title>', caseSensitive: false)
            .firstMatch(html)
            ?.group(1);
    var image = meta('og:image');
    if (image != null && image.startsWith('/')) {
      final u = Uri.parse(url);
      image = '${u.scheme}://${u.host}$image';
    }
    final t = title?.trim();
    if ((t == null || t.isEmpty) && image == null) return null;
    return _Meta(t, (meta('og:description') ?? meta('description'))?.trim(), image);
  } catch (_) {
    return null;
  }
}

/// بطاقة معاينة رابط داخل فقاعة الرسالة؛ الضغط يفتح الرابط.
class LinkPreviewCard extends StatelessWidget {
  const LinkPreviewCard({super.key, required this.url, required this.fg});

  final String url;
  final Color fg;

  Future<void> _open() async {
    try {
      await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final host = Uri.tryParse(url)?.host ?? url;
    final future = _cache.putIfAbsent(url, () => _fetch(url));
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _open,
        child: FutureBuilder<_Meta?>(
          future: future,
          builder: (context, snap) {
            final m = snap.data;
            return Container(
              constraints: const BoxConstraints(maxWidth: 260),
              decoration: BoxDecoration(
                color: fg.withAlpha(22),
                borderRadius: BorderRadius.circular(10),
                border: BorderDirectional(
                    start: BorderSide(color: fg.withAlpha(160), width: 3)),
              ),
              clipBehavior: Clip.antiAlias,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (m?.image != null)
                    Image(
                      image: CachedNetworkImageProvider(m!.image!),
                      height: 120,
                      width: double.infinity,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                    ),
                  Padding(
                    padding: const EdgeInsets.all(8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(host,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                color: fg.withAlpha(170), fontSize: 11)),
                        if (snap.connectionState != ConnectionState.done)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(
                                    strokeWidth: 2, color: fg)),
                          )
                        else if (m?.title != null)
                          Text(m!.title!,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  color: fg,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 13)),
                        if (m?.desc != null && m!.desc!.isNotEmpty)
                          Text(m.desc!,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  color: fg.withAlpha(200), fontSize: 12)),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
