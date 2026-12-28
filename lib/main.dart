import 'dart:async';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core/l10n/app_locale_controller.dart';
import 'core/l10n/app_strings.dart';
import 'core/providers/nav_shell_provider.dart';
import 'core/providers/storage_provider.dart';
import 'core/services/background_keepalive_service.dart';
import 'core/services/workspace_prefs_provider.dart';
import 'core/storage/local_storage_service.dart';
import 'core/theme/app_theme.dart';
import 'features/document_translation/presentation/screens/document_translation_screen.dart';
import 'features/manga_translation/presentation/screens/manga_studio_screen.dart';
import 'features/onboarding/presentation/screens/onboarding_screen.dart';
import 'features/providers/presentation/screens/live_models_finder_screen.dart';
import 'features/settings/domain/entities/app_settings.dart';
import 'features/settings/presentation/providers/settings_provider.dart';
import 'features/settings/presentation/screens/settings_screen.dart';

export 'core/providers/nav_shell_provider.dart' show navigationIndexProvider;

/// Clean-slate v2.0.0 Application Widget with 3 focused tabs:
/// 1. اسناد (Docs)
/// 2. مانگا (Manga)
/// 3. مدل‌های رایگان (Providers)
class DocLingoApp extends ConsumerWidget {
  const DocLingoApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final appThemeMode = ref.watch(
      settingsProvider.select((s) => s.themeMode),
    );
    final textDirection = ref.watch(
      appLocaleControllerProvider.select((s) => s.textDirection),
    );
    final langCode = ref.watch(
      appLocaleControllerProvider.select((s) => s.languageCode),
    );
    BackgroundKeepAliveService.setUiLanguage(langCode);
    final ThemeMode materialThemeMode = switch (appThemeMode) {
      AppThemeMode.light => ThemeMode.light,
      AppThemeMode.dark => ThemeMode.dark,
      AppThemeMode.system => ThemeMode.system,
    };

    return MaterialApp(
      title: 'Holkimanyus',
      debugShowCheckedModeBanner: false,
      builder: (context, child) {
        if (child == null) return const SizedBox.shrink();
        return Directionality(
          textDirection: textDirection,
          child: ErrorBoundaryWrapper(child: child),
        );
      },
      theme: _buildLightTheme(),
      darkTheme: _buildDarkTheme(),
      themeMode: materialThemeMode,
      initialRoute: '/',
      routes: {
        '/': (context) => const _RootGate(),
        '/home': (context) => const _MainNavigation(),
        '/onboarding': (context) => const OnboardingScreen(),
        '/document': (context) => const DocumentTranslationScreen(),
        '/manga': (context) => const MangaStudioScreen(),
        '/manga-studio': (context) => const MangaStudioScreen(),
        '/providers': (context) => const LiveModelsFinderScreen(),
        '/settings': (context) => const SettingsScreen(),
      },
    );
  }

  ThemeData _buildLightTheme() {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      colorScheme: ColorScheme.fromSeed(
        seedColor: AppTheme.accent,
        brightness: Brightness.light,
      ),
      textTheme: GoogleFonts.interTextTheme(ThemeData.light().textTheme),
      appBarTheme: const AppBarTheme(centerTitle: false, elevation: 0),
      cardTheme: CardThemeData(
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: Colors.grey.shade300),
        ),
        margin: EdgeInsets.zero,
      ),
      inputDecorationTheme: InputDecorationTheme(
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
        filled: true,
      ),
    );
  }

  ThemeData _buildDarkTheme() {
    return AppTheme.theme.copyWith(
      textTheme: GoogleFonts.interTextTheme(ThemeData.dark().textTheme),
    );
  }
}

/// Routes first-time launches to [OnboardingScreen] until `has_seen_onboarding`
/// is persisted in SharedPreferences, then enters [_MainNavigation].
class _RootGate extends ConsumerWidget {
  const _RootGate();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hasSeenOnboarding = ref.watch(
      appLocaleControllerProvider.select((s) => s.hasSeenOnboarding),
    );
    if (!hasSeenOnboarding) {
      return const OnboardingScreen();
    }
    return const _MainNavigation();
  }
}

