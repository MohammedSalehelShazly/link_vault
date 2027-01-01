import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../../core/platform/platform_io.dart';
import '../../core/security/url_security.dart';
import '../models/link_item.dart';
import 'thumbnail_cache_service.dart';

class SyncConfig {
  const SyncConfig({
    this.syncFilePath,
    this.deletedIds = const {},
    this.lastSyncedAt,
  });

  final String? syncFilePath;
  final Map<String, DateTime> deletedIds;
  final DateTime? lastSyncedAt;

  SyncConfig copyWith({
    String? syncFilePath,
    bool clearSyncFilePath = false,
    Map<String, DateTime>? deletedIds,
    DateTime? lastSyncedAt,
  }) {
    return SyncConfig(
      syncFilePath:
          clearSyncFilePath ? null : (syncFilePath ?? this.syncFilePath),
      deletedIds: deletedIds ?? this.deletedIds,
      lastSyncedAt: lastSyncedAt ?? this.lastSyncedAt,
    );
  }
}

class SyncMergeResult {
  const SyncMergeResult({
    required this.itemsToUpsertLocally,
    required this.idsToDeleteLocally,
    required this.mergedLinks,
    required this.mergedDeletedIds,
    required this.addedCount,
    required this.updatedCount,
    required this.removedCount,
  });

  final List<LinkItem> itemsToUpsertLocally;
  final List<String> idsToDeleteLocally;
  final List<LinkItem> mergedLinks;
  final Map<String, DateTime> mergedDeletedIds;
  final int addedCount;
  final int updatedCount;
  final int removedCount;
}

/// Shared JSON serialization & two-way merge engine used by both online
/// Google Drive API sync and optional local JSON file sync.
class JsonSyncService {
  JsonSyncService({required ThumbnailCacheService cacheService})
      : _cacheService = cacheService;

  final ThumbnailCacheService _cacheService;
  final _uuid = const Uuid();

  static const _configFileName = 'link_vault_sync_config.json';
  static const _webConfigKey = 'link_vault_sync_config_v1';

  Future<String?> _getConfigFilePath() async {
    final supportPath = await getAppSupportPath();
    if (supportPath == null) return null;
    return p.join(supportPath, _configFileName);
  }

  Future<SyncConfig> loadConfig() async {
    try {
      String? rawText;
      if (kIsWeb) {
        final prefs = await SharedPreferences.getInstance();
        rawText = prefs.getString(_webConfigKey);
      } else {
        final path = await _getConfigFilePath();
        if (path != null) {
          rawText = await readLocalTextFile(path);
        }
      }
      if (rawText == null || rawText.isEmpty) return const SyncConfig();

      final decoded = jsonDecode(rawText);
      if (decoded is! Map<String, dynamic>) return const SyncConfig();

      final rawDeleted = decoded['deletedIds'];
      final deletedMap = <String, DateTime>{};
      if (rawDeleted is Map) {
        for (final entry in rawDeleted.entries) {
          final dt = DateTime.tryParse(entry.value.toString());
          if (dt != null) {
            deletedMap[entry.key.toString()] = dt;
          }
        }
      }

      return SyncConfig(
        syncFilePath: decoded['syncFilePath'] as String?,
        deletedIds: deletedMap,
        lastSyncedAt: DateTime.tryParse(
          (decoded['lastSyncedAt'] as String?) ?? '',
        ),
      );
    } catch (_) {
      return const SyncConfig();
    }
  }

