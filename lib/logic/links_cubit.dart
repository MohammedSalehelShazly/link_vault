import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' show PlatformDispatcher;

import 'package:equatable/equatable.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../core/l10n/app_strings.dart';
import '../core/platform/platform_io.dart';
import '../data/datasources/link_local_db.dart';
import '../data/models/link_item.dart';
import '../data/services/backup_service.dart';
import '../data/services/google_drive_sync_service.dart';
import '../data/services/json_sync_service.dart';
import '../data/services/thumbnail_cache_service.dart';

enum LinkSortOrder { newest, oldest, titleAsc, custom }

class LinkDraft {
  const LinkDraft({
    required this.url,
    required this.title,
    required this.description,
    required this.category,
    required this.tags,
    this.thumbnailUrl,
    this.pickedLocalImagePath,
    this.removeThumbnail = false,
  });

  final String url;
  final String title;
  final String description;
  final String category;
  final List<String> tags;
  final String? thumbnailUrl;
  final String? pickedLocalImagePath;
  final bool removeThumbnail;
}

class LinksState extends Equatable {
  const LinksState({
    this.allLinks = const [],
    this.isLoading = false,
    this.isBusy = false,
    this.isSyncing = false,
    this.syncFilePath,
    this.lastSyncedAt,
    this.isGoogleDriveConnected = false,
    this.googleDriveEmail,
    this.googleDriveLastSyncedAt,
    this.savedClientId,
    this.savedClientSecret,
    this.searchQuery = '',
    this.selectedCategory,
    this.selectedTag,
    this.sortOrder = LinkSortOrder.newest,
    this.isGridView = true,
    this.isDarkMode = true,
    this.localeCode = 'en',
    this.feedbackMessage,
    this.feedbackIsError = false,
    this.feedbackNonce = 0,
  });

  final List<LinkItem> allLinks;
  final bool isLoading;
  final bool isBusy;
  final bool isSyncing;
  final String? syncFilePath;
  final DateTime? lastSyncedAt;
  final bool isGoogleDriveConnected;
  final String? googleDriveEmail;
  final DateTime? googleDriveLastSyncedAt;
  final String? savedClientId;
  final String? savedClientSecret;
  final String searchQuery;
  final String? selectedCategory;
  final String? selectedTag;
  final LinkSortOrder sortOrder;
  final bool isGridView;
  final bool isDarkMode;
  final String localeCode;
  final String? feedbackMessage;
  final bool feedbackIsError;
  final int feedbackNonce;

  bool get isArabic => localeCode == 'ar';

  bool get isJsonLinked => syncFilePath != null && syncFilePath!.isNotEmpty;

  String get syncFileName => isJsonLinked ? p.basename(syncFilePath!) : '';

  List<LinkItem> get filteredLinks {
    final q = searchQuery.trim().toLowerCase();
    final filtered = allLinks.where((item) {
      if (selectedCategory != null && item.category != selectedCategory) {
        return false;
      }
      if (selectedTag != null && !item.tags.contains(selectedTag)) {
        return false;
      }
      if (q.isNotEmpty) {
        final inTitle = item.title.toLowerCase().contains(q);
        final inDesc = item.description.toLowerCase().contains(q);
        final inUrl = item.url.toLowerCase().contains(q);
        final inCat = item.category.toLowerCase().contains(q);
        final inTags = item.tags.any((t) => t.toLowerCase().contains(q));
        if (!inTitle && !inDesc && !inUrl && !inCat && !inTags) {
          return false;
        }
      }
      return true;
    }).toList();

    switch (sortOrder) {
      case LinkSortOrder.newest:
        filtered.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      case LinkSortOrder.oldest:
        filtered.sort((a, b) => a.createdAt.compareTo(b.createdAt));
      case LinkSortOrder.titleAsc:
        filtered.sort(
          (a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()),
        );
      case LinkSortOrder.custom:
        filtered.sort((a, b) {
          final ao = a.sortOrder;
          final bo = b.sortOrder;
          if (ao != null && bo != null) {
            final cmp = ao.compareTo(bo);
            if (cmp != 0) return cmp;
          } else if (ao != null) {
            return 1;
          } else if (bo != null) {
            return -1;
          }
          return b.createdAt.compareTo(a.createdAt);
        });
    }
    return filtered;
  }

  Map<String, int> get categoriesWithCounts {
    final map = <String, int>{};
    for (final link in allLinks) {
      map[link.category] = (map[link.category] ?? 0) + 1;
    }
    final sortedKeys = map.keys.toList()..sort();
    return {for (final k in sortedKeys) k: map[k]!};
  }

  Map<String, int> get tagsWithCounts {
    final map = <String, int>{};
    for (final link in allLinks) {
      for (final tag in link.tags) {
        map[tag] = (map[tag] ?? 0) + 1;
      }
    }
    final sortedEntries = map.entries.toList()
      ..sort((a, b) {
        final cmp = b.value.compareTo(a.value);
        return cmp != 0 ? cmp : a.key.compareTo(b.key);
      });
    return {for (final e in sortedEntries) e.key: e.value};
  }

  bool get hasActiveFilters =>
      searchQuery.trim().isNotEmpty ||
      selectedCategory != null ||
      selectedTag != null;

