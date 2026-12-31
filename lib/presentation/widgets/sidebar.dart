import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/platform/platform_io.dart';
import '../../logic/links_cubit.dart';
import 'text_prompt_dialog.dart';

class Sidebar extends StatelessWidget {
  const Sidebar({super.key, this.isDrawer = false});

  final bool isDrawer;

  void _closeDrawerIfNeeded(BuildContext context) {
    if (isDrawer) {
      Navigator.of(context).maybePop();
    }
  }

  String _formatSyncTime(DateTime? dt, AppStrings l10n) {
    if (dt == null) return l10n.ready;
    final diff = DateTime.now().difference(dt);
    if (diff.inSeconds < 45) return l10n.justNow;
    if (diff.inMinutes < 60) return l10n.minutesAgo(diff.inMinutes);
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    return '$hh:$mm';
  }

  Future<void> _handleConnectGoogleDrive(BuildContext context) async {
    final cubit = context.read<LinksCubit>();
    if (cubit.supportsOneTapGoogleDrive) {
      await cubit.connectGoogleDriveOneTap();
      return;
    }
    await _showConnectGoogleDriveDialog(context);
  }

  Future<void> _showConnectGoogleDriveDialog(BuildContext context) async {
    final cubit = context.read<LinksCubit>();
    final result = await showDialog<({String clientId, String clientSecret})>(
      context: context,
      builder: (_) => _GoogleDriveCredentialsDialog(
        initialClientId: cubit.state.savedClientId ?? '',
        initialClientSecret: cubit.state.savedClientSecret ?? '',
      ),
    );

    if (result != null &&
        result.clientId.isNotEmpty &&
        result.clientSecret.isNotEmpty) {
      await cubit.connectGoogleDrive(
        clientId: result.clientId,
        clientSecret: result.clientSecret,
      );
    }
  }

  Future<void> _promptRenameCategory(
    BuildContext context,
    String oldName,
  ) async {
    final l10n = context.l10n;
    final cubit = context.read<LinksCubit>();
    final newName = await showTextPromptDialog(
      context,
      title: l10n.renameCategoryTitle,
      labelText: l10n.newCategoryName,
      initialValue: oldName,
      prefixIcon: Icons.folder_rounded,
      confirmLabel: l10n.save,
      cancelLabel: l10n.cancel,
      maxWidth: 380,
    );
    if (newName != null && newName.isNotEmpty && newName != oldName) {
      await cubit.renameCategory(oldName, newName);
    }
  }

  Future<void> _confirmDeleteCategory(
    BuildContext context,
    String categoryName,
  ) async {
    final l10n = context.l10n;
    final cubit = context.read<LinksCubit>();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        title: Text(l10n.deleteCategoryTitle),
        content: Text(l10n.deleteCategoryBody(categoryName)),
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
    if (confirmed == true) {
      await cubit.deleteCategory(categoryName);
    }
  }

  Future<void> _promptRenameTag(BuildContext context, String oldTag) async {
    final l10n = context.l10n;
    final cubit = context.read<LinksCubit>();
    final newTag = await showTextPromptDialog(
      context,
      title: l10n.renameTagTitle,
      labelText: l10n.newTagName,
      initialValue: oldTag,
      prefixIcon: Icons.sell_rounded,
      confirmLabel: l10n.save,
      cancelLabel: l10n.cancel,
      maxWidth: 380,
    );
    if (newTag != null && newTag.isNotEmpty && newTag != oldTag) {
      await cubit.renameTag(oldTag, newTag);
    }
  }

