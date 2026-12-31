import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../logic/links_cubit.dart';

class Sidebar extends StatelessWidget {
  const Sidebar({super.key, this.isDrawer = false});

  final bool isDrawer;

  void _closeDrawerIfNeeded(BuildContext context) {
    if (isDrawer) {
      Navigator.of(context).maybePop();
    }
  }

  String _formatSyncTime(DateTime? dt) {
    if (dt == null) return 'Ready';
    final diff = DateTime.now().difference(dt);
    if (diff.inSeconds < 45) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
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
    final idCtrl = TextEditingController(text: cubit.state.savedClientId ?? '');
    final secretCtrl = TextEditingController(
      text: cubit.state.savedClientSecret ?? '',
    );

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
        title: const Row(
          children: [
            Icon(Icons.add_to_drive_rounded),
            SizedBox(width: 10),
            Expanded(child: Text('Connect Google Drive')),
          ],
        ),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Enter your Google Cloud OAuth 2.0 Desktop App credentials once. '
                  'LinkVault will open Google Sign-In in your browser and sync '
                  'LinkVault/link_vault_sync.json directly to your Google Drive.',
                  style: TextStyle(fontSize: 12.5, height: 1.4),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: idCtrl,
                  decoration: const InputDecoration(
                    labelText: 'OAuth Client ID',
                    hintText: 'xxxx.apps.googleusercontent.com',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: secretCtrl,
                  obscureText: true,
                  decoration: const InputDecoration(
                    labelText: 'OAuth Client Secret',
                    hintText: 'GOCSPX-...',
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.of(ctx).pop(true),
            icon: const Icon(Icons.login_rounded, size: 17),
            label: const Text('Sign in with Google'),
          ),
        ],
      ),
    );

    final clientId = idCtrl.text.trim();
    final clientSecret = secretCtrl.text.trim();
    idCtrl.dispose();
    secretCtrl.dispose();

    if (confirmed == true && clientId.isNotEmpty && clientSecret.isNotEmpty) {
      await cubit.connectGoogleDrive(
        clientId: clientId,
        clientSecret: clientSecret,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return BlocBuilder<LinksCubit, LinksState>(
      builder: (context, state) {
        final cubit = context.read<LinksCubit>();
        final categories = state.categoriesWithCounts;
        final tags = state.tagsWithCounts;

        return Container(
          width: isDrawer ? null : 260,
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF111827) : Colors.white,
            border: isDrawer
                ? null
                : Border(
                    right: BorderSide(
                      color: scheme.outlineVariant.withAlpha(120),
                    ),
                  ),
          ),
          child: SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Brand header
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 18, 12, 14),
                  child: Row(
                    children: [
                      Image.asset(
                        'assets/icon/app_icon.png',
                        width: 38,
                        height: 38,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Link vault',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              '${state.allLinks.length} saved links',
                              style: TextStyle(
                                fontSize: 11,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: state.isDarkMode ? 'Light mode' : 'Dark mode',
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
                          tooltip: 'Close',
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
                        label: 'All Links',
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
                          'CATEGORIES',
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
                            'No categories yet',
                            style: TextStyle(
                              fontSize: 12,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        )
                      else
                        ...categories.entries.map(
                          (entry) => _NavTile(
                            icon: Icons.folder_rounded,
                            label: entry.key,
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
                          ),
                        ),
                      const SizedBox(height: 18),
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        child: Text(
                          'TAGS',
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
                            'No tags yet',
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
                              return FilterChip(
                                label: Text('#${entry.key} (${entry.value})'),
                                labelStyle: const TextStyle(fontSize: 11.5),
                                visualDensity: VisualDensity.compact,
                                selected: isSelected,
                                onSelected: (_) {
                                  cubit.selectTag(entry.key);
                                  _closeDrawerIfNeeded(context);
                                },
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
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
                  child: Container(
                    padding: const EdgeInsets.all(12),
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
                                              ? 'Syncing online...'
                                              : 'Drive • ${_formatSyncTime(state.googleDriveLastSyncedAt)}',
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
                                        label: const Text(
                                          'Sync',
                                          style: TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                        style: FilledButton.styleFrom(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 10,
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
                                          'Sign out',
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
                                              ? 'Signing in...'
                                              : 'Sign in with Google',
                                          style: const TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                        Text(
                                          'Sync links with Google Drive',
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

                // Manual Backup / Restore JSON actions
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 6, 12, 12),
                  child: Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: state.isBusy ? null : cubit.importBackup,
                          icon: const Icon(Icons.download_rounded, size: 17),
                          label: const Text(
                            'Import',
                            style: TextStyle(fontSize: 12.5),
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
                          label: const Text(
                            'Export',
                            style: TextStyle(fontSize: 12.5),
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

class _NavTile extends StatelessWidget {
  const _NavTile({
    required this.icon,
    required this.label,
    required this.count,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final int count;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color:
          selected ? scheme.primaryContainer.withAlpha(150) : Colors.transparent,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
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
            ],
          ),
        ),
      ),
    );
  }
}