  LinksState copyWith({
    List<LinkItem>? allLinks,
    bool? isLoading,
    bool? isBusy,
    bool? isSyncing,
    String? syncFilePath,
    bool clearSyncFilePath = false,
    DateTime? lastSyncedAt,
    bool clearLastSyncedAt = false,
    bool? isGoogleDriveConnected,
    String? googleDriveEmail,
    bool clearGoogleDriveEmail = false,
    DateTime? googleDriveLastSyncedAt,
    bool clearGoogleDriveLastSyncedAt = false,
    String? savedClientId,
    String? savedClientSecret,
    String? searchQuery,
    String? selectedCategory,
    bool clearCategory = false,
    String? selectedTag,
    bool clearTag = false,
    LinkSortOrder? sortOrder,
    bool? isGridView,
    bool? isDarkMode,
    String? localeCode,
    String? feedbackMessage,
    bool? feedbackIsError,
    int? feedbackNonce,
  }) {
    return LinksState(
      allLinks: allLinks ?? this.allLinks,
      isLoading: isLoading ?? this.isLoading,
      isBusy: isBusy ?? this.isBusy,
      isSyncing: isSyncing ?? this.isSyncing,
      syncFilePath:
          clearSyncFilePath ? null : (syncFilePath ?? this.syncFilePath),
      lastSyncedAt:
          clearLastSyncedAt ? null : (lastSyncedAt ?? this.lastSyncedAt),
      isGoogleDriveConnected:
          isGoogleDriveConnected ?? this.isGoogleDriveConnected,
      googleDriveEmail: clearGoogleDriveEmail
          ? null
          : (googleDriveEmail ?? this.googleDriveEmail),
      googleDriveLastSyncedAt: clearGoogleDriveLastSyncedAt
          ? null
          : (googleDriveLastSyncedAt ?? this.googleDriveLastSyncedAt),
      savedClientId: savedClientId ?? this.savedClientId,
      savedClientSecret: savedClientSecret ?? this.savedClientSecret,
      searchQuery: searchQuery ?? this.searchQuery,
      selectedCategory:
          clearCategory ? null : (selectedCategory ?? this.selectedCategory),
      selectedTag: clearTag ? null : (selectedTag ?? this.selectedTag),
      sortOrder: sortOrder ?? this.sortOrder,
      isGridView: isGridView ?? this.isGridView,
      isDarkMode: isDarkMode ?? this.isDarkMode,
      localeCode: localeCode ?? this.localeCode,
      feedbackMessage: feedbackMessage ?? this.feedbackMessage,
      feedbackIsError: feedbackIsError ?? this.feedbackIsError,
      feedbackNonce: feedbackNonce ?? this.feedbackNonce,
    );
  }

  @override
  List<Object?> get props => [
        allLinks,
        isLoading,
        isBusy,
        isSyncing,
        syncFilePath,
        lastSyncedAt,
        isGoogleDriveConnected,
        googleDriveEmail,
        googleDriveLastSyncedAt,
        savedClientId,
        savedClientSecret,
        searchQuery,
        selectedCategory,
        selectedTag,
        sortOrder,
        isGridView,
        isDarkMode,
        localeCode,
        feedbackMessage,
        feedbackIsError,
        feedbackNonce,
      ];
}

class LinksCubit extends Cubit<LinksState> {
  LinksCubit({
    required LinkLocalDb db,
    required ThumbnailCacheService cacheService,
    required BackupService backupService,
    required JsonSyncService syncService,
    required GoogleDriveSyncService driveSyncService,
  })  : _db = db,
        _cacheService = cacheService,
        _backupService = backupService,
        _syncService = syncService,
        _driveSyncService = driveSyncService,
        super(const LinksState());

  final LinkLocalDb _db;
  final ThumbnailCacheService _cacheService;
  final BackupService _backupService;
  final JsonSyncService _syncService;
  final GoogleDriveSyncService _driveSyncService;
  final _uuid = const Uuid();

  static const _themePrefKey = 'link_vault_dark_mode_v1';
  static const _sortOrderPrefKey = 'link_vault_sort_order_v1';
  static const _localePrefKey = 'link_vault_locale_v1';
  static const _maxImportBytes = 15 * 1024 * 1024;

  SyncConfig _syncConfig = const SyncConfig();

  void _emitFeedback(String message, {bool isError = false}) {
    emit(
      state.copyWith(
        feedbackMessage: message,
        feedbackIsError: isError,
        feedbackNonce: state.feedbackNonce + 1,
      ),
    );
  }

  LinkSortOrder _parseSortOrder(String? raw) {
    for (final order in LinkSortOrder.values) {
      if (order.name == raw) return order;
    }
    return LinkSortOrder.newest;
  }

  String _resolveInitialLocale(String? saved) {
    if (saved == 'ar' || saved == 'en') return saved!;
    final deviceLang = PlatformDispatcher.instance.locale.languageCode;
    return deviceLang == 'ar' ? 'ar' : 'en';
  }

