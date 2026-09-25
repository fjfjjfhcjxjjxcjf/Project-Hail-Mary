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
import 'features/manga_translation/presentation/screens/manga_translation_screen.dart';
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
        '/manga': (context) => const MangaTranslationScreen(),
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

/// Gate that checks if onboarding has been completed via Settings.
/// If complete, navigates directly to main app; otherwise shows onboarding.
class _OnboardingGate extends ConsumerWidget {
  const _OnboardingGate();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Read settings once to check onboarding status
    final settings = ref.read(settingsProvider);
    if (settings.onboardingCompleted) {
      // Navigate directly to main navigation
      WidgetsBinding.instance.addPostFrameCallback((_) {
        Navigator.of(context).pushReplacementNamed('/home');
      });
      // Show a placeholder while navigation happens
      return Scaffold(
        backgroundColor: const Color(0xFF0B0D13),
        body: const Center(
          child: CircularProgressIndicator(color: Color(0xFF6366F1)),
        ),
      );
    }
    return const OnboardingScreen();
  }
}

/// Main navigation with bottom bar — 4 tabs: Dashboard, Translate, Providers, Settings
class _MainNavigation extends ConsumerWidget {
  const _MainNavigation();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currentIndex = ref.watch(navigationIndexProvider);

    return Scaffold(
      body: _screens[currentIndex],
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
        ],
      ),
    );
  }

  static final List<Widget> _screens = [
    const DashboardScreen(),
    const DocumentTranslationScreen(),
    const ProviderManagementScreen(),
    const SettingsScreen(),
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
  await storage.init();

  runApp(
    ProviderScope(
      overrides: [
        localStorageServiceProvider.overrideWithValue(storage),
      ],
      child: const DocLingoApp(),
    ),
  );
}
