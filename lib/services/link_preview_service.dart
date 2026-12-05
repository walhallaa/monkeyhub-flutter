import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:html/parser.dart' as html_parser;
import 'package:http/http.dart' as http;

import '../media/image_raster.dart' show CroppedImage, compressForSend;

/// Parsed metadata for a single URL, used to render a preview card.
///
/// Any field may be null when the source page omits it. A preview with
/// nothing but [url] is still rendered as a minimal domain pill so the
/// user knows the link is at least reachable.
class LinkPreview {
  const LinkPreview({
    required this.url,
    this.title,
    this.description,
    this.imageUrl,
    this.siteName,
  });

  final String url;
  final String? title;
  final String? description;
  final String? imageUrl;
  final String? siteName;

  String get domain {
    try {
      final host = Uri.parse(url).host;
      return host.startsWith('www.') ? host.substring(4) : host;
    } catch (_) {
      return url;
    }
  }

  /// The wire form: only what the sender ships with a message. The picture
  /// travels as the message's poster file, never as a URL.
  Map<String, dynamic> toJson() => {
        'url': url,
        if (title != null && title!.isNotEmpty) 'title': title,
        if (description != null && description!.isNotEmpty)
          'description': description,
        if (siteName != null && siteName!.isNotEmpty) 'siteName': siteName,
      };

  static LinkPreview? fromJson(Object? j) {
    if (j is! Map) return null;
    final url = j['url'];
    if (url is! String || url.isEmpty) return null;
    return LinkPreview(
      url: url,
      title: j['title'] as String?,
      description: j['description'] as String?,
      siteName: j['siteName'] as String?,
    );
  }

  bool get hasContent =>
      (title?.isNotEmpty ?? false) ||
      (description?.isNotEmpty ?? false) ||
      (imageUrl?.isNotEmpty ?? false);
}

/// A preview ready to ship with a message: the text fields plus the picture,
/// already shrunk for the wire. Built by the SENDER, once.
class BuiltLinkPreview {
  const BuiltLinkPreview({required this.preview, this.image});
  final LinkPreview preview;

  /// At most [LinkPreviewService.maxImageEdge] px on the longest side and
  /// [LinkPreviewService.maxImageBytes] bytes, JPEG. Null when the page had no
  /// usable picture.
  final CroppedImage? image;
}

/// Builds link previews on the SENDING device. Receivers never call this: they
/// draw what the sender shipped, so a linked site sees one request, from the
/// person who chose to share the link, and not one from every recipient.
///
/// In-memory cache + deduper for [LinkPreview] fetches. Singleton via
/// [LinkPreviewService.instance] — each message bubble re-mounts on rebuild
/// and would otherwise re-fetch the same OG metadata on every scroll.
class LinkPreviewService {
  LinkPreviewService._();
  static final LinkPreviewService instance = LinkPreviewService._();

  final Map<String, Future<LinkPreview?>> _inflight = {};
  final Map<String, LinkPreview?> _cache = {};

  /// Returns a cached preview synchronously if one exists, otherwise null.
  /// Use [hasCached] to distinguish a cached failure from an unfetched URL.
  LinkPreview? cached(String url) => _cache[url];

  /// A failed fetch is a cached result too. The transcript must distinguish
  /// that from an unfetched URL so remounting a failed link does not briefly
  /// reserve a large image placeholder and change the surrounding row offsets.
  bool hasCached(String url) => _cache.containsKey(url);

  Future<LinkPreview?> fetch(String url) {
    final existing = _inflight[url];
    if (existing != null) return existing;
    if (_cache.containsKey(url)) return Future.value(_cache[url]);

    final future = _fetch(url).then((preview) {
      _cache[url] = preview;
      _inflight.remove(url);
      return preview;
    }).catchError((_) {
      _cache[url] = null;
      _inflight.remove(url);
      return null;
    });

    _inflight[url] = future;
    return future;
  }

  /// Longest side of the picture that ships with a message.
  static const int maxImageEdge = 512;

  /// Upper bound for that picture. Quality steps down until it fits.
  static const int maxImageBytes = 80 * 1024;

  /// Biggest download we are willing to decode for the picture.
  static const int _maxDownloadBytes = 6 * 1024 * 1024;

  /// Fetches [url]'s metadata and picture, shrinks the picture, and returns
  /// both, or null when nothing useful came back inside [budget] (the caller
  /// then sends the plain link; a send is never held longer than this).
  Future<BuiltLinkPreview?> buildForSend(
    String url, {
    Duration budget = const Duration(seconds: 3),
  }) async {
    try {
      return await _build(url).timeout(budget);
    } catch (_) {
      return null;
    }
  }

