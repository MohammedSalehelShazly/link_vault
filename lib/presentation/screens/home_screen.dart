import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/l10n/app_strings.dart';
import '../../data/models/link_item.dart';
import '../../data/services/link_preview_service.dart';
import '../../logic/links_cubit.dart';
import '../widgets/add_edit_link_dialog.dart';
import '../widgets/link_card.dart';
import '../widgets/link_detail_sheet.dart';
import '../widgets/sidebar.dart';
import '../widgets/thumbnail_view.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.previewService});

  final LinkPreviewService previewService;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _searchCtrl = TextEditingController();
  final _scaffoldKey = GlobalKey<ScaffoldState>();
  bool _isReordering = false;
  List<LinkItem> _reorderingItems = const [];

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _enterReorderMode(List<LinkItem> currentLinks) {
    if (currentLinks.length < 2) return;
    HapticFeedback.mediumImpact();
    setState(() {
      _isReordering = true;
      _reorderingItems = List<LinkItem>.from(currentLinks);
    });
  }

  void _cancelReorderMode() {
    setState(() {
      _isReordering = false;
      _reorderingItems = const [];
    });
  }

  Future<void> _saveReorderMode(LinksCubit cubit) async {
    final ordered = List<LinkItem>.from(_reorderingItems);
    setState(() {
      _isReordering = false;
      _reorderingItems = const [];
    });
    await cubit.saveCustomOrder(ordered);
  }

  Future<void> _openAddDialog(BuildContext context) async {
    final cubit = context.read<LinksCubit>();
    final draft = await showDialog<LinkDraft>(
      context: context,
      builder: (_) => AddEditLinkDialog(
        previewService: widget.previewService,
        existingCategories: cubit.state.categoriesWithCounts.keys.toList(),
        existingTags: cubit.state.tagsWithCounts.keys.toList(),
      ),
    );
    if (draft != null && mounted) {
      await cubit.addLink(draft);
    }
  }

  Future<void> _openDetailSheet(
    BuildContext context,
    LinkItem item, {
    bool startInEditMode = false,
  }) async {
    final cubit = context.read<LinksCubit>();
    await showLinkDetailSheet(
      context,
      item: item,
      previewService: widget.previewService,
      existingCategories: cubit.state.categoriesWithCounts.keys.toList(),
      existingTags: cubit.state.tagsWithCounts.keys.toList(),
      startInEditMode: startInEditMode,
      onSave: (draft) => cubit.updateLink(item, draft),
      onDelete: () => _confirmDelete(context, item),
      onCategoryTap: cubit.selectCategory,
      onTagTap: cubit.selectTag,
    );
  }

  Future<void> _confirmDelete(BuildContext context, LinkItem item) async {
    final cubit = context.read<LinksCubit>();
    final l10n = context.l10n;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        title: Text(l10n.deleteLinkTitle),
        content: Text(l10n.deleteLinkBody(item.title)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
              foregroundColor: Theme.of(ctx).colorScheme.onError,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(l10n.delete),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      await cubit.deleteLink(item);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final screenWidth = MediaQuery.sizeOf(context).width;
    final useDrawer = screenWidth < 840;
    final isPhone = screenWidth < 600;
    final pagePadding = isPhone ? 12.0 : (useDrawer ? 16.0 : 22.0);

    return BlocListener<LinksCubit, LinksState>(
      listenWhen: (prev, curr) => prev.feedbackNonce != curr.feedbackNonce,
      listener: (context, state) {
        if (state.feedbackMessage != null) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(state.feedbackMessage!),
              backgroundColor: state.feedbackIsError ? scheme.error : null,
              duration: const Duration(seconds: 3),
            ),
          );
        }
      },
      child: Scaffold(
        key: _scaffoldKey,
        drawer: useDrawer
            ? Drawer(
                width: (screenWidth * 0.84).clamp(260.0, 320.0),
                child: const Sidebar(isDrawer: true),
              )
            : null,
        floatingActionButton: (isPhone && !_isReordering)
            ? BlocBuilder<LinksCubit, LinksState>(
                buildWhen: (prev, curr) => prev.isBusy != curr.isBusy,
                builder: (context, state) {
                  return FloatingActionButton.extended(
                    onPressed:
                        state.isBusy ? null : () => _openAddDialog(context),
                    icon: const Icon(Icons.add_rounded),
                    label: Text(context.l10n.addLink),
                  );
                },
              )
            : null,
        body: Row(
          children: [
            if (!useDrawer) const Sidebar(),
            Expanded(
              child: BlocBuilder<LinksCubit, LinksState>(
                builder: (context, state) {
                  final cubit = context.read<LinksCubit>();
                  final links = state.filteredLinks;

                  if (_searchCtrl.text != state.searchQuery) {
                    _searchCtrl.value = TextEditingValue(
                      text: state.searchQuery,
                      selection: TextSelection.collapsed(
                        offset: state.searchQuery.length,
                      ),
                    );
                  }

                  return SafeArea(
                    bottom: false,
                    child: Column(
                      children: [
                        // Responsive Top Toolbar
                        _buildToolbar(
                          context: context,
                          state: state,
                          cubit: cubit,
                          scheme: scheme,
                          useDrawer: useDrawer,
                          isPhone: isPhone,
                          horizontalPadding: pagePadding,
                        ),

                        if (state.isBusy)
                          const LinearProgressIndicator(minHeight: 2),

                        // Reorder Mode action banner
                        if (_isReordering)
                          _ReorderBanner(
                            count: _reorderingItems.length,
                            isPhone: isPhone,
                            horizontalPadding: pagePadding,
                            onCancel: _cancelReorderMode,
                            onSave: () => _saveReorderMode(cubit),
                          ),

                        // Active filter chips bar (Wrap prevents overflow on phones)
                        if (!_isReordering && state.hasActiveFilters)
                          Padding(
                            padding: EdgeInsets.fromLTRB(
                              pagePadding,
                              10,
                              pagePadding,
                              0,
                            ),
                            child: SizedBox(
                              width: double.infinity,
                              child: Wrap(
                                spacing: 8,
                                runSpacing: 6,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Text(
                                    context.l10n.showingCount(
                                      links.length,
                                      state.allLinks.length,
                                    ),
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      color: scheme.onSurfaceVariant,
                                    ),
                                  ),
                                  if (state.selectedCategory != null)
                                    InputChip(
                                      label: Text(
                                        '${context.l10n.category}: ${context.l10n.displayCategory(state.selectedCategory!)}',
                                        style: const TextStyle(fontSize: 12),
                                      ),
                                      visualDensity: VisualDensity.compact,
                                      onDeleted: () =>
                                          cubit.selectCategory(null),
                                    ),
                                  if (state.selectedTag != null)
                                    InputChip(
                                      label: Text(
                                        '#${state.selectedTag}',
                                        style: const TextStyle(fontSize: 12),
                                      ),
                                      visualDensity: VisualDensity.compact,
                                      onDeleted: () => cubit.selectTag(null),
                                    ),
                                  TextButton(
                                    onPressed: cubit.clearFilters,
                                    style: TextButton.styleFrom(
                                      visualDensity: VisualDensity.compact,
                                    ),
                                    child: Text(context.l10n.clearAll),
                                  ),
                                ],
                              ),
                            ),
                          ),

                        // Content: Reorderable list OR normal Masonry grid / list
                        Expanded(
                          child: _isReordering
                              ? ReorderableListView.builder(
                                  padding: EdgeInsets.all(pagePadding),
                                  buildDefaultDragHandles: false,
                                  itemCount: _reorderingItems.length,
                                  onReorder: (oldIndex, newIndex) {
                                    setState(() {
                                      if (newIndex > oldIndex) newIndex -= 1;
                                      final moved = _reorderingItems
                                          .removeAt(oldIndex);
                                      _reorderingItems.insert(newIndex, moved);
                                    });
                                  },
                                  itemBuilder: (context, index) {
                                    final item = _reorderingItems[index];
                                    return _ReorderItemTile(
                                      key: ValueKey('reorder_${item.id}'),
                                      index: index,
                                      item: item,
                                    );
                                  },
                                )
                              : state.isLoading
                                  ? const Center(
                                      child: CircularProgressIndicator(),
                                    )
                                  : links.isEmpty
                                      ? _EmptyState(
                                          hasFilters: state.hasActiveFilters,
                                          onAdd: () => _openAddDialog(context),
                                          onClearFilters: cubit.clearFilters,
                                        )
                                      : state.isGridView
                                          ? _ResponsiveMasonryGrid(
                                              items: links,
                                              padding: pagePadding,
                                              bottomPadding:
                                                  isPhone ? 88 : pagePadding,
                                              itemBuilder: (item) => LinkCard(
                                                key: ValueKey(item.id),
                                                item: item,
                                                isListMode: false,
                                                onTap: () => _openDetailSheet(
                                                  context,
                                                  item,
                                                ),
                                                onLongPress: () =>
                                                    _enterReorderMode(links),
                                                onEdit: () => _openDetailSheet(
                                                  context,
                                                  item,
                                                  startInEditMode: true,
                                                ),
                                                onDelete: () => _confirmDelete(
                                                  context,
                                                  item,
                                                ),
                                                onTagTap: cubit.selectTag,
                                                onCategoryTap:
                                                    cubit.selectCategory,
                                              ),
                                            )
                                          : ListView.separated(
                                              padding: EdgeInsets.fromLTRB(
                                                pagePadding,
                                                pagePadding,
                                                pagePadding,
                                                isPhone ? 88 : pagePadding,
                                              ),
                                              itemCount: links.length,
                                              separatorBuilder: (_, __) =>
                                                  SizedBox(
                                                height: isPhone ? 10 : 12,
                                              ),
                                              itemBuilder: (context, index) {
                                                final item = links[index];
                                                return LinkCard(
                                                  key: ValueKey(item.id),
                                                  item: item,
                                                  isListMode: true,
                                                  onTap: () => _openDetailSheet(
                                                    context,
                                                    item,
                                                  ),
                                                  onLongPress: () =>
                                                      _enterReorderMode(links),
                                                  onEdit: () =>
                                                      _openDetailSheet(
                                                    context,
                                                    item,
                                                    startInEditMode: true,
                                                  ),
                                                  onDelete: () =>
                                                      _confirmDelete(
                                                    context,
                                                    item,
                                                  ),
                                                  onTagTap: cubit.selectTag,
                                                  onCategoryTap:
                                                      cubit.selectCategory,
                                                );
                                              },
                                            ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildToolbar({
    required BuildContext context,
    required LinksState state,
    required LinksCubit cubit,
    required ColorScheme scheme,
    required bool useDrawer,
    required bool isPhone,
    required double horizontalPadding,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final l10n = context.l10n;
    final searchField = SizedBox(
      height: 44,
      child: TextField(
        controller: _searchCtrl,
        onChanged: cubit.setSearchQuery,
        decoration: InputDecoration(
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 10,
          ),
          hintText: isPhone ? l10n.searchHintPhone : l10n.searchHintDesktop,
          prefixIcon: const Icon(Icons.search_rounded, size: 20),
          suffixIcon: state.searchQuery.isNotEmpty
              ? IconButton(
                  icon: const Icon(Icons.close_rounded, size: 18),
                  onPressed: () {
                    _searchCtrl.clear();
                    cubit.setSearchQuery('');
                  },
                )
              : null,
        ),
      ),
    );

    final sortDropdown = DropdownButtonHideUnderline(
      child: Container(
        height: 44,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: scheme.outlineVariant),
        ),
        child: DropdownButton<LinkSortOrder>(
          value: state.sortOrder,
          onChanged: (v) {
            if (v != null) cubit.setSortOrder(v);
          },
          items: [
            DropdownMenuItem(
              value: LinkSortOrder.newest,
              child: Text(l10n.sortNewest, style: const TextStyle(fontSize: 13)),
            ),
            DropdownMenuItem(
              value: LinkSortOrder.oldest,
              child: Text(l10n.sortOldest, style: const TextStyle(fontSize: 13)),
            ),
            DropdownMenuItem(
              value: LinkSortOrder.titleAsc,
              child:
                  Text(l10n.sortTitleAsc, style: const TextStyle(fontSize: 13)),
            ),
            DropdownMenuItem(
              value: LinkSortOrder.custom,
              child: Text(l10n.sortCustom, style: const TextStyle(fontSize: 13)),
            ),
          ],
        ),
      ),
    );

    final viewToggle = IconButton.outlined(
      tooltip: state.isGridView ? l10n.switchToList : l10n.switchToGrid,
      onPressed: cubit.toggleViewMode,
      icon: Icon(
        state.isGridView
            ? Icons.view_agenda_rounded
            : Icons.auto_awesome_mosaic_rounded,
        size: 20,
      ),
    );

    return Container(
      padding: EdgeInsets.fromLTRB(
        horizontalPadding,
        isPhone ? 10 : 14,
        horizontalPadding,
        isPhone ? 10 : 14,
      ),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF111827) : Colors.white,
        border: Border(
          bottom: BorderSide(color: scheme.outlineVariant.withAlpha(120)),
        ),
      ),
      child: isPhone
          ? Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    IconButton(
                      tooltip: l10n.categoriesAndTags,
                      onPressed: () => _scaffoldKey.currentState?.openDrawer(),
                      icon: const Icon(Icons.menu_rounded),
                    ),
                    const SizedBox(width: 2),
                    Expanded(
                      child: Text(
                        state.selectedCategory != null
                            ? l10n.displayCategory(state.selectedCategory!)
                            : (state.selectedTag != null
                                ? '#${state.selectedTag}'
                                : l10n.appTitle),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    sortDropdown,
                    const SizedBox(width: 6),
                    viewToggle,
                  ],
                ),
                const SizedBox(height: 8),
                searchField,
              ],
            )
          : Row(
              children: [
                if (useDrawer) ...[
                  IconButton(
                    tooltip: l10n.categoriesAndTags,
                    onPressed: () => _scaffoldKey.currentState?.openDrawer(),
                    icon: const Icon(Icons.menu_rounded),
                  ),
                  const SizedBox(width: 6),
                ],
                Expanded(child: searchField),
                const SizedBox(width: 10),
                sortDropdown,
                const SizedBox(width: 8),
                viewToggle,
                const SizedBox(width: 10),
                SizedBox(
                  height: 44,
                  child: FilledButton.icon(
                    onPressed:
                        state.isBusy ? null : () => _openAddDialog(context),
                    icon: const Icon(Icons.add_rounded, size: 19),
                    label: Text(l10n.addLink),
                  ),
                ),
              ],
            ),
    );
  }
}

/// Adaptive multi-column masonry layout:
/// - Phones (< 560px): 1 clean full-width column
/// - Tablets (560px–899px): 2 columns
/// - Desktop (>= 900px): 2 to 5 dynamic columns
class _ResponsiveMasonryGrid extends StatelessWidget {
  const _ResponsiveMasonryGrid({
    required this.items,
    required this.itemBuilder,
    required this.padding,
    required this.bottomPadding,
  });

  final List<LinkItem> items;
  final Widget Function(LinkItem item) itemBuilder;
  final double padding;
  final double bottomPadding;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final spacing = padding < 16 ? 12.0 : 16.0;
        final usableWidth = constraints.maxWidth - (padding * 2);
        final int columnCount;
        if (usableWidth < 540) {
          columnCount = 1;
        } else if (usableWidth < 860) {
          columnCount = 2;
        } else {
          columnCount = (usableWidth / 320).floor().clamp(2, 5);
        }

        final columns = List.generate(columnCount, (_) => <LinkItem>[]);
        for (var i = 0; i < items.length; i++) {
          columns[i % columnCount].add(items[i]);
        }

        return SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            padding,
            padding,
            padding,
            bottomPadding,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var colIdx = 0; colIdx < columnCount; colIdx++) ...[
                if (colIdx > 0) SizedBox(width: spacing),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var rowIdx = 0;
                          rowIdx < columns[colIdx].length;
                          rowIdx++) ...[
                        if (rowIdx > 0) SizedBox(height: spacing),
                        itemBuilder(columns[colIdx][rowIdx]),
                      ],
                    ],
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({
    required this.hasFilters,
    required this.onAdd,
    required this.onClearFilters,
  });

  final bool hasFilters;
  final VoidCallback onAdd;
  final VoidCallback onClearFilters;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              hasFilters ? Icons.search_off_rounded : Icons.bookmarks_rounded,
              size: 56,
              color: scheme.onSurfaceVariant.withAlpha(140),
            ),
            const SizedBox(height: 14),
            Text(
              hasFilters
                  ? context.l10n.noMatchingLinks
                  : context.l10n.vaultEmpty,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 6),
            Text(
              hasFilters
                  ? context.l10n.noMatchingHint
                  : context.l10n.vaultEmptyHint,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 18),
            if (hasFilters)
              OutlinedButton(
                onPressed: onClearFilters,
                child: Text(context.l10n.clearFilters),
              )
            else
              FilledButton.icon(
                onPressed: onAdd,
                icon: const Icon(Icons.add_rounded),
                label: Text(context.l10n.addFirstLink),
              ),
          ],
        ),
      ),
    );
  }
}

