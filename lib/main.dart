import 'dart:async';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:google_fonts/google_fonts.dart';
import 'core/storage/local_storage_service.dart';
import 'core/providers/storage_provider.dart';
import 'features/settings/presentation/providers/theme_provider.dart';
import 'features/providers/presentation/screens/provider_management_screen.dart';
import 'features/settings/presentation/screens/settings_screen.dart';
import 'features/onboarding/presentation/screens/onboarding_screen.dart';
import 'features/dashboard/presentation/screens/dashboard_screen.dart';
import 'features/document_translation/presentation/screens/document_translation_screen.dart';
import 'features/text_translation/presentation/screens/text_translation_screen.dart';
import 'features/manga_translation/presentation/screens/manga_studio_screen.dart';
import 'features/settings/presentation/providers/settings_provider.dart';
import 'features/settings/domain/entities/app_settings.dart';

/// Main Application Widget
class DocLingoApp extends ConsumerWidget {
  const DocLingoApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(themeModeProvider);
    final isDark = themeMode == AppThemeMode.dark ||
        (themeMode == AppThemeMode.system &&
            MediaQuery.of(context).platformBrightness == Brightness.dark);

    return MaterialApp(
      title: 'Holkimanyus',
      debugShowCheckedModeBanner: false,
      // Custom error widget — never show a gray blank screen
      builder: (context, child) {
        if (child == null) return const SizedBox.shrink();
        return ErrorBoundaryWrapper(child: child);
      },
      theme: _getTheme(isDark, true),
      darkTheme: _getTheme(true, false),
      themeMode: themeMode == AppThemeMode.system
          ? null
          : (isDark ? ThemeMode.dark : ThemeMode.light),
      initialRoute: '/',
      routes: {
        '/': (context) => const _OnboardingGate(),
        '/home': (context) => const _MainNavigation(),
        '/document': (context) => const DocumentTranslationScreen(),
        '/text': (context) => const TextTranslationScreen(),
        '/manga': (context) => const MangaStudioScreen(),
        '/manga-studio': (context) => const MangaStudioScreen(),
        '/providers': (context) => const ProviderManagementScreen(),
        '/settings': (context) => const SettingsScreen(),
      },
    );
  }

  ThemeData _getTheme(bool isDark, bool isLight) {
    final base = ThemeData(
      useMaterial3: true,
      brightness: isDark ? Brightness.dark : Brightness.light,
      colorScheme: ColorScheme.fromSeed(
        seedColor: const Color(0xFF6366F1),
        brightness: isDark ? Brightness.dark : Brightness.light,
      ),
      textTheme: GoogleFonts.interTextTheme(
        isDark ? const TextTheme() : const TextTheme(),
      ),
      appBarTheme: const AppBarTheme(
        centerTitle: true,
        elevation: 0,
      ),
      cardTheme: CardThemeData(
        elevation: 2,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        filled: true,
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        indicatorShape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
      ),
    );
    return base;
  }
}

/// Wraps the entire app in an error boundary so unhandled exceptions
/// render a recovery UI instead of a dead gray Flutter error screen.
class ErrorBoundaryWrapper extends StatefulWidget {
  final Widget child;
  const ErrorBoundaryWrapper({super.key, required this.child});

  @override
  State<ErrorBoundaryWrapper> createState() => _ErrorBoundaryWrapperState();
}

class _ErrorBoundaryWrapperState extends State<ErrorBoundaryWrapper> {
  Object? _error;
  StackTrace? _stack;

  @override
  void initState() {
    super.initState();
    // Install an uncaught error handler in the zone so async errors
    // surface as a recovery UI instead of a gray blank screen.
    _installErrorHandler();
  }

