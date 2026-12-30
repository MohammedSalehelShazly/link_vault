import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';

class GoogleDriveAuthState {
  const GoogleDriveAuthState({
    this.clientId,
    this.clientSecret,
    this.accessToken,
    this.refreshToken,
    this.tokenExpiry,
    this.driveFolderId,
    this.driveFileId,
    this.userEmail,
    this.lastSyncedAt,
  });

  final String? clientId;
  final String? clientSecret;
  final String? accessToken;
  final String? refreshToken;
  final DateTime? tokenExpiry;
  final String? driveFolderId;
  final String? driveFileId;
  final String? userEmail;
  final DateTime? lastSyncedAt;

  bool get isConnected =>
      (refreshToken != null && refreshToken!.isNotEmpty) ||
      (accessToken != null && accessToken!.isNotEmpty);

  GoogleDriveAuthState copyWith({
    String? clientId,
    String? clientSecret,
    String? accessToken,
    String? refreshToken,
    DateTime? tokenExpiry,
    String? driveFolderId,
    String? driveFileId,
    String? userEmail,
    DateTime? lastSyncedAt,
  }) {
    return GoogleDriveAuthState(
      clientId: clientId ?? this.clientId,
      clientSecret: clientSecret ?? this.clientSecret,
      accessToken: accessToken ?? this.accessToken,
      refreshToken: refreshToken ?? this.refreshToken,
      tokenExpiry: tokenExpiry ?? this.tokenExpiry,
      driveFolderId: driveFolderId ?? this.driveFolderId,
      driveFileId: driveFileId ?? this.driveFileId,
      userEmail: userEmail ?? this.userEmail,
      lastSyncedAt: lastSyncedAt ?? this.lastSyncedAt,
    );
  }
}