class _ReorderBanner extends StatelessWidget {
  const _ReorderBanner({
    required this.count,
    required this.isPhone,
    required this.horizontalPadding,
    required this.onCancel,
    required this.onSave,
  });

  final int count;
  final bool isPhone;
  final double horizontalPadding;
  final VoidCallback onCancel;
  final VoidCallback onSave;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final l10n = context.l10n;
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: horizontalPadding,
        vertical: 10,
      ),
      decoration: BoxDecoration(
        color: scheme.primaryContainer.withAlpha(140),
        border: Border(
          bottom: BorderSide(color: scheme.primary.withAlpha(90)),
        ),
      ),
      child: Row(
        children: [
          Icon(
            Icons.drag_indicator_rounded,
            size: 20,
            color: scheme.primary,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  l10n.reorderModeTitle(count, isPhone),
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: scheme.onPrimaryContainer,
                  ),
                ),
                if (!isPhone)
                  Text(
                    l10n.reorderModeHint,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: scheme.onPrimaryContainer.withAlpha(200),
                    ),
                  ),
              ],
            ),
          ),
          TextButton(
            onPressed: onCancel,
            child: Text(l10n.cancel),
          ),
          const SizedBox(width: 6),
          FilledButton.icon(
            onPressed: onSave,
            icon: const Icon(Icons.check_rounded, size: 18),
            label: Text(isPhone ? l10n.save : l10n.saveOrder),
          ),
        ],
      ),
    );
  }
}

