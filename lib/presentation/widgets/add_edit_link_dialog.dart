import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../../core/l10n/app_strings.dart';
import '../../data/models/link_item.dart';
import '../../data/services/link_preview_service.dart';
import '../../logic/links_cubit.dart';
import 'smart_taxonomy_fields.dart';
import 'text_prompt_dialog.dart';
import 'thumbnail_view.dart';

class AddEditLinkDialog extends StatefulWidget {
  const AddEditLinkDialog({
    super.key,
    required this.previewService,
    required this.existingCategories,
    required this.existingTags,
    this.existingItem,
  });

  final LinkPreviewService previewService;
  final List<String> existingCategories;
  final List<String> existingTags;
  final LinkItem? existingItem;

  @override
  State<AddEditLinkDialog> createState() => _AddEditLinkDialogState();
}

class _AddEditLinkDialogState extends State<AddEditLinkDialog> {
  static const _defaultCategories = [
    kUncategorizedCategory,
    'Development',
    'Design',
    'Articles',
    'Tools',
    'Videos',
  ];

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

  bool _isFetching = false;
  String? _fetchNotice;

  bool get _isEditing => widget.existingItem != null;

  @override
  void initState() {
    super.initState();
    final item = widget.existingItem;
    _urlCtrl = TextEditingController(text: item?.url ?? '');
    _titleCtrl = TextEditingController(text: item?.title ?? '');
    _descCtrl = TextEditingController(text: item?.description ?? '');
    _categoryCtrl = TextEditingController(
      text: item?.category ?? kUncategorizedCategory,
    );
    _tagInputCtrl = TextEditingController();
    _tags = List<String>.from(item?.tags ?? const []);
    _thumbnailUrl = item?.thumbnailUrl;
    _existingCachedPath = item?.thumbnailLocalPath;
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

  List<String> get _suggestedCategories {
    final set = <String>{..._defaultCategories, ...widget.existingCategories};
    return set.toList()..sort();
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
            ? liveL10n.previewFetchedNoImage
            : liveL10n.previewFetchedSuccess;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _fetchNotice = context.l10n.previewFetchFailed;
      });
    } finally {
      if (mounted) {
        setState(() => _isFetching = false);
      }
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
      final dataUri = 'data:$mime;base64,${base64Encode(bytes)}';
      setState(() {
        _pickedLocalImagePath = dataUri;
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
      setState(() {
        _thumbnailUrl = chosen;
        _pickedLocalImagePath = null;
        _existingCachedPath = null;
        _removeThumbnail = false;
      });
    }
  }

  void _clearThumbnail() {
    setState(() {
      _thumbnailUrl = null;
      _pickedLocalImagePath = null;
      _existingCachedPath = null;
      _removeThumbnail = true;
    });
  }

  void _addTagsFromInput() {
    final raw = _tagInputCtrl.text.trim();
    if (raw.isEmpty) return;
    final newTags = raw
        .split(RegExp(r'[,،]'))
        .map((e) => e.trim().replaceFirst(RegExp(r'^#'), ''))
        .where((e) => e.isNotEmpty);
    setState(() {
      for (final t in newTags) {
        if (!_tags.contains(t)) {
          _tags.add(t);
        }
      }
      _tagInputCtrl.clear();
    });
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    _addTagsFromInput();

    final normalizedUrl = widget.previewService.normalizeUrl(_urlCtrl.text);
    final draft = LinkDraft(
      url: normalizedUrl,
      title: _titleCtrl.text.trim(),
      description: _descCtrl.text.trim(),
      category: _categoryCtrl.text.trim().isEmpty
          ? kUncategorizedCategory
          : _categoryCtrl.text.trim(),
      tags: _tags,
      thumbnailUrl: _thumbnailUrl,
      pickedLocalImagePath: _pickedLocalImagePath,
      removeThumbnail: _removeThumbnail,
    );

    Navigator.of(context).pop(draft);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final l10n = context.l10n;
    final screenSize = MediaQuery.sizeOf(context);
    final isMobile = screenSize.width < 600;
    final horizontalPad = isMobile ? 16.0 : 22.0;

    final previewLocalPath = _removeThumbnail
        ? null
        : (_pickedLocalImagePath ?? _existingCachedPath);
    final previewRemoteUrl = _removeThumbnail ? null : _thumbnailUrl;
    final fallbackHost = Uri.tryParse(
          widget.previewService.normalizeUrl(_urlCtrl.text),
        )?.host ??
        'Link';

    final thumbBox = Container(
      width: isMobile ? double.infinity : 210,
      height: isMobile ? 180 : 150,
      decoration: BoxDecoration(
        color: Theme.of(context).brightness == Brightness.dark
            ? const Color(0xFF0F172A)
            : const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(10),
      ),
      child: ThumbnailView(
        localPath: previewLocalPath,
        networkUrl: previewRemoteUrl,
        fallbackLabel: fallbackHost,
        borderRadius: BorderRadius.circular(10),
        fit: BoxFit.contain,
      ),
    );

    final thumbControls = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.thumbnailPreview,
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 4),
        Text(
          l10n.cachedAutoHint,
          style: TextStyle(fontSize: 11.5, color: scheme.onSurfaceVariant),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton.icon(
              onPressed: _pickLocalImage,
              icon: const Icon(Icons.upload_rounded, size: 16),
              label: Text(l10n.uploadImage, style: const TextStyle(fontSize: 12)),
            ),
            OutlinedButton.icon(
              onPressed: _promptCustomImageUrl,
              icon: const Icon(Icons.image_rounded, size: 16),
              label: Text(l10n.imageUrl, style: const TextStyle(fontSize: 12)),
            ),
            TextButton.icon(
              onPressed: _clearThumbnail,
              icon: const Icon(Icons.hide_image_rounded, size: 16),
              label: Text(l10n.placeholder, style: const TextStyle(fontSize: 12)),
            ),
          ],
        ),
      ],
    );

    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final maxDialogHeight =
        (screenSize.height - bottomInset - (isMobile ? 32 : 48))
            .clamp(280.0, screenSize.height * 0.92);

    return Dialog(
      insetPadding: EdgeInsets.symmetric(
        horizontal: isMobile ? 12 : 24,
        vertical: isMobile ? 16 : 24,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 640,
          maxHeight: maxDialogHeight,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Header
            Padding(
              padding:
                  EdgeInsetsDirectional.fromSTEB(horizontalPad, 16, 10, 12),
              child: Row(
                children: [
                  Icon(
                    _isEditing ? Icons.edit_rounded : Icons.add_link_rounded,
                    color: scheme.primary,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      _isEditing ? l10n.editLink : l10n.addNewLink,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: l10n.close,
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),

            // Body
            Flexible(
              child: SingleChildScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: EdgeInsets.fromLTRB(
                  horizontalPad,
                  horizontalPad,
                  horizontalPad,
                  horizontalPad + 24,
                ),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // URL + Fetch button (responsive stack on narrow phones)
                      if (isMobile) ...[
                        TextFormField(
                          controller: _urlCtrl,
                          autofocus: !_isEditing,
                          keyboardType: TextInputType.url,
                          textDirection: TextDirection.ltr,
                          decoration: InputDecoration(
                            labelText: l10n.url,
                            hintText: 'flutter.dev',
                            prefixIcon: const Icon(Icons.link_rounded),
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
                          onFieldSubmitted: (_) => _fetchPreview(),
                        ),
                        const SizedBox(height: 10),
                        SizedBox(
                          height: 44,
                          child: FilledButton.tonalIcon(
                            onPressed: _isFetching ? null : _fetchPreview,
                            icon: _isFetching
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Icon(
                                    Icons.auto_awesome_rounded,
                                    size: 18,
                                  ),
                            label: Text(
                              _isFetching
                                  ? l10n.fetchingPreview
                                  : l10n.fetchPreview,
                            ),
                          ),
                        ),
                      ] else
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: TextFormField(
                                controller: _urlCtrl,
                                autofocus: !_isEditing,
                                keyboardType: TextInputType.url,
                                textDirection: TextDirection.ltr,
                                decoration: InputDecoration(
                                  labelText: l10n.url,
                                  hintText: 'flutter.dev',
                                  prefixIcon: const Icon(Icons.link_rounded),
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
                                onFieldSubmitted: (_) => _fetchPreview(),
                              ),
                            ),
                            const SizedBox(width: 10),
                            SizedBox(
                              height: 48,
                              child: FilledButton.tonalIcon(
                                onPressed: _isFetching ? null : _fetchPreview,
                                icon: _isFetching
                                    ? const SizedBox(
                                        width: 16,
                                        height: 16,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                        ),
                                      )
                                    : const Icon(
                                        Icons.auto_awesome_rounded,
                                        size: 18,
                                      ),
                                label: Text(
                                  _isFetching ? l10n.fetching : l10n.fetch,
                                ),
                              ),
                            ),
                          ],
                        ),

                      if (_fetchNotice != null) ...[
                        const SizedBox(height: 8),
                        Text(
                          _fetchNotice!,
                          style: TextStyle(
                            fontSize: 12,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],

                      const SizedBox(height: 16),

                      // Thumbnail preview + edit controls
                      if (isMobile) ...[
                        thumbBox,
                        const SizedBox(height: 12),
                        thumbControls,
                      ] else
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            thumbBox,
                            const SizedBox(width: 14),
                            Expanded(child: thumbControls),
                          ],
                        ),

                      const SizedBox(height: 18),

                      // Title
                      TextFormField(
                        controller: _titleCtrl,
                        decoration: InputDecoration(
                          labelText: l10n.title,
                          hintText: l10n.pageTitleHint,
                          prefixIcon: const Icon(Icons.title_rounded),
                        ),
                      ),
                      const SizedBox(height: 14),

                      // Description
                      TextFormField(
                        controller: _descCtrl,
                        minLines: 2,
                        maxLines: 4,
                        decoration: InputDecoration(
                          labelText: l10n.description,
                          hintText: l10n.descHint,
                          prefixIcon: const Icon(Icons.notes_rounded),
                        ),
                      ),
                      const SizedBox(height: 14),

                      // Category (scrollable row + popup search above)
                      SmartCategoryField(
                        controller: _categoryCtrl,
                        categories: _suggestedCategories,
                      ),
                      const SizedBox(height: 16),

                      // Tags (inline tag box + popup search above)
                      SmartTagsField(
                        controller: _tagInputCtrl,
                        selectedTags: _tags,
                        allExistingTags: widget.existingTags,
                        isMobile: isMobile,
                        onAddTags: (newTags) {
                          setState(() {
                            for (final t in newTags) {
                              if (!_tags.contains(t)) {
                                _tags.add(t);
                              }
                            }
                          });
                        },
                        onRemoveTag: (tag) {
                          setState(() => _tags.remove(tag));
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ),

            const Divider(height: 1),
            // Footer
            Padding(
              padding: EdgeInsets.fromLTRB(horizontalPad, 12, horizontalPad, 14),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: Text(l10n.cancel),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: FilledButton.icon(
                      onPressed: _isFetching ? null : _submit,
                      icon: const Icon(Icons.check_rounded, size: 18),
                      label: Text(
                        _isEditing ? l10n.saveChanges : l10n.saveLink,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