/// Direct online Google Drive API v3 sync service using OAuth2 loopback flow.
/// Creates and updates `LinkVault/link_vault_sync.json` directly in the user's
/// Google Drive (backed by their Google One storage quota).
class GoogleDriveSyncService {
  GoogleDriveSyncService({Dio? dio})
      : _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 15),
                receiveTimeout: const Duration(seconds: 30),
              ),
            );

  final Dio _dio;
  static const _authFileName = 'link_vault_gdrive_auth.json';
  static const _syncFileName = 'link_vault_sync.json';
  static const _folderName = 'LinkVault';

  GoogleDriveAuthState _auth = const GoogleDriveAuthState();
  GoogleDriveAuthState get authState => _auth;
  HttpServer? _activeServer;

  Future<void> _closeActiveServer() async {
    final existing = _activeServer;
    _activeServer = null;
    if (existing != null) {
      try {
        await existing.close(force: true);
      } catch (_) {}
    }
  }

  Future<File> get _authFile async {
    final dir = await getApplicationSupportDirectory();
    return File(p.join(dir.path, _authFileName));
  }

  Future<GoogleDriveAuthState> loadAuth() async {
    try {
      final file = await _authFile;
      if (!await file.exists()) {
        _auth = const GoogleDriveAuthState();
        return _auth;
      }
      final map = jsonDecode(await file.readAsString());
      if (map is! Map<String, dynamic>) {
        _auth = const GoogleDriveAuthState();
        return _auth;
      }
      _auth = GoogleDriveAuthState(
        clientId: map['clientId'] as String?,
        clientSecret: map['clientSecret'] as String?,
        accessToken: map['accessToken'] as String?,
        refreshToken: map['refreshToken'] as String?,
        tokenExpiry: DateTime.tryParse((map['tokenExpiry'] as String?) ?? ''),
        driveFolderId: map['driveFolderId'] as String?,
        driveFileId: map['driveFileId'] as String?,
        userEmail: map['userEmail'] as String?,
        lastSyncedAt: DateTime.tryParse((map['lastSyncedAt'] as String?) ?? ''),
      );
      return _auth;
    } catch (_) {
      _auth = const GoogleDriveAuthState();
      return _auth;
    }
  }

  Future<void> _saveAuth() async {
    final file = await _authFile;
    final payload = {
      'clientId': _auth.clientId,
      'clientSecret': _auth.clientSecret,
      'accessToken': _auth.accessToken,
      'refreshToken': _auth.refreshToken,
      'tokenExpiry': _auth.tokenExpiry?.toIso8601String(),
      'driveFolderId': _auth.driveFolderId,
      'driveFileId': _auth.driveFileId,
      'userEmail': _auth.userEmail,
      'lastSyncedAt': _auth.lastSyncedAt?.toIso8601String(),
    };
    await file.writeAsString(
      const JsonEncoder.withIndent('  ').convert(payload),
      flush: true,
    );
  }

  Future<GoogleDriveAuthState> signIn({
    required String clientId,
    required String clientSecret,
  }) async {
    final cleanId = clientId.trim();
    final cleanSecret = clientSecret.trim();
    if (cleanId.isEmpty || cleanSecret.isEmpty) {
      throw const FormatException('Client ID and Client Secret are required.');
    }

    // Persist credentials immediately so the user does not need to re-type them
    _auth = _auth.copyWith(clientId: cleanId, clientSecret: cleanSecret);
    await _saveAuth();

    // Close any previous pending loopback listener before starting a new one
    await _closeActiveServer();

    final server = await HttpServer.bind(
      InternetAddress.anyIPv4,
      0,
      shared: true,
    );
    _activeServer = server;
    final redirectUri =
        Uri(scheme: 'http', host: '127.0.0.1', port: server.port).toString();

    final driveScope =
        Uri.https('www.googleapis.com', '/auth/drive.file').toString();
    final emailScope =
        Uri.https('www.googleapis.com', '/auth/userinfo.email').toString();

    final authUri = Uri.https('accounts.google.com', '/o/oauth2/v2/auth', {
      'client_id': cleanId,
      'redirect_uri': redirectUri,
      'response_type': 'code',
      'scope': '$driveScope $emailScope',
      'access_type': 'offline',
      'prompt': 'consent',
    });

    final launched = await launchUrl(
      authUri,
      mode: Platform.isAndroid
          ? LaunchMode.inAppBrowserView
          : LaunchMode.externalApplication,
    );
    if (!launched) {
      await _closeActiveServer();
      throw Exception('Could not open browser for Google Sign-In.');
    }

    String? authCode;
    String? authError;

    try {
      await for (final request in server.timeout(const Duration(minutes: 3))) {
        final params = request.uri.queryParameters;
        if (!params.containsKey('code') && !params.containsKey('error')) {
          // Ignore stray browser requests (e.g. /favicon.ico)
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
                  '<h2>Connected to LinkVault</h2>'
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
      if (_activeServer == server) {
        _activeServer = null;
      }
      await server.close(force: true);
      if (Platform.isAndroid) {
        try {
          await closeInAppWebView();
        } catch (_) {}
      }
    }

    // If sign-in was completed via the pasted Redirect URL fallback while waiting,
    // return the already-authenticated state cleanly without throwing.
    if (_auth.isConnected) {
      return _auth;
    }

    if (authError != null) {
      throw Exception('Google sign-in denied: $authError');
    }
    if (authCode == null || authCode.isEmpty) {
      throw Exception('No authorization code returned by Google.');
    }

    return _exchangeCodeForTokens(
      clientId: cleanId,
      clientSecret: cleanSecret,
      authCode: authCode,
      redirectUri: redirectUri,
    );
  }

  /// Fallback completion for Android devices where Chrome Custom Tabs / MIUI
  /// blocks loopback traffic to 127.0.0.1. Extracts the exact redirect port and
  /// authorization code from the copied browser URL and exchanges it directly.
  Future<GoogleDriveAuthState> completeSignInFromRedirectUrl({
    required String clientId,
    required String clientSecret,
    required String redirectUrl,
  }) async {
    await _closeActiveServer();

    final cleanId = clientId.trim();
    final cleanSecret = clientSecret.trim();
    final rawUrl = redirectUrl.trim();

    if (cleanId.isEmpty || cleanSecret.isEmpty) {
      throw const FormatException('Client ID and Client Secret are required.');
    }
    if (rawUrl.isEmpty) {
      throw const FormatException('Please paste the redirected browser URL.');
    }

    final parsed = Uri.tryParse(rawUrl);
    if (parsed == null || parsed.host.isEmpty) {
      throw const FormatException(
        'Invalid redirect URL. Please copy the full address from the browser bar.',
      );
    }

    final authError = parsed.queryParameters['error'];
    if (authError != null && authError.isNotEmpty) {
      throw Exception('Google sign-in denied: $authError');
    }

    final authCode = parsed.queryParameters['code'];
    if (authCode == null || authCode.isEmpty) {
      throw const FormatException(
        'No authorization code found in the pasted URL.',
      );
    }

    final redirectUri = Uri(
      scheme: parsed.scheme.isEmpty ? 'http' : parsed.scheme,
      host: parsed.host,
      port: parsed.hasPort ? parsed.port : null,
    ).toString();

    return _exchangeCodeForTokens(
      clientId: cleanId,
      clientSecret: cleanSecret,
      authCode: authCode,
      redirectUri: redirectUri,
    );
  }

  Future<GoogleDriveAuthState> _exchangeCodeForTokens({
    required String clientId,
    required String clientSecret,
    required String authCode,
    required String redirectUri,
  }) async {
    final tokenUri = Uri.https('oauth2.googleapis.com', '/token');
    final tokenRes = await _dio.post<Map<String, dynamic>>(
      tokenUri.toString(),
      data: {
        'code': authCode,
        'client_id': clientId,
        'client_secret': clientSecret,
        'redirect_uri': redirectUri,
        'grant_type': 'authorization_code',
      },
      options: Options(contentType: Headers.formUrlEncodedContentType),
    );

    final tokenData = tokenRes.data ?? const {};
    final accessToken = tokenData['access_token'] as String?;
    final refreshToken = tokenData['refresh_token'] as String?;
    final expiresIn = (tokenData['expires_in'] as num?)?.toInt() ?? 3600;

    if (accessToken == null || accessToken.isEmpty) {
      throw Exception('Failed to obtain access token from Google.');
    }

    String? email;
    try {
      final infoUri = Uri.https('www.googleapis.com', '/oauth2/v2/userinfo');
      final infoRes = await _dio.get<Map<String, dynamic>>(
        infoUri.toString(),
        options: Options(
          headers: {'Authorization': 'Bearer $accessToken'},
        ),
      );
      email = infoRes.data?['email'] as String?;
    } catch (_) {
      // Optional email display
    }

    _auth = GoogleDriveAuthState(
      clientId: clientId,
      clientSecret: clientSecret,
      accessToken: accessToken,
      refreshToken: refreshToken ?? _auth.refreshToken,
      tokenExpiry: DateTime.now().add(Duration(seconds: expiresIn)),
      userEmail: email,
    );
    await _saveAuth();
    return _auth;
  }

  Future<void> signOut() async {
    _auth = GoogleDriveAuthState(
      clientId: _auth.clientId,
      clientSecret: _auth.clientSecret,
    );
    await _saveAuth();
  }

  Future<String> _ensureAccessToken() async {
    if (!_auth.isConnected) {
      throw Exception('Not signed in to Google Drive.');
    }

    final expiry = _auth.tokenExpiry;
    final stillValid = _auth.accessToken != null &&
        _auth.accessToken!.isNotEmpty &&
        expiry != null &&
        DateTime.now().isBefore(expiry.subtract(const Duration(seconds: 60)));

    if (stillValid) {
      return _auth.accessToken!;
    }

    if (_auth.refreshToken == null ||
        _auth.refreshToken!.isEmpty ||
        _auth.clientId == null ||
        _auth.clientSecret == null) {
      throw Exception('Google Drive session expired. Please sign in again.');
    }

    final tokenUri = Uri.https('oauth2.googleapis.com', '/token');
    final res = await _dio.post<Map<String, dynamic>>(
      tokenUri.toString(),
      data: {
        'client_id': _auth.clientId,
        'client_secret': _auth.clientSecret,
        'refresh_token': _auth.refreshToken,
        'grant_type': 'refresh_token',
      },
      options: Options(contentType: Headers.formUrlEncodedContentType),
    );

    final data = res.data ?? const {};
    final newToken = data['access_token'] as String?;
    final expiresIn = (data['expires_in'] as num?)?.toInt() ?? 3600;
    if (newToken == null || newToken.isEmpty) {
      throw Exception('Failed to refresh Google Drive access token.');
    }

    _auth = _auth.copyWith(
      accessToken: newToken,
      tokenExpiry: DateTime.now().add(Duration(seconds: expiresIn)),
    );
    await _saveAuth();
    return newToken;
  }

  Future<String> _ensureFolderId(String token) async {
    if (_auth.driveFolderId != null && _auth.driveFolderId!.isNotEmpty) {
      return _auth.driveFolderId!;
    }

    final searchUri = Uri.https('www.googleapis.com', '/drive/v3/files', {
      'q': "name = '$_folderName' and mimeType = 'application/vnd.google-apps.folder' and trashed = false",
      'fields': 'files(id, name)',
      'spaces': 'drive',
    });

    final searchRes = await _dio.get<Map<String, dynamic>>(
      searchUri.toString(),
      options: Options(headers: {'Authorization': 'Bearer $token'}),
    );

    final files = (searchRes.data?['files'] as List?) ?? const [];
    if (files.isNotEmpty && files.first is Map) {
      final folderId = (files.first as Map)['id'] as String;
      _auth = _auth.copyWith(driveFolderId: folderId);
      await _saveAuth();
      return folderId;
    }

    final createUri = Uri.https('www.googleapis.com', '/drive/v3/files');
    final createRes = await _dio.post<Map<String, dynamic>>(
      createUri.toString(),
      data: {
        'name': _folderName,
        'mimeType': 'application/vnd.google-apps.folder',
      },
      options: Options(
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
      ),
    );

    final folderId = createRes.data?['id'] as String?;
    if (folderId == null || folderId.isEmpty) {
      throw Exception('Failed to create LinkVault folder in Google Drive.');
    }

    _auth = _auth.copyWith(driveFolderId: folderId);
    await _saveAuth();
    return folderId;
  }

  Future<String?> _findSyncFileId(String token) async {
    if (_auth.driveFileId != null && _auth.driveFileId!.isNotEmpty) {
      return _auth.driveFileId;
    }

    final searchUri = Uri.https('www.googleapis.com', '/drive/v3/files', {
      'q': "name = '$_syncFileName' and trashed = false",
      'fields': 'files(id, name, modifiedTime)',
      'orderBy': 'modifiedTime desc',
      'spaces': 'drive',
    });

    final res = await _dio.get<Map<String, dynamic>>(
      searchUri.toString(),
      options: Options(headers: {'Authorization': 'Bearer $token'}),
    );

    final files = (res.data?['files'] as List?) ?? const [];
    if (files.isNotEmpty && files.first is Map) {
      final fileId = (files.first as Map)['id'] as String;
      _auth = _auth.copyWith(driveFileId: fileId);
      await _saveAuth();
      return fileId;
    }
    return null;
  }

  Future<String?> downloadSyncJson() async {
    final token = await _ensureAccessToken();
    final fileId = await _findSyncFileId(token);
    if (fileId == null) return null;

    final downloadUri = Uri.https(
      'www.googleapis.com',
      '/drive/v3/files/$fileId',
      {'alt': 'media'},
    );

    try {
      final res = await _dio.get<String>(
        downloadUri.toString(),
        options: Options(
          responseType: ResponseType.plain,
          headers: {'Authorization': 'Bearer $token'},
        ),
      );
      return res.data;
    } on DioException catch (e) {
      if (e.response?.statusCode == 404) {
        // File was deleted on Drive; clear cached fileId so next upload recreates it
        _auth = GoogleDriveAuthState(
          clientId: _auth.clientId,
          clientSecret: _auth.clientSecret,
          accessToken: _auth.accessToken,
          refreshToken: _auth.refreshToken,
          tokenExpiry: _auth.tokenExpiry,
          driveFolderId: _auth.driveFolderId,
          userEmail: _auth.userEmail,
        );
        await _saveAuth();
        return null;
      }
      rethrow;
    }
  }

  Future<void> uploadSyncJson(String jsonContent) async {
    final token = await _ensureAccessToken();
    final existingFileId = await _findSyncFileId(token);

    if (existingFileId != null) {
      final updateUri = Uri.https(
        'www.googleapis.com',
        '/upload/drive/v3/files/$existingFileId',
        {'uploadType': 'media'},
      );
      await _dio.patch<dynamic>(
        updateUri.toString(),
        data: utf8.encode(jsonContent),
        options: Options(
          headers: {
            'Authorization': 'Bearer $token',
            'Content-Type': 'application/json; charset=UTF-8',
          },
        ),
      );
    } else {
      final folderId = await _ensureFolderId(token);
      final boundary = 'link_vault_boundary_${DateTime.now().millisecondsSinceEpoch}';
      final metadata = jsonEncode({
        'name': _syncFileName,
        'mimeType': 'application/json',
        'parents': [folderId],
      });

      final body = '--$boundary\r\n'
          'Content-Type: application/json; charset=UTF-8\r\n\r\n'
          '$metadata\r\n'
          '--$boundary\r\n'
          'Content-Type: application/json; charset=UTF-8\r\n\r\n'
          '$jsonContent\r\n'
          '--$boundary--';

      final createUri = Uri.https(
        'www.googleapis.com',
        '/upload/drive/v3/files',
        {'uploadType': 'multipart'},
      );

      final res = await _dio.post<Map<String, dynamic>>(
        createUri.toString(),
        data: utf8.encode(body),
        options: Options(
          headers: {
            'Authorization': 'Bearer $token',
            'Content-Type': 'multipart/related; boundary=$boundary',
          },
        ),
      );

      final createdId = res.data?['id'] as String?;
      if (createdId != null && createdId.isNotEmpty) {
        _auth = _auth.copyWith(driveFileId: createdId);
      }
    }

    _auth = _auth.copyWith(lastSyncedAt: DateTime.now());
    await _saveAuth();
  }
}