  Future<void> loadLinks() async {
    emit(state.copyWith(isLoading: true));
    try {
      // 1. Load saved theme, locale, sort order & local data immediately
      final prefs = await SharedPreferences.getInstance();
      final savedDarkMode = prefs.getBool(_themePrefKey);
      final savedSortOrder =
          _parseSortOrder(prefs.getString(_sortOrderPrefKey));
      final resolvedLocale =
          _resolveInitialLocale(prefs.getString(_localePrefKey));
      final links = await _db.getAllLinks();
      _syncConfig = await _syncService.loadConfig();

      // Ensure native devices always have a visible auto-save JSON path
      if (!kIsWeb &&
          (_syncConfig.syncFilePath == null ||
              _syncConfig.syncFilePath!.isEmpty)) {
        final defaultPath = await getDefaultLocalSyncFilePath();
        if (defaultPath != null && defaultPath.isNotEmpty) {
          _syncConfig = _syncConfig.copyWith(syncFilePath: defaultPath);
          await _syncService.saveConfig(_syncConfig);
        }
      }

      emit(
        state.copyWith(
          allLinks: links,
          isLoading: false,
          isDarkMode: savedDarkMode ?? state.isDarkMode,
          localeCode: resolvedLocale,
          sortOrder: savedSortOrder,
          syncFilePath: _syncConfig.syncFilePath,
          lastSyncedAt: _syncConfig.lastSyncedAt,
        ),
      );

      // 2. Restore Google Drive session & sync in the background (non-blocking)
      final driveAuth = await _driveSyncService.loadAuth();
      emit(
        state.copyWith(
          isGoogleDriveConnected: driveAuth.isConnected,
          googleDriveEmail: driveAuth.userEmail,
          googleDriveLastSyncedAt: driveAuth.lastSyncedAt,
          savedClientId: driveAuth.clientId,
          savedClientSecret: driveAuth.clientSecret,
        ),
      );

      if (driveAuth.isConnected) {
        await syncWithGoogleDrive(silentIfNoChanges: true);
      }

      if (!kIsWeb &&
          _syncConfig.syncFilePath != null &&
          _syncConfig.syncFilePath!.isNotEmpty) {
        final fileExists = await localFileExists(_syncConfig.syncFilePath!);
        if (fileExists) {
          await syncWithLinkedJson(silentIfNoChanges: true);
        } else {
          await _syncService.writeSyncFile(
            filePath: _syncConfig.syncFilePath!,
            links: state.allLinks,
            deletedIds: _syncConfig.deletedIds,
          );
          final now = DateTime.now();
          _syncConfig = _syncConfig.copyWith(lastSyncedAt: now);
          await _syncService.saveConfig(_syncConfig);
          emit(state.copyWith(lastSyncedAt: now));
        }
      }
    } catch (e) {
      emit(state.copyWith(isLoading: false));
      _emitFeedback('Failed to load links: $e', isError: true);
    }
  }

  // ===================== GOOGLE DRIVE ONLINE SYNC =====================

  bool get supportsOneTapGoogleDrive => _driveSyncService.supportsOneTapSignIn;

  Future<void> connectGoogleDriveOneTap() async {
    emit(state.copyWith(isSyncing: true));
    try {
      final auth = await _driveSyncService.signInOneTap();
      emit(
        state.copyWith(
          isSyncing: false,
          isGoogleDriveConnected: auth.isConnected,
          googleDriveEmail: auth.userEmail,
          savedClientId: auth.clientId,
          savedClientSecret: auth.clientSecret,
        ),
      );
      await syncWithGoogleDrive(silentIfNoChanges: false);
    } catch (e) {
      emit(state.copyWith(isSyncing: false));
      _emitFeedback('Google Drive sign-in failed: $e', isError: true);
    }
  }

  Future<void> connectGoogleDrive({
    required String clientId,
    required String clientSecret,
  }) async {
    emit(
      state.copyWith(
        isSyncing: true,
        savedClientId: clientId.trim(),
        savedClientSecret: clientSecret.trim(),
      ),
    );
    try {
      final auth = await _driveSyncService.signIn(
        clientId: clientId,
        clientSecret: clientSecret,
      );
      emit(
        state.copyWith(
          isSyncing: false,
          isGoogleDriveConnected: auth.isConnected,
          googleDriveEmail: auth.userEmail,
          savedClientId: auth.clientId,
          savedClientSecret: auth.clientSecret,
        ),
      );
      await syncWithGoogleDrive(silentIfNoChanges: false);
    } catch (e) {
      emit(state.copyWith(isSyncing: false));
      _emitFeedback('Google Drive sign-in failed: $e', isError: true);
    }
  }

  Future<void> syncWithGoogleDrive({bool silentIfNoChanges = false}) async {
    if (!_driveSyncService.authState.isConnected) return;
    emit(state.copyWith(isSyncing: true));
    try {
      final localLinks = await _db.getAllLinks();
      final remoteRawJson = await _driveSyncService.downloadSyncJson();

      final result = await _syncService.mergeWithRawJson(
        rawJson: remoteRawJson,
        localLinks: localLinks,
        localDeletedIds: _syncConfig.deletedIds,
      );

      // Apply remote deletions locally
      final localById = {for (final l in localLinks) l.id: l};
      for (final deletedId in result.idsToDeleteLocally) {
        await _db.deleteLink(deletedId);
        await _cacheService.deleteCachedFile(
          localById[deletedId]?.thumbnailLocalPath,
        );
      }

      // Apply remote additions/updates locally
      for (final item in result.itemsToUpsertLocally) {
        await _db.insertLink(item);
      }

      final refreshedLinks = await _db.getAllLinks();
      final mergedJson = await _syncService.buildSyncJsonString(
        links: refreshedLinks,
        deletedIds: result.mergedDeletedIds,
      );

      await _driveSyncService.uploadSyncJson(mergedJson);

      final now = DateTime.now();
      _syncConfig = _syncConfig.copyWith(deletedIds: result.mergedDeletedIds);
      await _syncService.saveConfig(_syncConfig);

      emit(
        state.copyWith(
          allLinks: refreshedLinks,
          isSyncing: false,
          googleDriveLastSyncedAt: now,
        ),
      );

      final hasChanges = result.addedCount > 0 ||
          result.updatedCount > 0 ||
          result.removedCount > 0;
      if (!silentIfNoChanges || hasChanges) {
        final msg = hasChanges
            ? 'Google Drive synced (+${result.addedCount} added, ${result.updatedCount} updated, ${result.removedCount} removed).'
            : 'Synced with Google Drive (LinkVault/link_vault_sync.json).';
        _emitFeedback(msg);
      }
    } on GoogleDriveSessionExpiredException {
      emit(
        state.copyWith(
          isSyncing: false,
          isGoogleDriveConnected: false,
          clearGoogleDriveEmail: true,
        ),
      );
      _emitFeedback(
        state.isArabic
            ? 'انتهت جلسة Google Drive، يرجى تسجيل الدخول مرة أخرى.'
            : 'Google Drive session expired. Please sign in again.',
        isError: true,
      );
    } catch (e) {
      emit(state.copyWith(isSyncing: false));
      _emitFeedback('Google Drive sync error: $e', isError: true);
    }
  }

