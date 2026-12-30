import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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

  Future<void> _showConnectGoogleDriveDialog(BuildContext context) async {
    final cubit = context.read<LinksCubit>();
    final idCtrl = TextEditingController(text: cubit.state.savedClientId ?? '');
    final secretCtrl = TextEditingController(
      text: cubit.state.savedClientSecret ?? '',
    );
    final redirectCtrl = TextEditingController();

    final action = await showDialog<String>(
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
                  'LinkVault will open Google Sign-In and sync '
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
                const SizedBox(height: 16),
                const Divider(height: 1),
                const SizedBox(height: 12),
                Text(
                  'Android fallback: If the browser stops on a 127.0.0.1 error '
                  'after approving, copy the full URL from the browser bar, '
                  'close it, paste it below, and tap Complete with URL.',
                  style: TextStyle(
                    fontSize: 11.5,
                    height: 1.35,
                    color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: redirectCtrl,
                  decoration: InputDecoration(
                    labelText: 'Redirect URL (optional)',
                    hintText: 'Paste redirected loopback URL here',
                    suffixIcon: IconButton(
                      tooltip: 'Paste from clipboard',
                      icon: const Icon(Icons.content_paste_rounded, size: 18),
                      onPressed: () async {
                        final clip =
                            await Clipboard.getData(Clipboard.kTextPlain);
                        final text = clip?.text?.trim();
                        if (text != null && text.isNotEmpty) {
                          redirectCtrl.text = text;
                        }
                      },
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          OutlinedButton.icon(
            onPressed: () => Navigator.of(ctx).pop('complete_url'),
            icon: const Icon(Icons.link_rounded, size: 17),
            label: const Text('Complete with URL'),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.of(ctx).pop('signin'),
            icon: const Icon(Icons.login_rounded, size: 17),
            label: const Text('Sign in'),
          ),
        ],
      ),
    );

    final clientId = idCtrl.text.trim();
    final clientSecret = secretCtrl.text.trim();
    final redirectUrl = redirectCtrl.text.trim();
    idCtrl.dispose();
    secretCtrl.dispose();
    redirectCtrl.dispose();

    if (clientId.isEmpty || clientSecret.isEmpty) return;

    if (action == 'signin') {
      await cubit.connectGoogleDrive(
        clientId: clientId,
        clientSecret: clientSecret,
      );
    } else if (action == 'complete_url' && redirectUrl.isNotEmpty) {
      await cubit.completeGoogleDriveSignInFromUrl(
        clientId: clientId,
        clientSecret: clientSecret,
        redirectUrl: redirectUrl,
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
                              'LinkVault',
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
                              ? Icons.light_mode_outlined
                              : Icons.dark_mode_outlined,
                          size: 19,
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
                        icon: Icons.grid_view_rounded,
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
                            icon: Icons.folder_outlined,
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
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: state.isGoogleDriveConnected
                          ? scheme.primaryContainer.withAlpha(95)
                          : scheme.surfaceContainerHighest.withAlpha(110),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: state.isGoogleDriveConnected
                            ? scheme.primary.withAlpha(100)
                            : scheme.outlineVariant.withAlpha(100),
                      ),
                    ),
                    child: state.isGoogleDriveConnected
                        ? Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Icon(
                                    state.isSyncing
                                        ? Icons.sync_rounded
                                        : Icons.cloud_done_rounded,
                                    size: 16,
                                    color: scheme.primary,
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      state.googleDriveEmail ?? 'Google Drive',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                  InkWell(
                                    onTap: state.isSyncing
                                        ? null
                                        : cubit.disconnectGoogleDrive,
                                    borderRadius: BorderRadius.circular(4),
                                    child: Tooltip(
                                      message: 'Disconnect Google Drive',
                                      child: Icon(
                                        Icons.logout_rounded,
                                        size: 15,
                                        color: scheme.onSurfaceVariant,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      state.isSyncing
                                          ? 'Syncing online...'
                                          : 'Drive • ${_formatSyncTime(state.googleDriveLastSyncedAt)}',
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        color: scheme.onSurfaceVariant,
                                      ),
                                    ),
                                  ),
                                  TextButton(
                                    onPressed: state.isSyncing
                                        ? null
                                        : () => cubit.syncWithGoogleDrive(),
                                    style: TextButton.styleFrom(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 2,
                                      ),
                                      minimumSize: Size.zero,
                                      tapTargetSize:
                                          MaterialTapTargetSize.shrinkWrap,
                                    ),
                                    child: const Text(
                                      'Sync',
                                      style: TextStyle(fontSize: 11.5),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          )
                        : InkWell(
                            borderRadius: BorderRadius.circular(8),
                            onTap: () => _showConnectGoogleDriveDialog(context),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.add_to_drive_rounded,
                                  size: 19,
                                  color: scheme.primary,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      const Text(
                                        'Connect Google Drive',
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      Text(
                                        'Online sync via Drive API',
                                        style: TextStyle(
                                          fontSize: 10.5,
                                          color: scheme.onSurfaceVariant,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const Icon(Icons.chevron_right_rounded, size: 17),
                              ],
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
                          icon: const Icon(
                            Icons.file_download_outlined,
                            size: 16,
                          ),
                          label: const Text(
                            'Import',
                            style: TextStyle(fontSize: 12),
                          ),
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 9),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: state.isBusy ? null : cubit.exportBackup,
                          icon: const Icon(Icons.file_upload_outlined, size: 16),
                          label: const Text(
                            'Export',
                            style: TextStyle(fontSize: 12),
                          ),
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 9),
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