  Future<BuiltLinkPreview?> _build(String url) async {
    final preview = await fetch(url);
    if (preview == null || !preview.hasContent) return null;
    CroppedImage? image;
    final imageUrl = preview.imageUrl;
    if (imageUrl != null && imageUrl.isNotEmpty) {
      image = await _shrunkImage(imageUrl);
    }
    return BuiltLinkPreview(preview: preview, image: image);
  }

  Future<CroppedImage?> _shrunkImage(String imageUrl) async {
    try {
      final uri = Uri.parse(imageUrl);
      if (uri.scheme != 'http' && uri.scheme != 'https') return null;
      final response = await http
          .get(uri, headers: _headers)
          .timeout(const Duration(seconds: 3));
      if (response.statusCode < 200 || response.statusCode >= 300) return null;
      final bytes = response.bodyBytes;
      if (bytes.isEmpty || bytes.length > _maxDownloadBytes) return null;
      for (final quality in const [70, 55, 40]) {
        final best = await compressForSend(
          bytes,
          maxEdge: maxImageEdge,
          quality: quality,
        );
        if (best.bytes.length <= maxImageBytes) return best;
      }
      // Still too big at the lowest quality: ship the text without a picture.
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<LinkPreview?> _fetch(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null || !(uri.scheme == 'http' || uri.scheme == 'https')) {
      return null;
    }

    final fetched = await _getFollowingRedirects(uri)
        .timeout(const Duration(seconds: 6));
    final response = fetched.response;
    // Relative og:image paths resolve against the page that served them,
    // not the short link the user pasted.
    final pageUri = fetched.uri;

    if (response.statusCode < 200 || response.statusCode >= 300) {
      return LinkPreview(url: url);
    }

    final body = _decodeBody(response);
    final document = html_parser.parse(body);

    String? meta(String selectorAttr, String selectorValue) {
      for (final element
          in document.querySelectorAll('meta[$selectorAttr]')) {
        if (element.attributes[selectorAttr]?.toLowerCase() == selectorValue) {
          final content = element.attributes['content']?.trim();
          if (content != null && content.isNotEmpty) return content;
        }
      }
      return null;
    }

    final title = meta('property', 'og:title') ??
        meta('name', 'twitter:title') ??
        document.querySelector('title')?.text.trim();

    final description = meta('property', 'og:description') ??
        meta('name', 'twitter:description') ??
        meta('name', 'description');

    final rawImage = meta('property', 'og:image') ??
        meta('property', 'og:image:url') ??
        meta('property', 'og:image:secure_url') ??
        meta('name', 'twitter:image') ??
        meta('name', 'twitter:image:src') ??
        meta('itemprop', 'image') ??
        _linkHref(document, 'image_src') ??
        _firstSizableImage(document) ??
        _linkHref(document, 'apple-touch-icon') ??
        _linkHref(document, 'apple-touch-icon-precomposed') ??
        _linkHref(document, 'icon');

    final siteName = meta('property', 'og:site_name');

    return LinkPreview(
      url: url,
      title: _decodeEntities(title),
      description: _decodeEntities(description),
      imageUrl: rawImage == null ? null : _resolveUrl(pageUri, rawImage),
      siteName: _decodeEntities(siteName),
    );
  }

  // Many sites only emit rich OG/Twitter meta to known crawler UAs.
  // facebookexternalhit is the most widely-served-against bot signature.
  static const _headers = {
    'User-Agent':
        'facebookexternalhit/1.1 (+https://www.facebook.com/externalhit_uatext.php)',
    'Accept': 'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8',
  };

  static const _maxRedirects = 6;

  /// Follows redirects hop by hop instead of letting dart:io do it.
  ///
  /// dart:io's built-in redirect following lands Google Maps share links
  /// (maps.app.goo.gl/...) on the generic "Google Maps" page, while the same
  /// three hops followed by hand reach the place page with its name, rating,
  /// address and photo in og:* meta. Doing it ourselves also tells us the
  /// final URL. The browser client cannot see 3xx responses at all, so web
  /// keeps the plain fetch.
  Future<({http.Response response, Uri uri})> _getFollowingRedirects(
    Uri start,
  ) async {
    if (kIsWeb) {
      return (response: await http.get(start, headers: _headers), uri: start);
    }
    final client = http.Client();
    try {
      var current = start;
      for (var hop = 0; ; hop++) {
        final request = http.Request('GET', current)
          ..followRedirects = false
          ..headers.addAll(_headers);
        final response =
            await http.Response.fromStream(await client.send(request));
        final location = response.headers['location'];
        final isRedirect = response.statusCode >= 300 &&
            response.statusCode < 400 &&
            location != null &&
            location.isNotEmpty;
        if (!isRedirect || hop >= _maxRedirects) {
          return (response: response, uri: current);
        }
        final next = current.resolve(location);
        if (next.scheme != 'http' && next.scheme != 'https') {
          return (response: response, uri: current);
        }
        current = next;
      }
    } finally {
      client.close();
    }
  }

  /// Pulls `href` from `<link rel="$rel">` — used to mine alternate image
  /// sources (image_src, apple-touch-icon, favicon) when og:image is missing.
  String? _linkHref(dynamic document, String rel) {
    for (final el in document.querySelectorAll('link[rel]')) {
      final attr = el.attributes['rel']?.toLowerCase() ?? '';
      // rel can be space-separated ("icon mask-icon"); match any token.
      if (attr.split(RegExp(r'\s+')).contains(rel.toLowerCase())) {
        final href = el.attributes['href']?.trim();
        if (href != null && href.isNotEmpty) return href;
      }
    }
    return null;
  }

  /// Best-effort fallback when no metadata image is present: scan the
  /// document for the first reasonably large `<img>` (declared width/height
  /// ≥ 200, or src that looks like a hero/banner). Avoids picking up tiny
  /// tracking pixels, sprite sheets, and icon thumbnails.
  String? _firstSizableImage(dynamic document) {
    for (final el in document.querySelectorAll('img')) {
      final src = el.attributes['src']?.trim();
      if (src == null || src.isEmpty) continue;
      // Skip data URIs and likely-tracking 1x1 GIFs.
      if (src.startsWith('data:')) continue;
      final w = int.tryParse(el.attributes['width'] ?? '');
      final h = int.tryParse(el.attributes['height'] ?? '');
      if (w != null && w < 80) continue;
      if (h != null && h < 80) continue;
      // If dimensions aren't declared, accept any non-icon-looking path.
      final lower = src.toLowerCase();
      if (lower.contains('spacer') ||
          lower.contains('pixel') ||
          lower.endsWith('.svg')) {
        continue;
      }
      return src;
    }
    return null;
  }

  String _decodeBody(http.Response response) {
    final contentType = response.headers['content-type'] ?? '';
    final charsetMatch =
        RegExp(r'charset=([\w\-]+)', caseSensitive: false).firstMatch(contentType);
    final charset = charsetMatch?.group(1)?.toLowerCase();
    try {
      if (charset == null || charset == 'utf-8' || charset == 'utf8') {
        return utf8.decode(response.bodyBytes, allowMalformed: true);
      }
      if (charset == 'iso-8859-1' || charset == 'latin-1') {
        return latin1.decode(response.bodyBytes, allowInvalid: true);
      }
    } catch (_) {}
    return response.body;
  }

  String? _resolveUrl(Uri base, String maybeRelative) {
    try {
      return base.resolve(maybeRelative).toString();
    } catch (_) {
      return maybeRelative;
    }
  }

  String? _decodeEntities(String? value) {
    if (value == null) return null;
    // Cheap unescape for the handful of entities that crop up in OG meta;
    // pulling in a full HTML entity decoder for these isn't worth the dep.
    return value
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'")
        .replaceAll('&apos;', "'");
  }
}

/// Detects bare http/https URLs in a string. Trailing punctuation that's
/// almost never part of a URL (`.,;:!?)]}>`) is stripped so "see https://x.com."
/// yields the URL without the period.
class UrlDetector {
  static final RegExp _pattern = RegExp(
    r'https?://[^\s<>"]+',
    caseSensitive: false,
  );