  Future<void> disconnectGoogleDrive() async {
    await _driveSyncService.signOut();
    emit(
      state.copyWith(
        isGoogleDriveConnected: false,
        clearGoogleDriveEmail: true,
        clearGoogleDriveLastSyncedAt: true,
      ),
    );
    _emitFeedback('Disconnected from Google Drive. Local data is kept.');
  }

  Future<void> _pushToAllSyncTargets(List<LinkItem> currentLinks) async {
    // 1. Push to online Google Drive API
    if (_driveSyncService.authState.isConnected) {
      try {
        emit(state.copyWith(isSyncing: true));
        final jsonStr = await _syncService.buildSyncJsonString(
          links: currentLinks,
          deletedIds: _syncConfig.deletedIds,
        );
        await _driveSyncService.uploadSyncJson(jsonStr);
        emit(
          state.copyWith(
            isSyncing: false,
            googleDriveLastSyncedAt: DateTime.now(),
          ),
        );
      } on GoogleDriveSessionExpiredException {
        emit(
          state.copyWith(
            isSyncing: false,
            isGoogleDriveConnected: false,
            clearGoogleDriveEmail: true,
          ),
        );
        _emitFeedback(
          state.isArabic
              ? 'تم الحفظ محليًا، لكن انتهت جلسة Google Drive — يرجى تسجيل الدخول مرة أخرى.'
              : 'Saved locally, but your Google Drive session expired. Please sign in again.',
          isError: true,
        );
      } catch (e) {
        emit(state.copyWith(isSyncing: false));
        _emitFeedback(
          'Saved locally, but Google Drive upload failed: $e',
          isError: true,
        );
      }
    }

    // 2. Push to local JSON file if linked
    final path = _syncConfig.syncFilePath;
    if (path != null && path.isNotEmpty) {
      try {
        await _syncService.writeSyncFile(
          filePath: path,
          links: currentLinks,
          deletedIds: _syncConfig.deletedIds,
        );
        final now = DateTime.now();
        _syncConfig = _syncConfig.copyWith(lastSyncedAt: now);
        await _syncService.saveConfig(_syncConfig);
        emit(state.copyWith(lastSyncedAt: now));
      } catch (e) {
        _emitFeedback(
          'Saved locally, but local JSON auto-save failed: $e',
          isError: true,
        );
      }
    }
  }

  // ===================== LOCAL JSON FILE SYNC =====================

  bool get _isMobileNative =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  Future<void> createAndLinkJsonFile() async {
    try {
      Uint8List? mobileBytes;
      if (_isMobileNative) {
        final jsonStr = await _syncService.buildSyncJsonString(
          links: state.allLinks,
          deletedIds: _syncConfig.deletedIds,
        );
        mobileBytes = Uint8List.fromList(utf8.encode(jsonStr));
      }

      final outputPath = await FilePicker.platform.saveFile(
        dialogTitle: 'Create Auto-Saved JSON File',
        fileName: 'link_vault_sync.json',
        type: FileType.custom,
        allowedExtensions: const ['json'],
        bytes: mobileBytes,
      );
      if (outputPath == null) return;

      // On Android/iOS, FilePicker.saveFile(bytes: ...) already writes the file
      // via SAF and may return a content:// URI that dart:io File cannot write
      // to repeatedly. Only relink persistent auto-save when a real file path
      // is returned.
      if (_isMobileNative && outputPath.startsWith('content://')) {
        _emitFeedback(
          state.isArabic
              ? 'تم حفظ نسخة JSON في الموقع المختار بنجاح.'
              : 'Saved JSON snapshot to the selected location.',
        );
        return;
      }

      emit(state.copyWith(isSyncing: true));
      if (!_isMobileNative) {
        await _syncService.writeSyncFile(
          filePath: outputPath,
          links: state.allLinks,
          deletedIds: _syncConfig.deletedIds,
        );
      }
      final now = DateTime.now();
      _syncConfig = _syncConfig.copyWith(
        syncFilePath: outputPath,
        lastSyncedAt: now,
      );
      await _syncService.saveConfig(_syncConfig);

      emit(
        state.copyWith(
          isSyncing: false,
          syncFilePath: outputPath,
          lastSyncedAt: now,
        ),
      );
      _emitFeedback('Linked local JSON file: ${p.basename(outputPath)}');
    } catch (e) {
      emit(state.copyWith(isSyncing: false));
      _emitFeedback('Failed to create JSON file: $e', isError: true);
    }
  }

