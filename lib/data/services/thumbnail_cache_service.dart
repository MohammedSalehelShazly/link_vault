import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:path/path.dart' as p;

import '../../core/platform/platform_io.dart';
import '../../core/security/url_security.dart';

class ThumbnailCacheService {
  ThumbnailCacheService({Dio? dio})
      : _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 12),
                receiveTimeout: const Duration(seconds: 18),
                followRedirects: true,
                maxRedirects: 5,
                headers: const {
                  'User-Agent':
                      'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) '
                      'AppleWebKit/537.36 (KHTML, like Gecko) '
                      'Chrome/128.0.0.0 Safari/537.36',
                  'Accept': 'image/avif,image/webp,image/apng,image/*,*/*;q=0.8',
                },
              ),
            );

  final Dio _dio;
  static const int _maxDownloadBytes = 10 * 1024 * 1024; // 10 MB remote image cap
  static const int _maxExportBytes = 2 * 1024 * 1024; // 2 MB cap per embedded image
  static const int _maxWebInlineBase64Chars = 220 * 1024; // keep browser storage lean

  static const Set<String> _allowedImageExtensions = {
    '.jpg',
    '.jpeg',
    '.png',
    '.webp',
    '.gif',
  };

  Future<String?> _getCacheDirPath() async {
    final supportPath = await getAppSupportPath();
    if (supportPath == null) return null;
    final dirPath = p.join(supportPath, 'link_vault_thumbs');
    await ensureDirectoryExists(dirPath);
    return dirPath;
  }

  /// Builds a guaranteed in-directory file path immune to path traversal.
  String? _buildSafeCachePath(String dirPath, String linkId, String ext) {
    final safeId = SecurityUtils.sanitizeFileToken(linkId);
    final safeExt = _allowedImageExtensions.contains(ext.toLowerCase())
        ? (ext.toLowerCase() == '.jpeg' ? '.jpg' : ext.toLowerCase())
        : '.jpg';
    final fileName = '${safeId}_${DateTime.now().millisecondsSinceEpoch}$safeExt';
    final normalizedDir = p.normalize(dirPath);
    final candidate = p.normalize(p.join(normalizedDir, fileName));
    if (!p.isWithin(normalizedDir, candidate)) return null;
    return candidate;
  }

  bool _isAllowedRasterContentType(String contentType) {
    final lower = contentType.toLowerCase().split(';').first.trim();
    if (lower.isEmpty) return true; // fallback to extension when header omitted
    if (lower == 'image/svg+xml') return false;
    return lower.startsWith('image/');
  }

  Future<String?> cacheFromUrl(String imageUrl, String linkId) async {
    if (kIsWeb) {
      // On web, images render directly via networkUrl (or Cloudflare Worker /image proxy).
      return null;
    }
    final safeUri = SecurityUtils.tryParseSafeHttpUri(imageUrl);
    if (safeUri == null) return null;

    try {
      final response = await _dio.get<List<int>>(
        safeUri.toString(),
        options: Options(responseType: ResponseType.bytes),
      );
      final bytes = response.data;
      if (bytes == null || bytes.isEmpty || bytes.length > _maxDownloadBytes) {
        return null;
      }

      final contentType = response.headers.value('content-type') ?? '';
      if (!_isAllowedRasterContentType(contentType)) return null;

      final ext = _resolveExtension(
        contentType: contentType,
        urlOrPath: safeUri.toString(),
      );
      final dirPath = await _getCacheDirPath();
      if (dirPath == null) return null;

      final fullPath = _buildSafeCachePath(dirPath, linkId, ext);
      if (fullPath == null) return null;

      await writeLocalBytes(fullPath, bytes);
      return fullPath;
    } catch (_) {
      return null;
    }
  }

  Future<String?> cacheFromLocalFile(String sourcePath, String linkId) async {
    if (sourcePath.startsWith('data:image/')) {
      if (sourcePath.toLowerCase().startsWith('data:image/svg')) return null;
      return sourcePath;
    }
    if (kIsWeb) return null;
    try {
      final length = await localFileLength(sourcePath);
      if (length == 0 || length > _maxDownloadBytes) return null;

      final dirPath = await _getCacheDirPath();
      if (dirPath == null) return null;

      final ext = _resolveExtension(urlOrPath: sourcePath);
      final targetPath = _buildSafeCachePath(dirPath, linkId, ext);
      if (targetPath == null) return null;

      final copied = await copyLocalFile(sourcePath, targetPath);
      return copied ? targetPath : null;
    } catch (_) {
      return null;
    }
  }

  Future<String?> cacheFromBase64(
    String base64Data,
    String linkId, {
    String? ext,
  }) async {
    if (kIsWeb) {
      if (base64Data.isEmpty || base64Data.length > _maxWebInlineBase64Chars) {
        return null;
      }
      final mime = _mimeFromExt(ext);
      return 'data:$mime;base64,$base64Data';
    }
    try {
      final bytes = base64Decode(base64Data);
      if (bytes.isEmpty || bytes.length > _maxDownloadBytes) return null;

      final dirPath = await _getCacheDirPath();
      if (dirPath == null) return null;

      final targetPath = _buildSafeCachePath(dirPath, linkId, ext ?? '.jpg');
      if (targetPath == null) return null;

      await writeLocalBytes(targetPath, bytes);
      return targetPath;
    } catch (_) {
      return null;
    }
  }

  Future<({String base64Data, String ext})?> readAsBase64(
    String? localPath,
  ) async {
    if (localPath == null || localPath.isEmpty) return null;

    if (localPath.startsWith('data:image/')) {
      final commaIndex = localPath.indexOf(',');
      if (commaIndex == -1) return null;
      final header = localPath.substring(0, commaIndex);
      if (header.toLowerCase().contains('svg')) return null;
      final data = localPath.substring(commaIndex + 1);
      if (data.isEmpty) return null;
      final ext = _extFromDataHeader(header);
      return (base64Data: data, ext: ext);
    }

    if (kIsWeb) return null;

    try {
      if (!await localFileExists(localPath)) return null;
      final length = await localFileLength(localPath);
      if (length == 0 || length > _maxExportBytes) return null;
      final bytes = await readLocalBytes(localPath);
      if (bytes == null || bytes.isEmpty) return null;
      final ext =
          p.extension(localPath).isEmpty ? '.jpg' : p.extension(localPath);
      return (base64Data: base64Encode(bytes), ext: ext);
    } catch (_) {
      return null;
    }
  }

  Future<void> deleteCachedFile(String? localPath) async {
    if (kIsWeb || localPath == null || localPath.isEmpty) return;
    if (localPath.startsWith('data:image/')) return;
    try {
      final dirPath = await _getCacheDirPath();
      if (dirPath == null) return;
      final normalizedDir = p.normalize(dirPath);
      final normalizedFile = p.normalize(localPath);
      if (!p.isWithin(normalizedDir, normalizedFile)) {
        return;
      }
      await deleteLocalFile(normalizedFile);
    } catch (_) {
      // Ignore cleanup errors
    }
  }

  String _mimeFromExt(String? ext) {
    final lower = (ext ?? '').toLowerCase();
    if (lower == '.png') return 'image/png';
    if (lower == '.webp') return 'image/webp';
    if (lower == '.gif') return 'image/gif';
    return 'image/jpeg';
  }

  String _extFromDataHeader(String header) {
    final lower = header.toLowerCase();
    if (lower.contains('png')) return '.png';
    if (lower.contains('webp')) return '.webp';
    if (lower.contains('gif')) return '.gif';
    return '.jpg';
  }

  String _resolveExtension({String contentType = '', String urlOrPath = ''}) {
    final ct = contentType.toLowerCase();
    if (ct.contains('png')) return '.png';
    if (ct.contains('webp')) return '.webp';
    if (ct.contains('gif')) return '.gif';
    if (ct.contains('jpeg') || ct.contains('jpg')) return '.jpg';

    final cleanPath = Uri.tryParse(urlOrPath)?.path ?? urlOrPath;
    final ext = p.extension(cleanPath).toLowerCase();
    if (_allowedImageExtensions.contains(ext)) {
      return ext == '.jpeg' ? '.jpg' : ext;
    }
    return '.jpg';
  }
}