  /// The detection rule itself, exposed so `url_detector_parity_test.dart` can
  /// compare it against `LINK_PATTERN` in backend/convex/messages.ts.
  ///
  /// The server owns the same rule in TypeScript, because it is what decides
  /// which rows carry `messages.hasLink` and therefore which messages the LINKS
  /// tab is able to read at all. Drift between the two produces no error —
  /// just a tab that pages through history rendering nothing.
  static RegExp get pattern => _pattern;

  static const _trailingTrim = '.,;:!?)]}>\'"';

  /// Returns all URL matches as (start, end, url) tuples in document order.
  static List<UrlMatch> matches(String text) {
    final out = <UrlMatch>[];
    for (final m in _pattern.allMatches(text)) {
      var url = m.group(0)!;
      var end = m.end;
      while (url.isNotEmpty && _trailingTrim.contains(url[url.length - 1])) {
        url = url.substring(0, url.length - 1);
        end -= 1;
      }
      if (url.isEmpty) continue;
      out.add(UrlMatch(start: m.start, end: end, url: url));
    }
    return out;
  }

  /// Returns the unique URLs (first-occurrence order) found in [text].
  static List<String> extract(String text) {
    final seen = <String>{};
    final out = <String>[];
    for (final m in matches(text)) {
      if (seen.add(m.url)) out.add(m.url);
    }
    return out;
  }

}

class UrlMatch {
  const UrlMatch({required this.start, required this.end, required this.url});
  final int start;
  final int end;
  final String url;
}
