import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/l10n/app_strings.dart';

/// Category input with:
/// 1. Live search popup that appears ABOVE the text field as the user types.
/// 2. Compact horizontal scrollable row of all categories underneath so it
///    never takes up vertical space.
class SmartCategoryField extends StatefulWidget {
  const SmartCategoryField({
    super.key,
    required this.controller,
    required this.categories,
    this.onChanged,
  });

  final TextEditingController controller;
  final List<String> categories;
  final ValueChanged<String>? onChanged;

  @override
  State<SmartCategoryField> createState() => _SmartCategoryFieldState();
}

class _SmartCategoryFieldState extends State<SmartCategoryField> {
  final _focusNode = FocusNode();

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final currentText = widget.controller.text.trim().toLowerCase();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            return RawAutocomplete<String>(
              textEditingController: widget.controller,
              focusNode: _focusNode,
              optionsViewOpenDirection: OptionsViewOpenDirection.up,
              optionsBuilder: (TextEditingValue value) {
                final q = value.text.trim().toLowerCase();
                if (q.isEmpty) return const Iterable<String>.empty();
                return widget.categories.where(
                  (c) => c.toLowerCase().contains(q) && c.toLowerCase() != q,
                );
              },
              onSelected: (selection) {
                widget.controller.text = selection;
                widget.controller.selection = TextSelection.collapsed(
                  offset: selection.length,
                );
                widget.onChanged?.call(selection);
                setState(() {});
              },
              fieldViewBuilder: (
                context,
                textController,
                focusNode,
                onFieldSubmitted,
              ) {
                return TextFormField(
                  controller: textController,
                  focusNode: focusNode,
                  scrollPadding: const EdgeInsets.only(bottom: 120),
                  onChanged: (v) {
                    widget.onChanged?.call(v);
                    setState(() {});
                  },
                  decoration: InputDecoration(
                    labelText: context.l10n.category,
                    hintText: context.l10n.searchOrTypeCategory,
                    prefixIcon: const Icon(Icons.folder_rounded, size: 20),
                  ),
                );
              },
              optionsViewBuilder: (context, onSelected, options) {
                final list = options.toList();
                return Align(
                  alignment: AlignmentDirectional.bottomStart,
                  child: Material(
                    elevation: 8,
                    borderRadius: BorderRadius.circular(12),
                    color: scheme.surfaceContainerHigh,
                    clipBehavior: Clip.antiAlias,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxHeight: 180,
                        maxWidth: constraints.maxWidth,
                      ),
                      child: ListView.separated(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        shrinkWrap: true,
                        itemCount: list.length,
                        separatorBuilder: (_, __) => Divider(
                          height: 1,
                          color: scheme.outlineVariant.withAlpha(80),
                        ),
                        itemBuilder: (context, index) {
                          final option = list[index];
                          return ListTile(
                            dense: true,
                            leading: Icon(
                              Icons.folder_rounded,
                              size: 18,
                              color: scheme.primary,
                            ),
                            title: Text(
                              context.l10n.displayCategory(option),
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            onTap: () => onSelected(option),
                          );
                        },
                      ),
                    ),
                  ),
                );
              },
            );
          },
        ),
        if (widget.categories.isNotEmpty) ...[
          const SizedBox(height: 8),
          SizedBox(
            height: 38,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: widget.categories.length,
              separatorBuilder: (_, __) => const SizedBox(width: 6),
              itemBuilder: (context, index) {
                final cat = widget.categories[index];
                final isSelected = cat.toLowerCase() == currentText;
                return ChoiceChip(
                  label: Text(
                    context.l10n.displayCategory(cat),
                    style: const TextStyle(fontSize: 12),
                  ),
                  selected: isSelected,
                  showCheckmark: false,
                  visualDensity: VisualDensity.compact,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  onSelected: (_) {
                    widget.controller.text = cat;
                    widget.controller.selection = TextSelection.collapsed(
                      offset: cat.length,
                    );
                    widget.onChanged?.call(cat);
                    setState(() {});
                  },
                );
              },
            ),
          ),
        ],
      ],
    );
  }
}

/// Tags input styled as a unified inline tag-chip box:
/// - Selected tags appear as removable chips inline next to the typing cursor.
/// - Typing triggers a live search popup ABOVE the box matching existing tags.
/// - Pressing Enter or typing a comma commits a new tag immediately; Backspace
///   on empty input removes the last tag.
/// - Compact horizontal scrollable row of unselected existing tags underneath.
class SmartTagsField extends StatefulWidget {
  const SmartTagsField({
    super.key,
    required this.controller,
    required this.selectedTags,
    required this.allExistingTags,
    required this.onAddTags,
    required this.onRemoveTag,
    this.isMobile = false,
  });