/// Error boundary wrapper so unhandled runtime exceptions render a clean recovery UI.
class ErrorBoundaryWrapper extends ConsumerStatefulWidget {
  final Widget child;
  const ErrorBoundaryWrapper({super.key, required this.child});

  @override
  ConsumerState<ErrorBoundaryWrapper> createState() =>
      _ErrorBoundaryWrapperState();
}

class _ErrorBoundaryWrapperState extends ConsumerState<ErrorBoundaryWrapper> {
  Object? _error;

  @override
  void initState() {
    super.initState();
    FlutterError.onError = (errorDetails) {
      if (mounted) {
        setState(() => _error = errorDetails.exception);
      } else {
        debugPrint('[ErrorBoundary] Unhandled FlutterError: ${errorDetails.exception}');
      }
    };
    PlatformDispatcher.instance.onError = (error, stack) {
      if (mounted) {
        setState(() => _error = error);
      }
      return true;
    };
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) {
      final s = ref.watch(appStringsProvider);
      final raw = _error.toString();
      final clipped = raw.length > 300 ? raw.substring(0, 300) : raw;
      return Scaffold(
        backgroundColor: AppTheme.background,
        body: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.error_outline, color: Colors.orange, size: 68),
                const SizedBox(height: 16),
                Text(
                  s.errorOccurred,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  clipped,
                  style: const TextStyle(color: Colors.grey, fontSize: 12.5),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 22),
                FilledButton.icon(
                  onPressed: () => setState(() => _error = null),
                  icon: const Icon(Icons.refresh),
                  label: Text(s.tryAgain),
                ),
              ],
            ),
          ),
        ),
      );
    }
    return widget.child;
  }
}

/// Clean 3-tab Bottom Navigation: Docs | Manga | Providers
class _MainNavigation extends ConsumerWidget {
  const _MainNavigation();

  static const List<Widget> _screens = [
    DocumentTranslationScreen(),
    MangaStudioScreen(),
    LiveModelsFinderScreen(),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currentIndex = ref.watch(navigationIndexProvider).clamp(0, 2);
    final s = ref.watch(appStringsProvider);

    return Scaffold(
      body: IndexedStack(
        index: currentIndex,
        children: _screens,
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: currentIndex,
        onDestinationSelected: (index) {
          ref.read(navigationIndexProvider.notifier).setState(index);
        },
        destinations: [
          NavigationDestination(
            icon: const Icon(Icons.description_outlined),
            selectedIcon: const Icon(Icons.description),
            label: s.navDocs,
          ),
          NavigationDestination(
            icon: const Icon(Icons.auto_stories_outlined),
            selectedIcon: const Icon(Icons.auto_stories),
            label: s.navManga,
          ),
          NavigationDestination(
            icon: const Icon(Icons.auto_awesome_outlined),
            selectedIcon: const Icon(Icons.auto_awesome),
            label: s.navProviders,
          ),
        ],
      ),
    );
  }
}

void main() async {
  ErrorWidget.builder = (FlutterErrorDetails details) {
    return Material(
      color: const Color(0xFF0F111A),
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: SingleChildScrollView(
              child: Text(
                'UI Error: ${details.exceptionAsString()}\n\n${details.stack?.toString().split('\n').take(15).join('\n') ?? ''}',
                style: const TextStyle(color: Colors.redAccent, fontSize: 11),
                textDirection: TextDirection.ltr,
              ),
            ),
        ),
      ),
    );
  };

  WidgetsFlutterBinding.ensureInitialized();
  await Hive.initFlutter();

  final storage = LocalStorageService();
  try {
    await storage.init();
  } catch (e) {
    debugPrint('[main] Hive init failed — continuing with defaults: $e');
  }

  SharedPreferences? prefs;
  try {
    prefs = await SharedPreferences.getInstance();
  } catch (e) {
    debugPrint('[main] SharedPreferences init failed: $e');
  }

  runZonedGuarded(
    () {
      runApp(
        ProviderScope(
          overrides: [
            localStorageServiceProvider.overrideWithValue(storage),
            sharedPreferencesProvider.overrideWithValue(prefs),
          ],
          child: const DocLingoApp(),
        ),
      );
    },
    (error, stack) {
      debugPrint('[main] Uncaught zone error: $error\n$stack');
    },
  );
}