  void _installErrorHandler() {
    FlutterError.onError = (errorDetails) {
      if (mounted) {
        setState(() {
          _error = errorDetails.exception;
          _stack = errorDetails.stack;
        });
      } else {
        debugPrint('[ErrorBoundary] Unhandled FlutterError: ${errorDetails.exception}');
      }
    };
    // Catch uncaught async errors
    PlatformDispatcher.instance.onError = (error, stack) {
      if (mounted) {
        setState(() {
          _error = error;
          _stack = stack;
        });
      }
      return true;
    };
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) {
      return Scaffold(
        backgroundColor: const Color(0xFF0B0D13),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.error_outline, color: Colors.orange, size: 72),
                const SizedBox(height: 16),
                const Text(
                  'Something went wrong',
                  style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                Text(
                  _error!.toString().substring(0, _error!.toString().length.clamp(0, 300)),
                  style: const TextStyle(color: Colors.grey, fontSize: 13),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 24),
                ElevatedButton.icon(
                  onPressed: () => setState(() { _error = null; _stack = null; }),
                  icon: const Icon(Icons.refresh),
                  label: const Text('Retry'),
                  style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF6366F1)),
                ),
                const SizedBox(height: 12),
                OutlinedButton(
                  onPressed: () {
                    // Pop back to root and restart the app route
                    Navigator.of(context).popUntil((route) => route.isFirst);
                    Navigator.of(context).pushReplacementNamed('/');
                  },
                  child: const Text('Restart App'),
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

/// Gate that checks if onboarding has been completed via Settings.
/// If complete, navigates directly to main app; otherwise shows onboarding.
class _OnboardingGate extends ConsumerStatefulWidget {
  const _OnboardingGate();

  @override
  ConsumerState<_OnboardingGate> createState() => _OnboardingGateState();
}

class _OnboardingGateState extends ConsumerState<_OnboardingGate> {
  bool _navigating = false;
  bool _errorState = false;

  @override
  void initState() {
    super.initState();
    _checkOnboarding();
  }

  Future<void> _checkOnboarding() async {
    try {
      final settings = ref.read(settingsProvider);
      if (settings.onboardingCompleted && mounted) {
        setState(() => _navigating = true);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _navigating && !_errorState) {
            Navigator.of(context).pushReplacementNamed('/home');
          }
        });
      }
    } catch (e) {
      debugPrint('[OnboardingGate] Error reading settings: $e — attempting reset');
      try {
        await ref.read(settingsProvider.notifier).reset();
        if (mounted) {
          setState(() => _errorState = false);
        }
      } catch (_) {
        if (mounted) setState(() => _errorState = true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_errorState) {
      return Scaffold(
        backgroundColor: const Color(0xFF0B0D13),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.error_outline, color: Colors.orange, size: 64),
                const SizedBox(height: 16),
                const Text(
                  'Settings corrupted — resetting',
                  style: TextStyle(color: Colors.white, fontSize: 16),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 24),
                ElevatedButton(
                  onPressed: () async {
                    try {
                      await ref.read(settingsProvider.notifier).reset();
                    } catch (_) {}
                    if (mounted) {
                      Navigator.of(context).pushReplacementNamed('/home');
                    }
                  },
                  child: const Text('Continue to App'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    try {
      final settings = ref.read(settingsProvider);
      if (settings.onboardingCompleted) {
        if (!_navigating) {
          setState(() => _navigating = true);
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && _navigating) {
              Navigator.of(context).pushReplacementNamed('/home');
            }
          });
        }
        return Scaffold(
          backgroundColor: const Color(0xFF0B0D13),
          body: const Center(
            child: CircularProgressIndicator(color: Color(0xFF6366F1)),
          ),
        );
      }
      return const OnboardingScreen();
    } catch (e) {
      debugPrint('[OnboardingGate] Build-time error: $e');
      return Scaffold(
        backgroundColor: const Color(0xFF0B0D13),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.error_outline, color: Colors.orange, size: 64),
                const SizedBox(height: 16),
                const Text(
                  'Settings corrupted — resetting',
                  style: TextStyle(color: Colors.white, fontSize: 16),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                Text(
                  e.toString().substring(0, e.toString().length.clamp(0, 200)),
                  style: const TextStyle(color: Colors.grey, fontSize: 12),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 24),
                ElevatedButton(
                  onPressed: () async {
                    try {
                      await ref.read(settingsProvider.notifier).reset();
                    } catch (_) {}
                    if (mounted) {
                      Navigator.of(context).pushReplacementNamed('/home');
                    }
                  },
                  child: const Text('Continue to App'),
                ),
              ],
            ),
          ),
        ),
      );
    }
  }
}

/// Main navigation with bottom bar — 4 tabs: Dashboard, Translate, Providers, Settings
class _MainNavigation extends ConsumerWidget {
  const _MainNavigation();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currentIndex = ref.watch(navigationIndexProvider);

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
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.dashboard_outlined),
            selectedIcon: Icon(Icons.dashboard),
            label: 'Dashboard',
          ),
          NavigationDestination(
            icon: Icon(Icons.book_outlined),
            selectedIcon: Icon(Icons.book),
            label: 'Translate',
          ),
          NavigationDestination(
            icon: Icon(Icons.api_outlined),
            selectedIcon: Icon(Icons.api),
            label: 'Providers',
          ),
          NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings),
            label: 'Settings',
          ),
          NavigationDestination(
            icon: Icon(Icons.auto_stories_outlined),
            selectedIcon: Icon(Icons.auto_stories),
            label: 'Manga',
          ),
        ],
      ),
    );
  }

  static final List<Widget> _screens = [
    const DashboardScreen(),
    const DocumentTranslationScreen(),
    const ProviderManagementScreen(),
    const SettingsScreen(),
    const MangaStudioScreen(),
  ];
}

/// Simple navigation index provider
final navigationIndexProvider =
    StateNotifierProvider<_NavigationIndexNotifier, int>((ref) {
      return _NavigationIndexNotifier();
    });

class _NavigationIndexNotifier extends StateNotifier<int> {
  _NavigationIndexNotifier() : super(0);

  void setState(int index) => state = index;
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Hive.initFlutter();

  final storage = LocalStorageService();
  try {
    await storage.init();
  } catch (e) {
    debugPrint('[main] Hive init failed — continuing with empty storage: $e');
  }

  runZonedGuarded(
    () {
      runApp(
        ProviderScope(
          overrides: [
            localStorageServiceProvider.overrideWithValue(storage),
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
