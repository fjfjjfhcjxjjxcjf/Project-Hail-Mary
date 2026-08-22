import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import '../providers/theme_provider.dart';
import 'onboarding_screen.dart';
import 'dashboard_screen.dart';

/// Main Application Widget
class DocLingoApp extends ConsumerWidget {
  const DocLingoApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(themeModeProvider);
    final isDark = themeMode == AppThemeMode.dark || 
                   (themeMode == AppThemeMode.system && MediaQuery.of(context).platformBrightness == Brightness.dark);
    
    return MaterialApp(
      title: 'DocLingo',
      debugShowCheckedModeBanner: false,
      theme: _getTheme(isDark, true),
      darkTheme: _getTheme(true, false),
      themeMode: themeMode == AppThemeMode.system ? null : (isDark ? ThemeMode.dark : ThemeMode.light),
      initialRoute: '/',
      routes: {
        '/': (context) => const _OnboardingGate(),
        '/home': (context) => const _MainNavigation(),
        '/translation': (context) => const TranslationScreen(),
        '/providers': (context) => const ProviderManagementScreen(),
        '/history': (context) => const TranslationHistoryScreen(),
        '/settings': (context) => const SettingsScreen(),
      },
    );
  }

  ThemeData _getTheme(bool isDark, bool isLight) {
    final base = ThemeData(
      useMaterial3: true,
      brightness: isDark ? Brightness.dark : Brightness.light,
      colorScheme: ColorScheme.fromSeed(
        seedColor: const Color(0xFF2196F3),
        brightness: isDark ? Brightness.dark : Brightness.light,
      ),
      textTheme: GoogleFonts.interTextTheme(
        isDark ? const TextTheme() : const TextTheme(),
      ),
      appBarTheme: const AppBarTheme(
        centerTitle: true,
        elevation: 0,
      ),
      cardTheme: CardTheme(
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

/// Gate that checks if onboarding has been completed
class _OnboardingGate extends ConsumerWidget {
  const _OnboardingGate();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // In a real app, check if onboarding was completed
    // For now, always show onboarding
    return const OnboardingScreen();
  }
}

/// Main navigation with bottom bar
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
          ref.read(navigationIndexProvider.notifier).setState(() => index);
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.dashboard),
            label: 'Dashboard',
          ),
          NavigationDestination(
            icon: Icon(Icons.translate),
            label: 'Translate',
          ),
          NavigationDestination(
            icon: Icon(Icons.storage),
            label: 'Providers',
          ),
          NavigationDestination(
            icon: Icon(Icons.settings),
            label: 'Settings',
          ),
        ],
      ),
    );
  }

  static final List<Widget> _screens = const [
    DashboardScreen(),
    TranslationScreen(),
    ProviderManagementScreen(),
    SettingsScreen(),
  ];
}

/// Simple navigation index provider
final navigationIndexProvider = StateNotifierProvider<_NavigationIndexNotifier, int>((ref) {
  return _NavigationIndexNotifier();
});

class _NavigationIndexNotifier extends StateNotifier<int> {
  _NavigationIndexNotifier() : super(0);

  void setState(int index) => state = index;
}

/// Translation Screen (placeholder)
class TranslationScreen extends StatelessWidget {
  const TranslationScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(
        child: Text('Translation Screen'),
      ),
    );
  }
}

/// Provider Management Screen (placeholder)
class ProviderManagementScreen extends StatelessWidget {
  const ProviderManagementScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(
        child: Text('Provider Management'),
      ),
    );
  }
}

/// Translation History Screen (placeholder)
class TranslationHistoryScreen extends StatelessWidget {
  const TranslationHistoryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(
        child: Text('Translation History'),
      ),
    );
  }
}

/// Settings Screen
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(themeModeProvider);
    
    return Scaffold(
      appBar: AppBar(
        title: const Text('Settings'),
      ),
      body: ListView(
        children: [
          const ListTile(
            title: Text('Theme'),
          ),
          RadioListTile<AppThemeMode>(
            title: const Text('Light'),
            value: AppThemeMode.light,
            groupValue: themeMode,
            onChanged: (value) => ref.read(themeModeProvider.notifier).setThemeMode(value!),
          ),
          RadioListTile<AppThemeMode>(
            title: const Text('Dark'),
            value: AppThemeMode.dark,
            groupValue: themeMode,
            onChanged: (value) => ref.read(themeModeProvider.notifier).setThemeMode(value!),
          ),
          RadioListTile<AppThemeMode>(
            title: const Text('System'),
            value: AppThemeMode.system,
            groupValue: themeMode,
            onChanged: (value) => ref.read(themeModeProvider.notifier).setThemeMode(value!),
          ),
          const Divider(),
          const ListTile(
            title: Text('About'),
            subtitle: Text('DocLingo v1.0.0'),
          ),
        ],
      ),
    );
  }
}
