import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:google_sign_in/google_sign_in.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/platform/platform_io.dart';

class GoogleDriveSessionExpiredException implements Exception {
  const GoogleDriveSessionExpiredException([
    this.message = 'Google Drive session expired. Please sign in again.',
  ]);

  final String message;

  @override
  String toString() => message;
}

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
/// - On Android: uses native `google_sign_in` (one-tap Google Account Picker).
/// - On Web: uses `google_sign_in` with `--dart-define=GDRIVE_WEB_CLIENT_ID=...`.
/// - On macOS / Windows / Linux: uses OAuth 2.0 loopback flow with optional
///   `--dart-define=GDRIVE_CLIENT_ID=...` & `GDRIVE_CLIENT_SECRET=...`.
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
  static const _webAuthKey = 'link_vault_gdrive_auth_v1';
  static const _syncFileName = 'link_vault_sync.json';
  static const _folderName = 'LinkVault';

  static const _envDesktopClientId = String.fromEnvironment('GDRIVE_CLIENT_ID');
  static const _envDesktopClientSecret =
      String.fromEnvironment('GDRIVE_CLIENT_SECRET');
  static const _envWebClientId = String.fromEnvironment('GDRIVE_WEB_CLIENT_ID');

  static final String _driveScope =
      Uri.https('www.googleapis.com', '/auth/drive.file').toString();
  static final String _emailScope =
      Uri.https('www.googleapis.com', '/auth/userinfo.email').toString();

  late final GoogleSignIn _googleSignIn = GoogleSignIn(
    clientId: (kIsWeb && _envWebClientId.trim().isNotEmpty)
        ? _envWebClientId.trim()
        : null,
    scopes: <String>[_driveScope, _emailScope],
  );

  GoogleDriveAuthState _auth = const GoogleDriveAuthState();
  GoogleDriveAuthState get authState => _auth;

  bool get hasEmbeddedDesktopCredentials =>
      _envDesktopClientId.trim().isNotEmpty &&
      _envDesktopClientSecret.trim().isNotEmpty;

  bool get hasWebClientId => _envWebClientId.trim().isNotEmpty;

  /// True on Android, Web (when Web Client ID is configured), or Desktop when
  /// OAuth credentials were embedded at build time via `--dart-define`.
  bool get supportsOneTapSignIn =>
      isAndroidNative || kIsWeb || hasEmbeddedDesktopCredentials;

  Future<String?> _getAuthFilePath() async {
    final supportPath = await getAppSupportPath();
    if (supportPath == null) return null;
    return p.join(supportPath, _authFileName);
  }

  Future<GoogleDriveAuthState> loadAuth() async {
    try {
      String? rawText;
      if (kIsWeb) {
        final prefs = await SharedPreferences.getInstance();
        rawText = prefs.getString(_webAuthKey);
      } else {
        final path = await _getAuthFilePath();
        if (path != null) {
          rawText = await readLocalTextFile(path);
        }
      }

      if (rawText != null && rawText.isNotEmpty) {
        final map = jsonDecode(rawText);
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

    // On Web, never trust a stale accessToken read from localStorage.
    if (kIsWeb && _auth.accessToken != null && _auth.accessToken!.isNotEmpty) {
      _auth = _auth.copyWith(accessToken: '');
    }

    // Only attempt silent Google Sign-In restore if the user previously connected.
    // This avoids a 10-12s GIS timeout on Web when visiting signed-out.
    if (_auth.isNativeGoogleSignIn &&
        (isAndroidNative || (kIsWeb && hasWebClientId))) {
      try {
        final account = await _googleSignIn
            .signInSilently()
            .timeout(const Duration(seconds: 4));
        final token =
            account != null ? await _extractTokenFromAccount(account) : null;
        if (account != null && token != null && token.isNotEmpty) {
          _auth = _auth.copyWith(
            accessToken: token,
            tokenExpiry: DateTime.now().add(const Duration(minutes: 50)),
            userEmail: account.email,
            isNativeGoogleSignIn: true,
          );
          await _saveAuth();
        } else {
          await _clearExpiredSession();
        }
      } catch (_) {
        await _clearExpiredSession();
      }
    }

    return _auth;
  }

  Future<String?> _extractTokenFromAccount(GoogleSignInAccount account) async {
    try {
      final auth = await account.authentication;
      if (auth.accessToken != null && auth.accessToken!.isNotEmpty) {
        return auth.accessToken;
      }
    } catch (_) {}

    // Fallback for Flutter Web (GIS) where authHeaders carries the Bearer token
    // even when authentication.accessToken is null.
    try {
      final headers = await account.authHeaders;
      final rawAuth = headers['Authorization'] ?? headers['authorization'];
      if (rawAuth != null && rawAuth.startsWith('Bearer ')) {
        final token = rawAuth.substring(7).trim();
        if (token.isNotEmpty) return token;
      }
    } catch (_) {}

    return null;
  }

  Future<void> _saveAuth() async {
    final payload = {
      'clientId': _auth.clientId,
      'clientSecret': _auth.clientSecret,
      // Keep Web access tokens strictly in memory (never in localStorage).
      'accessToken': kIsWeb ? null : _auth.accessToken,
      'refreshToken': kIsWeb ? null : _auth.refreshToken,
      'tokenExpiry': kIsWeb ? null : _auth.tokenExpiry?.toIso8601String(),
      'driveFolderId': _auth.driveFolderId,
      'driveFileId': _auth.driveFileId,
      'userEmail': _auth.userEmail,
      'lastSyncedAt': _auth.lastSyncedAt?.toIso8601String(),
      'isNativeGoogleSignIn': _auth.isNativeGoogleSignIn,
    };
    final encoded = const JsonEncoder.withIndent('  ').convert(payload);

    if (kIsWeb) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_webAuthKey, encoded);
      return;
    }

    final path = await _getAuthFilePath();
    if (path != null) {
      await writeLocalTextFile(path, encoded);
    }
  }

  Future<GoogleDriveAuthState> signInOneTap() async {
    if (kIsWeb) {
      if (!hasWebClientId) {
        throw const FormatException(
          'Web Google Sign-In is not configured (missing GDRIVE_WEB_CLIENT_ID).',
        );
      }
      return _signInViaGoogleSignInPlugin();
    }
    if (isAndroidNative) {
      return _signInViaGoogleSignInPlugin();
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

  Future<GoogleDriveAuthState> _signInViaGoogleSignInPlugin() async {
    final account = await _googleSignIn.signIn();
    if (account == null) {
      throw Exception('Google sign-in cancelled.');
    }

    // `_googleSignIn` already requests `_driveScope` & `_emailScope` in the
    // first signIn() popup. Calling `requestScopes()` unconditionally after an
    // `await` on Web opens a second popup outside the user gesture, which
    // browsers block with "Pop-ups blocked". Only request scopes if missing.
    var token = await _extractTokenFromAccount(account);
    if (!kIsWeb || token == null || token.isEmpty) {
      final granted = await _googleSignIn.requestScopes(<String>[_driveScope]);
      if (!granted) {
        throw Exception('Google Drive permission was not granted.');
      }
      final refreshedAccount = _googleSignIn.currentUser ?? account;
      token = await _extractTokenFromAccount(refreshedAccount) ?? token;
    }

    final refreshedAccount = _googleSignIn.currentUser ?? account;

    if (token == null || token.isEmpty) {
      throw Exception('Failed to obtain Google access token.');
    }

    _auth = GoogleDriveAuthState(
      accessToken: token,
      tokenExpiry: DateTime.now().add(const Duration(minutes: 50)),
      userEmail: refreshedAccount.email,
      driveFolderId: _auth.driveFolderId,
      driveFileId: _auth.driveFileId,
      lastSyncedAt: _auth.lastSyncedAt,
      isNativeGoogleSignIn: true,
    );
    await _saveAuth();
    return _auth;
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

    _auth = _auth.copyWith(clientId: cleanId, clientSecret: cleanSecret);
    await _saveAuth();

    final result = await runDesktopLoopbackOAuth(
      clientId: cleanId,
      scope: '$_driveScope $_emailScope',
    );

    return _exchangeCodeForTokens(
      clientId: cleanId,
      clientSecret: cleanSecret,
      authCode: result.authCode,
      redirectUri: result.redirectUri,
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
    if (isAndroidNative || kIsWeb) {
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

  Future<void> _clearExpiredSession() async {
    _auth = GoogleDriveAuthState(
      clientId: _auth.clientId,
      clientSecret: _auth.clientSecret,
      refreshToken: kIsWeb ? null : _auth.refreshToken,
      driveFolderId: _auth.driveFolderId,
      driveFileId: _auth.driveFileId,
      lastSyncedAt: _auth.lastSyncedAt,
      isNativeGoogleSignIn: false,
    );
    await _saveAuth();
  }

  Future<T> _runWithAuthRetry<T>(Future<T> Function(String token) action) async {
    final token = await _ensureAccessToken();
    try {
      return await action(token);
    } on DioException catch (e) {
      if (e.response?.statusCode != 401) rethrow;
      try {
        final refreshed = await _ensureAccessToken(forceRefresh: true);
        return await action(refreshed);
      } on DioException catch (retryError) {
        if (retryError.response?.statusCode == 401) {
          await _clearExpiredSession();
          throw const GoogleDriveSessionExpiredException();
        }
        rethrow;
      } on GoogleDriveSessionExpiredException {
        await _clearExpiredSession();
        rethrow;
      } catch (_) {
        await _clearExpiredSession();
        throw const GoogleDriveSessionExpiredException();
      }
    }
  }

  Future<String> _ensureAccessToken({bool forceRefresh = false}) async {
    if (!_auth.isConnected) {
      throw const GoogleDriveSessionExpiredException();
    }

    if ((isAndroidNative || kIsWeb) && _auth.isNativeGoogleSignIn) {
      final expiry = _auth.tokenExpiry;
      final cachedStillValid = !forceRefresh &&
          _auth.accessToken != null &&
          _auth.accessToken!.isNotEmpty &&
          expiry != null &&
          DateTime.now().isBefore(expiry.subtract(const Duration(seconds: 60)));
      if (cachedStillValid) {
        return _auth.accessToken!;
      }

      var account = forceRefresh ? null : _googleSignIn.currentUser;
      account ??= await _googleSignIn
          .signInSilently()
          .timeout(const Duration(seconds: 6), onTimeout: () => null);
      if (account == null) {
        await _clearExpiredSession();
        throw const GoogleDriveSessionExpiredException();
      }

      var token = await _extractTokenFromAccount(account);
      // Never trigger a browser popup via `requestScopes()` during background
      // token refresh on Web (browsers block popups outside a direct click).
      if (!kIsWeb &&
          (token == null ||
              token.isEmpty ||
              (forceRefresh && token == _auth.accessToken))) {
        final granted = await _googleSignIn.requestScopes(<String>[_driveScope]);
        if (granted) {
          final current = _googleSignIn.currentUser ?? account;
          token = await _extractTokenFromAccount(current);
        }
      }
      if (token == null || token.isEmpty || (forceRefresh && token == _auth.accessToken)) {
        await _clearExpiredSession();
        throw const GoogleDriveSessionExpiredException();
      }
      _auth = _auth.copyWith(
        accessToken: token,
        tokenExpiry: DateTime.now().add(const Duration(minutes: 50)),
        userEmail: account.email,
      );
      await _saveAuth();
      return token;
    }

    final expiry = _auth.tokenExpiry;
    final stillValid = !forceRefresh &&
        _auth.accessToken != null &&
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
    return _runWithAuthRetry((token) async {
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
    });
  }

  Future<void> uploadSyncJson(String jsonContent) async {
    await _runWithAuthRetry((token) async {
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
    });
  }
}
