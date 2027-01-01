import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/security/url_security.dart';
import '../../data/models/link_item.dart';
import '../../data/services/link_preview_service.dart';
import '../../logic/links_cubit.dart';
import 'smart_taxonomy_fields.dart';
import 'text_prompt_dialog.dart';
import 'thumbnail_view.dart';

/// Opens a responsive Link Details sheet (modal bottom sheet on phones, centered
/// sheet dialog on tablets/desktop) with an in-place Edit toggle that smoothly
/// transforms the content into editable fields.
Future<void> showLinkDetailSheet(
  BuildContext context, {
  required LinkItem item,
  required LinkPreviewService previewService,
  required List<String> existingCategories,
  required List<String> existingTags,
  required Future<void> Function(LinkDraft draft) onSave,
  required VoidCallback onDelete,
  required ValueChanged<String> onCategoryTap,
  required ValueChanged<String> onTagTap,
  bool startInEditMode = false,
}) async {
  final isMobile = MediaQuery.sizeOf(context).width < 600;

  Widget buildContent() => _LinkDetailSheetBody(
        item: item,
        previewService: previewService,
        existingCategories: existingCategories,
        existingTags: existingTags,
        onSave: onSave,
        onDelete: onDelete,
        onCategoryTap: onCategoryTap,
        onTagTap: onTagTap,
        startInEditMode: startInEditMode,
        isBottomSheet: isMobile,
      );

  if (isMobile) {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetCtx) {
        final bottomInset = MediaQuery.viewInsetsOf(sheetCtx).bottom;
        final maxHeight = (MediaQuery.sizeOf(sheetCtx).height - bottomInset)
            .clamp(280.0, MediaQuery.sizeOf(sheetCtx).height * 0.92);
        return AnimatedPadding(
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOut,
          padding: EdgeInsets.only(bottom: bottomInset),
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: maxHeight),
            child: buildContent(),
          ),
        );
      },
    );
  } else {
    await showDialog<void>(
      context: context,
      builder: (dialogCtx) {
        final bottomInset = MediaQuery.viewInsetsOf(dialogCtx).bottom;
        final availableHeight =
            (MediaQuery.sizeOf(dialogCtx).height - bottomInset) * 0.90;
        return Dialog(
          insetPadding:
              const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          clipBehavior: Clip.antiAlias,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: 660,
              maxHeight: availableHeight.clamp(280.0, 900.0),
            ),
            child: buildContent(),
          ),
        );
      },
    );
  }
}

class _LinkDetailSheetBody extends StatefulWidget {
  const _LinkDetailSheetBody({
    required this.item,
    required this.previewService,
    required this.existingCategories,
    required this.existingTags,
    required this.onSave,
    required this.onDelete,
    required this.onCategoryTap,
    required this.onTagTap,
    required this.startInEditMode,
    required this.isBottomSheet,
  });

  final LinkItem item;
  final LinkPreviewService previewService;
  final List<String> existingCategories;
  final List<String> existingTags;
  final Future<void> Function(LinkDraft draft) onSave;
  final VoidCallback onDelete;
  final ValueChanged<String> onCategoryTap;
  final ValueChanged<String> onTagTap;
  final bool startInEditMode;
  final bool isBottomSheet;

  @override
  State<_LinkDetailSheetBody> createState() => _LinkDetailSheetBodyState();
}

class _LinkDetailSheetBodyState extends State<_LinkDetailSheetBody> {
  static const _defaultCategories = [
    kUncategorizedCategory,
    'Development',
    'Design',
    'Articles',
    'Tools',
    'Videos',
  ];

  static final _arabicRegex = RegExp(r'[\u0600-\u06FF]');

  late bool _isEditing;
  bool _isSaving = false;
  bool _isFetching = false;
  String? _fetchNotice;

  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _urlCtrl;
  late final TextEditingController _titleCtrl;
  late final TextEditingController _descCtrl;
  late final TextEditingController _categoryCtrl;
  late final TextEditingController _tagInputCtrl;

  late List<String> _tags;
  String? _thumbnailUrl;
  String? _pickedLocalImagePath;
  String? _existingCachedPath;
  bool _removeThumbnail = false;

  late LinkItem _displayItem;

