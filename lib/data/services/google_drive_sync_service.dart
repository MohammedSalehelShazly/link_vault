import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:google_sign_in/google_sign_in.dart';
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
    this.isNativeGoogleSignIn = false,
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
  final bool isNativeGoogleSignIn;

  bool get isConnected =>
      isNativeGoogleSignIn ||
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
    bool? isNativeGoogleSignIn,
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
      isNativeGoogleSignIn: isNativeGoogleSignIn ?? this.isNativeGoogleSignIn,
    );
  }
}

/// Direct online Google Drive API v3 sync service.
///
/// - On Android: uses native `google_sign_in` (one-tap Google Account Picker,
///   no Client ID/Secret input required, no loopback browser issues).
/// - On macOS / Desktop: uses OAuth 2.0 loopback flow, automatically reading
///   build-time `--dart-define=GDRIVE_CLIENT_ID=...` & `GDRIVE_CLIENT_SECRET=...`
///   when available (for one-tap sign-in), or falling back to user-provided
///   Desktop OAuth credentials.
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

  static const _envDesktopClientId = String.fromEnvironment('GDRIVE_CLIENT_ID');
  static const _envDesktopClientSecret =
      String.fromEnvironment('GDRIVE_CLIENT_SECRET');

  static final String _driveScope =
      Uri.https('www.googleapis.com', '/auth/drive.file').toString();
  static final String _emailScope =
      Uri.https('www.googleapis.com', '/auth/userinfo.email').toString();

  late final GoogleSignIn _googleSignIn = GoogleSignIn(
    scopes: <String>[_driveScope, _emailScope],
  );

  GoogleDriveAuthState _auth = const GoogleDriveAuthState();
  GoogleDriveAuthState get authState => _auth;
  HttpServer? _activeServer;

  bool get hasEmbeddedDesktopCredentials =>
      _envDesktopClientId.trim().isNotEmpty &&
      _envDesktopClientSecret.trim().isNotEmpty;

  /// True on Android (native Google Sign-In) or Desktop when OAuth credentials
  /// were embedded at build time via `--dart-define`.
  bool get supportsOneTapSignIn =>
      Platform.isAndroid || hasEmbeddedDesktopCredentials;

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
      if (await file.exists()) {
        final map = jsonDecode(await file.readAsString());
        if (map is Map<String, dynamic>) {
          _auth = GoogleDriveAuthState(
            clientId: map['clientId'] as String?,
            clientSecret: map['clientSecret'] as String?,
            accessToken: map['accessToken'] as String?,
            refreshToken: map['refreshToken'] as String?,
            tokenExpiry:
                DateTime.tryParse((map['tokenExpiry'] as String?) ?? ''),
            driveFolderId: map['driveFolderId'] as String?,
            driveFileId: map['driveFileId'] as String?,
            userEmail: map['userEmail'] as String?,
            lastSyncedAt:
                DateTime.tryParse((map['lastSyncedAt'] as String?) ?? ''),
            isNativeGoogleSignIn:
                (map['isNativeGoogleSignIn'] as bool?) ?? false,
          );
        }
      }
    } catch (_) {
      _auth = const GoogleDriveAuthState();
    }

    // On Android, restore the native Google Sign-In session silently on startup.
    if (Platform.isAndroid) {
      try {
        final account = await _googleSignIn.signInSilently();
        if (account != null) {
          final auth = await account.authentication;
          _auth = _auth.copyWith(
            accessToken: auth.accessToken,
            userEmail: account.email,
            isNativeGoogleSignIn: true,
          );
          await _saveAuth();
        } else if (_auth.isNativeGoogleSignIn) {
          _auth = _auth.copyWith(isNativeGoogleSignIn: false, accessToken: '');
        }
      } catch (_) {
        // Keep cached state if offline; _ensureAccessToken will retry when online.
      }
    }

    return _auth;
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
      'isNativeGoogleSignIn': _auth.isNativeGoogleSignIn,
    };
    await file.writeAsString(
      const JsonEncoder.withIndent('  ').convert(payload),
      flush: true,
    );
  }

  /// One-tap sign-in for Android (native Google Account Picker) or macOS when
  /// built with `--dart-define=GDRIVE_CLIENT_ID=...` and `GDRIVE_CLIENT_SECRET=...`.
  Future<GoogleDriveAuthState> signInOneTap() async {
    if (Platform.isAndroid) {
      return _signInNativeAndroid();
    }
    if (hasEmbeddedDesktopCredentials) {
      return signIn(
        clientId: _envDesktopClientId,
        clientSecret: _envDesktopClientSecret,
      );
    }
    throw const FormatException(
      'Desktop OAuth credentials are not configured for one-tap sign-in.',
    );
  }

  Future<GoogleDriveAuthState> _signInNativeAndroid() async {
    final account = await _googleSignIn.signIn();
    if (account == null) {
      throw Exception('Google sign-in cancelled.');
    }

    final granted = await _googleSignIn.requestScopes(<String>[_driveScope]);
    if (!granted) {
      throw Exception('Google Drive permission was not granted.');
    }

    final auth = await account.authentication;
    final token = auth.accessToken;
    if (token == null || token.isEmpty) {
      throw Exception('Failed to obtain Google access token.');
    }

    _auth = GoogleDriveAuthState(
      accessToken: token,
      userEmail: account.email,
      driveFolderId: _auth.driveFolderId,
      driveFileId: _auth.driveFileId,
      lastSyncedAt: _auth.lastSyncedAt,
      isNativeGoogleSignIn: true,
    );
    await _saveAuth();
    return _auth;
  }

  /// Desktop OAuth 2.0 loopback flow (macOS / Linux / Windows).
  Future<GoogleDriveAuthState> signIn({
    required String clientId,
    required String clientSecret,
  }) async {
    final cleanId = clientId.trim();
    final cleanSecret = clientSecret.trim();
    if (cleanId.isEmpty || cleanSecret.isEmpty) {
      throw const FormatException('Client ID and Client Secret are required.');
    }

    _auth = _auth.copyWith(clientId: cleanId, clientSecret: cleanSecret);
    await _saveAuth();

    await _closeActiveServer();

    final server = await HttpServer.bind(
      InternetAddress.anyIPv4,
      0,
      shared: true,
    );
    _activeServer = server;
    final redirectUri =
        Uri(scheme: 'http', host: '127.0.0.1', port: server.port).toString();

    final authUri = Uri.https('accounts.google.com', '/o/oauth2/v2/auth', {
      'client_id': cleanId,
      'redirect_uri': redirectUri,
      'response_type': 'code',
      'scope': '$_driveScope $_emailScope',
      'access_type': 'offline',
      'prompt': 'consent',
    });

    final launched = await launchUrl(
      authUri,
      mode: LaunchMode.externalApplication,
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
    } catch (_) {}

    _auth = GoogleDriveAuthState(
      clientId: clientId,
      clientSecret: clientSecret,
      accessToken: accessToken,
      refreshToken: refreshToken ?? _auth.refreshToken,
      tokenExpiry: DateTime.now().add(Duration(seconds: expiresIn)),
      userEmail: email,
      isNativeGoogleSignIn: false,
    );
    await _saveAuth();
    return _auth;
  }

  Future<void> signOut() async {
    if (Platform.isAndroid) {
      try {
        await _googleSignIn.signOut();
      } catch (_) {}
    }
    _auth = GoogleDriveAuthState(
      clientId: _auth.clientId,
      clientSecret: _auth.clientSecret,
      isNativeGoogleSignIn: false,
    );
    await _saveAuth();
  }

  Future<String> _ensureAccessToken() async {
    if (!_auth.isConnected) {
      throw Exception('Not signed in to Google Drive.');
    }

    if (Platform.isAndroid && _auth.isNativeGoogleSignIn) {
      var account = _googleSignIn.currentUser;
      account ??= await _googleSignIn.signInSilently();
      if (account == null) {
        throw Exception('Google Drive session expired. Please sign in again.');
      }
      final auth = await account.authentication;
      final token = auth.accessToken;
      if (token == null || token.isEmpty) {
        throw Exception('Failed to refresh Google Drive access token.');
      }
      _auth = _auth.copyWith(accessToken: token, userEmail: account.email);
      return token;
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
      'q':
          "name = '$_folderName' and mimeType = 'application/vnd.google-apps.folder' and trashed = false",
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
        _auth = GoogleDriveAuthState(
          clientId: _auth.clientId,
          clientSecret: _auth.clientSecret,
          accessToken: _auth.accessToken,
          refreshToken: _auth.refreshToken,
          tokenExpiry: _auth.tokenExpiry,
          driveFolderId: _auth.driveFolderId,
          userEmail: _auth.userEmail,
          isNativeGoogleSignIn: _auth.isNativeGoogleSignIn,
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
      final boundary =
          'link_vault_boundary_${DateTime.now().millisecondsSinceEpoch}';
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