  Future<void> linkExistingJsonFile() async {
    try {
      final picked = await FilePicker.platform.pickFiles(
        dialogTitle: 'Select Existing LinkVault JSON File',
        type: FileType.custom,
        allowedExtensions: const ['json'],
      );
      final path = picked?.files.single.path;
      if (path == null) return;

      _syncConfig = _syncConfig.copyWith(syncFilePath: path);
      await _syncService.saveConfig(_syncConfig);
      emit(state.copyWith(syncFilePath: path));

      await syncWithLinkedJson(silentIfNoChanges: false);
    } catch (e) {
      _emitFeedback('Failed to link JSON file: $e', isError: true);
    }
  }

  Future<void> syncWithLinkedJson({bool silentIfNoChanges = false}) async {
    final path = _syncConfig.syncFilePath;
    if (path == null || path.isEmpty) return;

    emit(state.copyWith(isSyncing: true));
    try {
      final localLinks = await _db.getAllLinks();
      final result = await _syncService.mergeWithSyncFile(
        filePath: path,
        localLinks: localLinks,
        localDeletedIds: _syncConfig.deletedIds,
      );

      final localById = {for (final l in localLinks) l.id: l};
      for (final deletedId in result.idsToDeleteLocally) {
        await _db.deleteLink(deletedId);
        await _cacheService.deleteCachedFile(
          localById[deletedId]?.thumbnailLocalPath,
        );
      }

      for (final item in result.itemsToUpsertLocally) {
        await _db.insertLink(item);
      }

      final refreshedLinks = await _db.getAllLinks();

      await _syncService.writeSyncFile(
        filePath: path,
        links: refreshedLinks,
        deletedIds: result.mergedDeletedIds,
      );

      final now = DateTime.now();
      _syncConfig = _syncConfig.copyWith(
        deletedIds: result.mergedDeletedIds,
        lastSyncedAt: now,
      );
      await _syncService.saveConfig(_syncConfig);

      emit(
        state.copyWith(
          allLinks: refreshedLinks,
          isSyncing: false,
          lastSyncedAt: now,
        ),
      );

      final hasChanges = result.addedCount > 0 ||
          result.updatedCount > 0 ||
          result.removedCount > 0;
      if (!silentIfNoChanges || hasChanges) {
        final summary = hasChanges
            ? 'Local JSON synced (+${result.addedCount} added, ${result.updatedCount} updated, ${result.removedCount} removed).'
            : 'Already up to date with ${p.basename(path)}.';
        _emitFeedback(summary);
      }
    } catch (e) {
      emit(state.copyWith(isSyncing: false));
      _emitFeedback('Local JSON sync error: $e', isError: true);
    }
  }

  Future<void> unlinkJsonFile() async {
    _syncConfig = _syncConfig.copyWith(clearSyncFilePath: true);
    await _syncService.saveConfig(_syncConfig);
    emit(
      state.copyWith(
        clearSyncFilePath: true,
        clearLastSyncedAt: true,
      ),
    );
    _emitFeedback('Unlinked local JSON file.');
  }

  // ===================== CRUD =====================

  Future<void> addLink(LinkDraft draft) async {
    emit(state.copyWith(isBusy: true));
    try {
      final id = _uuid.v4();
      final now = DateTime.now();

      String? cachedPath;
      String? savedThumbUrl = draft.thumbnailUrl;

      if (draft.removeThumbnail) {
        cachedPath = null;
        savedThumbUrl = null;
      } else if (draft.pickedLocalImagePath != null) {
        cachedPath = await _cacheService.cacheFromLocalFile(
          draft.pickedLocalImagePath!,
          id,
        );
        savedThumbUrl = null;
      } else if (draft.thumbnailUrl != null && draft.thumbnailUrl!.isNotEmpty) {
        cachedPath = await _cacheService.cacheFromUrl(draft.thumbnailUrl!, id);
      }

      final existingOrders =
          state.allLinks.map((l) => l.sortOrder).whereType<int>().toList();
      final int? newSortOrder = existingOrders.isNotEmpty
          ? (existingOrders.reduce((a, b) => a < b ? a : b) - 1)
          : null;

      final item = LinkItem(
        id: id,
        url: draft.url,
        title: draft.title.trim().isEmpty ? draft.url : draft.title.trim(),
        description: draft.description.trim(),
        category: draft.category.trim().isEmpty
            ? kUncategorizedCategory
            : draft.category.trim(),
        tags: draft.tags,
        thumbnailUrl: savedThumbUrl,
        thumbnailLocalPath: cachedPath,
        sortOrder: newSortOrder,
        createdAt: now,
        updatedAt: now,
      );

      await _db.insertLink(item);
      final links = await _db.getAllLinks();
      emit(state.copyWith(allLinks: links, isBusy: false));
      await _pushToAllSyncTargets(links);
      _emitFeedback(
        state.isGoogleDriveConnected
            ? 'Link saved & uploaded to Google Drive.'
            : 'Link saved with local thumbnail cache.',
      );
    } catch (e) {
      emit(state.copyWith(isBusy: false));
      _emitFeedback('Failed to save link: $e', isError: true);
    }
  }