  @override
  void initState() {
    super.initState();
    _isEditing = widget.startInEditMode;
    _displayItem = widget.item;
    _urlCtrl = TextEditingController(text: widget.item.url);
    _titleCtrl = TextEditingController(text: widget.item.title);
    _descCtrl = TextEditingController(text: widget.item.description);
    _categoryCtrl = TextEditingController(text: widget.item.category);
    _tagInputCtrl = TextEditingController();
    _tags = List<String>.from(widget.item.tags);
    _thumbnailUrl = widget.item.thumbnailUrl;
    _existingCachedPath = widget.item.thumbnailLocalPath;
  }

  @override
  void dispose() {
    _urlCtrl.dispose();
    _titleCtrl.dispose();
    _descCtrl.dispose();
    _categoryCtrl.dispose();
    _tagInputCtrl.dispose();
    super.dispose();
  }

  TextDirection _directionFor(String text) =>
      _arabicRegex.hasMatch(text) ? TextDirection.rtl : TextDirection.ltr;

  List<String> get _suggestedCategories {
    final set = <String>{..._defaultCategories, ...widget.existingCategories};
    return set.toList()..sort();
  }

  String _formatDate(DateTime dt) {
    final y = dt.year;
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    return '$y-$m-$d  $hh:$mm';
  }

  void _resetEditFieldsFromDisplay() {
    _urlCtrl.text = _displayItem.url;
    _titleCtrl.text = _displayItem.title;
    _descCtrl.text = _displayItem.description;
    _categoryCtrl.text = _displayItem.category;
    _tagInputCtrl.clear();
    _tags = List<String>.from(_displayItem.tags);
    _thumbnailUrl = _displayItem.thumbnailUrl;
    _existingCachedPath = _displayItem.thumbnailLocalPath;
    _pickedLocalImagePath = null;
    _removeThumbnail = false;
    _fetchNotice = null;
  }

  Future<void> _openUrl() async {
    final uri = SecurityUtils.tryParseSafeHttpUri(_displayItem.url);
    if (uri != null) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  void _copyUrl() {
    Clipboard.setData(ClipboardData(text: _displayItem.url));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(context.l10n.urlCopied),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  Future<void> _fetchPreview() async {
    final l10n = context.l10n;
    final raw = _urlCtrl.text.trim();
    if (raw.isEmpty) {
      setState(() => _fetchNotice = l10n.enterUrlFirst);
      return;
    }
    setState(() {
      _isFetching = true;
      _fetchNotice = null;
    });
    try {
      final result = await widget.previewService.fetchPreview(raw);
      if (!mounted) return;
      final liveL10n = context.l10n;
      setState(() {
        _urlCtrl.text = result.normalizedUrl;
        _titleCtrl.text = result.title;
        _descCtrl.text = result.description;
        if (result.imageUrl != null) {
          _thumbnailUrl = result.imageUrl;
          _pickedLocalImagePath = null;
          _existingCachedPath = null;
          _removeThumbnail = false;
        }
        _fetchNotice = result.imageUrl == null
            ? liveL10n.previewFetchedShortNoImage
            : liveL10n.previewUpdatedSuccess;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _fetchNotice = context.l10n.previewFetchFailedShort);
    } finally {
      if (mounted) setState(() => _isFetching = false);
    }
  }

  Future<void> _pickLocalImage() async {
    final result = await FilePicker.platform.pickFiles(
      dialogTitle: context.l10n.chooseCustomThumbnail,
      type: FileType.image,
      withData: kIsWeb,
    );
    if (result == null || result.files.isEmpty || !mounted) return;

    if (kIsWeb) {
      final file = result.files.single;
      final bytes = file.bytes;
      if (bytes == null || bytes.isEmpty) return;
      final ext = (file.extension ?? 'jpg').toLowerCase();
      final mime = ext == 'png'
          ? 'image/png'
          : ext == 'webp'
              ? 'image/webp'
              : ext == 'gif'
                  ? 'image/gif'
                  : 'image/jpeg';
      setState(() {
        _pickedLocalImagePath = 'data:$mime;base64,${base64Encode(bytes)}';
        _thumbnailUrl = null;
        _removeThumbnail = false;
      });
      return;
    }

    final path = result.files.single.path;
    if (path != null) {
      setState(() {
        _pickedLocalImagePath = path;
        _thumbnailUrl = null;
        _removeThumbnail = false;
      });
    }
  }

  Future<void> _promptCustomImageUrl() async {
    final l10n = context.l10n;
    final chosen = await showTextPromptDialog(
      context,
      title: l10n.customThumbnailUrl,
      labelText: l10n.imageUrl,
      hintText: l10n.pasteImageAddress,
      initialValue: _thumbnailUrl ?? '',
      prefixIcon: Icons.image_rounded,
      keyboardType: TextInputType.url,
      textDirection: TextDirection.ltr,
      confirmLabel: l10n.apply,
      cancelLabel: l10n.cancel,
      maxWidth: 420,
    );

    if (chosen != null && chosen.isNotEmpty && mounted) {
      final safeUri = SecurityUtils.tryParseSafeHttpUri(chosen);
      if (safeUri == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.enterValidUrl)),
        );
        return;
      }
      setState(() {
        _thumbnailUrl = safeUri.toString();
        _pickedLocalImagePath = null;
        _existingCachedPath = null;
        _removeThumbnail = false;
      });
    }
  }

