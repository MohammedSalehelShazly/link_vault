import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

class ThumbnailCacheService {
  ThumbnailCacheService({Dio? dio})
      : _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 12),
                receiveTimeout: const Duration(seconds: 18),
                followRedirects: true,
                maxRedirects: 6,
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
  static const int _maxExportBytes = 2 * 1024 * 1024; // 2 MB cap per embedded image

  Future<Directory> get _cacheDir async {
    final supportDir = await getApplicationSupportDirectory();
    final dir = Directory(p.join(supportDir.path, 'link_vault_thumbs'));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  Future<String?> cacheFromUrl(String imageUrl, String linkId) async {
    try {
      final response = await _dio.get<List<int>>(
        imageUrl,
        options: Options(responseType: ResponseType.bytes),
      );
      final bytes = response.data;
      if (bytes == null || bytes.isEmpty) return null;

      final contentType = response.headers.value('content-type') ?? '';
      // Reject non-image HTML error pages
      if (contentType.toLowerCase().contains('text/html')) return null;

      final ext = _resolveExtension(contentType: contentType, urlOrPath: imageUrl);
      final dir = await _cacheDir;
      final fileName = '${linkId}_${DateTime.now().millisecondsSinceEpoch}$ext';
      final file = File(p.join(dir.path, fileName));
      await file.writeAsBytes(bytes, flush: true);
      return file.path;
    } catch (_) {
      return null;
    }
  }

  Future<String?> cacheFromLocalFile(String sourcePath, String linkId) async {
    try {
      final source = File(sourcePath);
      if (!await source.exists()) return null;

      final dir = await _cacheDir;
      final ext = _resolveExtension(urlOrPath: sourcePath);
      final fileName = '${linkId}_${DateTime.now().millisecondsSinceEpoch}$ext';
      final target = File(p.join(dir.path, fileName));
      await source.copy(target.path);
      return target.path;
    } catch (_) {
      return null;
    }
  }

  Future<String?> cacheFromBase64(
    String base64Data,
    String linkId, {
    String? ext,
  }) async {
    try {
      final bytes = base64Decode(base64Data);
      if (bytes.isEmpty) return null;

      final dir = await _cacheDir;
      final safeExt = (ext != null && ext.startsWith('.') && ext.length <= 6)
          ? ext
          : '.jpg';
      final fileName = '${linkId}_${DateTime.now().millisecondsSinceEpoch}$safeExt';
      final target = File(p.join(dir.path, fileName));
      await target.writeAsBytes(bytes, flush: true);
      return target.path;
    } catch (_) {
      return null;
    }
  }

  Future<({String base64Data, String ext})?> readAsBase64(String? localPath) async {
    if (localPath == null || localPath.isEmpty) return null;
    try {
      final file = File(localPath);
      if (!await file.exists()) return null;
      final length = await file.length();
      if (length == 0 || length > _maxExportBytes) return null;
      final bytes = await file.readAsBytes();
      final ext = p.extension(localPath).isEmpty ? '.jpg' : p.extension(localPath);
      return (base64Data: base64Encode(bytes), ext: ext);
    } catch (_) {
      return null;
    }
  }

  Future<void> deleteCachedFile(String? localPath) async {
    if (localPath == null || localPath.isEmpty) return;
    try {
      final dir = await _cacheDir;
      final normalizedDir = p.normalize(dir.path);
      final normalizedFile = p.normalize(localPath);
      if (!p.isWithin(normalizedDir, normalizedFile)) {
        return;
      }
      final file = File(normalizedFile);
      if (await file.exists()) {
        await file.delete();
      }
    } catch (_) {
      // Ignore cleanup errors
    }
  }

  String _resolveExtension({String contentType = '', String urlOrPath = ''}) {
    final ct = contentType.toLowerCase();
    if (ct.contains('png')) return '.png';
    if (ct.contains('webp')) return '.webp';
    if (ct.contains('gif')) return '.gif';
    if (ct.contains('jpeg') || ct.contains('jpg')) return '.jpg';

    final cleanPath = Uri.tryParse(urlOrPath)?.path ?? urlOrPath;
    final ext = p.extension(cleanPath).toLowerCase();
    if (const ['.png', '.jpg', '.jpeg', '.webp', '.gif'].contains(ext)) {
      return ext == '.jpeg' ? '.jpg' : ext;
    }
    return '.jpg';
  }
}