  Future<void> saveConfig(SyncConfig config) async {
    final payload = {
      'syncFilePath': config.syncFilePath,
      'lastSyncedAt': config.lastSyncedAt?.toIso8601String(),
      'deletedIds': {
        for (final entry in config.deletedIds.entries)
          entry.key: entry.value.toIso8601String(),
      },
    };
    final encoded = const JsonEncoder.withIndent('  ').convert(payload);
    if (kIsWeb) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_webConfigKey, encoded);
      return;
    }
    final path = await _getConfigFilePath();
    if (path != null) {
      await writeLocalTextFile(path, encoded);
    }
  }

  Future<String> buildSyncJsonString({
    required List<LinkItem> links,
    required Map<String, DateTime> deletedIds,
  }) async {
    final encodedItems = <Map<String, dynamic>>[];
    for (final link in links) {
      final thumbData =
          await _cacheService.readAsBase64(link.thumbnailLocalPath);
      encodedItems.add(
        link.toBackupJson(
          thumbnailBase64: thumbData?.base64Data,
          thumbnailExt: thumbData?.ext,
        ),
      );
    }

    final payload = {
      'app': 'LinkVault',
      'version': 2,
      'updatedAt': DateTime.now().toIso8601String(),
      'count': encodedItems.length,
      'deletedIds': {
        for (final entry in deletedIds.entries)
          entry.key: entry.value.toIso8601String(),
      },
      'items': encodedItems,
    };

    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  Future<void> writeSyncFile({
    required String filePath,
    required List<LinkItem> links,
    required Map<String, DateTime> deletedIds,
  }) async {
    if (kIsWeb) return;
    final jsonString = await buildSyncJsonString(
      links: links,
      deletedIds: deletedIds,
    );
    await writeLocalTextFile(filePath, jsonString);
  }

  Future<SyncMergeResult> mergeWithSyncFile({
    required String filePath,
    required List<LinkItem> localLinks,
    required Map<String, DateTime> localDeletedIds,
  }) async {
    if (kIsWeb) {
      return SyncMergeResult(
        itemsToUpsertLocally: const [],
        idsToDeleteLocally: const [],
        mergedLinks: localLinks,
        mergedDeletedIds: Map<String, DateTime>.from(localDeletedIds),
        addedCount: 0,
        updatedCount: 0,
        removedCount: 0,
      );
    }

    final rawText = (await readLocalTextFile(filePath))?.trim() ?? '';
    return mergeWithRawJson(
      rawJson: rawText,
      localLinks: localLinks,
      localDeletedIds: localDeletedIds,
    );
  }

  Future<SyncMergeResult> mergeWithRawJson({
    required String? rawJson,
    required List<LinkItem> localLinks,
    required Map<String, DateTime> localDeletedIds,
  }) async {
    final mergedDeleted = Map<String, DateTime>.from(localDeletedIds);
    final trimmed = (rawJson ?? '').trim();

    if (trimmed.isEmpty) {
      return SyncMergeResult(
        itemsToUpsertLocally: const [],
        idsToDeleteLocally: const [],
        mergedLinks: localLinks,
        mergedDeletedIds: mergedDeleted,
        addedCount: 0,
        updatedCount: 0,
        removedCount: 0,
      );
    }

    final decoded = jsonDecode(trimmed);
    final List<dynamic> rawItems;

    if (decoded is Map<String, dynamic>) {
      final remoteDeleted = decoded['deletedIds'];
      if (remoteDeleted is Map) {
        for (final entry in remoteDeleted.entries) {
          final dt = DateTime.tryParse(entry.value.toString());
          if (dt != null) {
            final key = entry.key.toString();
            final existing = mergedDeleted[key];
            if (existing == null || dt.isAfter(existing)) {
              mergedDeleted[key] = dt;
            }
          }
        }
      }
      rawItems = (decoded['items'] is List)
          ? decoded['items'] as List<dynamic>
          : const [];
    } else if (decoded is List) {
      rawItems = decoded;
    } else {
      throw const FormatException('Invalid LinkVault JSON file.');
    }

    final localById = {for (final l in localLinks) l.id: l};
    final mergedById = Map<String, LinkItem>.from(localById);
    final itemsToUpsert = <LinkItem>[];
    final idsToDelete = <String>[];
    int added = 0;
    int updated = 0;
    int removed = 0;

    for (final local in localLinks) {
      final deletedAt = mergedDeleted[local.id];
      if (deletedAt != null && !local.updatedAt.isAfter(deletedAt)) {
        mergedById.remove(local.id);
        idsToDelete.add(local.id);
        removed++;
      }
    }

    for (final entry in rawItems) {
      if (entry is! Map<String, dynamic>) continue;
      final rawUrl = (entry['url'] as String?)?.trim() ?? '';
      final safeUri = SecurityUtils.tryParseSafeHttpUri(rawUrl);
      if (safeUri == null) continue;
      final url = safeUri.toString();

      final id = (entry['id'] as String?)?.trim().isNotEmpty == true
          ? entry['id'] as String
          : _uuid.v4();

      final now = DateTime.now();
      final createdAt =
          DateTime.tryParse((entry['createdAt'] as String?) ?? '') ?? now;
      final updatedAt =
          DateTime.tryParse((entry['updatedAt'] as String?) ?? '') ?? createdAt;

      final deletedAt = mergedDeleted[id];
      if (deletedAt != null && !updatedAt.isAfter(deletedAt)) {
        continue;
      }

      final existingLocal = mergedById[id];
      final shouldTakeRemote =
          existingLocal == null || updatedAt.isAfter(existingLocal.updatedAt);

      if (!shouldTakeRemote) {
        continue;
      }

      final title = (entry['title'] as String?)?.trim().isNotEmpty == true
          ? entry['title'] as String
          : url;
      final description = (entry['description'] as String?) ?? '';
      final category = (entry['category'] as String?)?.trim().isNotEmpty == true
          ? entry['category'] as String
          : 'Uncategorized';
      final tags = (entry['tags'] is List)
          ? (entry['tags'] as List)
              .map((e) => e.toString().trim())
              .where((e) => e.isNotEmpty)
              .toSet()
              .toList()
          : <String>[];
      final rawThumbUrl = entry['thumbnailUrl'] as String?;
      final thumbnailUrl = SecurityUtils.tryParseSafeHttpUri(rawThumbUrl)?.toString();
      final thumbnailBase64 = entry['thumbnailBase64'] as String?;
      final thumbnailExt = entry['thumbnailExt'] as String?;

      String? localThumbPath = existingLocal?.thumbnailLocalPath;
      final hasValidLocalThumb = localThumbPath != null &&
          (localThumbPath.startsWith('data:image/') ||
              localFileExistsSync(localThumbPath));

      if (!hasValidLocalThumb ||
          (existingLocal != null && thumbnailUrl != existingLocal.thumbnailUrl)) {
        if (thumbnailBase64 != null && thumbnailBase64.isNotEmpty) {
          localThumbPath = await _cacheService.cacheFromBase64(
            thumbnailBase64,
            id,
            ext: thumbnailExt,
          );
        } else if (thumbnailUrl != null && thumbnailUrl.isNotEmpty) {
          localThumbPath = await _cacheService.cacheFromUrl(thumbnailUrl, id);
        } else {
          localThumbPath = null;
        }
      }

      final sortOrder = (entry['sortOrder'] as num?)?.toInt();

      final mergedItem = LinkItem(
        id: id,
        url: url,
        title: title,
        description: description,
        category: category,
        tags: tags,
        thumbnailUrl: thumbnailUrl,
        thumbnailLocalPath: localThumbPath,
        sortOrder: sortOrder,
        createdAt: createdAt,
        updatedAt: updatedAt,
      );

      mergedById[id] = mergedItem;
      itemsToUpsert.add(mergedItem);
      if (existingLocal == null) {
        added++;
      } else {
        updated++;
      }
    }

    final mergedLinks = mergedById.values.toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

    return SyncMergeResult(
      itemsToUpsertLocally: itemsToUpsert,
      idsToDeleteLocally: idsToDelete,
      mergedLinks: mergedLinks,
      mergedDeletedIds: mergedDeleted,
      addedCount: added,
      updatedCount: updated,
      removedCount: removed,
    );
  }
}