  Future<void> updateLink(LinkItem existing, LinkDraft draft) async {
    emit(state.copyWith(isBusy: true));
    try {
      String? newLocalPath = existing.thumbnailLocalPath;
      String? newThumbUrl = draft.thumbnailUrl;
      String? pathToDelete;

      if (draft.removeThumbnail) {
        pathToDelete = existing.thumbnailLocalPath;
        newLocalPath = null;
        newThumbUrl = null;
      } else if (draft.pickedLocalImagePath != null) {
        final cached = await _cacheService.cacheFromLocalFile(
          draft.pickedLocalImagePath!,
          existing.id,
        );
        if (cached != null) {
          pathToDelete = existing.thumbnailLocalPath;
          newLocalPath = cached;
          newThumbUrl = null;
        }
      } else if (draft.thumbnailUrl != null &&
          draft.thumbnailUrl!.isNotEmpty &&
          draft.thumbnailUrl != existing.thumbnailUrl) {
        final cached = await _cacheService.cacheFromUrl(
          draft.thumbnailUrl!,
          existing.id,
        );
        pathToDelete = existing.thumbnailLocalPath;
        newLocalPath = cached;
        newThumbUrl = draft.thumbnailUrl;
      }

      final updated = existing.copyWith(
        url: draft.url,
        title: draft.title.trim().isEmpty ? draft.url : draft.title.trim(),
        description: draft.description.trim(),
        category:
            draft.category.trim().isEmpty ? 'General' : draft.category.trim(),
        tags: draft.tags,
        thumbnailUrl: newThumbUrl,
        clearThumbnailUrl: newThumbUrl == null,
        thumbnailLocalPath: newLocalPath,
        clearThumbnailLocalPath: newLocalPath == null,
        updatedAt: DateTime.now(),
      );

      await _db.updateLink(updated);
      if (pathToDelete != null && pathToDelete != newLocalPath) {
        await _cacheService.deleteCachedFile(pathToDelete);
      }

      final links = await _db.getAllLinks();
      emit(state.copyWith(allLinks: links, isBusy: false));
      await _pushToAllSyncTargets(links);
      _emitFeedback(
        state.isGoogleDriveConnected
            ? 'Link updated & synced to Google Drive.'
            : 'Link updated.',
      );
    } catch (e) {
      emit(state.copyWith(isBusy: false));
      _emitFeedback('Failed to update link: $e', isError: true);
    }
  }

  Future<void> deleteLink(LinkItem item) async {
    emit(state.copyWith(isBusy: true));
    try {
      await _db.deleteLink(item.id);
      await _cacheService.deleteCachedFile(item.thumbnailLocalPath);

      final updatedDeleted = Map<String, DateTime>.from(_syncConfig.deletedIds)
        ..[item.id] = DateTime.now();
      _syncConfig = _syncConfig.copyWith(deletedIds: updatedDeleted);
      await _syncService.saveConfig(_syncConfig);

      final links = await _db.getAllLinks();
      emit(state.copyWith(allLinks: links, isBusy: false));
      await _pushToAllSyncTargets(links);
      _emitFeedback(
        state.isGoogleDriveConnected
            ? 'Link deleted & synced to Google Drive.'
            : 'Link deleted.',
      );
    } catch (e) {
      emit(state.copyWith(isBusy: false));
      _emitFeedback('Failed to delete link: $e', isError: true);
    }
  }

  Future<void> exportBackup() async {
    if (state.allLinks.isEmpty) {
      _emitFeedback('No links to export yet.', isError: true);
      return;
    }

    try {
      final timestamp = DateTime.now().toIso8601String().split('T').first;
      final fileName = 'link_vault_backup_$timestamp.json';

      if (kIsWeb) {
        emit(state.copyWith(isBusy: true));
        final jsonStr = await _backupService.exportToJson(state.allLinks);
        await downloadTextFileOnWeb(fileName, jsonStr);
        emit(state.copyWith(isBusy: false));
        _emitFeedback('Exported ${state.allLinks.length} links to JSON.');
        return;
      }

      final jsonStr = await _backupService.exportToJson(state.allLinks);
      final outputPath = await FilePicker.platform.saveFile(
        dialogTitle: 'Export LinkVault Backup',
        fileName: fileName,
        type: FileType.custom,
        allowedExtensions: const ['json'],
        bytes: _isMobileNative
            ? Uint8List.fromList(utf8.encode(jsonStr))
            : null,
      );
      if (outputPath == null) return;

      emit(state.copyWith(isBusy: true));
      if (!_isMobileNative) {
        await writeLocalTextFile(outputPath, jsonStr);
      }
      emit(state.copyWith(isBusy: false));
      _emitFeedback('Exported ${state.allLinks.length} links to JSON.');
    } catch (e) {
      emit(state.copyWith(isBusy: false));
      _emitFeedback('Export failed: $e', isError: true);
    }
  }

