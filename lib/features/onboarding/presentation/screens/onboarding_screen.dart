import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/app_locale_controller.dart';
import '../../../../core/l10n/app_strings.dart';

/// First-launch global intro flow:
/// - Step 1: UI language selector (auto-detects device locale; live RTL/LTR switch)
/// - Step 2: 4 concise intro slides including the strictly English closing
///   dedication slide (`With love, jellybean`) and finish action.
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final _pageController = PageController();
  int _currentPage = 0;

  // Page 0 = Language Selector; Pages 1..4 = 4 Intro Slides
  static const int _totalPages = 5;

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _goToPage(int page) {
    final target = page.clamp(0, _totalPages - 1);
    _pageController.animateToPage(
      target,
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
  }

  Future<void> _finishOnboarding() async {
    await ref.read(appLocaleControllerProvider.notifier).completeOnboarding();
    if (!mounted) return;
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final localeState = ref.watch(appLocaleControllerProvider);
    final s = AppStrings(localeState.languageCode);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Directionality(
      textDirection: localeState.textDirection,
      child: Scaffold(
        body: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    if (_currentPage > 0)
                      TextButton.icon(
                        onPressed: () => _goToPage(_currentPage - 1),
                        icon: const Icon(Icons.arrow_back_rounded, size: 18),
                        label: Text(s.backBtn),
                      )
                    else
                      const SizedBox(width: 72),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: List.generate(_totalPages, (idx) {
                        final active = idx == _currentPage;
                        return AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          margin: const EdgeInsets.symmetric(horizontal: 3.5),
                          width: active ? 20 : 7,
                          height: 7,
                          decoration: BoxDecoration(
                            color: active
                                ? colors.primary
                                : colors.outlineVariant,
                            borderRadius: BorderRadius.circular(8),
                          ),
                        );
                      }),
                    ),
                    if (_currentPage < _totalPages - 1)
                      TextButton(
                        onPressed: _finishOnboarding,
                        child: Text(s.skipBtn),
                      )
                    else
                      const SizedBox(width: 72),
                  ],
                ),
              ),
              Expanded(
                child: PageView(
                  controller: _pageController,
                  onPageChanged: (idx) => setState(() => _currentPage = idx),
                  children: [
                    _buildLanguageStep(localeState, s, theme, colors),
                    _buildFeatureSlide(
                      icon: Icons.menu_book_rounded,
                      title: s.slide1Title,
                      body: s.slide1Body,
                      theme: theme,
                      colors: colors,
                    ),
                    _buildFeatureSlide(
                      icon: Icons.auto_stories_rounded,
                      title: s.slide2Title,
                      body: s.slide2Body,
                      theme: theme,
                      colors: colors,
                    ),
                    _buildFeatureSlide(
                      icon: Icons.shield_outlined,
                      title: s.slide3Title,
                      body: s.slide3Body,
                      theme: theme,
                      colors: colors,
                    ),
                    _buildDedicationSlide(theme, colors),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                child: SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: _currentPage == _totalPages - 1
                      ? FilledButton.icon(
                          onPressed: _finishOnboarding,
                          icon: const Icon(Icons.rocket_launch_rounded, size: 19),
                          label: Text(
                            s.getStartedBtn,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        )
                      : FilledButton(
                          onPressed: () => _goToPage(_currentPage + 1),
                          child: Text(
                            _currentPage == 0 ? s.continueBtn : s.nextBtn,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLanguageStep(
    AppLocaleState localeState,
    AppStrings s,
    ThemeData theme,
    ColorScheme colors,
  ) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: colors.primary.withOpacity(0.14),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Icon(
                Icons.language_rounded,
                size: 30,
                color: colors.primary,
              ),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            s.onboardingChooseLangTitle,
            textAlign: TextAlign.center,
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            s.onboardingChooseLangSubtitle,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 16),
          Expanded(
            child: GridView.builder(
              itemCount: AppLocaleController.supportedLanguages.length,
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 220,
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                mainAxisExtent: 62,
              ),
              itemBuilder: (_, idx) {
                final lang = AppLocaleController.supportedLanguages[idx];
                final selected = lang.code == localeState.languageCode;
                return InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => ref
                      .read(appLocaleControllerProvider.notifier)
                      .setLanguage(lang.code),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: selected
                          ? colors.primary.withOpacity(0.14)
                          : colors.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: selected ? colors.primary : colors.outlineVariant,
                        width: selected ? 1.6 : 1.0,
                      ),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                lang.nativeName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 13.5,
                                  color: selected
                                      ? colors.primary
                                      : colors.onSurface,
                                ),
                              ),
                              if (lang.nativeName != lang.englishName)
                                Text(
                                  lang.englishName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: colors.onSurfaceVariant,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        if (selected)
                          Icon(
                            Icons.check_circle_rounded,
                            size: 18,
                            color: colors.primary,
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFeatureSlide({
    required IconData icon,
    required String title,
    required String body,
    required ThemeData theme,
    required ColorScheme colors,
  }) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 16),
        child: Card(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 72,
                  height: 72,
                  decoration: BoxDecoration(
                    color: colors.primary.withOpacity(0.14),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Icon(icon, size: 36, color: colors.primary),
                ),
                const SizedBox(height: 22),
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  body,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                    height: 1.55,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Closing dedication slide — strictly in English regardless of selected UI language.
  Widget _buildDedicationSlide(ThemeData theme, ColorScheme colors) {
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.favorite_rounded,
                size: 40,
                color: colors.primary.withOpacity(0.9),
              ),
              const SizedBox(height: 20),
              Text(
                AppStrings.dedicationText,
                textAlign: TextAlign.center,
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w500,
                  letterSpacing: 0.4,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