  final TextEditingController controller;
  final List<String> selectedTags;
  final List<String> allExistingTags;
  final ValueChanged<List<String>> onAddTags;
  final ValueChanged<String> onRemoveTag;
  final bool isMobile;

  @override
  State<SmartTagsField> createState() => _SmartTagsFieldState();
}

class _SmartTagsFieldState extends State<SmartTagsField> {
  late final FocusNode _focusNode;
  bool _isFocused = false;

  @override
  void initState() {
    super.initState();
    _focusNode = FocusNode(
      onKeyEvent: (node, event) {
        if (event is KeyDownEvent &&
            event.logicalKey == LogicalKeyboardKey.backspace &&
            widget.controller.text.isEmpty &&
            widget.selectedTags.isNotEmpty) {
          widget.onRemoveTag(widget.selectedTags.last);
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
    );
    _focusNode.addListener(_handleFocusChange);
    widget.controller.addListener(_handleTextChange);
  }

  void _handleFocusChange() {
    if (mounted && _isFocused != _focusNode.hasFocus) {
      setState(() => _isFocused = _focusNode.hasFocus);
      if (_focusNode.hasFocus) {
        Future<void>.delayed(const Duration(milliseconds: 220), () {
          if (!mounted || !_focusNode.hasFocus) return;
          Scrollable.ensureVisible(
            context,
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOutCubic,
            alignment: 0.7,
          );
        });
      }
    }
  }

  void _handleTextChange() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _focusNode.removeListener(_handleFocusChange);
    widget.controller.removeListener(_handleTextChange);
    _focusNode.dispose();
    super.dispose();
  }

  void _commitCurrentInput({bool keepFocus = true}) {
    final raw = widget.controller.text.trim();
    if (raw.isEmpty) return;
    final parsed = raw
        .split(RegExp(r'[,،]'))
        .map((e) => e.trim().replaceFirst(RegExp(r'^#'), ''))
        .where((e) => e.isNotEmpty)
        .toList();
    if (parsed.isNotEmpty) {
      widget.onAddTags(parsed);
    }
    widget.controller.clear();
    if (keepFocus) {
      _focusNode.requestFocus();
    }
  }

  void _onChanged(String value) {
    if (value.contains(',') || value.contains('،')) {
      final parts = value.split(RegExp(r'[,،]'));
      final completed = parts
          .sublist(0, parts.length - 1)
          .map((e) => e.trim().replaceFirst(RegExp(r'^#'), ''))
          .where((e) => e.isNotEmpty)
          .toList();
      final remainder = parts.last;
      if (completed.isNotEmpty) {
        widget.onAddTags(completed);
      }
      widget.controller.value = TextEditingValue(
        text: remainder,
        selection: TextSelection.collapsed(offset: remainder.length),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final selectedLower =
        widget.selectedTags.map((t) => t.toLowerCase()).toSet();
    final availableSuggestions = widget.allExistingTags
        .where((t) => !selectedLower.contains(t.toLowerCase()))
        .toList();

    final hasTypedText = widget.controller.text.trim().isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsetsDirectional.only(start: 2, bottom: 6),
          child: Row(
            children: [
              Icon(
                Icons.sell_rounded,
                size: 15,
                color: _isFocused ? scheme.primary : scheme.onSurfaceVariant,
              ),
              const SizedBox(width: 6),
              Text(
                context.l10n.tagsLabel,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: _isFocused ? scheme.primary : scheme.onSurfaceVariant,
                ),
              ),
              if (widget.selectedTags.isNotEmpty) ...[
                const SizedBox(width: 6),
                Text(
                  '(${widget.selectedTags.length})',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ],
          ),
        ),
        LayoutBuilder(
          builder: (context, constraints) {
            return RawAutocomplete<String>(
              textEditingController: widget.controller,
              focusNode: _focusNode,
              optionsViewOpenDirection: OptionsViewOpenDirection.up,
              optionsBuilder: (TextEditingValue value) {
                final q = value.text
                    .trim()
                    .replaceFirst(RegExp(r'^#'), '')
                    .toLowerCase();
                if (q.isEmpty) return const Iterable<String>.empty();
                return availableSuggestions.where(
                  (t) => t.toLowerCase().contains(q),
                );
              },
              onSelected: (selection) {
                widget.onAddTags([selection]);
                widget.controller.clear();
                _focusNode.requestFocus();
              },
              fieldViewBuilder: (
                context,
                textController,
                focusNode,
                onFieldSubmitted,
              ) {
                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => focusNode.requestFocus(),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 140),
                    constraints: const BoxConstraints(minHeight: 52),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: isDark
                          ? const Color(0xFF0F172A).withAlpha(140)
                          : scheme.surfaceContainerLowest,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: _isFocused
                            ? scheme.primary
                            : scheme.outlineVariant,
                        width: _isFocused ? 1.6 : 1.0,
                      ),
                    ),
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        ...widget.selectedTags.map(
                          (tag) => _InlineTagChip(
                            label: tag,
                            onRemove: () => widget.onRemoveTag(tag),
                          ),
                        ),
                        IntrinsicWidth(
                          child: ConstrainedBox(
                            constraints: BoxConstraints(
                              minWidth: widget.selectedTags.isEmpty ? 180 : 96,
                              maxWidth: constraints.maxWidth - 24,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Flexible(
                                  child: TextField(
                                    controller: textController,
                                    focusNode: focusNode,
                                    scrollPadding:
                                        const EdgeInsets.only(bottom: 120),
                                    onChanged: _onChanged,
                                    onSubmitted: (_) => _commitCurrentInput(),
                                    textInputAction: TextInputAction.done,
                                    style: const TextStyle(fontSize: 13.5),
                                    decoration: InputDecoration(
                                      isDense: true,
                                      filled: false,
                                      border: InputBorder.none,
                                      enabledBorder: InputBorder.none,
                                      focusedBorder: InputBorder.none,
                                      contentPadding:
                                          const EdgeInsets.symmetric(
                                        horizontal: 4,
                                        vertical: 6,
                                      ),
                                      hintText: widget.selectedTags.isEmpty
                                          ? (widget.isMobile
                                              ? context.l10n.typeTagHintMobile
                                              : context.l10n.typeTagHintDesktop)
                                          : context.l10n.addTagHint,
                                      hintStyle: TextStyle(
                                        fontSize: 13,
                                        color: scheme.onSurfaceVariant
                                            .withAlpha(170),
                                      ),
                                    ),
                                  ),
                                ),
                                if (hasTypedText)
                                  InkWell(
                                    onTap: _commitCurrentInput,
                                    borderRadius: BorderRadius.circular(6),
                                    child: Container(
                                      padding: const EdgeInsets.all(4),
                                      decoration: BoxDecoration(
                                        color: scheme.primaryContainer,
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Icon(
                                        Icons.add_rounded,
                                        size: 15,
                                        color: scheme.onPrimaryContainer,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
              optionsViewBuilder: (context, onSelected, options) {
                final list = options.toList();
                return Align(
                  alignment: AlignmentDirectional.bottomStart,
                  child: Material(
                    elevation: 8,
                    borderRadius: BorderRadius.circular(12),
                    color: scheme.surfaceContainerHigh,
                    clipBehavior: Clip.antiAlias,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxHeight: 180,
                        maxWidth: constraints.maxWidth,
                      ),
                      child: ListView.separated(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        shrinkWrap: true,
                        itemCount: list.length,
                        separatorBuilder: (_, __) => Divider(
                          height: 1,
                          color: scheme.outlineVariant.withAlpha(80),
                        ),
                        itemBuilder: (context, index) {
                          final option = list[index];
                          return ListTile(
                            dense: true,
                            leading: Icon(
                              Icons.sell_rounded,
                              size: 17,
                              color: scheme.primary,
                            ),
                            title: Text(
                              '#$option',
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            onTap: () => onSelected(option),
                          );
                        },
                      ),
                    ),
                  ),
                );
              },
            );
          },
        ),
        if (availableSuggestions.isNotEmpty) ...[
          const SizedBox(height: 8),
          SizedBox(
            height: 36,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: availableSuggestions.length,
              separatorBuilder: (_, __) => const SizedBox(width: 6),
              itemBuilder: (context, index) {
                final tag = availableSuggestions[index];
                return ActionChip(
                  label: Text(
                    '#$tag',
                    style: const TextStyle(fontSize: 11.5),
                  ),
                  visualDensity: VisualDensity.compact,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  onPressed: () {
                    widget.onAddTags([tag]);
                    _focusNode.requestFocus();
                  },
                );
              },
            ),
          ),
        ],
      ],
    );
  }
}

class _InlineTagChip extends StatelessWidget {
  const _InlineTagChip({
    required this.label,
    required this.onRemove,
  });

  final String label;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: isDark
            ? scheme.primaryContainer.withAlpha(185)
            : scheme.primaryContainer.withAlpha(210),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: scheme.primary.withAlpha(65),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: scheme.onPrimaryContainer,
            ),
          ),
          const SizedBox(width: 5),
          InkWell(
            onTap: onRemove,
            borderRadius: BorderRadius.circular(4),
            child: Padding(
              padding: const EdgeInsets.all(1),
              child: Icon(
                Icons.close_rounded,
                size: 14,
                color: scheme.onPrimaryContainer.withAlpha(200),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
