import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../core/platform/platform_io.dart';
import '../../data/services/link_preview_service.dart';

/// Displays a cached local thumbnail (disk file on native or inline Base64 data
/// URI on web), falling back to a remote URL (proxied via Cloudflare Worker on
/// web when configured) or a styled gradient placeholder.
class ThumbnailView extends StatefulWidget {
  const ThumbnailView({
    super.key,
    this.localPath,
    this.networkUrl,
    required this.fallbackLabel,
    this.borderRadius = BorderRadius.zero,
    this.adaptive = false,
    this.maxAdaptiveHeight = 420,
    this.minAdaptiveHeight = 140,
    this.fit = BoxFit.cover,
  });

  final String? localPath;
  final String? networkUrl;
  final String fallbackLabel;
  final BorderRadius borderRadius;
  final bool adaptive;
  final double maxAdaptiveHeight;
  final double minAdaptiveHeight;
  final BoxFit fit;

  @override
  State<ThumbnailView> createState() => _ThumbnailViewState();
}

class _ThumbnailViewState extends State<ThumbnailView> {
  ImageStream? _imageStream;
  ImageStreamListener? _listener;
  Size? _naturalSize;
  bool _hasLoadError = false;
  Uint8List? _decodedDataBytes;

  Uint8List? _tryDecodeDataUri(String? path) {
    if (path == null || !path.startsWith('data:image/')) return null;
    final comma = path.indexOf(',');
    if (comma == -1) return null;
    try {
      return base64Decode(path.substring(comma + 1));
    } catch (_) {
      return null;
    }
  }

  String? get _effectiveNetworkUrl {
    final raw = widget.networkUrl?.trim();
    if (raw == null || raw.isEmpty) return null;
    return LinkPreviewService.resolveWebImageUrl(raw);
  }

  ImageProvider? _resolveProvider() {
    if (_decodedDataBytes != null && _decodedDataBytes!.isNotEmpty) {
      return MemoryImage(_decodedDataBytes!);
    }
    if (widget.localPath != null &&
        widget.localPath!.isNotEmpty &&
        !widget.localPath!.startsWith('data:image/')) {
      final provider = localFileImageProvider(widget.localPath!);
      if (provider != null) return provider;
    }
    final netUrl = _effectiveNetworkUrl;
    if (netUrl != null) {
      return NetworkImage(netUrl);
    }
    return null;
  }

  bool get _hasAnyImageSource {
    if (_decodedDataBytes != null && _decodedDataBytes!.isNotEmpty) return true;
    if (widget.localPath != null &&
        widget.localPath!.isNotEmpty &&
        !widget.localPath!.startsWith('data:image/') &&
        localFileExistsSync(widget.localPath!)) {
      return true;
    }
    return _effectiveNetworkUrl != null;
  }

  @override
  void initState() {
    super.initState();
    _decodedDataBytes = _tryDecodeDataUri(widget.localPath);
    _resolveImageMetrics();
  }

