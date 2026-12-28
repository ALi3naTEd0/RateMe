import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'core/services/logging.dart';
import 'core/services/theme_service.dart' as ts;
import 'core/services/timeout_client.dart';
import 'database/api_key_manager.dart';
import 'database/database_helper.dart';
import 'features/collection/collection_page.dart';
import 'features/custom_lists/lists_page.dart';
import 'features/home/home_shell.dart';
import 'features/preload/preload_service.dart';
import 'features/search/search_page.dart';
import 'features/settings/settings_page.dart';

/// Every request of the app goes through a client that gives up in time.
Future<void> main() =>
    http.runWithClient(_start, () => TimeoutClient(IOClient()));

Future<void> _start() async {
  try {
    // Initialize Flutter binding
    WidgetsFlutterBinding.ensureInitialized();
    // Initialize database factory
    await _initializeDatabaseFactory();
    // Initialize logging first
    Logging.initialize();
    Logging.severe('===== Logging system initialized =====');
    // CRITICAL FIX: Preload theme settings before building the UI
    await PreloadService.preloadEssentialSettings();
    runApp(const MyApp());
    // Initialize services
    await ApiKeyManager.instance.initialize();
    await DatabaseHelper.initialize();
    await ts.ThemeService.initialize();
    Logging.severe('MAIN: Application initialized');
  } catch (e, stack) {
    Logging.severe('MAIN: Error initializing application', e, stack);
  }
}

/// Initialize the appropriate database factory based on platform
Future<void> _initializeDatabaseFactory() async {
  // Log that we're initializing database factory
  Logging.severe('Initializing database factory for current platform');
  try {
    // For desktop platforms and non-Android/iOS, use FFI
    if (kIsWeb) {
      // Web has its own initialization in sqflite package
      Logging.severe('Web platform detected, using default factory');
    } else if (Platform.isLinux || Platform.isWindows || Platform.isMacOS) {
      // Initialize FFI for desktop platforms
      Logging.severe('Desktop platform detected, using FFI database factory');
      // Initialize FFI
      sqfliteFfiInit();
      // Set global factory
      databaseFactory = databaseFactoryFfi;
    } else {
      // Android/iOS use the regular factory which is already set up
      Logging.severe('Mobile platform detected, using default factory');
    }
  } catch (e) {
    Logging.severe('Error initializing database factory: $e');
    // In case of failure, try to use FFI as a fallback
    try {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
      Logging.severe('Falling back to FFI database factory after error');
    } catch (fallbackError) {
      Logging.severe(
          'Critical error: Failed to initialize any database factory: $fallbackError');
    }
  }
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  final _refresh = LibraryRefresh();
  final _shell = GlobalKey<HomeShellState>();

  @override
  void dispose() {
    _refresh.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: ts.ThemeService.instance,
        builder: (context, _) => MaterialApp(
          title: 'RateMe!',
          debugShowCheckedModeBanner: false,
          theme: ts.ThemeService.lightTheme,
          darkTheme: ts.ThemeService.darkTheme,
          themeMode: ts.ThemeService.themeMode,
          home: HomeShell(
            key: _shell,
            refresh: _refresh,
            destinations: [
              HomeDestination(
                label: 'Collection',
                icon: Icons.grid_view_outlined,
                page: CollectionPage(
                  refresh: _refresh,
                  onOpenSettings: () => _shell.currentState!.openSettings(),
                  onOpenSearch: () => _shell.currentState!.select(1),
                ),
              ),
              HomeDestination(
                label: 'Search',
                icon: Icons.search,
                page: SearchPage(refresh: _refresh),
              ),
              HomeDestination(
                label: 'Lists',
                icon: Icons.format_list_bulleted,
                page: ListsPage(refresh: _refresh),
              ),
            ],
            settingsBuilder: (_) => const SettingsPage(),
          ),
        ),
      );
}