  void _addTags(List<String> newTags) {
    setState(() {
      for (final t in newTags) {
        if (!_tags.any((e) => e.toLowerCase() == t.toLowerCase())) {
          _tags.add(t);
        }
      }
    });
  }

  Future<void> _saveEdits() async {
    if (!_formKey.currentState!.validate()) return;

    final pendingTagText = _tagInputCtrl.text.trim();
    if (pendingTagText.isNotEmpty) {
      final extra = pendingTagText
          .split(RegExp(r'[,،]'))
          .map((e) => e.trim().replaceFirst(RegExp(r'^#'), ''))
          .where((e) => e.isNotEmpty)
          .toList();
      _addTags(extra);
      _tagInputCtrl.clear();
    }

    final normalizedUrl = widget.previewService.normalizeUrl(_urlCtrl.text);
    final draft = LinkDraft(
      url: normalizedUrl,
      title: _titleCtrl.text.trim(),
      description: _descCtrl.text.trim(),
      category: _categoryCtrl.text.trim().isEmpty
          ? kUncategorizedCategory
          : _categoryCtrl.text.trim(),
      tags: List<String>.from(_tags),
      thumbnailUrl: _thumbnailUrl,
      pickedLocalImagePath: _pickedLocalImagePath,
      removeThumbnail: _removeThumbnail,
    );

    setState(() => _isSaving = true);
    try {
      await widget.onSave(draft);
      if (!mounted) return;
      setState(() {
        _displayItem = _displayItem.copyWith(
          url: draft.url,
          title: draft.title.isEmpty ? draft.url : draft.title,
          description: draft.description,
          category: draft.category,
          tags: draft.tags,
          thumbnailUrl: draft.removeThumbnail ? null : draft.thumbnailUrl,
          clearThumbnailUrl: draft.removeThumbnail,
          thumbnailLocalPath: draft.removeThumbnail
              ? null
              : (draft.pickedLocalImagePath ?? _displayItem.thumbnailLocalPath),
          clearThumbnailLocalPath: draft.removeThumbnail,
          updatedAt: DateTime.now(),
        );
        _isSaving = false;
        _isEditing = false;
      });
    } catch (_) {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final l10n = context.l10n;
    final horizontalPad = widget.isBottomSheet ? 16.0 : 22.0;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Top header bar
        Padding(
          padding: EdgeInsetsDirectional.fromSTEB(
            horizontalPad,
            widget.isBottomSheet ? 0 : 14,
            10,
            10,
          ),
          child: Row(
            children: [
              Icon(
                _isEditing ? Icons.edit_rounded : Icons.article_rounded,
                color: scheme.primary,
                size: 21,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  _isEditing ? l10n.editLink : l10n.linkDetails,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (!_isEditing)
                FilledButton.tonalIcon(
                  onPressed: () {
                    _resetEditFieldsFromDisplay();
                    setState(() => _isEditing = true);
                  },
                  icon: const Icon(Icons.edit_rounded, size: 17),
                  label: Text(l10n.edit),
                  style: FilledButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                  ),
                ),
              const SizedBox(width: 4),
              IconButton(
                tooltip: l10n.close,
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close_rounded),
              ),
            ],
          ),
        ),
        const Divider(height: 1),

        // Smooth animated switch between View Mode and Edit Mode
        Flexible(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 220),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeInCubic,
            child: _isEditing
                ? _buildEditBody(context, horizontalPad)
                : _buildViewBody(context, horizontalPad),
          ),
        ),

        const Divider(height: 1),
        _buildFooterBar(context, horizontalPad),
      ],
    );
  }

  Widget _buildViewBody(BuildContext context, double pad) {
    final scheme = Theme.of(context).colorScheme;
    final l10n = context.l10n;
    final titleDir = _directionFor(_displayItem.title);
    final descDir = _directionFor(_displayItem.description);

    return SingleChildScrollView(
      key: const ValueKey('view_mode'),
      padding: EdgeInsets.all(pad),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ThumbnailView(
            localPath: _displayItem.thumbnailLocalPath,
            networkUrl: _displayItem.thumbnailUrl,
            fallbackLabel: _displayItem.domain,
            borderRadius: BorderRadius.circular(14),
            adaptive: true,
            maxAdaptiveHeight: 360,
            minAdaptiveHeight: 150,
          ),
          const SizedBox(height: 16),

          SelectableText(
            _displayItem.title,
            textDirection: titleDir,
            style: const TextStyle(
              fontSize: 19,
              fontWeight: FontWeight.w700,
              height: 1.35,
            ),
          ),
          const SizedBox(height: 10),

          // URL bar
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHighest.withAlpha(130),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: scheme.outlineVariant.withAlpha(100)),
            ),
            child: Row(
              children: [
                Icon(Icons.link_rounded, size: 17, color: scheme.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: SelectableText(
                    _displayItem.url,
                    textDirection: TextDirection.ltr,
                    maxLines: 2,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: scheme.primary,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: l10n.copyUrl,
                  visualDensity: VisualDensity.compact,
                  onPressed: _copyUrl,
                  icon: const Icon(Icons.content_copy_rounded, size: 17),
                ),
              ],
            ),
          ),

          if (_displayItem.description.isNotEmpty) ...[
            const SizedBox(height: 14),
            SelectableText(
              _displayItem.description,
              textDirection: descDir,
              style: TextStyle(
                fontSize: 14,
                color: scheme.onSurfaceVariant,
                height: 1.55,
              ),
            ),
          ],

          const SizedBox(height: 16),

          // Category & Tags
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ActionChip(
                avatar: Icon(
                  Icons.folder_rounded,
                  size: 16,
                  color: scheme.primary,
                ),
                label: Text(
                  l10n.displayCategory(_displayItem.category),
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                onPressed: () {
                  Navigator.of(context).pop();
                  widget.onCategoryTap(_displayItem.category);
                },
              ),
              ..._displayItem.tags.map(
                (tag) => ActionChip(
                  avatar: Icon(
                    Icons.sell_rounded,
                    size: 14,
                    color: scheme.onSurfaceVariant,
                  ),
                  label: Text('#$tag', style: const TextStyle(fontSize: 12)),
                  onPressed: () {
                    Navigator.of(context).pop();
                    widget.onTagTap(tag);
                  },
                ),
              ),
            ],
          ),

          const SizedBox(height: 16),
          Row(
            children: [
              Icon(
                Icons.schedule_rounded,
                size: 14,
                color: scheme.onSurfaceVariant,
              ),
              const SizedBox(width: 6),
              Text(
                l10n.savedAt(_formatDate(_displayItem.createdAt)),
                style: TextStyle(
                  fontSize: 11.5,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildEditBody(BuildContext context, double pad) {
    final scheme = Theme.of(context).colorScheme;
    final l10n = context.l10n;
    final isMobile = widget.isBottomSheet;
    final previewLocalPath = _removeThumbnail
        ? null
        : (_pickedLocalImagePath ?? _existingCachedPath);
    final previewRemoteUrl = _removeThumbnail ? null : _thumbnailUrl;
    final fallbackHost = Uri.tryParse(
          widget.previewService.normalizeUrl(_urlCtrl.text),
        )?.host ??
        'Link';

    return SingleChildScrollView(
      key: const ValueKey('edit_mode'),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: EdgeInsets.fromLTRB(pad, pad, pad, pad + 24),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // URL + Fetch
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _urlCtrl,
                    keyboardType: TextInputType.url,
                    textDirection: TextDirection.ltr,
                    decoration: InputDecoration(
                      labelText: l10n.url,
                      prefixIcon: const Icon(Icons.link_rounded, size: 20),
                    ),
                    validator: (val) {
                      final v = val?.trim() ?? '';
                      if (v.isEmpty) return l10n.urlRequired;
                      final uri = Uri.tryParse(
                        widget.previewService.normalizeUrl(v),
                      );
                      if (uri == null || uri.host.isEmpty) {
                        return l10n.enterValidUrl;
                      }
                      return null;
                    },
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  height: 48,
                  child: FilledButton.tonalIcon(
                    onPressed: _isFetching ? null : _fetchPreview,
                    icon: _isFetching
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.auto_awesome_rounded, size: 18),
                    label: Text(_isFetching ? '...' : l10n.fetch),
                  ),
                ),
              ],
            ),
            if (_fetchNotice != null) ...[
              const SizedBox(height: 6),
              Text(
                _fetchNotice!,
                style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
              ),
            ],
            const SizedBox(height: 14),

            // Thumbnail controls
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                SizedBox(
                  width: 96,
                  height: 74,
                  child: ThumbnailView(
                    localPath: previewLocalPath,
                    networkUrl: previewRemoteUrl,
                    fallbackLabel: fallbackHost,
                    borderRadius: BorderRadius.circular(10),
                    fit: BoxFit.cover,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      OutlinedButton.icon(
                        onPressed: _pickLocalImage,
                        icon: const Icon(Icons.upload_rounded, size: 16),
                        label: Text(
                          l10n.uploadShort,
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                      OutlinedButton.icon(
                        onPressed: _promptCustomImageUrl,
                        icon: const Icon(Icons.image_rounded, size: 16),
                        label: Text(
                          l10n.urlShort,
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                      TextButton.icon(
                        onPressed: () => setState(() {
                          _thumbnailUrl = null;
                          _pickedLocalImagePath = null;
                          _existingCachedPath = null;
                          _removeThumbnail = true;
                        }),
                        icon: const Icon(Icons.hide_image_rounded, size: 16),
                        label: Text(
                          l10n.clearShort,
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),

            TextFormField(
              controller: _titleCtrl,
              decoration: InputDecoration(
                labelText: l10n.title,
                hintText: l10n.pageTitleHint,
                prefixIcon: const Icon(Icons.title_rounded, size: 20),
              ),
            ),
            const SizedBox(height: 12),

            TextFormField(
              controller: _descCtrl,
              minLines: 2,
              maxLines: 4,
              decoration: InputDecoration(
                labelText: l10n.description,
                hintText: l10n.descHint,
                prefixIcon: const Icon(Icons.notes_rounded, size: 20),
              ),
            ),
            const SizedBox(height: 14),

            SmartCategoryField(
              controller: _categoryCtrl,
              categories: _suggestedCategories,
            ),
            const SizedBox(height: 14),

            SmartTagsField(
              controller: _tagInputCtrl,
              selectedTags: _tags,
              allExistingTags: widget.existingTags,
              onAddTags: _addTags,
              onRemoveTag: (tag) => setState(() => _tags.remove(tag)),
              isMobile: isMobile,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFooterBar(BuildContext context, double pad) {
    final scheme = Theme.of(context).colorScheme;
    final l10n = context.l10n;
    if (_isEditing) {
      return Padding(
        padding: EdgeInsets.fromLTRB(pad, 10, pad, 12),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            TextButton(
              onPressed: _isSaving
                  ? null
                  : () {
                      _resetEditFieldsFromDisplay();
                      setState(() => _isEditing = false);
                    },
              child: Text(l10n.cancel),
            ),
            const SizedBox(width: 8),
            FilledButton.icon(
              onPressed: _isSaving ? null : _saveEdits,
              icon: _isSaving
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.check_rounded, size: 18),
              label: Text(_isSaving ? l10n.saving : l10n.saveChanges),
            ),
          ],
        ),
      );
    }

    return Padding(
      padding: EdgeInsets.fromLTRB(pad, 10, pad, 12),
      child: Row(
        children: [
          IconButton.outlined(
            tooltip: l10n.delete,
            onPressed: () {
              Navigator.of(context).pop();
              widget.onDelete();
            },
            icon: Icon(
              Icons.delete_outline_rounded,
              size: 20,
              color: scheme.error,
            ),
          ),
          const SizedBox(width: 8),
          IconButton.outlined(
            tooltip: l10n.copyLink,
            onPressed: _copyUrl,
            icon: const Icon(Icons.content_copy_rounded, size: 19),
          ),
          const Spacer(),
          FilledButton.icon(
            onPressed: _openUrl,
            icon: const Icon(Icons.open_in_new_rounded, size: 18),
            label: Text(l10n.openInBrowser),
          ),
        ],
      ),
    );
  }
}