  @override
  void didUpdateWidget(covariant ThumbnailView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.localPath != widget.localPath ||
        oldWidget.networkUrl != widget.networkUrl ||
        oldWidget.adaptive != widget.adaptive) {
      _decodedDataBytes = _tryDecodeDataUri(widget.localPath);
      _naturalSize = null;
      _hasLoadError = false;
      _resolveImageMetrics();
    }
  }

  void _resolveImageMetrics() {
    _unsubscribe();
    if (!widget.adaptive) return;
    final provider = _resolveProvider();
    if (provider == null) return;

    final stream = provider.resolve(const ImageConfiguration());
    final listener = ImageStreamListener(
      (ImageInfo info, bool _) {
        if (!mounted) return;
        final w = info.image.width.toDouble();
        final h = info.image.height.toDouble();
        if (w > 0 && h > 0) {
          setState(() {
            _naturalSize = Size(w, h);
            _hasLoadError = false;
          });
        }
      },
      onError: (_, __) {
        if (!mounted) return;
        setState(() => _hasLoadError = true);
      },
    );
    stream.addListener(listener);
    _imageStream = stream;
    _listener = listener;
  }

  void _unsubscribe() {
    if (_imageStream != null && _listener != null) {
      _imageStream!.removeListener(_listener!);
    }
    _imageStream = null;
    _listener = null;
  }

  @override
  void dispose() {
    _unsubscribe();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.adaptive) {
      return ClipRRect(
        borderRadius: widget.borderRadius,
        child: _buildRawImage(context, fit: widget.fit),
      );
    }

    if (_hasLoadError || !_hasAnyImageSource) {
      return ClipRRect(
        borderRadius: widget.borderRadius,
        child: SizedBox(
          width: double.infinity,
          height: 150,
          child: _buildPlaceholder(context),
        ),
      );
    }

    return ClipRRect(
      borderRadius: widget.borderRadius,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final cardWidth =
              constraints.maxWidth.isFinite ? constraints.maxWidth : 320.0;
          final isDark = Theme.of(context).brightness == Brightness.dark;
          final backdropColor =
              isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9);

          if (_naturalSize == null) {
            return Container(
              width: double.infinity,
              height: 180,
              color: backdropColor,
              child: _buildRawImage(context, fit: BoxFit.contain),
            );
          }

          final natW = _naturalSize!.width;
          final natH = _naturalSize!.height;

          if (natW < 220 && natH < 220) {
            final compactHeight = natH.clamp(110.0, 165.0);
            return Container(
              width: double.infinity,
              height: compactHeight,
              color: backdropColor,
              padding: const EdgeInsets.all(16),
              child: Center(
                child: _buildRawImage(context, fit: BoxFit.contain),
              ),
            );
          }

          final aspectRatio = natW / natH;
          final naturalHeight = cardWidth / aspectRatio;
          final clampedHeight = naturalHeight.clamp(
            widget.minAdaptiveHeight,
            widget.maxAdaptiveHeight,
          );
          final useContain = naturalHeight > widget.maxAdaptiveHeight;

          return Container(
            width: double.infinity,
            height: clampedHeight,
            color: backdropColor,
            child: _buildRawImage(
              context,
              fit: useContain ? BoxFit.contain : BoxFit.cover,
            ),
          );
        },
      ),
    );
  }

  Widget _buildRawImage(BuildContext context, {required BoxFit fit}) {
    if (_decodedDataBytes != null && _decodedDataBytes!.isNotEmpty) {
      return Image.memory(
        _decodedDataBytes!,
        fit: fit,
        width: double.infinity,
        height: double.infinity,
        errorBuilder: (_, __, ___) => _buildNetworkOrPlaceholder(context, fit),
      );
    }

    if (widget.localPath != null &&
        widget.localPath!.isNotEmpty &&
        !widget.localPath!.startsWith('data:image/') &&
        localFileExistsSync(widget.localPath!)) {
      return buildLocalFileImage(
        widget.localPath!,
        fit: fit,
        errorBuilder: (_, __, ___) => _buildNetworkOrPlaceholder(context, fit),
      );
    }

    return _buildNetworkOrPlaceholder(context, fit);
  }

  Widget _buildNetworkOrPlaceholder(BuildContext context, BoxFit fit) {
    final netUrl = _effectiveNetworkUrl;
    if (netUrl != null) {
      return Image.network(
        netUrl,
        fit: fit,
        width: double.infinity,
        height: double.infinity,
        loadingBuilder: (context, child, progress) {
          if (progress == null) return child;
          return _buildPlaceholder(context, showSpinner: true);
        },
        errorBuilder: (_, __, ___) => _buildPlaceholder(context),
      );
    }
    return _buildPlaceholder(context);
  }

  Widget _buildPlaceholder(BuildContext context, {bool showSpinner = false}) {
    final scheme = Theme.of(context).colorScheme;
    final cleanLabel = widget.fallbackLabel.trim();
    final initial = cleanLabel.isNotEmpty ? cleanLabel[0].toUpperCase() : 'L';
    final hash = cleanLabel.codeUnits.fold<int>(0, (acc, c) => acc + c);
    final hue = (hash * 37) % 360;
    final colorA = HSLColor.fromAHSL(1, hue.toDouble(), 0.45, 0.35).toColor();
    final colorB =
        HSLColor.fromAHSL(1, ((hue + 40) % 360).toDouble(), 0.50, 0.25)
            .toColor();

    return Container(
      width: double.infinity,
      height: double.infinity,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [colorA, colorB],
        ),
      ),
      child: Center(
        child: showSpinner
            ? SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: scheme.onPrimary,
                ),
              )
            : Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: Colors.white.withAlpha(36),
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      initial,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Text(
                      cleanLabel.isEmpty ? 'No Preview' : cleanLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.white.withAlpha(210),
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}
