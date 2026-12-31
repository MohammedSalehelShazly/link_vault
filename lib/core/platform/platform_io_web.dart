import 'dart:convert';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:web/web.dart' as web;

bool get isAndroidNative => false;
bool get isWindowsOrLinuxNative => false;
bool get isDesktopNative => false;

Future<void> initDesktopSqlite() async {}

Future<String?> getAppSupportPath() async => null;

Future<String?> getDefaultLocalSyncFilePath() async => null;

Future<bool> openContainingFolder(String filePath) async => false;

Future<void> ensureDirectoryExists(String dirPath) async {}

Future<bool> localFileExists(String path) async => false;

bool localFileExistsSync(String path) => false;

Future<int> localFileLength(String path) async => 0;

Future<String?> readLocalTextFile(String path) async => null;

Future<void> writeLocalTextFile(String path, String content) async {}

Future<Uint8List?> readLocalBytes(String path) async => null;

Future<void> writeLocalBytes(String path, List<int> bytes) async {}

Future<bool> copyLocalFile(String sourcePath, String targetPath) async => false;

Future<void> deleteLocalFile(String path) async {}

ImageProvider? localFileImageProvider(String path) => null;

Widget buildLocalFileImage(
  String path, {
  required BoxFit fit,
  required Widget Function(BuildContext, Object, StackTrace?) errorBuilder,
}) {
  return const SizedBox.shrink();
}

Future<bool> downloadTextFileOnWeb(String filename, String content) async {
  try {
    final bytes = utf8.encode(content);
    final blob = web.Blob(
      <JSAny>[bytes.toJS].toJS,
      web.BlobPropertyBag(type: 'application/json;charset=utf-8'),
    );
    final objectUrl = web.URL.createObjectURL(blob);
    final anchor = web.document.createElement('a') as web.HTMLAnchorElement
      ..href = objectUrl
      ..download = filename
      ..style.display = 'none';
    web.document.body?.append(anchor);
    anchor.click();
    anchor.remove();
    web.URL.revokeObjectURL(objectUrl);
    return true;
  } catch (_) {
    return false;
  }
}

Future<void> closeActiveLoopbackServer() async {}

Future<({String authCode, String redirectUri})> runDesktopLoopbackOAuth({
  required String clientId,
  required String scope,
}) {
  throw UnsupportedError('Loopback OAuth is not supported on web.');
}
