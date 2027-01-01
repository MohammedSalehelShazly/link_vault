import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html_parser;

import '../../core/security/url_security.dart';

class LinkPreviewResult {
  const LinkPreviewResult({
    required this.normalizedUrl,
    required this.title,
    required this.description,
    this.imageUrl,
  });

  final String normalizedUrl;
  final String title;
  final String description;
  final String? imageUrl;
}

class LinkPreviewService {
  LinkPreviewService({Dio? dio})
      : _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 12),
                receiveTimeout: const Duration(seconds: 14),
                followRedirects: true,
                maxRedirects: 6,
                validateStatus: (status) => status != null && status < 500,
              ),
            );

  final Dio _dio;

  /// Optional Cloudflare Worker base URL injected at build time for Flutter Web
  /// (`--dart-define=PREVIEW_WORKER_URL=...`).
  static const String workerBaseUrl = String.fromEnvironment(
    'PREVIEW_WORKER_URL',
  );

  /// Routes remote image URLs through the Cloudflare Worker `/image` proxy on
  /// Web so CORS-restricted thumbnails (e.g. Instagram/Facebook CDN) load cleanly.
  static String resolveWebImageUrl(String imageUrl) {
    if (!kIsWeb) return imageUrl;
    if (SecurityUtils.tryParseSafeHttpUri(imageUrl) == null) return '';
    final base = workerBaseUrl.trim();
    if (base.isEmpty) return imageUrl;
    final cleanBase = base.endsWith('/') ? base.substring(0, base.length - 1) : base;
    if (imageUrl.startsWith(cleanBase)) return imageUrl;
    final parsed = SecurityUtils.tryParseSafeHttpUri(cleanBase);
    if (parsed == null) return imageUrl;
    final proxied = parsed.replace(
      path: '/image',
      queryParameters: {'url': imageUrl},
    );
    return proxied.toString();
  }

  static const _whatsappHeaders = <String, String>{
    'User-Agent': 'WhatsApp/2.23.20.0',
    'Accept': 'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8',
    'Accept-Language': 'ar,en-US;q=0.9,en;q=0.8',
  };

  static const _facebookBotHeaders = <String, String>{
    'User-Agent': 'facebookexternalhit/1.1',
    'Accept': 'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8',
    'Accept-Language': 'ar,en-US;q=0.9,en;q=0.8',
  };

  static const _twitterBotHeaders = <String, String>{
    'User-Agent': 'Twitterbot/1.0',
    'Accept': 'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8',
  };

  static const _browserHeaders = <String, String>{
    'User-Agent':
        'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) '
        'AppleWebKit/537.36 (KHTML, like Gecko) '
        'Chrome/128.0.0.0 Safari/537.36',
    'Accept': 'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8',
    'Accept-Language': 'ar,en-US;q=0.9,en;q=0.8',
  };

  String normalizeUrl(String rawUrl) {
    final trimmed = rawUrl.trim();
    if (trimmed.isEmpty) return '';
    final parsed = Uri.tryParse(trimmed);
    if (parsed != null && parsed.hasScheme) {
      return SecurityUtils.isSafeHttpUri(parsed) ? trimmed : '';
    }
    final slashIdx = trimmed.indexOf('/');
    final host = slashIdx == -1 ? trimmed : trimmed.substring(0, slashIdx);
    final path = slashIdx == -1 ? '' : trimmed.substring(slashIdx);
    final candidate = Uri(scheme: 'https', host: host, path: path);
    return SecurityUtils.isSafeHttpUri(candidate) ? candidate.toString() : '';
  }

  bool _isSocialPlatform(String host) {
    final h = host.toLowerCase();
    return h.contains('instagram') ||
        h.contains('instagr') ||
        h.contains('facebook') ||
        h.startsWith('fb.') ||
        h.contains('.fb.') ||
        h.contains('threads') ||
        h.contains('tiktok') ||
        h == 'x.com' ||
        h.endsWith('.x.com') ||
        h.contains('twitter') ||
        h.contains('linkedin');
  }

  Future<LinkPreviewResult> fetchPreview(String rawUrl) async {
    final normalized = normalizeUrl(rawUrl);
    final uri = Uri.tryParse(normalized);
    if (uri == null || uri.host.isEmpty) {
      throw const FormatException('Please enter a valid URL.');
    }

    if (kIsWeb) {
      return _fetchViaCloudflareWorker(normalized, uri);
    }

    // Social platforms serve full Open Graph previews to WhatsApp / Facebook
    // link crawlers, whereas standard browser UAs often hit a login shell.
    final headerSequence = _isSocialPlatform(uri.host)
        ? <Map<String, String>>[
            _whatsappHeaders,
            _facebookBotHeaders,
            _twitterBotHeaders,
            _browserHeaders,
          ]
        : <Map<String, String>>[
            _browserHeaders,
            _whatsappHeaders,
            _facebookBotHeaders,
          ];

    LinkPreviewResult? bestResult;

    for (final headers in headerSequence) {
      try {
        final result = await _fetchWithHeaders(normalized, uri, headers);
        if (result == null) continue;

        final hasRealImage =
            result.imageUrl != null && !_isGenericLogo(result.imageUrl!);
        final lowerTitle = result.title.toLowerCase();
        final hasRichText =
            result.description.isNotEmpty ||
            (result.title.isNotEmpty &&
                lowerTitle != 'instagram' &&
                lowerTitle != 'facebook' &&
                lowerTitle != 'login • instagram');

        if (bestResult == null) {
          bestResult = result;
        } else {
          final bestHasRealImage = bestResult.imageUrl != null &&
              !_isGenericLogo(bestResult.imageUrl!);
          if ((hasRealImage && !bestHasRealImage) ||
              (hasRealImage == bestHasRealImage &&
                  result.description.length > bestResult.description.length)) {
            bestResult = result;
          }
        }

        if (hasRealImage && hasRichText) {
          return result;
        }
      } catch (_) {
        // Try next User-Agent strategy
      }
    }

    // Fallback for Instagram posts/reels via public embed endpoint
    if (uri.host.toLowerCase().contains('instagram') &&
        (bestResult == null ||
            bestResult.imageUrl == null ||
            _isGenericLogo(bestResult.imageUrl!))) {
      final igFallback = await _fetchInstagramEmbedFallback(normalized, uri);
      if (igFallback != null) {
        bestResult = LinkPreviewResult(
          normalizedUrl: normalized,
          title: igFallback.title.isNotEmpty
              ? igFallback.title
              : (bestResult?.title ?? uri.host),
          description: igFallback.description.isNotEmpty
              ? igFallback.description
              : (bestResult?.description ?? ''),
          imageUrl: igFallback.imageUrl ?? bestResult?.imageUrl,
        );
      }
    }

    if (bestResult != null) {
      return bestResult;
    }

    return LinkPreviewResult(
      normalizedUrl: normalized,
      title: uri.host.replaceFirst(RegExp(r'^www\.'), ''),
      description: '',
    );
  }

  Future<LinkPreviewResult?> _fetchWithHeaders(
    String normalizedUrl,
    Uri initialUri,
    Map<String, String> headers,
  ) async {
    final response = await _dio.get<String>(
      normalizedUrl,
      options: Options(
        responseType: ResponseType.plain,
        headers: headers,
      ),
    );

    final htmlBody = response.data ?? '';
    if (htmlBody.trim().isEmpty) return null;

    final finalUri =
        response.realUri.host.isNotEmpty ? response.realUri : initialUri;
    final doc = html_parser.parse(htmlBody);

    final title = _firstNonEmpty([
          _metaContent(doc, property: 'og:title'),
          _metaContent(doc, name: 'twitter:title'),
          doc.querySelector('title')?.text,
          finalUri.host.replaceFirst(RegExp(r'^www\.'), ''),
        ]) ??
        finalUri.host;

    final description = _firstNonEmpty([
          _metaContent(doc, property: 'og:description'),
          _metaContent(doc, name: 'twitter:description'),
          _metaContent(doc, name: 'description'),
        ]) ??
        '';

    final candidates = <String?>[
      _metaContent(doc, property: 'og:image:secure_url'),
      _metaContent(doc, property: 'og:image'),
      _metaContent(doc, name: 'twitter:image'),
      _metaContent(doc, name: 'twitter:image:src'),
      _linkHref(doc, 'image_src'),
      _linkHref(doc, 'apple-touch-icon'),
      _linkHref(doc, 'icon'),
    ];

    String? resolvedImage;
    for (final raw in candidates) {
      if (raw == null || raw.trim().isEmpty || raw.startsWith('data:')) {
        continue;
      }
      final resolved = _resolveUrl(finalUri, raw.trim());
      if (resolved == null) continue;

      if (!_isGenericLogo(resolved)) {
        resolvedImage = resolved;
        break;
      }
      resolvedImage ??= resolved;
    }

    return LinkPreviewResult(
      normalizedUrl: normalizedUrl,
      title: title,
      description: description,
      imageUrl: resolvedImage,
    );
  }

  Future<LinkPreviewResult?> _fetchInstagramEmbedFallback(
    String normalizedUrl,
    Uri uri,
  ) async {
    try {
      final segments = uri.pathSegments.where((s) => s.isNotEmpty).toList();
      if (segments.length < 2) return null;
      final type = segments[0]; // reel, reels, p, tv
      final code = segments[1];
      if (!const ['reel', 'reels', 'p', 'tv'].contains(type)) return null;

      final embedUri = Uri.https(uri.host, '/$type/$code/embed/captioned/');
      final response = await _dio.get<String>(
        embedUri.toString(),
        options: Options(
          responseType: ResponseType.plain,
          headers: _browserHeaders,
        ),
      );

      final htmlBody = response.data ?? '';
      if (htmlBody.isEmpty) return null;

      final doc = html_parser.parse(htmlBody);
      String? imageUrl = doc
          .querySelector('img.EmbeddedMediaImage')
          ?.attributes['src'];

      if (imageUrl == null || imageUrl.isEmpty) {
        for (final img in doc.querySelectorAll('img')) {
          final src = img.attributes['src'] ?? '';
          if (src.isNotEmpty && !_isGenericLogo(src)) {
            imageUrl = src;
            break;
          }
        }
      }

      final username = doc.querySelector('.UsernameText')?.text.trim() ?? '';
      final caption = doc.querySelector('.Caption')?.text.trim() ?? '';

      return LinkPreviewResult(
        normalizedUrl: normalizedUrl,
        title: username.isNotEmpty ? '$username on Instagram' : '',
        description: caption.replaceAll(RegExp(r'\s+'), ' '),
        imageUrl: imageUrl,
      );
    } catch (_) {
      return null;
    }
  }

  bool _isGenericLogo(String imageUrl) {
    final parsed = Uri.tryParse(imageUrl);
    final path = (parsed?.path ?? imageUrl).toLowerCase();
    return path.contains('/rsrc') ||
        path.contains('rsrc.php') ||
        path.contains('/static/') ||
        path.contains('fb_icon') ||
        path.endsWith('.ico') ||
        path.contains('favicon');
  }

  String? _resolveUrl(Uri baseUri, String raw) {
    try {
      final resolved = baseUri.resolve(raw);
      return SecurityUtils.isSafeHttpUri(resolved) ? resolved.toString() : null;
    } catch (_) {
      return null;
    }
  }

  String? _metaContent(dom.Document doc, {String? property, String? name}) {
    final selector = property != null
        ? 'meta[property="$property"]'
        : 'meta[name="$name"]';
    return doc.querySelector(selector)?.attributes['content'];
  }

  String? _linkHref(dom.Document doc, String relContains) {
    for (final link in doc.querySelectorAll('link')) {
      final rel = (link.attributes['rel'] ?? '').toLowerCase();
      if (rel.contains(relContains)) {
        final href = link.attributes['href'];
        if (href != null && href.trim().isNotEmpty) {
          return href.trim();
        }
      }
    }
    return null;
  }

  Future<LinkPreviewResult> _fetchViaCloudflareWorker(
    String normalizedUrl,
    Uri uri,
  ) async {
    final base = workerBaseUrl.trim();

    // 1. Primary on Web: Cloudflare Worker (when PREVIEW_WORKER_URL is set)
    if (base.isNotEmpty) {
      try {
        final cleanBase =
            base.endsWith('/') ? base.substring(0, base.length - 1) : base;
        final baseUri = Uri.parse(cleanBase);
        final endpoint = baseUri.replace(
          path: '/preview',
          queryParameters: {'url': normalizedUrl},
        );

        final res = await _dio.get<Map<String, dynamic>>(endpoint.toString());
        final data = res.data;
        if (data != null) {
          final title = (data['title'] as String?)?.trim() ?? '';
          final description = (data['description'] as String?)?.trim() ?? '';
          final imageUrl = (data['imageUrl'] as String?)?.trim();
          return LinkPreviewResult(
            normalizedUrl: normalizedUrl,
            title: title.isNotEmpty
                ? title
                : uri.host.replaceFirst(RegExp(r'^www\.'), ''),
            description: description,
            imageUrl:
                (imageUrl != null && imageUrl.isNotEmpty) ? imageUrl : null,
          );
        }
      } catch (_) {
        // Fall through to Microlink fallback
      }
    }

    // 2. Fallback for local Web debug (`flutter run -d chrome` without --dart-define)
    //    or if the Worker is temporarily unreachable.
    try {
      final microlinkUri = Uri.https('api.microlink.io', '/', {
        'url': normalizedUrl,
      });
      final res = await _dio.get<Map<String, dynamic>>(microlinkUri.toString());
      final data = res.data?['data'];
      if (data is Map) {
        final title = (data['title'] as String?)?.trim() ?? '';
        final description = (data['description'] as String?)?.trim() ?? '';
        final imageMap = data['image'];
        final logoMap = data['logo'];
        final imageUrl = (imageMap is Map ? imageMap['url'] as String? : null) ??
            (logoMap is Map ? logoMap['url'] as String? : null);
        return LinkPreviewResult(
          normalizedUrl: normalizedUrl,
          title: title.isNotEmpty
              ? title
              : uri.host.replaceFirst(RegExp(r'^www\.'), ''),
          description: description,
          imageUrl: (imageUrl != null && imageUrl.trim().isNotEmpty)
              ? imageUrl.trim()
              : null,
        );
      }
    } catch (_) {
      // Fall back gracefully to domain title
    }

    return LinkPreviewResult(
      normalizedUrl: normalizedUrl,
      title: uri.host.replaceFirst(RegExp(r'^www\.'), ''),
      description: '',
    );
  }

  String? _firstNonEmpty(List<String?> values) {
    for (final v in values) {
      if (v != null && v.trim().isNotEmpty) {
        return v.trim().replaceAll(RegExp(r'\s+'), ' ');
      }
    }
    return null;
  }
}