  Future<void> importBackup() async {
    try {
      final picked = await FilePicker.platform.pickFiles(
        dialogTitle: 'Import LinkVault JSON Backup',
        type: FileType.custom,
        allowedExtensions: const ['json'],
        withData: kIsWeb,
      );
      if (picked == null || picked.files.isEmpty) return;

      final pickedFile = picked.files.single;
      if (pickedFile.size > _maxImportBytes) {
        _emitFeedback(
          state.isArabic
              ? 'حجم ملف النسخة الاحتياطية يتجاوز الحد المسموح (15 ميجابايت).'
              : 'Backup file exceeds the 15 MB safety limit.',
          isError: true,
        );
        return;
      }

      String? rawJson;
      if (kIsWeb) {
        final bytes = pickedFile.bytes;
        if (bytes == null) return;
        if (bytes.length > _maxImportBytes) {
          _emitFeedback(
            state.isArabic
                ? 'حجم ملف النسخة الاحتياطية يتجاوز الحد المسموح (15 ميجابايت).'
                : 'Backup file exceeds the 15 MB safety limit.',
            isError: true,
          );
          return;
        }
        rawJson = utf8.decode(bytes);
      } else {
        final path = pickedFile.path;
        if (path == null) return;
        rawJson = await readLocalTextFile(path);
      }
      if (rawJson == null || rawJson.isEmpty) return;
      if (rawJson.length > _maxImportBytes) {
        _emitFeedback(
          state.isArabic
              ? 'حجم ملف النسخة الاحتياطية يتجاوز الحد المسموح (15 ميجابايت).'
              : 'Backup file exceeds the 15 MB safety limit.',
          isError: true,
        );
        return;
      }

      emit(state.copyWith(isBusy: true));
      final existingUrls =
          state.allLinks.map((e) => e.url.toLowerCase()).toSet();

      final result = await _backupService.importFromJson(
        rawJson,
        existingUrls: existingUrls,
      );

      for (final item in result.items) {
        await _db.insertLink(item);
      }

      final links = await _db.getAllLinks();
      emit(state.copyWith(allLinks: links, isBusy: false));
      await _pushToAllSyncTargets(links);
      _emitFeedback(
        'Imported ${result.items.length} links'
        '${result.skippedCount > 0 ? ' (${result.skippedCount} skipped as duplicates/invalid)' : ''}.',
      );
    } catch (e) {
      emit(state.copyWith(isBusy: false));
      _emitFeedback('Import failed: $e', isError: true);
    }
  }

  void setSearchQuery(String query) => emit(state.copyWith(searchQuery: query));

  void selectCategory(String? category) {
    if (category == null) {
      emit(state.copyWith(clearCategory: true));
    } else {
      emit(state.copyWith(selectedCategory: category));
    }
  }

  void selectTag(String? tag) {
    if (tag == null || state.selectedTag == tag) {
      emit(state.copyWith(clearTag: true));
    } else {
      emit(state.copyWith(selectedTag: tag));
    }
  }

  void clearFilters() {
    emit(
      state.copyWith(
        searchQuery: '',
        clearCategory: true,
        clearTag: true,
      ),
    );
  }