class _ReorderItemTile extends StatelessWidget {
  const _ReorderItemTile({
    super.key,
    required this.index,
    required this.item,
  });

  final int index;
  final LinkItem item;

  static final _arabicRegex = RegExp(r'[\u0600-\u06FF]');

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final titleDir =
        _arabicRegex.hasMatch(item.title) ? TextDirection.rtl : TextDirection.ltr;

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: ReorderableDelayedDragStartListener(
        index: index,
        child: Material(
          color: isDark ? const Color(0xFF1E293B) : Colors.white,
          borderRadius: BorderRadius.circular(12),
          elevation: 1,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: scheme.outlineVariant.withAlpha(140),
              ),
            ),
            child: Row(
              children: [
                ReorderableDragStartListener(
                  index: index,
                  child: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: scheme.surfaceContainerHighest.withAlpha(140),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(
                      Icons.drag_handle_rounded,
                      size: 20,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Container(
                  width: 28,
                  height: 28,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: scheme.primaryContainer.withAlpha(160),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '${index + 1}',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: scheme.onPrimaryContainer,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: SizedBox(
                    width: 52,
                    height: 52,
                    child: ThumbnailView(
                      localPath: item.thumbnailLocalPath,
                      networkUrl: item.thumbnailUrl,
                      fallbackLabel: item.domain,
                      fit: BoxFit.cover,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        item.title,
                        textDirection: titleDir,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: scheme.primaryContainer.withAlpha(130),
                              borderRadius: BorderRadius.circular(5),
                            ),
                            child: Text(
                              context.l10n.displayCategory(item.category),
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w600,
                                color: scheme.onPrimaryContainer,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              item.domain,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11.5,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
