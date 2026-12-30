import 'dart:io';

import 'package:flutter/material.dart';

/// Displays a cached local thumbnail, falling back to a remote URL or a styled
/// gradient placeholder.
///
/// When [adaptive] is true, the widget adapts to the image's natural aspect
/// ratio (like WhatsApp link cards): portrait Reels expand vertically to show
/// the full image without cropping, landscape images fit cleanly, and small
/// icons/thumbnails stay compact without ugly upscaling.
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

  ImageProvider? _resolveProvider() {
    if (widget.localPath != null && widget.localPath!.isNotEmpty) {
      final file = File(widget.localPath!);
      if (file.existsSync()) {
        return FileImage(file);
      }
    }
    if (widget.networkUrl != null && widget.networkUrl!.isNotEmpty) {
      return NetworkImage(widget.networkUrl!);
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    _resolveImageMetrics();
  }

  @override
  void didUpdateWidget(covariant ThumbnailView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.localPath != widget.localPath ||
        oldWidget.networkUrl != widget.networkUrl ||
        oldWidget.adaptive != widget.adaptive) {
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

    final hasImage =
        !_hasLoadError &&
        ((widget.localPath != null &&
                widget.localPath!.isNotEmpty &&
                File(widget.localPath!).existsSync()) ||
            (widget.networkUrl != null && widget.networkUrl!.isNotEmpty));

    if (!hasImage) {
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
          final cardWidth = constraints.maxWidth.isFinite
              ? constraints.maxWidth
              : 320.0;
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

          // Small icon/thumbnail (e.g. <= 200px wide): keep compact, centered, no blurry upscaling
          if (natW < 220 && natH < 220) {
            final compactHeight =
                natH.clamp(110.0, 165.0);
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

          // Natural proportional height for landscape, square, and portrait (Reels)
          final aspectRatio = natW / natH;
          final naturalHeight = cardWidth / aspectRatio;
          final clampedHeight = naturalHeight.clamp(
            widget.minAdaptiveHeight,
            widget.maxAdaptiveHeight,
          );

          // If image is taller than maxAdaptiveHeight, use BoxFit.contain so
          // the entire image stays visible without cutting off heads or text.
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
    if (widget.localPath != null && widget.localPath!.isNotEmpty) {
      final file = File(widget.localPath!);
      if (file.existsSync()) {
        return Image.file(
          file,
          fit: fit,
          width: double.infinity,
          height: double.infinity,
          errorBuilder: (_, __, ___) => _buildNetworkOrPlaceholder(context, fit),
        );
      }
    }
    return _buildNetworkOrPlaceholder(context, fit);
  }

  Widget _buildNetworkOrPlaceholder(BuildContext context, BoxFit fit) {
    if (widget.networkUrl != null && widget.networkUrl!.isNotEmpty) {
      return Image.network(
        widget.networkUrl!,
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