  Future<void> setSortOrder(LinkSortOrder order) async {
    emit(state.copyWith(sortOrder: order));
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_sortOrderPrefKey, order.name);
    } catch (_) {}
  }

  Future<void> saveCustomOrder(List<LinkItem> reorderedVisible) async {
    if (reorderedVisible.isEmpty) return;
    emit(state.copyWith(isBusy: true));
    try {
      final now = DateTime.now();
      final fullList = List<LinkItem>.from(state.allLinks);
      fullList.sort((a, b) {
        final ao = a.sortOrder;
        final bo = b.sortOrder;
        if (ao != null && bo != null) {
          final cmp = ao.compareTo(bo);
          if (cmp != 0) return cmp;
        } else if (ao != null) {
          return 1;
        } else if (bo != null) {
          return -1;
        }
        return b.createdAt.compareTo(a.createdAt);
      });

      final visibleIds = reorderedVisible.map((e) => e.id).toSet();
      final List<LinkItem> finalSequence;
      if (visibleIds.length == fullList.length) {
        finalSequence = List<LinkItem>.from(reorderedVisible);
      } else {
        finalSequence = List<LinkItem>.from(fullList);
        final slotIndices = <int>[];
        for (var i = 0; i < finalSequence.length; i++) {
          if (visibleIds.contains(finalSequence[i].id)) {
            slotIndices.add(i);
          }
        }
        for (var k = 0;
            k < slotIndices.length && k < reorderedVisible.length;
            k++) {
          finalSequence[slotIndices[k]] = reorderedVisible[k];
        }
      }

      final changedItems = <LinkItem>[];
      for (var i = 0; i < finalSequence.length; i++) {
        final item = finalSequence[i];
        if (item.sortOrder != i) {
          changedItems.add(item.copyWith(sortOrder: i, updatedAt: now));
        }
      }

      if (changedItems.isNotEmpty) {
        await _db.updateLinksBatch(changedItems);
      }

      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_sortOrderPrefKey, LinkSortOrder.custom.name);

      final refreshedLinks = await _db.getAllLinks();
      emit(
        state.copyWith(
          allLinks: refreshedLinks,
          sortOrder: LinkSortOrder.custom,
          isBusy: false,
        ),
      );

      if (changedItems.isNotEmpty) {
        await _pushToAllSyncTargets(refreshedLinks);
      }
      _emitFeedback(
        state.isGoogleDriveConnected
            ? 'Custom order saved & synced to Google Drive.'
            : 'Custom order saved.',
      );
    } catch (e) {
      emit(state.copyWith(isBusy: false));
      _emitFeedback('Failed to save custom order: $e', isError: true);
    }
  }

  void toggleViewMode() => emit(state.copyWith(isGridView: !state.isGridView));

  Future<void> toggleTheme() async {
    final next = !state.isDarkMode;
    emit(state.copyWith(isDarkMode: next));
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_themePrefKey, next);
    } catch (_) {}
  }

  Future<void> toggleLocale() async {
    final next = state.isArabic ? 'en' : 'ar';
    emit(state.copyWith(localeCode: next));
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_localePrefKey, next);
    } catch (_) {}
  }

  Future<void> changeLocalBackupFileLocation() async {
    if (kIsWeb) return;
    await createAndLinkJsonFile();
  }

  // ===================== CATEGORY & TAG MANAGEMENT =====================

  Future<void> renameCategory(String oldName, String newName) async {
    final trimmed = newName.trim();
    if (trimmed.isEmpty || trimmed == oldName) return;
    emit(state.copyWith(isBusy: true));
    try {
      final now = DateTime.now();
      final changed = <LinkItem>[];
      for (final item in state.allLinks) {
        if (item.category == oldName) {
          changed.add(item.copyWith(category: trimmed, updatedAt: now));
        }
      }
      if (changed.isNotEmpty) {
        await _db.updateLinksBatch(changed);
      }
      final links = await _db.getAllLinks();
      emit(
        state.copyWith(
          allLinks: links,
          selectedCategory: state.selectedCategory == oldName
              ? trimmed
              : state.selectedCategory,
          isBusy: false,
        ),
      );
      if (changed.isNotEmpty) {
        await _pushToAllSyncTargets(links);
      }
      _emitFeedback(
        state.isArabic
            ? 'تم تعديل اسم التصنيف إلى "$trimmed".'
            : 'Category renamed to "$trimmed".',
      );
    } catch (e) {
      emit(state.copyWith(isBusy: false));
      _emitFeedback('Failed to rename category: $e', isError: true);
    }
  }

  Future<void> deleteCategory(String categoryName) async {
    if (categoryName.toLowerCase() == kUncategorizedCategory.toLowerCase()) {
      return;
    }
    emit(state.copyWith(isBusy: true));
    try {
      final now = DateTime.now();
      final changed = <LinkItem>[];
      for (final item in state.allLinks) {
        if (item.category == categoryName) {
          changed.add(
            item.copyWith(category: kUncategorizedCategory, updatedAt: now),
          );
        }
      }
      if (changed.isNotEmpty) {
        await _db.updateLinksBatch(changed);
      }
      final links = await _db.getAllLinks();
      emit(
        state.copyWith(
          allLinks: links,
          clearCategory: state.selectedCategory == categoryName,
          isBusy: false,
        ),
      );
      if (changed.isNotEmpty) {
        await _pushToAllSyncTargets(links);
      }
      _emitFeedback(
        state.isArabic
            ? 'تم حذف التصنيف ونقل عناصره إلى "غير مصنف".'
            : 'Category deleted and its links moved to Uncategorized.',
      );
    } catch (e) {
      emit(state.copyWith(isBusy: false));
      _emitFeedback('Failed to delete category: $e', isError: true);
    }
  }

  Future<void> renameTag(String oldTag, String newTag) async {
    final cleaned = newTag.trim().replaceFirst(RegExp(r'^#'), '').trim();
    if (cleaned.isEmpty || cleaned == oldTag) return;
    emit(state.copyWith(isBusy: true));
    try {
      final now = DateTime.now();
      final changed = <LinkItem>[];
      for (final item in state.allLinks) {
        if (item.tags.contains(oldTag)) {
          final updatedTags = <String>[];
          for (final t in item.tags) {
            final replacement = (t == oldTag) ? cleaned : t;
            if (!updatedTags.contains(replacement)) {
              updatedTags.add(replacement);
            }
          }
          changed.add(item.copyWith(tags: updatedTags, updatedAt: now));
        }
      }
      if (changed.isNotEmpty) {
        await _db.updateLinksBatch(changed);
      }
      final links = await _db.getAllLinks();
      emit(
        state.copyWith(
          allLinks: links,
          selectedTag:
              state.selectedTag == oldTag ? cleaned : state.selectedTag,
          isBusy: false,
        ),
      );
      if (changed.isNotEmpty) {
        await _pushToAllSyncTargets(links);
      }
      _emitFeedback(
        state.isArabic
            ? 'تم تعديل الوسم إلى "#$cleaned".'
            : 'Tag renamed to "#$cleaned".',
      );
    } catch (e) {
      emit(state.copyWith(isBusy: false));
      _emitFeedback('Failed to rename tag: $e', isError: true);
    }
  }

  Future<void> deleteTag(String tagName) async {
    emit(state.copyWith(isBusy: true));
    try {
      final now = DateTime.now();
      final changed = <LinkItem>[];
      for (final item in state.allLinks) {
        if (item.tags.contains(tagName)) {
          final updatedTags = item.tags.where((t) => t != tagName).toList();
          changed.add(item.copyWith(tags: updatedTags, updatedAt: now));
        }
      }
      if (changed.isNotEmpty) {
        await _db.updateLinksBatch(changed);
      }
      final links = await _db.getAllLinks();
      emit(
        state.copyWith(
          allLinks: links,
          clearTag: state.selectedTag == tagName,
          isBusy: false,
        ),
      );
      if (changed.isNotEmpty) {
        await _pushToAllSyncTargets(links);
      }
      _emitFeedback(
        state.isArabic
            ? 'تم حذف الوسم "#$tagName" من كافة العناصر.'
            : 'Tag "#$tagName" removed from all links.',
      );
    } catch (e) {
      emit(state.copyWith(isBusy: false));
      _emitFeedback('Failed to delete tag: $e', isError: true);
    }
  }
}