  Future<void> _confirmDeleteTag(BuildContext context, String tagName) async {
    final l10n = context.l10n;
    final cubit = context.read<LinksCubit>();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        title: Text(l10n.deleteTagTitle),
        content: Text(l10n.deleteTagBody(tagName)),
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
    if (confirmed == true) {
      await cubit.deleteTag(tagName);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final l10n = context.l10n;

    return BlocBuilder<LinksCubit, LinksState>(
      builder: (context, state) {
        final cubit = context.read<LinksCubit>();
        final categories = state.categoriesWithCounts;
        final tags = state.tagsWithCounts;

        return Container(
          width: isDrawer ? null : 272,
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF111827) : Colors.white,
            border: isDrawer
                ? null
                : BorderDirectional(
                    end: BorderSide(
                      color: scheme.outlineVariant.withAlpha(120),
                    ),
                  ),
          ),
          child: SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Brand header + Language & Theme toggles
                Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(18, 16, 10, 12),
                  child: Row(
                    children: [
                      Image.asset(
                        'assets/icon/app_icon.png',
                        width: 36,
                        height: 36,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              l10n.appTitle,
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              l10n.savedLinksCount(state.allLinks.length),
                              style: TextStyle(
                                fontSize: 11,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Tooltip(
                        message: l10n.switchLanguage,
                        child: InkWell(
                          onTap: cubit.toggleLocale,
                          borderRadius: BorderRadius.circular(8),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: scheme.surfaceContainerHighest
                                  .withAlpha(150),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              l10n.languageBadge,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: scheme.primary,
                              ),
                            ),
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip:
                            state.isDarkMode ? l10n.lightMode : l10n.darkMode,
                        onPressed: cubit.toggleTheme,
                        icon: Icon(
                          state.isDarkMode
                              ? Icons.wb_sunny_rounded
                              : Icons.dark_mode_rounded,
                          size: 20,
                        ),
                      ),
                      if (isDrawer)
                        IconButton(
                          tooltip: l10n.close,
                          onPressed: () => Navigator.of(context).maybePop(),
                          icon: const Icon(Icons.close_rounded, size: 20),
                        ),
                    ],
                  ),
                ),
                const Divider(height: 1),

                // Scrollable Categories & Tags
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 12,
                    ),
                    children: [
                      _NavTile(
                        icon: Icons.auto_awesome_mosaic_rounded,
                        label: l10n.allLinks,
                        count: state.allLinks.length,
                        selected: state.selectedCategory == null &&
                            state.selectedTag == null,
                        onTap: () {
                          cubit.clearFilters();
                          _closeDrawerIfNeeded(context);
                        },
                      ),
                      const SizedBox(height: 16),
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        child: Text(
                          l10n.categories,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.7,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                      if (categories.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          child: Text(
                            l10n.noCategoriesYet,
                            style: TextStyle(
                              fontSize: 12,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        )
                      else
                        ...categories.entries.map((entry) {
                          final isUncategorized = entry.key.toLowerCase() ==
                              kUncategorizedCategory.toLowerCase();
                          return _NavTile(
                            icon: isUncategorized
                                ? Icons.folder_off_rounded
                                : Icons.folder_rounded,
                            label: l10n.displayCategory(entry.key),
                            count: entry.value,
                            selected: state.selectedCategory == entry.key,
                            onTap: () {
                              cubit.selectCategory(
                                state.selectedCategory == entry.key
                                    ? null
                                    : entry.key,
                              );
                              _closeDrawerIfNeeded(context);
                            },
                            onRename: isUncategorized
                                ? null
                                : () =>
                                    _promptRenameCategory(context, entry.key),
                            onDelete: isUncategorized
                                ? null
                                : () =>
                                    _confirmDeleteCategory(context, entry.key),
                          );
                        }),
                      const SizedBox(height: 18),
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        child: Text(
                          l10n.tags,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.7,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                      if (tags.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          child: Text(
                            l10n.noTagsYet,
                            style: TextStyle(
                              fontSize: 12,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        )
                      else
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 6,
                          ),
                          child: Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: tags.entries.map((entry) {
                              final isSelected = state.selectedTag == entry.key;
                              return _SidebarTagPill(
                                tag: entry.key,
                                count: entry.value,
                                selected: isSelected,
                                onTap: () {
                                  cubit.selectTag(entry.key);
                                  _closeDrawerIfNeeded(context);
                                },
                                onRename: () =>
                                    _promptRenameTag(context, entry.key),
                                onDelete: () =>
                                    _confirmDeleteTag(context, entry.key),
                              );
                            }).toList(),
                          ),
                        ),
                    ],
                  ),
                ),

                const Divider(height: 1),

                // Online Google Drive Cloud Sync card
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
                  child: Container(
                    padding: const EdgeInsets.all(11),
                    decoration: BoxDecoration(
                      color: state.isGoogleDriveConnected
                          ? scheme.primaryContainer.withAlpha(85)
                          : scheme.surfaceContainerHighest.withAlpha(110),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: state.isGoogleDriveConnected
                            ? scheme.primary.withAlpha(100)
                            : scheme.outlineVariant.withAlpha(100),
                      ),
                    ),
                    child: state.isGoogleDriveConnected
                        ? Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(6),
                                    decoration: BoxDecoration(
                                      color: scheme.primary.withAlpha(28),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Icon(
                                      state.isSyncing
                                          ? Icons.cloud_sync_rounded
                                          : Icons.cloud_done_rounded,
                                      size: 18,
                                      color: scheme.primary,
                                    ),
                                  ),
                                  const SizedBox(width: 9),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          state.googleDriveEmail ??
                                              'Google Drive',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                        const SizedBox(height: 1),
                                        Text(
                                          state.isSyncing
                                              ? l10n.syncingOnline
                                              : 'Drive • ${_formatSyncTime(state.googleDriveLastSyncedAt, l10n)}',
                                          style: TextStyle(
                                            fontSize: 11,
                                            color: scheme.onSurfaceVariant,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  Expanded(
                                    child: SizedBox(
                                      height: 36,
                                      child: FilledButton.tonalIcon(
                                        onPressed: state.isSyncing
                                            ? null
                                            : () => cubit.syncWithGoogleDrive(),
                                        icon: state.isSyncing
                                            ? const SizedBox(
                                                width: 14,
                                                height: 14,
                                                child:
                                                    CircularProgressIndicator(
                                                  strokeWidth: 2,
                                                ),
                                              )
                                            : const Icon(
                                                Icons.cloud_sync_rounded,
                                                size: 16,
                                              ),
                                        label: Text(
                                          l10n.syncNow,
                                          style: const TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                        style: FilledButton.styleFrom(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: SizedBox(
                                      height: 36,
                                      child: OutlinedButton.icon(
                                        onPressed: state.isSyncing
                                            ? null
                                            : cubit.disconnectGoogleDrive,
                                        icon: Icon(
                                          Icons.logout_rounded,
                                          size: 16,
                                          color: scheme.error,
                                        ),
                                        label: Text(
                                          l10n.signOut,
                                          style: TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w600,
                                            color: scheme.error,
                                          ),
                                        ),
                                        style: OutlinedButton.styleFrom(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                          ),
                                          side: BorderSide(
                                            color: scheme.error.withAlpha(110),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          )
                        : InkWell(
                            borderRadius: BorderRadius.circular(8),
                            onTap: state.isSyncing
                                ? null
                                : () => _handleConnectGoogleDrive(context),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 2),
                              child: Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(6),
                                    decoration: BoxDecoration(
                                      color: scheme.primary.withAlpha(25),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Icon(
                                      state.isSyncing
                                          ? Icons.cloud_sync_rounded
                                          : Icons.add_to_drive_rounded,
                                      size: 20,
                                      color: scheme.primary,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          state.isSyncing
                                              ? l10n.signingIn
                                              : l10n.signInWithGoogle,
                                          style: const TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                        Text(
                                          l10n.syncWithDriveSubtitle,
                                          style: TextStyle(
                                            fontSize: 11,
                                            color: scheme.onSurfaceVariant,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const Icon(
                                    Icons.chevron_right_rounded,
                                    size: 18,
                                  ),
                                ],
                              ),
                            ),
                          ),
                  ),
                ),

                // Visible Local Auto-Save JSON file card (Native) or offline cache note (Web)
                if (!kIsWeb && state.isJsonLinked)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
                    child: Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: scheme.surfaceContainerHighest.withAlpha(95),
                        borderRadius: BorderRadius.circular(11),
                        border: Border.all(
                          color: scheme.outlineVariant.withAlpha(100),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                Icons.folder_copy_rounded,
                                size: 15,
                                color: scheme.primary,
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  l10n.localAutoSave,
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              Text(
                                _formatSyncTime(state.lastSyncedAt, l10n),
                                style: TextStyle(
                                  fontSize: 10.5,
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Tooltip(
                            message: state.syncFilePath!,
                            child: Text(
                              state.syncFilePath!,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              textDirection: TextDirection.ltr,
                              style: TextStyle(
                                fontSize: 10.5,
                                color: scheme.onSurfaceVariant,
                                height: 1.25,
                              ),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              _MiniActionChip(
                                icon: Icons.content_copy_rounded,
                                label: l10n.copy,
                                onTap: () {
                                  Clipboard.setData(
                                    ClipboardData(text: state.syncFilePath!),
                                  );
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(l10n.pathCopied),
                                      duration: const Duration(seconds: 2),
                                    ),
                                  );
                                },
                              ),
                              if (isDesktopNative) ...[
                                const SizedBox(width: 6),
                                _MiniActionChip(
                                  icon: Icons.folder_open_rounded,
                                  label: l10n.open,
                                  onTap: () =>
                                      openContainingFolder(state.syncFilePath!),
                                ),
                              ],
                              const Spacer(),
                              _MiniActionChip(
                                icon: Icons.drive_file_move_rounded,
                                label: l10n.change,
                                onTap: cubit.changeLocalBackupFileLocation,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  )
                else if (kIsWeb)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 0, 14, 4),
                    child: Row(
                      children: [
                        Icon(
                          Icons.offline_pin_rounded,
                          size: 14,
                          color: scheme.primary,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            l10n.localCacheWebNote,
                            style: TextStyle(
                              fontSize: 11,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                // Manual Backup / Restore JSON actions
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
                  child: Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: state.isBusy ? null : cubit.importBackup,
                          icon: const Icon(Icons.download_rounded, size: 17),
                          label: Text(
                            l10n.importBtn,
                            style: const TextStyle(fontSize: 12.5),
                          ),
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 10),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: state.isBusy ? null : cubit.exportBackup,
                          icon: const Icon(Icons.upload_rounded, size: 17),
                          label: Text(
                            l10n.exportBtn,
                            style: const TextStyle(fontSize: 12.5),
                          ),
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 10),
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
      },
    );
  }
}

class _MiniActionChip extends StatelessWidget {
  const _MiniActionChip({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
        decoration: BoxDecoration(
          color: scheme.surface.withAlpha(180),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: scheme.outlineVariant.withAlpha(110)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 12.5, color: scheme.primary),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: scheme.onSurface,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NavTile extends StatelessWidget {
  const _NavTile({
    required this.icon,
    required this.label,
    required this.count,
    required this.selected,
    required this.onTap,
    this.onRename,
    this.onDelete,
  });

  final IconData icon;
  final String label;
  final int count;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback? onRename;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final l10n = context.l10n;
    final hasActions = onRename != null || onDelete != null;

    return Material(
      color:
          selected ? scheme.primaryContainer.withAlpha(150) : Colors.transparent,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: Padding(
          padding: EdgeInsetsDirectional.fromSTEB(
            10,
            6,
            hasActions ? 2 : 10,
            6,
          ),
          child: Row(
            children: [
              Icon(
                icon,
                size: 17,
                color: selected ? scheme.primary : scheme.onSurfaceVariant,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    color: selected ? scheme.primary : scheme.onSurface,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: selected
                      ? scheme.primary.withAlpha(28)
                      : scheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '$count',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: selected ? scheme.primary : scheme.onSurfaceVariant,
                  ),
                ),
              ),
              if (hasActions)
                PopupMenuButton<String>(
                  padding: EdgeInsets.zero,
                  iconSize: 16,
                  splashRadius: 16,
                  icon: Icon(
                    Icons.more_vert_rounded,
                    size: 16,
                    color: scheme.onSurfaceVariant.withAlpha(180),
                  ),
                  onSelected: (value) {
                    if (value == 'rename') onRename?.call();
                    if (value == 'delete') onDelete?.call();
                  },
                  itemBuilder: (ctx) => [
                    if (onRename != null)
                      PopupMenuItem(
                        value: 'rename',
                        child: Row(
                          children: [
                            const Icon(
                              Icons.drive_file_rename_outline_rounded,
                              size: 18,
                            ),
                            const SizedBox(width: 8),
                            Text(l10n.rename),
                          ],
                        ),
                      ),
                    if (onDelete != null)
                      PopupMenuItem(
                        value: 'delete',
                        child: Row(
                          children: [
                            Icon(
                              Icons.delete_outline_rounded,
                              size: 18,
                              color: scheme.error,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              l10n.delete,
                              style: TextStyle(color: scheme.error),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SidebarTagPill extends StatelessWidget {
  const _SidebarTagPill({
    required this.tag,
    required this.count,
    required this.selected,
    required this.onTap,
    required this.onRename,
    required this.onDelete,
  });

  final String tag;
  final int count;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback onRename;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final l10n = context.l10n;

    return Container(
      decoration: BoxDecoration(
        color: selected
            ? scheme.primaryContainer
            : scheme.surfaceContainerHighest.withAlpha(150),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: selected
              ? scheme.primary.withAlpha(120)
              : scheme.outlineVariant.withAlpha(110),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(8),
            child: Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(8, 5, 4, 5),
              child: Text(
                '#$tag ($count)',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  color: selected
                      ? scheme.onPrimaryContainer
                      : scheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
          PopupMenuButton<String>(
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 140),
            onSelected: (v) {
              if (v == 'rename') onRename();
              if (v == 'delete') onDelete();
            },
            itemBuilder: (ctx) => [
              PopupMenuItem(
                value: 'rename',
                child: Row(
                  children: [
                    const Icon(
                      Icons.drive_file_rename_outline_rounded,
                      size: 17,
                    ),
                    const SizedBox(width: 8),
                    Text(l10n.rename),
                  ],
                ),
              ),
              PopupMenuItem(
                value: 'delete',
                child: Row(
                  children: [
                    Icon(
                      Icons.delete_outline_rounded,
                      size: 17,
                      color: scheme.error,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      l10n.delete,
                      style: TextStyle(color: scheme.error),
                    ),
                  ],
                ),
              ),
            ],
            child: Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(2, 5, 5, 5),
              child: Icon(
                Icons.more_vert_rounded,
                size: 14,
                color: selected
                    ? scheme.onPrimaryContainer.withAlpha(200)
                    : scheme.onSurfaceVariant.withAlpha(180),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _GoogleDriveCredentialsDialog extends StatefulWidget {
  const _GoogleDriveCredentialsDialog({
    required this.initialClientId,
    required this.initialClientSecret,
  });

  final String initialClientId;
  final String initialClientSecret;

  @override
  State<_GoogleDriveCredentialsDialog> createState() =>
      _GoogleDriveCredentialsDialogState();
}

class _GoogleDriveCredentialsDialogState
    extends State<_GoogleDriveCredentialsDialog> {
  late final TextEditingController _idCtrl;
  late final TextEditingController _secretCtrl;

  @override
  void initState() {
    super.initState();
    _idCtrl = TextEditingController(text: widget.initialClientId);
    _secretCtrl = TextEditingController(text: widget.initialClientSecret);
  }

  @override
  void dispose() {
    _idCtrl.dispose();
    _secretCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    Navigator.of(context).pop((
      clientId: _idCtrl.text.trim(),
      clientSecret: _secretCtrl.text.trim(),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      title: Row(
        children: [
          const Icon(Icons.add_to_drive_rounded),
          const SizedBox(width: 10),
          Expanded(child: Text(l10n.signInWithGoogle)),
        ],
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l10n.isArabic
                    ? 'أدخل بيانات OAuth 2.0 الخاصة بـ Google Cloud مرة واحدة للمزامنة المباشرة مع Google Drive.'
                    : 'Enter your Google Cloud OAuth 2.0 Desktop App credentials once. '
                        'Link vault will open Google Sign-In in your browser and sync directly to your Google Drive.',
                style: const TextStyle(fontSize: 12.5, height: 1.4),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _idCtrl,
                textDirection: TextDirection.ltr,
                decoration: const InputDecoration(
                  labelText: 'OAuth Client ID',
                  hintText: 'xxxx.apps.googleusercontent.com',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _secretCtrl,
                textDirection: TextDirection.ltr,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'OAuth Client Secret',
                  hintText: 'GOCSPX-...',
                ),
                onSubmitted: (_) => _submit(),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
        FilledButton.icon(
          onPressed: _submit,
          icon: const Icon(Icons.login_rounded, size: 17),
          label: Text(l10n.signInWithGoogle),
        ),
      ],
    );
  }
}
