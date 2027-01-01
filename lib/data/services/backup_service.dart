import 'dart:convert';

import 'package:uuid/uuid.dart';

import '../../core/security/url_security.dart';
import '../models/link_item.dart';
import 'thumbnail_cache_service.dart';

class ImportResult {
  const ImportResult({
    required this.items,
    required this.skippedCount,
  });

  final List<LinkItem> items;
  final int skippedCount;
}

class BackupService {
  BackupService({required ThumbnailCacheService cacheService})
      : _cacheService = cacheService;

  final ThumbnailCacheService _cacheService;
  final _uuid = const Uuid();

  Future<String> exportToJson(List<LinkItem> links) async {
    final encodedItems = <Map<String, dynamic>>[];

    for (final link in links) {
      final thumbData = await _cacheService.readAsBase64(link.thumbnailLocalPath);
      encodedItems.add(
        link.toBackupJson(
          thumbnailBase64: thumbData?.base64Data,
          thumbnailExt: thumbData?.ext,
        ),
      );
    }

    final payload = {
      'app': 'LinkVault',
      'version': 1,
      'exportedAt': DateTime.now().toIso8601String(),
      'count': encodedItems.length,
      'items': encodedItems,
    };

    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  Future<ImportResult> importFromJson(
    String rawJson, {
    required Set<String> existingUrls,
  }) async {
    final decoded = jsonDecode(rawJson);
    final List<dynamic> rawItems;

    if (decoded is Map<String, dynamic> && decoded['items'] is List) {
      rawItems = decoded['items'] as List<dynamic>;
    } else if (decoded is List) {
      rawItems = decoded;
    } else {
      throw const FormatException('Invalid backup JSON format.');
    }

    final imported = <LinkItem>[];
    int skipped = 0;

    for (final entry in rawItems) {
      if (entry is! Map<String, dynamic>) {
        skipped++;
        continue;
      }

      final rawUrl = (entry['url'] as String?)?.trim() ?? '';
      final safeUri = SecurityUtils.tryParseSafeHttpUri(rawUrl);
      if (safeUri == null || existingUrls.contains(rawUrl.toLowerCase())) {
        skipped++;
        continue;
      }
      final url = safeUri.toString();

      final id = (entry['id'] as String?)?.trim().isNotEmpty == true
          ? entry['id'] as String
          : _uuid.v4();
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

      String? localPath;
      if (thumbnailBase64 != null && thumbnailBase64.isNotEmpty) {
        localPath = await _cacheService.cacheFromBase64(
          thumbnailBase64,
          id,
          ext: thumbnailExt,
        );
      } else if (thumbnailUrl != null && thumbnailUrl.isNotEmpty) {
        localPath = await _cacheService.cacheFromUrl(thumbnailUrl, id);
      }

      final now = DateTime.now();
      final createdAt =
          DateTime.tryParse((entry['createdAt'] as String?) ?? '') ?? now;
      final updatedAt =
          DateTime.tryParse((entry['updatedAt'] as String?) ?? '') ?? now;
      final sortOrder = (entry['sortOrder'] as num?)?.toInt();

      imported.add(
        LinkItem(
          id: id,
          url: url,
          title: title,
          description: description,
          category: category,
          tags: tags,
          thumbnailUrl: thumbnailUrl,
          thumbnailLocalPath: localPath,
          sortOrder: sortOrder,
          createdAt: createdAt,
          updatedAt: updatedAt,
        ),
      );
      existingUrls.add(url.toLowerCase());
    }

    return ImportResult(items: imported, skippedCount: skipped);
  }
}
