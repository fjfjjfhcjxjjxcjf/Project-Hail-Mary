import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:holkimanyus/core/l10n/app_locale_controller.dart';
import 'package:holkimanyus/core/l10n/app_strings.dart';
import 'package:holkimanyus/core/services/simple_translation_engine.dart';
import 'package:holkimanyus/core/services/workspace_prefs_provider.dart';
import 'package:holkimanyus/features/onboarding/presentation/screens/onboarding_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('AppLocaleController & i18n switching (v1.0.1)', () {
    test('auto-detects supported device locales and falls back to en', () {
      expect(
        AppLocaleController.detectDeviceLanguageCode(const Locale('fa', 'IR')),
        'fa',
      );
      expect(
        AppLocaleController.detectDeviceLanguageCode(const Locale('ar', 'SA')),
        'ar',
      );
      expect(
        AppLocaleController.detectDeviceLanguageCode(const Locale('de', 'DE')),
        'de',
      );
      expect(
        AppLocaleController.detectDeviceLanguageCode(const Locale('zh', 'CN')),
        'zh',
      );
      expect(
        AppLocaleController.detectDeviceLanguageCode(const Locale('pt', 'BR')),
        'en',
      );
    });

    test('sets RTL for fa/ar and LTR for en/de/fr/es/zh/ja/ko/ru without touching API keys or prompts', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'v2_docs_api_key': 'sk-or-v1-keep-me',
        'v2_docs_custom_prompt': 'Keep literary tone',
      });
      final prefs = await SharedPreferences.getInstance();

      final wsNotifier = WorkspacePrefsNotifier(prefs);
      final localeController = AppLocaleController(prefs, const Locale('en'));

      expect(localeController.state.languageCode, 'en');
      expect(localeController.state.textDirection, TextDirection.ltr);
      expect(localeController.state.hasSeenOnboarding, isFalse);

      await localeController.setLanguage('fa');
      expect(localeController.state.languageCode, 'fa');
      expect(localeController.state.isRtl, isTrue);
      expect(localeController.state.textDirection, TextDirection.rtl);
      expect(prefs.getString(AppLocaleController.prefsLocaleKey), 'fa');

      await localeController.setLanguage('ar');
      expect(localeController.state.isRtl, isTrue);
      expect(localeController.state.textDirection, TextDirection.rtl);

      for (final code in const ['en', 'de', 'fr', 'es', 'zh', 'ja', 'ko', 'ru']) {
        await localeController.setLanguage(code);
        expect(
          localeController.state.isRtl,
          isFalse,
          reason: '$code must use LTR directionality',
        );
        expect(localeController.state.textDirection, TextDirection.ltr);
      }

      // Confirm WorkspacePrefsNotifier keys and custom prompts remain intact
      expect(wsNotifier.state.docsApiKey, 'sk-or-v1-keep-me');
      expect(wsNotifier.state.docsCustomPrompt, 'Keep literary tone');
      expect(prefs.getString('v2_docs_api_key'), 'sk-or-v1-keep-me');

      // Confirm has_seen_onboarding persists across restarts
      await localeController.completeOnboarding();
      expect(localeController.state.hasSeenOnboarding, isTrue);
      expect(prefs.getBool(AppLocaleController.prefsOnboardingKey), isTrue);

      final reloaded = AppLocaleController(prefs);
      expect(reloaded.state.hasSeenOnboarding, isTrue);
      expect(reloaded.state.languageCode, 'ru');
    });

    test('AppStrings exposes Get Started / شروع and keeps dedication strictly English', () {
      expect(AppStrings('en').getStartedBtn, 'Get Started');
      expect(AppStrings('fa').getStartedBtn, 'شروع');
      expect(AppStrings.dedicationText, 'With love, jellybean');
    });

    testWidgets('OnboardingScreen switches RTL/LTR live, shows English dedication slide, and completes onboarding', (tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final prefs = await SharedPreferences.getInstance();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
          ],
          child: const MaterialApp(
            home: OnboardingScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Step 1: Switch to Persian and verify immediate RTL flip & Persian labels
      await tester.ensureVisible(find.text('فارسی'));
      await tester.tap(find.text('فارسی'));
      await tester.pumpAndSettle();

      expect(
        Directionality.of(tester.element(find.byType(Scaffold))),
        TextDirection.rtl,
      );
      expect(find.text('انتخاب زبان برنامه'), findsOneWidget);
      expect(find.text('ادامه'), findsOneWidget);

      // Switch to German and verify immediate LTR flip
      await tester.ensureVisible(find.text('Deutsch'));
      await tester.tap(find.text('Deutsch'));
      await tester.pumpAndSettle();
      expect(
        Directionality.of(tester.element(find.byType(Scaffold))),
        TextDirection.ltr,
      );
      expect(find.text('Weiter'), findsOneWidget);

      // Switch back to Persian and advance through all 4 Step-2 slides
      await tester.ensureVisible(find.text('فارسی'));
      await tester.tap(find.text('فارسی'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('ادامه'));
      await tester.pumpAndSettle();
      expect(find.text('استودیو اسناد و زیرنویس'), findsOneWidget);

      await tester.tap(find.text('بعدی'));
      await tester.pumpAndSettle();
      expect(find.text('استودیو مانگا و کمیک'), findsOneWidget);

      await tester.tap(find.text('بعدی'));
      await tester.pumpAndSettle();
      expect(find.text('حریم خصوصی کامل (BYOK)'), findsOneWidget);

      await tester.tap(find.text('بعدی'));
      await tester.pumpAndSettle();

      // Final slide: dedication MUST remain strictly English even under Persian UI
      final dedicationFinder = find.text('With love, jellybean');
      expect(dedicationFinder, findsOneWidget);
      expect(
        Directionality.of(tester.element(dedicationFinder)),
        TextDirection.ltr,
      );
      expect(find.text('شروع'), findsOneWidget);

      await tester.tap(find.text('شروع'));
      await tester.pumpAndSettle();
      expect(prefs.getBool(AppLocaleController.prefsOnboardingKey), isTrue);
    });
  });
}
