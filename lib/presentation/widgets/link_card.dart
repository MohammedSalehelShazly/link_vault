import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/security/url_security.dart';
import '../../data/models/link_item.dart';
import 'thumbnail_view.dart';

class LinkCard extends StatefulWidget {
  const LinkCard({
    super.key,
    required this.item,
    required this.isListMode,
    required this.onTap,
    this.onLongPress,
    required this.onEdit,
    required this.onDelete,
    required this.onTagTap,
    required this.onCategoryTap,
  });

  final LinkItem item;
  final bool isListMode;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final ValueChanged<String> onTagTap;
  final ValueChanged<String> onCategoryTap;

  @override
  State<LinkCard> createState() => _LinkCardState();
}

class _LinkCardState extends State<LinkCard> {
  bool _hovered = false;

  static final _arabicRegex = RegExp(r'[\u0600-\u06FF]');

  TextDirection _directionFor(String text) {
    return _arabicRegex.hasMatch(text) ? TextDirection.rtl : TextDirection.ltr;
  }

  Future<void> _openUrl() async {
    final uri = SecurityUtils.tryParseSafeHttpUri(widget.item.url);
    if (uri != null) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  void _copyUrl() {
    Clipboard.setData(ClipboardData(text: widget.item.url));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(context.l10n.urlCopied),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF1E293B) : Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: _hovered
                ? scheme.primary.withAlpha(140)
                : scheme.outlineVariant.withAlpha(130),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withAlpha(_hovered ? 28 : 10),
              blurRadius: _hovered ? 14 : 6,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: widget.isListMode
            ? _buildListLayout(context)
            : _buildGridLayout(context),
      ),
    );
  }

  Widget _buildGridLayout(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final titleDir = _directionFor(widget.item.title);
    final descDir = _directionFor(widget.item.description);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Adaptive full-image preview header
        InkWell(
          onTap: widget.onTap,
          onLongPress: widget.onLongPress,
          child: Stack(
            children: [
              ThumbnailView(
                localPath: widget.item.thumbnailLocalPath,
                networkUrl: widget.item.thumbnailUrl,
                fallbackLabel: widget.item.domain,
                adaptive: true,
                maxAdaptiveHeight: 420,
                minAdaptiveHeight: 120,
              ),
              Positioned(
                left: 10,
                bottom: 10,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withAlpha(170),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.language_rounded,
                        size: 12,
                        color: Colors.white70,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        widget.item.domain,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (widget.item.thumbnailLocalPath != null)
                Positioned(
                  right: 8,
                  top: 8,
                  child: Tooltip(
                    message: context.l10n.cachedLocally,
                    child: Container(
                      padding: const EdgeInsets.all(5),
                      decoration: BoxDecoration(
                        color: Colors.black.withAlpha(140),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: const Icon(
                        Icons.offline_pin_rounded,
                        size: 14,
                        color: Color(0xFF4ADE80),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),

        // Content body (natural height, auto RTL/LTR)
        InkWell(
          onTap: widget.onTap,
          onLongPress: widget.onLongPress,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  widget.item.title,
                  textDirection: titleDir,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    height: 1.3,
                  ),
                ),
                if (widget.item.description.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    widget.item.description,
                    textDirection: descDir,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: scheme.onSurfaceVariant,
                      height: 1.4,
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 5,
                  children: [
                    _CategoryPill(
                      label: widget.item.category,
                      onTap: () => widget.onCategoryTap(widget.item.category),
                    ),
                    ...widget.item.tags.take(4).map(
                          (tag) => _TagPill(
                            tag: tag,
                            onTap: () => widget.onTagTap(tag),
                          ),
                        ),
                  ],
                ),
              ],
            ),
          ),
        ),

        const Divider(height: 1),
        _buildActionBar(scheme),
      ],
    );
  }

  Widget _buildListLayout(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final titleDir = _directionFor(widget.item.title);
    final descDir = _directionFor(widget.item.description);
    final backdrop = Theme.of(context).brightness == Brightness.dark
        ? const Color(0xFF0F172A)
        : const Color(0xFFF1F5F9);

    return LayoutBuilder(
      builder: (context, constraints) {
        final isNarrow = constraints.maxWidth < 560;

        if (isNarrow) {
          // Compact mobile list item (no horizontal overflow on 320px–559px)
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              InkWell(
                onTap: widget.onTap,
                onLongPress: widget.onLongPress,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 104,
                      height: 104,
                      color: backdrop,
                      child: ThumbnailView(
                        localPath: widget.item.thumbnailLocalPath,
                        networkUrl: widget.item.thumbnailUrl,
                        fallbackLabel: widget.item.domain,
                        fit: BoxFit.contain,
                      ),
                    ),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              widget.item.title,
                              textDirection: titleDir,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                height: 1.25,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              widget.item.domain,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11,
                                color: scheme.primary,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            if (widget.item.description.isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Text(
                                widget.item.description,
                                textDirection: descDir,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 5,
                              runSpacing: 4,
                              children: [
                                _CategoryPill(
                                  label: widget.item.category,
                                  onTap: () => widget.onCategoryTap(
                                    widget.item.category,
                                  ),
                                ),
                                ...widget.item.tags.take(2).map(
                                      (tag) => _TagPill(
                                        tag: tag,
                                        onTap: () => widget.onTagTap(tag),
                                      ),
                                    ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              _buildActionBar(scheme),
            ],
          );
        }

        // Wide tablet / desktop list item
        return SizedBox(
          height: 126,
          child: Row(
            children: [
              InkWell(
                onTap: widget.onTap,
                onLongPress: widget.onLongPress,
                child: Container(
                  width: 190,
                  height: 126,
                  color: backdrop,
                  child: ThumbnailView(
                    localPath: widget.item.thumbnailLocalPath,
                    networkUrl: widget.item.thumbnailUrl,
                    fallbackLabel: widget.item.domain,
                    fit: BoxFit.contain,
                  ),
                ),
              ),
              Expanded(
                child: InkWell(
                  onTap: widget.onTap,
                  onLongPress: widget.onLongPress,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                widget.item.title,
                                textDirection: titleDir,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              widget.item.domain,
                              style: TextStyle(
                                fontSize: 11.5,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          widget.item.description.isEmpty
                              ? widget.item.url
                              : widget.item.description,
                          textDirection: descDir,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                        const Spacer(),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: [
                            _CategoryPill(
                              label: widget.item.category,
                              onTap: () =>
                                  widget.onCategoryTap(widget.item.category),
                            ),
                            ...widget.item.tags.take(5).map(
                                  (tag) => _TagPill(
                                    tag: tag,
                                    onTap: () => widget.onTagTap(tag),
                                  ),
                                ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: context.l10n.openInBrowser,
                      onPressed: _openUrl,
                      icon: const Icon(Icons.open_in_new_rounded, size: 18),
                    ),
                    IconButton(
                      tooltip: context.l10n.copyLink,
                      onPressed: _copyUrl,
                      icon: const Icon(Icons.content_copy_rounded, size: 18),
                    ),
                    IconButton(
                      tooltip: context.l10n.edit,
                      onPressed: widget.onEdit,
                      icon: const Icon(Icons.edit_rounded, size: 18),
                    ),
                    IconButton(
                      tooltip: context.l10n.delete,
                      onPressed: widget.onDelete,
                      icon: Icon(
                        Icons.delete_outline_rounded,
                        size: 19,
                        color: scheme.error,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildActionBar(ColorScheme scheme) {
    final l10n = context.l10n;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      child: Row(
        children: [
          IconButton(
            tooltip: l10n.openInBrowser,
            onPressed: _openUrl,
            icon: const Icon(Icons.open_in_new_rounded, size: 17),
          ),
          IconButton(
            tooltip: l10n.copyLink,
            onPressed: _copyUrl,
            icon: const Icon(Icons.content_copy_rounded, size: 17),
          ),
          const Spacer(),
          IconButton(
            tooltip: l10n.edit,
            onPressed: widget.onEdit,
            icon: const Icon(Icons.edit_rounded, size: 17),
          ),
          IconButton(
            tooltip: l10n.delete,
            onPressed: widget.onDelete,
            icon: Icon(
              Icons.delete_outline_rounded,
              size: 18,
              color: scheme.error,
            ),
          ),
        ],
      ),
    );
  }
}

class _CategoryPill extends StatelessWidget {
  const _CategoryPill({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      borderRadius: BorderRadius.circular(6),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
        decoration: BoxDecoration(
          color: scheme.primaryContainer.withAlpha(170),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          context.l10n.displayCategory(label),
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: scheme.onPrimaryContainer,
          ),
        ),
      ),
    );
  }
}

class _TagPill extends StatelessWidget {
  const _TagPill({required this.tag, required this.onTap});

  final String tag;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      borderRadius: BorderRadius.circular(6),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          '#$tag',
          style: TextStyle(
            fontSize: 11,
            color: scheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}
