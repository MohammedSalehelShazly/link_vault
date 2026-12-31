import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'core/platform/platform_io.dart';
import 'core/theme/app_theme.dart';
import 'data/datasources/link_local_db.dart';
import 'data/services/backup_service.dart';
import 'data/services/google_drive_sync_service.dart';
import 'data/services/json_sync_service.dart';
import 'data/services/link_preview_service.dart';
import 'data/services/thumbnail_cache_service.dart';
import 'logic/links_cubit.dart';
import 'presentation/screens/home_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initDesktopSqlite();

  final db = LinkLocalDb();
  final cacheService = ThumbnailCacheService();
  final previewService = LinkPreviewService();
  final backupService = BackupService(cacheService: cacheService);
  final syncService = JsonSyncService(cacheService: cacheService);
  final driveSyncService = GoogleDriveSyncService();

  runApp(
    LinkVaultApp(
      db: db,
      cacheService: cacheService,
      previewService: previewService,
      backupService: backupService,
      syncService: syncService,
      driveSyncService: driveSyncService,
    ),
  );
}

class LinkVaultApp extends StatelessWidget {
  const LinkVaultApp({
    super.key,
    required this.db,
    required this.cacheService,
    required this.previewService,
    required this.backupService,
    required this.syncService,
    required this.driveSyncService,
  });

  final LinkLocalDb db;
  final ThumbnailCacheService cacheService;
  final LinkPreviewService previewService;
  final BackupService backupService;
  final JsonSyncService syncService;
  final GoogleDriveSyncService driveSyncService;

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => LinksCubit(
        db: db,
        cacheService: cacheService,
        backupService: backupService,
        syncService: syncService,
        driveSyncService: driveSyncService,
      )..loadLinks(),
      child: BlocBuilder<LinksCubit, LinksState>(
        buildWhen: (prev, curr) =>
            prev.isDarkMode != curr.isDarkMode ||
            prev.localeCode != curr.localeCode,
        builder: (context, state) {
          return MaterialApp(
            title: 'Link vault',
            debugShowCheckedModeBanner: false,
            locale: Locale(state.localeCode),
            supportedLocales: const [Locale('en'), Locale('ar')],
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            theme: AppTheme.light(),
            darkTheme: AppTheme.dark(),
            themeMode: state.isDarkMode ? ThemeMode.dark : ThemeMode.light,
            home: HomeScreen(previewService: previewService),
          );
        },
      ),
    );
  }
}
