import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:url_launcher/url_launcher.dart';

bool get isAndroidNative => Platform.isAndroid;
bool get isWindowsOrLinuxNative => Platform.isWindows || Platform.isLinux;
bool get isDesktopNative =>
    Platform.isMacOS || Platform.isWindows || Platform.isLinux;

Future<void> initDesktopSqlite() async {
  if (Platform.isWindows || Platform.isLinux) {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  }
}

Future<String?> getAppSupportPath() async {
  final dir = await getApplicationSupportDirectory();
  return dir.path;
}

Future<String?> getDefaultLocalSyncFilePath() async {
  final docsDir = await getApplicationDocumentsDirectory();
  final separator = Platform.pathSeparator;
  return '${docsDir.path}${separator}LinkVault${separator}link_vault_data.json';
}

Future<bool> openContainingFolder(String filePath) async {
  try {
    final file = File(filePath);
    if (!await file.parent.exists()) {
      await file.parent.create(recursive: true);
    }
    if (Platform.isMacOS) {
      final args = await file.exists() ? ['-R', filePath] : [file.parent.path];
      await Process.run('open', args);
      return true;
    }
    if (Platform.isWindows) {
      final args =
          await file.exists() ? ['/select,', filePath] : [file.parent.path];
      await Process.run('explorer', args);
      return true;
    }
    if (Platform.isLinux) {
      await Process.run('xdg-open', [file.parent.path]);
      return true;
    }
  } catch (_) {}
  return false;
}

Future<void> ensureDirectoryExists(String dirPath) async {
  final dir = Directory(dirPath);
  if (!await dir.exists()) {
    await dir.create(recursive: true);
  }
}

Future<bool> localFileExists(String path) => File(path).exists();

bool localFileExistsSync(String path) => File(path).existsSync();

Future<int> localFileLength(String path) => File(path).length();

Future<String?> readLocalTextFile(String path) async {
  final file = File(path);
  if (!await file.exists()) return null;
  return file.readAsString();
}

Future<void> writeLocalTextFile(String path, String content) async {
  final file = File(path);
  if (!await file.parent.exists()) {
    await file.parent.create(recursive: true);
  }
  await file.writeAsString(content, flush: true);
}

Future<Uint8List?> readLocalBytes(String path) async {
  final file = File(path);
  if (!await file.exists()) return null;
  return file.readAsBytes();
}

Future<void> writeLocalBytes(String path, List<int> bytes) async {
  final file = File(path);
  if (!await file.parent.exists()) {
    await file.parent.create(recursive: true);
  }
  await file.writeAsBytes(bytes, flush: true);
}

Future<bool> copyLocalFile(String sourcePath, String targetPath) async {
  final source = File(sourcePath);
  if (!await source.exists()) return false;
  final target = File(targetPath);
  if (!await target.parent.exists()) {
    await target.parent.create(recursive: true);
  }
  await source.copy(target.path);
  return true;
}

Future<void> deleteLocalFile(String path) async {
  final file = File(path);
  if (await file.exists()) {
    await file.delete();
  }
}

ImageProvider? localFileImageProvider(String path) {
  final file = File(path);
  if (!file.existsSync()) return null;
  return FileImage(file);
}

Widget buildLocalFileImage(
  String path, {
  required BoxFit fit,
  required Widget Function(BuildContext, Object, StackTrace?) errorBuilder,
}) {
  return Image.file(
    File(path),
    fit: fit,
    width: double.infinity,
    height: double.infinity,
    errorBuilder: errorBuilder,
  );
}

Future<bool> downloadTextFileOnWeb(String filename, String content) async {
  return false;
}

HttpServer? _activeLoopbackServer;

Future<void> closeActiveLoopbackServer() async {
  final existing = _activeLoopbackServer;
  _activeLoopbackServer = null;
  if (existing != null) {
    try {
      await existing.close(force: true);
    } catch (_) {}
  }
}

Future<({String authCode, String redirectUri})> runDesktopLoopbackOAuth({
  required String clientId,
  required String scope,
}) async {
  await closeActiveLoopbackServer();

  final server = await HttpServer.bind(
    InternetAddress.anyIPv4,
    0,
    shared: true,
  );
  _activeLoopbackServer = server;

  final redirectUri =
      Uri(scheme: 'http', host: '127.0.0.1', port: server.port).toString();

  final authUri = Uri.https('accounts.google.com', '/o/oauth2/v2/auth', {
    'client_id': clientId,
    'redirect_uri': redirectUri,
    'response_type': 'code',
    'scope': scope,
    'access_type': 'offline',
    'prompt': 'consent',
  });

  final launched = await launchUrl(
    authUri,
    mode: LaunchMode.externalApplication,
  );
  if (!launched) {
    await closeActiveLoopbackServer();
    throw Exception('Could not open browser for Google Sign-In.');
  }

  String? authCode;
  String? authError;

  try {
    await for (final request in server.timeout(const Duration(minutes: 3))) {
      final params = request.uri.queryParameters;
      if (!params.containsKey('code') && !params.containsKey('error')) {
        request.response.statusCode = HttpStatus.notFound;
        await request.response.close();
        continue;
      }

      authCode = params['code'];
      authError = params['error'];

      request.response.statusCode = HttpStatus.ok;
      request.response.headers.contentType = ContentType.html;
      request.response.write(
        authCode != null
            ? '<html><body style="font-family:-apple-system,sans-serif;text-align:center;padding:48px;">'
                '<h2>Connected to Link vault</h2>'
                '<p>Google Drive sync is ready. You can close this tab and return to the app.</p>'
                '</body></html>'
            : '<html><body style="font-family:-apple-system,sans-serif;text-align:center;padding:48px;">'
                '<h2>Sign-In Cancelled</h2>'
                '<p>${authError ?? "Authorization failed."}</p>'
                '</body></html>',
      );
      await request.response.close();
      break;
    }
  } finally {
    if (_activeLoopbackServer == server) {
      _activeLoopbackServer = null;
    }
    await server.close(force: true);
  }

  if (authError != null) {
    throw Exception('Google sign-in denied: $authError');
  }
  if (authCode == null || authCode.isEmpty) {
    throw Exception('No authorization code returned by Google.');
  }

  return (authCode: authCode, redirectUri: redirectUri);
}
