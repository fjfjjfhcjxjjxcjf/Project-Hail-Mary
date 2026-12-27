import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app_locale_controller.dart';

/// Strongly-typed UI strings supporting all 10 global UI locales:
/// `en`, `fa`, `ar`, `de`, `fr`, `es`, `zh`, `ja`, `ko`, `ru`.
class AppStrings {
  final String languageCode;

  const AppStrings(this.languageCode);

  /// Dedication slide text — ALWAYS kept strictly in English regardless of UI language.
  static const String dedicationText = 'With love, jellybean';

  String _tr(Map<String, String> map) => map[languageCode] ?? map['en']!;

  // ── Navigation & Shell ──
  String get navDocs => _tr(const {
        'en': 'Docs',
        'fa': 'اسناد (Docs)',
        'ar': 'المستندات',
        'de': 'Dokumente',
        'fr': 'Documents',
        'es': 'Documentos',
        'zh': '文档',
        'ja': '文書',
        'ko': '문서',
        'ru': 'Документы',
      });

  String get navManga => _tr(const {
        'en': 'Manga',
        'fa': 'مانگا (Manga)',
        'ar': 'المانغا',
        'de': 'Manga',
        'fr': 'Manga',
        'es': 'Manga',
        'zh': '漫画',
        'ja': 'マンガ',
        'ko': '만화',
        'ru': 'Манга',
      });

  String get navProviders => _tr(const {
        'en': 'Free Models',
        'fa': 'مدل‌های رایگان',
        'ar': 'النماذج المجانية',
        'de': 'Gratis-Modelle',
        'fr': 'Modèles gratuits',
        'es': 'Modelos gratis',
        'zh': '免费模型',
        'ja': '無料モデル',
        'ko': '무료 모델',
        'ru': 'Бесплатные модели',
      });

  String get errorOccurred => _tr(const {
        'en': 'An unexpected error occurred',
        'fa': 'خطایی در برنامه رخ داد',
        'ar': 'حدث خطأ غير متوقع',
        'de': 'Ein unerwarteter Fehler ist aufgetreten',
        'fr': 'Une erreur inattendue s’est produite',
        'es': 'Ocurrió un error inesperado',
        'zh': '发生意外错误',
        'ja': '予期しないエラーが発生しました',
        'ko': '예기치 않은 오류가 발생했습니다',
        'ru': 'Произошла непредвиденная ошибка',
      });

  String get tryAgain => _tr(const {
        'en': 'Try Again',
        'fa': 'تلاش مجدد',
        'ar': 'إعادة المحاولة',
        'de': 'Erneut versuchen',
        'fr': 'Réessayer',
        'es': 'Reintentar',
        'zh': '重试',
        'ja': '再試行',
        'ko': '다시 시도',
        'ru': 'Повторить',
      });

  // ── Onboarding ──
  String get onboardingChooseLangTitle => _tr(const {
        'en': 'Choose App Language',
        'fa': 'انتخاب زبان برنامه',
        'ar': 'اختر لغة التطبيق',
        'de': 'App-Sprache wählen',
        'fr': 'Choisir la langue de l’application',
        'es': 'Elige el idioma de la aplicación',
        'zh': '选择应用语言',
        'ja': 'アプリの言語を選択',
        'ko': '앱 언어 선택',
        'ru': 'Выберите язык приложения',
      });

  String get onboardingChooseLangSubtitle => _tr(const {
        'en': 'Select your preferred interface language. You can change it anytime in Settings.',
        'fa': 'زبان رابط کاربری را انتخاب کنید. هر زمان از بخش تنظیمات قابل تغییر است.',
        'ar': 'اختر لغة الواجهة المفضلة. يمكنك تغييرها في أي وقت من الإعدادات.',
        'de': 'Wähle deine bevorzugte Sprache. Du kannst sie jederzeit in den Einstellungen ändern.',
        'fr': 'Sélectionnez la langue de l’interface. Modifiable à tout moment dans les paramètres.',
        'es': 'Selecciona el idioma de la interfaz. Puedes cambiarlo cuando quieras en Ajustes.',
        'zh': '选择界面语言，之后可随时在设置中更改。',
        'ja': '表示言語を選択してください。設定からいつでも変更できます。',
        'ko': '앱 인터페이스 언어를 선택하세요. 설정에서 언제든 변경할 수 있습니다.',
        'ru': 'Выберите язык интерфейса. Его можно изменить в настройках в любое время.',
      });

  String get continueBtn => _tr(const {
        'en': 'Continue',
        'fa': 'ادامه',
        'ar': 'متابعة',
        'de': 'Weiter',
        'fr': 'Continuer',
        'es': 'Continuar',
        'zh': '继续',
        'ja': '次へ',
        'ko': '계속',
        'ru': 'Продолжить',
      });

  String get nextBtn => _tr(const {
        'en': 'Next',
        'fa': 'بعدی',
        'ar': 'التالي',
        'de': 'Weiter',
        'fr': 'Suivant',
        'es': 'Siguiente',
        'zh': '下一步',
        'ja': '次へ',
        'ko': '다음',
        'ru': 'Далее',
      });

  String get backBtn => _tr(const {
        'en': 'Back',
        'fa': 'قبلی',
        'ar': 'رجوع',
        'de': 'Zurück',
        'fr': 'Retour',
        'es': 'Atrás',
        'zh': '上一步',
        'ja': '戻る',
        'ko': '이전',
        'ru': 'Назад',
      });

  String get skipBtn => _tr(const {
        'en': 'Skip',
        'fa': 'رد شدن',
        'ar': 'تخطي',
        'de': 'Überspringen',
        'fr': 'Passer',
        'es': 'Omitir',
        'zh': '跳过',
        'ja': 'スキップ',
        'ko': '건너뛰기',
        'ru': 'Пропустить',
      });

  String get getStartedBtn => _tr(const {
        'en': 'Get Started',
        'fa': 'شروع',
        'ar': 'ابدأ الآن',
        'de': 'Loslegen',
        'fr': 'Commencer',
        'es': 'Empezar',
        'zh': '开始使用',
        'ja': 'はじめる',
        'ko': '시작하기',
        'ru': 'Начать',
      });

  String get slide1Title => _tr(const {
        'en': 'Document & Subtitle Studio',
        'fa': 'استودیو اسناد و زیرنویس',
        'ar': 'استوديو المستندات والترجمة',
        'de': 'Dokument- & Untertitel-Studio',
        'fr': 'Studio Documents & Sous-titres',
        'es': 'Estudio de Documentos y Subtítulos',
        'zh': '文档与字幕工作室',
        'ja': '文書・字幕スタジオ',
        'ko': '문서 및 자막 스튜디오',
        'ru': 'Студия документов и субтитров',
      });

  String get slide1Body => _tr(const {
        'en': 'Translate books, documents, and subtitles into 8 print-grade formats (PDF, EPUB, DOCX, HTML, TXT, MD, SRT, VTT) with smart Vision OCR for scanned PDFs.',
        'fa': 'ترجمه کتاب‌ها، اسناد و زیرنویس با خروجی در ۸ فرمت استاندارد چاپی و دیجیتال، فهرست خودکار دوگذری، پاورقی واقعی و OCR هوشمند برای PDFهای اسکن‌شده.',
        'ar': 'ترجمة الكتب والمستندات والترجمات بثماني صيغ احترافية للطباعة والنشر مع ميزة OCR الذكية لملفات PDF الممسوحة ضوئياً.',
        'de': 'Übersetze Bücher, Dokumente und Untertitel in 8 druckreife Formate (PDF, EPUB, DOCX, HTML, TXT, MD, SRT, VTT) mit smarter Vision-OCR für gescannte PDFs.',
        'fr': 'Traduisez livres, documents et sous-titres vers 8 formats prêts pour l’impression avec OCR Vision intelligent pour les PDF numérisés.',
        'es': 'Traduce libros, documentos y subtítulos en 8 formatos editoriales con OCR por visión inteligente para PDFs escaneados.',
        'zh': '支持 8 种出版级导出格式（PDF、EPUB、DOCX、HTML、TXT、MD、SRT、VTT），内置智能视觉 OCR 识别扫描版 PDF。',
        'ja': '書籍・文書・字幕を8つの出力形式に翻訳。スキャンPDF向けのスマートVision OCRと印刷品質の自動組版に対応。',
        'ko': '책, 문서, 자막을 8가지 출판급 형식으로 번역하고 스캔된 PDF도 스마트 Vision OCR로 정확하게 추출합니다.',
        'ru': 'Переводите книги, документы и субтитры в 8 форматов (PDF, EPUB, DOCX, HTML, TXT, MD, SRT, VTT) с умным Vision OCR для сканов.',
      });

  String get slide2Title => _tr(const {
        'en': 'Manga & Comic Studio',
        'fa': 'استودیو مانگا و کمیک',
        'ar': 'استوديو المانغا والقصص المصورة',
        'de': 'Manga- & Comic-Studio',
        'fr': 'Studio Manga & BD',
        'es': 'Estudio de Manga y Cómics',
        'zh': '漫画与条漫工作室',
        'ja': 'マンガ・コミックスタジオ',
        'ko': '만화 & 코믹 스튜디오',
        'ru': 'Студия манги и комиксов',
      });

  String get slide2Body => _tr(const {
        'en': 'Automatic speech-balloon and SFX detection, smart bubble cleaning with optional AI inpainting, and crisp readable typesetting.',
        'fa': 'تشخیص خودکار حباب‌های گفتگو و افکت‌های صوتی، پاک‌سازی هوشمند و بازسازی اختیاری تصویر با حروف‌چینی خوانا.',
        'ar': 'اكتشاف تلقائي لفقاعات الحوار والمؤثرات الصوتية وتنظيف ذكي للخلفية مع تنضيد احترافي مقروء.',
        'de': 'Automatische Sprechblasen- und SFX-Erkennung, saubere Bereinigung mit optionalem KI-Inpainting und klarer Schriftsatz.',
        'fr': 'Détection automatique des bulles et SFX, nettoyage intelligent avec inpainting IA optionnel et typographie lisible.',
        'es': 'Detección automática de globos y SFX, limpieza inteligente con inpainting IA opcional y tipografía nítida.',
        'zh': '自动识别对话气泡与拟声词，智能擦除并支持可选 AI 修复与清晰排版。',
        'ja': 'フキダシや効果音を自動検出し、スマートな背景消去・AI補完ときれいな写植を行います。',
        'ko': '말풍선과 효과음 자동 감지, 스마트 배경 정리 및 선택적 AI 인페인팅과 깔끔한 식자를 지원합니다.',
        'ru': 'Автопоиск баллонов и звуковых эффектов, умная очистка и опциональный AI-инпейнтинг с аккуратной вёрсткой.',
      });

  String get slide3Title => _tr(const {
        'en': 'BYOK & Local Privacy',
        'fa': 'حریم خصوصی کامل (BYOK)',
        'ar': 'الخصوصية والمفتاح الخاص (BYOK)',
        'de': 'BYOK & Lokaler Datenschutz',
        'fr': 'BYOK & Confidentialité locale',
        'es': 'BYOK y Privacidad Local',
        'zh': '自带密钥与本地隐私',
        'ja': 'BYOK・完全ローカルプライバシー',
        'ko': 'BYOK 및 로컬 개인정보 보호',
        'ru': 'BYOK и локальная приватность',
      });

  String get slide3Body => _tr(const {
        'en': 'Bring your own API key (Gemini, OpenRouter, Groq, and more) or use free translation mode. All keys and progress stay strictly on your device.',
        'fa': 'کلید API خودتان را وارد کنید یا از حالت رایگان استفاده نمایید. تمام کلیدها، پرامپت‌ها و پیشرفت ترجمه فقط روی دستگاه شما ذخیره می‌شوند.',
        'ar': 'استخدم مفتاح API الخاص بك أو الوضع المجاني. تبقى جميع مفاتيحك وتقدمك محفوظة محلياً على جهازك فقط.',
        'de': 'Nutze deinen eigenen API-Schlüssel (Gemini, OpenRouter, Groq usw.) oder den Gratis-Modus. Alle Schlüssel bleiben lokal auf deinem Gerät.',
        'fr': 'Utilisez votre propre clé API ou le mode gratuit. Vos clés et votre progression restent strictement sur votre appareil.',
        'es': 'Usa tu propia clave API o el modo gratuito. Todas tus claves y avances permanecen estrictamente en tu dispositivo.',
        'zh': '支持自带 API 密钥或免费翻译模式。所有密钥、提示词与进度仅保存在您的设备本地。',
        'ja': 'ご自身のAPIキーまたは無料モードを利用可能。すべてのキーや進捗は端末内にのみ安全に保存されます。',
        'ko': '본인의 API 키를 사용하거나 무료 번역 모드를 이용하세요. 모든 키와 진행 상태는 기기 내부에만 저장됩니다.',
        'ru': 'Используйте свой API-ключ или бесплатный режим. Все ключи и прогресс хранятся исключительно на вашем устройстве.',
      });

  // ── Settings ──
  String get settingsTitle => _tr(const {
        'en': 'Settings',
        'fa': 'تنظیمات',
        'ar': 'الإعدادات',
        'de': 'Einstellungen',
        'fr': 'Paramètres',
        'es': 'Ajustes',
        'zh': '设置',
        'ja': '設定',
        'ko': '설정',
        'ru': 'Настройки',
      });

  String get appLanguageTitle => _tr(const {
        'en': 'App Language',
        'fa': 'زبان برنامه',
        'ar': 'لغة التطبيق',
        'de': 'App-Sprache',
        'fr': 'Langue de l’application',
        'es': 'Idioma de la aplicación',
        'zh': '应用语言',
        'ja': 'アプリの言語',
        'ko': '앱 언어',
        'ru': 'Язык приложения',
      });

  String get appLanguageSubtitle => _tr(const {
        'en': 'Changes interface text and layout direction without resetting keys or progress.',
        'fa': 'زبان و جهت چیدمان برنامه را بدون حذف کلیدها و پیشرفت ترجمه تغییر می‌دهد.',
        'ar': 'يغيّر لغة الواجهة واتجاهها دون مسح المفاتيح أو تقدم الترجمة.',
        'de': 'Ändert Sprache und Leserichtung, ohne Schlüssel oder Fortschritt zu verlieren.',
        'fr': 'Modifie la langue et le sens d’affichage sans effacer clés ni progression.',
        'es': 'Cambia el idioma y la dirección sin perder tus claves ni tu progreso.',
        'zh': '更改界面语言与排版方向，不会丢失 API 密钥或翻译进度。',
        'ja': 'APIキーや翻訳の進捗を保持したまま表示言語とレイアウト方向を変更します。',
        'ko': 'API 키나 번역 진행 상태를 유지한 채 앱 언어와 방향을 변경합니다.',
        'ru': 'Меняет язык и направление интерфейса без потери ключей и прогресса.',
      });

  String get exportFolderTitle => _tr(const {
        'en': 'Export Output Folder',
        'fa': 'مسیر ذخیره فایل‌های خروجی',
        'ar': 'مجلد حفظ الملفات المُصدَّرة',
        'de': 'Ausgabeordner für Exporte',
        'fr': 'Dossier d’exportation',
        'es': 'Carpeta de exportación',
        'zh': '导出保存目录',
        'ja': 'エクスポート保存先フォルダ',
        'ko': '내보내기 저장 폴더',
        'ru': 'Папка для экспорта',
      });

  String get changeExportFolder => _tr(const {
        'en': 'Change Export Folder',
        'fa': 'تغییر پوشه ذخیره',
        'ar': 'تغيير مجلد الحفظ',
        'de': 'Ordner ändern',
        'fr': 'Changer le dossier',
        'es': 'Cambiar carpeta',
        'zh': '更改保存目录',
        'ja': '保存先を変更',
        'ko': '저장 폴더 변경',
        'ru': 'Выбрать папку',
      });

  String get defaultBtn => _tr(const {
        'en': 'Default',
        'fa': 'پیش‌فرض',
        'ar': 'افتراضي',
        'de': 'Standard',
        'fr': 'Par défaut',
        'es': 'Predeterminado',
        'zh': '默认',
        'ja': 'デフォルト',
        'ko': '기본값',
        'ru': 'По умолчанию',
      });

  String get defaultFolderResetMsg => _tr(const {
        'en': 'Reset to default Download/HailMary_Translations folder.',
        'fa': 'مسیر پیش‌فرض Download/HailMary_Translations بازنشانی شد.',
        'ar': 'تمت استعادة المجلد الافتراضي Download/HailMary_Translations.',
        'de': 'Auf Standardordner Download/HailMary_Translations zurückgesetzt.',
        'fr': 'Réinitialisé vers Download/HailMary_Translations.',
        'es': 'Restablecido a Download/HailMary_Translations.',
        'zh': '已重置为默认目录 Download/HailMary_Translations。',
        'ja': 'デフォルトの Download/HailMary_Translations にリセットしました。',
        'ko': '기본 폴더 Download/HailMary_Translations로 재설정되었습니다.',
        'ru': 'Сброшено на папку Download/HailMary_Translations.',
      });

  String get pickFolderDialogTitle => _tr(const {
        'en': 'Select Export Output Folder',
        'fa': 'انتخاب پوشه ذخیره فایل‌های خروجی',
        'ar': 'اختر مجلد حفظ الملفات',
        'de': 'Ausgabeordner auswählen',
        'fr': 'Sélectionner le dossier d’export',
        'es': 'Seleccionar carpeta de salida',
        'zh': '选择导出目录',
        'ja': '保存先フォルダを選択',
        'ko': '내보내기 폴더 선택',
        'ru': 'Выберите папку экспорта',
      });

  String get exportFolderSetPrefix => _tr(const {
        'en': 'Export folder set:',
        'fa': 'پوشه خروجی تنظیم شد:',
        'ar': 'تم تعيين مجلد التصدير:',
        'de': 'Ausgabeordner festgelegt:',
        'fr': 'Dossier d’export défini :',
        'es': 'Carpeta de exportación:',
        'zh': '已设置导出目录：',
        'ja': '保存先を設定しました:',
        'ko': '내보내기 폴더 설정됨:',
        'ru': 'Папка экспорта задана:',
      });

  String get exportFolderErrorPrefix => _tr(const {
        'en': 'Failed to select folder:',
        'fa': 'خطا در انتخاب پوشه:',
        'ar': 'تعذر اختيار المجلد:',
        'de': 'Ordnerauswahl fehlgeschlagen:',
        'fr': 'Erreur de sélection du dossier :',
        'es': 'Error al elegir carpeta:',
        'zh': '选择目录失败：',
        'ja': 'フォルダの選択に失敗しました:',
        'ko': '폴더 선택 오류:',
        'ru': 'Ошибка выбора папки:',
      });

  String get themeTitle => _tr(const {
        'en': 'Appearance (Theme)',
        'fa': 'ظاهر برنامه (Theme)',
        'ar': 'المظهر (Theme)',
        'de': 'Erscheinungsbild (Theme)',
        'fr': 'Apparence (Thème)',
        'es': 'Apariencia (Tema)',
        'zh': '界面主题 (Theme)',
        'ja': '外観 (テーマ)',
        'ko': '테마 (Theme)',
        'ru': 'Оформление (Тема)',
      });

  String get themeSystem => _tr(const {
        'en': 'System',
        'fa': 'سیستم',
        'ar': 'النظام',
        'de': 'System',
        'fr': 'Système',
        'es': 'Sistema',
        'zh': '跟随系统',
        'ja': 'システム',
        'ko': '시스템',
        'ru': 'Системная',
      });

  String get themeDark => _tr(const {
        'en': 'Dark',
        'fa': 'تیره',
        'ar': 'داكن',
        'de': 'Dunkel',
        'fr': 'Sombre',
        'es': 'Oscuro',
        'zh': '深色',
        'ja': 'ダーク',
        'ko': '다크',
        'ru': 'Тёмная',
      });

  String get themeLight => _tr(const {
        'en': 'Light',
        'fa': 'روشن',
        'ar': 'فاتح',
        'de': 'Hell',
        'fr': 'Clair',
        'es': 'Claro',
        'zh': '浅色',
        'ja': 'ライト',
        'ko': '라이트',
        'ru': 'Светлая',
      });

  String get settingsTooltip => _tr(const {
        'en': 'Settings',
        'fa': 'تنظیمات پوشه خروجی، زبان و تم',
        'ar': 'الإعدادات',
        'de': 'Einstellungen',
        'fr': 'Paramètres',
        'es': 'Ajustes',
        'zh': '设置',
        'ja': '設定',
        'ko': '설정',
        'ru': 'Настройки',
      });

  // ── Docs Studio Screen ──
  String get docsScreenTitle => _tr(const {
        'en': 'Document & Subtitle Studio',
        'fa': 'ترجمه اسناد و زیرنویس',
        'ar': 'ترجمة المستندات والترجمات',
        'de': 'Dokument- & Untertitel-Studio',
        'fr': 'Traduction Documents & Sous-titres',
        'es': 'Traducción de Documentos y Subtítulos',
        'zh': '文档与字幕翻译',
        'ja': '文書・字幕翻訳',
        'ko': '문서 및 자막 번역',
        'ru': 'Перевод документов и субтитров',
      });

  String get newDocumentTooltip => _tr(const {
        'en': 'New document',
        'fa': 'سند جدید',
        'ar': 'مستند جديد',
        'de': 'Neues Dokument',
        'fr': 'Nouveau document',
        'es': 'Nuevo documento',
        'zh': '新建文档',
        'ja': '新しい文書',
        'ko': '새 문서',
        'ru': 'Новый документ',
      });

  String get resumeSavedTitle => _tr(const {
        'en': 'Resume Saved Translation',
        'fa': 'ادامه ترجمه ذخیره‌شده',
        'ar': 'استئناف الترجمة المحفوظة',
        'de': 'Gespeicherte Übersetzung fortsetzen',
        'fr': 'Reprendre la traduction sauvegardée',
        'es': 'Reanudar traducción guardada',
        'zh': '继续已保存的翻译',
        'ja': '保存された翻訳を再開',
        'ko': '저장된 번역 이어하기',
        'ru': 'Продолжить сохранённый перевод',
      });

  String get translationEngineTitle => _tr(const {
        'en': 'Translation Engine',
        'fa': 'موتور ترجمه',
        'ar': 'محرك الترجمة',
        'de': 'Übersetzungs-Engine',
        'fr': 'Moteur de traduction',
        'es': 'Motor de traducción',
        'zh': '翻译引擎',
        'ja': '翻訳エンジン',
        'ko': '번역 엔진',
        'ru': 'Движок перевода',
      });

  String get googleTranslateFree => _tr(const {
        'en': '🌐 Google Translate (Free)',
        'fa': '🌐 گوگل ترنسلیت (رایگان)',
        'ar': '🌐 ترجمة جوجل (مجاني)',
        'de': '🌐 Google Übersetzer (Gratis)',
        'fr': '🌐 Google Traduction (Gratuit)',
        'es': '🌐 Traductor de Google (Gratis)',
        'zh': '🌐 Google 翻译（免费）',
        'ja': '🌐 Google 翻訳（無料）',
        'ko': '🌐 Google 번역 (무료)',
        'ru': '🌐 Google Переводчик (Бесплатно)',
      });

  String get aiApiKeyMode => _tr(const {
        'en': '🤖 AI API Key (BYOK)',
        'fa': '🤖 کلید هوش مصنوعی (AI API)',
        'ar': '🤖 مفتاح الذكاء الاصطناعي (AI API)',
        'de': '🤖 KI-API-Schlüssel (BYOK)',
        'fr': '🤖 Clé API IA (BYOK)',
        'es': '🤖 Clave API de IA (BYOK)',
        'zh': '🤖 AI API 密钥 (BYOK)',
        'ja': '🤖 AI API キー (BYOK)',
        'ko': '🤖 AI API 키 (BYOK)',
        'ru': '🤖 AI API ключ (BYOK)',
      });

  String get providerLabel => _tr(const {
        'en': 'Provider',
        'fa': 'ارائه‌دهنده (Provider)',
        'ar': 'المزود (Provider)',
        'de': 'Anbieter (Provider)',
        'fr': 'Fournisseur',
        'es': 'Proveedor',
        'zh': '服务商 (Provider)',
        'ja': 'プロバイダー',
        'ko': '제공자 (Provider)',
        'ru': 'Провайдер',
      });

  String get modelsBtn => _tr(const {
        'en': 'Models',
        'fa': 'مدل‌ها',
        'ar': 'النماذج',
        'de': 'Modelle',
        'fr': 'Modèles',
        'es': 'Modelos',
        'zh': '模型',
        'ja': 'モデル',
        'ko': '모델',
        'ru': 'Модели',
      });

  String get customPromptToggle => _tr(const {
        'en': 'Custom Instructions (Prompt)',
        'fa': 'دستورالعمل دلخواه (Custom Prompt)',
        'ar': 'تعليمات مخصصة (Prompt)',
        'de': 'Benutzerdefinierter Prompt',
        'fr': 'Instructions personnalisées',
        'es': 'Instrucciones personalizadas',
        'zh': '自定义提示词 (Prompt)',
        'ja': 'カスタムプロンプト',
        'ko': '사용자 지정 프롬프트',
        'ru': 'Свой промпт (Custom Prompt)',
      });

  String get sourceLangLabel => _tr(const {
        'en': 'Source Language',
        'fa': 'زبان مبدا',
        'ar': 'لغة المصدر',
        'de': 'Quellsprache',
        'fr': 'Langue source',
        'es': 'Idioma de origen',
        'zh': '源语言',
        'ja': '翻訳元の言語',
        'ko': '원본 언어',
        'ru': 'Исходный язык',
      });

  String get targetLangLabel => _tr(const {
        'en': 'Target Language',
        'fa': 'زبان مقصد',
        'ar': 'لغة الهدف',
        'de': 'Zielsprache',
        'fr': 'Langue cible',
        'es': 'Idioma de destino',
        'zh': '目标语言',
        'ja': '翻訳先の言語',
        'ko': '대상 언어',
        'ru': 'Язык перевода',
      });

  String get bookCreditsTitle => _tr(const {
        'en': 'Optional Book Credits / Cover Info',
        'fa': 'مشخصات اختیاری کتاب / جلد',
        'ar': 'بيانات الكتاب والغلاف الاختيارية',
        'de': 'Optionale Buch- & Cover-Angaben',
        'fr': 'Crédits et couverture (optionnel)',
        'es': 'Créditos y portada (opcional)',
        'zh': '可选书籍与封面信息',
        'ja': '書籍・表紙クレジット（任意）',
        'ko': '선택적 책 / 표지 정보',
        'ru': 'Метаданные книги (необязательно)',
      });

  String get importFileTitle => _tr(const {
        'en': 'Select Document or Subtitle File',
        'fa': 'انتخاب فایل سند یا زیرنویس',
        'ar': 'اختر ملف مستند أو ترجمة',
        'de': 'Dokument oder Untertitel wählen',
        'fr': 'Sélectionner un document ou sous-titre',
        'es': 'Seleccionar documento o subtítulo',
        'zh': '选择文档或字幕文件',
        'ja': '文書または字幕ファイルを選択',
        'ko': '문서 또는 자막 파일 선택',
        'ru': 'Выберите документ или субтитры',
      });

  String get pickFileBtn => _tr(const {
        'en': 'Choose File',
        'fa': 'انتخاب فایل',
        'ar': 'اختيار ملف',
        'de': 'Datei wählen',
        'fr': 'Choisir un fichier',
        'es': 'Elegir archivo',
        'zh': '选择文件',
        'ja': 'ファイルを選択',
        'ko': '파일 선택',
        'ru': 'Выбрать файл',
      });

  String get readingFileBtn => _tr(const {
        'en': 'Reading file...',
        'fa': 'در حال خواندن فایل...',
        'ar': 'جارٍ قراءة الملف...',
        'de': 'Datei wird gelesen...',
        'fr': 'Lecture du fichier...',
        'es': 'Leyendo archivo...',
        'zh': '正在读取文件...',
        'ja': 'ファイルを読み込み中...',
        'ko': '파일 읽는 중...',
        'ru': 'Чтение файла...',
      });

  String get changeFileBtn => _tr(const {
        'en': 'Change',
        'fa': 'تغییر فایل',
        'ar': 'تغيير',
        'de': 'Ändern',
        'fr': 'Changer',
        'es': 'Cambiar',
        'zh': '更换文件',
        'ja': '変更',
        'ko': '변경',
        'ru': 'Сменить',
      });

  String get startTranslationBtn => _tr(const {
        'en': 'Start Translation',
        'fa': 'شروع ترجمه',
        'ar': 'بدء الترجمة',
        'de': 'Übersetzung starten',
        'fr': 'Démarrer la traduction',
        'es': 'Iniciar traducción',
        'zh': '开始翻译',
        'ja': '翻訳を開始',
        'ko': '번역 시작',
        'ru': 'Начать перевод',
      });

  String get retranslateBtn => _tr(const {
        'en': 'Translate Again',
        'fa': 'ترجمه مجدد',
        'ar': 'إعادة الترجمة',
        'de': 'Erneut übersetzen',
        'fr': 'Traduire à nouveau',
        'es': 'Traducir de nuevo',
        'zh': '重新翻译',
        'ja': '再翻訳',
        'ko': '다시 번역',
        'ru': 'Перевести снова',
      });

  String get cancelStopBtn => _tr(const {
        'en': 'Stop & Save Progress',
        'fa': 'توقف / ذخیره و خروج (Cancel)',
        'ar': 'إيقاف وحفظ التقدم',
        'de': 'Stopp & Fortschritt speichern',
        'fr': 'Arrêter et sauvegarder',
        'es': 'Detener y guardar',
        'zh': '停止并保存进度',
        'ja': '停止して進捗を保存',
        'ko': '중지 및 진행 저장',
        'ru': 'Остановить и сохранить',
      });

  String get exportTitle => _tr(const {
        'en': 'Save & Export (Download/HailMary_Translations)',
        'fa': 'ذخیره و خروجی (Download/HailMary_Translations)',
        'ar': 'الحفظ والتصدير (Download/HailMary_Translations)',
        'de': 'Speichern & Export (Download/HailMary_Translations)',
        'fr': 'Enregistrer & Exporter (Download/HailMary_Translations)',
        'es': 'Guardar y Exportar (Download/HailMary_Translations)',
        'zh': '保存与导出 (Download/HailMary_Translations)',
        'ja': '保存・エクスポート (Download/HailMary_Translations)',
        'ko': '저장 및 내보내기 (Download/HailMary_Translations)',
        'ru': 'Сохранение и экспорт (Download/HailMary_Translations)',
      });

  String get shareBtn => _tr(const {
        'en': 'Share',
        'fa': 'اشتراک‌گذاری (Share)',
        'ar': 'مشاركة',
        'de': 'Teilen',
        'fr': 'Partager',
        'es': 'Compartir',
        'zh': '分享',
        'ja': '共有',
        'ko': '공유',
        'ru': 'Поделиться',
      });

  String get otherFormatsLabel => _tr(const {
        'en': 'Export in other formats:',
        'fa': 'ذخیره با فرمت‌های دیگر:',
        'ar': 'تصدير بصيغ أخرى:',
        'de': 'In anderen Formaten speichern:',
        'fr': 'Exporter dans d’autres formats :',
        'es': 'Exportar en otros formatos:',
        'zh': '导出为其他格式：',
        'ja': '他の形式で保存:',
        'ko': '다른 형식으로 저장:',
        'ru': 'Сохранить в других форматах:',
      });

  String get livePreviewTitle => _tr(const {
        'en': 'Live Translation Preview',
        'fa': 'پیش‌نمایش زنده ترجمه',
        'ar': 'معاينة الترجمة المباشرة',
        'de': 'Live-Vorschau der Übersetzung',
        'fr': 'Aperçu en direct',
        'es': 'Vista previa en vivo',
        'zh': '实时翻译预览',
        'ja': 'ライブ翻訳プレビュー',
        'ko': '실시간 번역 미리보기',
        'ru': 'Предпросмотр перевода',
      });

  // ── Manga Screen ──
  String get mangaScreenTitle => _tr(const {
        'en': 'Manga & Comic Studio',
        'fa': 'استودیو مانگا و کمیک',
        'ar': 'استوديو المانغا والقصص المصورة',
        'de': 'Manga- & Comic-Studio',
        'fr': 'Studio Manga & BD',
        'es': 'Estudio de Manga y Cómics',
        'zh': '漫画与条漫工作室',
        'ja': 'マンガ・コミックスタジオ',
        'ko': '만화 & 코믹 스튜디오',
        'ru': 'Студия манги и комиксов',
      });

  String get startMangaBtn => _tr(const {
        'en': 'Start Manga Translation',
        'fa': 'شروع ترجمه مانگا',
        'ar': 'بدء ترجمة المانغا',
        'de': 'Manga-Übersetzung starten',
        'fr': 'Traduire le manga',
        'es': 'Iniciar traducción de manga',
        'zh': '开始翻译漫画',
        'ja': 'マンガ翻訳を開始',
        'ko': '만화 번역 시작',
        'ru': 'Начать перевод манги',
      });

  String get processingBtn => _tr(const {
        'en': 'Processing...',
        'fa': 'در حال پردازش...',
        'ar': 'جارٍ المعالجة...',
        'de': 'Verarbeitung...',
        'fr': 'Traitement...',
        'es': 'Procesando...',
        'zh': '处理中...',
        'ja': '処理中...',
        'ko': '처리 중...',
        'ru': 'Обработка...',
      });

  String get importMangaPagesBtn => _tr(const {
        'en': 'Select Images, CBZ/ZIP, or PDF',
        'fa': 'انتخاب تصاویر، CBZ/ZIP یا PDF',
        'ar': 'اختر صوراً أو CBZ/ZIP أو PDF',
        'de': 'Bilder, CBZ/ZIP oder PDF wählen',
        'fr': 'Choisir images, CBZ/ZIP ou PDF',
        'es': 'Elegir imágenes, CBZ/ZIP o PDF',
        'zh': '选择图片、CBZ/ZIP 或 PDF',
        'ja': '画像・CBZ/ZIP・PDFを選択',
        'ko': '이미지, CBZ/ZIP 또는 PDF 선택',
        'ru': 'Выбрать изображения, CBZ/ZIP или PDF',
      });

  String get setupMangaVisionBtn => _tr(const {
        'en': 'Configure Vision API Key & Model',
        'fa': 'تنظیم کلید و مدل Vision',
        'ar': 'إعداد مفتاح ونموذج Vision',
        'de': 'Vision-API-Schlüssel & Modell',
        'fr': 'Configurer clé & modèle Vision',
        'es': 'Configurar clave y modelo Vision',
        'zh': '配置 Vision API 密钥与模型',
        'ja': 'Vision APIキー・モデル設定',
        'ko': 'Vision API 키 및 모델 설정',
        'ru': 'Настроить Vision API и модель',
      });

  String get exportBtn => _tr(const {
        'en': 'Export',
        'fa': 'خروجی',
        'ar': 'تصدير',
        'de': 'Export',
        'fr': 'Exporter',
        'es': 'Exportar',
        'zh': '导出',
        'ja': '出力',
        'ko': '내보내기',
        'ru': 'Экспорт',
      });

  // ── Providers Screen ──
  String get providersScreenTitle => _tr(const {
        'en': 'Live Free Models',
        'fa': 'مدل‌های رایگان (زنده)',
        'ar': 'النماذج المجانية المباشرة',
        'de': 'Live Gratis-Modelle',
        'fr': 'Modèles gratuits en direct',
        'es': 'Modelos gratuitos en vivo',
        'zh': '实时免费模型',
        'ja': 'ライブ無料モデル一覧',
        'ko': '실시간 무료 모델',
        'ru': 'Бесплатные модели (онлайн)',
      });

  String get findFreeModelsBtn => _tr(const {
        'en': 'Find Live Models',
        'fa': 'پیدا کردن مدل‌های رایگان',
        'ar': 'جلب النماذج المباشرة',
        'de': 'Live-Modelle laden',
        'fr': 'Charger les modèles',
        'es': 'Buscar modelos',
        'zh': '获取实时模型列表',
        'ja': '利用可能なモデルを取得',
        'ko': '실시간 모델 불러오기',
        'ru': 'Найти доступные модели',
      });

  String get fetchingModelsBtn => _tr(const {
        'en': 'Fetching live models...',
        'fa': 'در حال دریافت لیست زنده...',
        'ar': 'جارٍ جلب النماذج...',
        'de': 'Modelle werden geladen...',
        'fr': 'Chargement des modèles...',
        'es': 'Cargando modelos...',
        'zh': '正在获取模型列表...',
        'ja': 'モデルを取得中...',
        'ko': '모델 목록 불러오는 중...',
        'ru': 'Загрузка списка моделей...',
      });

  String get cancelBtn => _tr(const {
        'en': 'Cancel',
        'fa': 'لغو',
        'ar': 'إلغاء',
        'de': 'Abbrechen',
        'fr': 'Annuler',
        'es': 'Cancelar',
        'zh': '取消',
        'ja': 'キャンセル',
        'ko': '취소',
        'ru': 'Отмена',
      });

  String get useInDocsBtn => _tr(const {
        'en': 'Use in Docs',
        'fa': 'استفاده در اسناد',
        'ar': 'استخدام في المستندات',
        'de': 'Für Dokumente',
        'fr': 'Utiliser (Docs)',
        'es': 'Usar en Docs',
        'zh': '用于文档',
        'ja': '文書で使用',
        'ko': '문서에 적용',
        'ru': 'Для документов',
      });

  String get useInMangaBtn => _tr(const {
        'en': 'Use in Manga',
        'fa': 'استفاده در مانگا',
        'ar': 'استخدام في المانغا',
        'de': 'Für Manga',
        'fr': 'Utiliser (Manga)',
        'es': 'Usar en Manga',
        'zh': '用于漫画',
        'ja': 'マンガで使用',
        'ko': '만화에 적용',
        'ru': 'Для манги',
      });

  // ── Common Buttons & File Dialogs ──
  String get closeBtn => _tr(const {
        'en': 'Close',
        'fa': 'بستن',
        'ar': 'إغلاق',
        'de': 'Schließen',
        'fr': 'Fermer',
        'es': 'Cerrar',
        'zh': '关闭',
        'ja': '閉じる',
        'ko': '닫기',
        'ru': 'Закрыть',
      });

  String get openBtn => _tr(const {
        'en': 'Open',
        'fa': 'باز کردن',
        'ar': 'فتح',
        'de': 'Öffnen',
        'fr': 'Ouvrir',
        'es': 'Abrir',
        'zh': '打开',
        'ja': '開く',
        'ko': '열기',
        'ru': 'Открыть',
      });

  String get saveBtn => _tr(const {
        'en': 'Save Settings',
        'fa': 'ذخیره تنظیمات',
        'ar': 'حفظ الإعدادات',
        'de': 'Einstellungen speichern',
        'fr': 'Enregistrer',
        'es': 'Guardar ajustes',
        'zh': '保存设置',
        'ja': '設定を保存',
        'ko': '설정 저장',
        'ru': 'Сохранить настройки',
      });

  String get understoodBtn => _tr(const {
        'en': 'Got it',
        'fa': 'متوجه شدم',
        'ar': 'فهمت',
        'de': 'Verstanden',
        'fr': 'Compris',
        'es': 'Entendido',
        'zh': '知道了',
        'ja': '了解',
        'ko': '확인',
        'ru': 'Понятно',
      });

  String get savedFileDialogTitle => _tr(const {
        'en': 'File Saved Successfully ✅',
        'fa': 'فایل با موفقیت ذخیره شد ✅',
        'ar': 'تم حفظ الملف بنجاح ✅',
        'de': 'Datei erfolgreich gespeichert ✅',
        'fr': 'Fichier enregistré ✅',
        'es': 'Archivo guardado ✅',
        'zh': '文件已保存 ✅',
        'ja': 'ファイルを保存しました ✅',
        'ko': '파일 저장 완료 ✅',
        'ru': 'Файл сохранён ✅',
      });

  String savedFileDetails(String name, String path, String size) => _tr({
        'en': 'Name: $name\nPath: $path\nSize: $size',
        'fa': 'نام: $name\nمسیر: $path\nحجم: $size',
        'ar': 'الاسم: $name\nالمسار: $path\nالحجم: $size',
        'de': 'Name: $name\nPfad: $path\nGröße: $size',
        'fr': 'Nom : $name\nChemin : $path\nTaille : $size',
        'es': 'Nombre: $name\nRuta: $path\nTamaño: $size',
        'zh': '名称：$name\n路径：$path\n大小：$size',
        'ja': '名前: $name\nパス: $path\nサイズ: $size',
        'ko': '이름: $name\n경로: $path\n크기: $size',
        'ru': 'Имя: $name\nПуть: $path\nРазмер: $size',
      });

  String errorOpeningFileMsg(String err) => _tr({
        'en': 'Failed to open file: $err',
        'fa': 'خطا در باز کردن فایل: $err',
        'ar': 'تعذر فتح الملف: $err',
        'de': 'Datei konnte nicht geöffnet werden: $err',
        'fr': 'Impossible d’ouvrir le fichier : $err',
        'es': 'Error al abrir archivo: $err',
        'zh': '打开文件失败：$err',
        'ja': 'ファイルを開けませんでした: $err',
        'ko': '파일 열기 오류: $err',
        'ru': 'Ошибка открытия файла: $err',
      });

  String errorExportMsg(String err) => _tr({
        'en': 'Export failed: $err',
        'fa': 'خطا در خروجی: $err',
        'ar': 'فشل التصدير: $err',
        'de': 'Export fehlgeschlagen: $err',
        'fr': 'Échec de l’export : $err',
        'es': 'Error al exportar: $err',
        'zh': '导出失败：$err',
        'ja': 'エクスポートに失敗しました: $err',
        'ko': '내보내기 오류: $err',
        'ru': 'Ошибка экспорта: $err',
      });

  String errorImportMsg(String err) => _tr({
        'en': 'Import error: $err',
        'fa': 'خطا در ایمپورت: $err',
        'ar': 'خطأ في الاستيراد: $err',
        'de': 'Importfehler: $err',
        'fr': 'Erreur d’import : $err',
        'es': 'Error al importar: $err',
        'zh': '导入失败：$err',
        'ja': 'インポートエラー: $err',
        'ko': '가져오기 오류: $err',
        'ru': 'Ошибка импорта: $err',
      });

  String errorLoadingFileMsg(String err) => _tr({
        'en': 'Failed to load file: $err',
        'fa': 'خطا در بارگذاری فایل: $err',
        'ar': 'تعذر تحميل الملف: $err',
        'de': 'Datei konnte nicht geladen werden: $err',
        'fr': 'Échec du chargement : $err',
        'es': 'Error al cargar archivo: $err',
        'zh': '加载文件失败：$err',
        'ja': 'ファイル読み込みエラー: $err',
        'ko': '파일 불러오기 오류: $err',
        'ru': 'Ошибка загрузки файла: $err',
      });

  String exportBuildingStatus(String fmt) => _tr({
        'en': 'Building ${fmt.toUpperCase()} file...',
        'fa': 'در حال ساخت فایل ${fmt.toUpperCase()}...',
        'ar': 'جارٍ إنشاء ملف ${fmt.toUpperCase()}...',
        'de': '${fmt.toUpperCase()}-Datei wird erstellt...',
        'fr': 'Génération du fichier ${fmt.toUpperCase()}...',
        'es': 'Generando archivo ${fmt.toUpperCase()}...',
        'zh': '正在生成 ${fmt.toUpperCase()} 文件...',
        'ja': '${fmt.toUpperCase()} ファイルを作成中...',
        'ko': '${fmt.toUpperCase()} 파일 생성 중...',
        'ru': 'Создание файла ${fmt.toUpperCase()}...',
      });

  /// Formats integer digits according to active UI locale (`۰–۹` for `fa`, `٠–٩` for `ar`, ASCII `0–9` elsewhere).
  String formatDigits(int value) {
    final ascii = '$value';
    if (languageCode == 'fa') {
      const p = ['۰', '۱', '۲', '۳', '۴', '۵', '۶', '۷', '۸', '۹'];
      return ascii.split('').map((c) => p[int.parse(c)]).join();
    }
    if (languageCode == 'ar') {
      const a = ['٠', '١', '٢', '٣', '٤', '٥', '٦', '٧', '٨', '٩'];
      return ascii.split('').map((c) => a[int.parse(c)]).join();
    }
    return ascii;
  }

  // ── Background Service & Notification Alerts ──
  String get notifProgressTitle => _tr(const {
        'en': 'Holkimanyus • Background Translation',
        'fa': 'Holkimanyus • ترجمه در پس‌زمینه',
        'ar': 'Holkimanyus • الترجمة في الخلفية',
        'de': 'Holkimanyus • Hintergrundübersetzung',
        'fr': 'Holkimanyus • Traduction en arrière-plan',
        'es': 'Holkimanyus • Traducción en segundo plano',
        'zh': 'Holkimanyus • 后台翻译',
        'ja': 'Holkimanyus • バックグラウンド翻訳',
        'ko': 'Holkimanyus • 백그라운드 번역',
        'ru': 'Holkimanyus • Фоновый перевод',
      });

  String notifProgressBlocks(int done, int total, int pct) {
    final d = formatDigits(done);
    final t = formatDigits(total);
    final p = formatDigits(pct);
    return _tr({
      'en': 'Translating: $d / $t ($p%)',
      'fa': 'در حال ترجمه: $d / $t ($p%)',
      'ar': 'جارٍ الترجمة: $d / $t ($p%)',
      'de': 'Übersetze: $d / $t ($p%)',
      'fr': 'Traduction : $d / $t ($p %)',
      'es': 'Traduciendo: $d / $t ($p%)',
      'zh': '正在翻译：$d / $t ($p%)',
      'ja': '翻訳中: $d / $t ($p%)',
      'ko': '번역 중: $d / $t ($p%)',
      'ru': 'Перевод: $d / $t ($p%)',
    });
  }

  String notifProgressBatches(int pct, int batch, int total) {
    final p = formatDigits(pct);
    final b = formatDigits(batch);
    final t = formatDigits(total);
    return _tr({
      'en': 'Translating: $p% — batch $b of $t',
      'fa': 'در حال ترجمه: $p% — بسته $b از $t',
      'ar': 'جارٍ الترجمة: $p% — الدفعة $b من $t',
      'de': 'Übersetze: $p% — Paket $b von $t',
      'fr': 'Traduction : $p % — lot $b sur $t',
      'es': 'Traduciendo: $p% — lote $b de $t',
      'zh': '正在翻译：$p% — 第 $b/$t 批',
      'ja': '翻訳中: $p% — バッチ $b / $t',
      'ko': '번역 중: $p% — 배치 $b/$t',
      'ru': 'Перевод: $p% — пакет $b из $t',
    });
  }

  String notifProgressPct(int pct) {
    final p = formatDigits(pct);
    return _tr({
      'en': 'Translating: $p%',
      'fa': 'در حال ترجمه: $p%',
      'ar': 'جارٍ الترجمة: $p%',
      'de': 'Übersetze: $p%',
      'fr': 'Traduction : $p %',
      'es': 'Traduciendo: $p%',
      'zh': '正在翻译：$p%',
      'ja': '翻訳中: $p%',
      'ko': '번역 중: $p%',
      'ru': 'Перевод: $p%',
    });
  }

  String get notifWaitOverloadTitle => _tr(const {
        'en': 'Holkimanyus • Waiting for busy server...',
        'fa': 'Holkimanyus • انتظار برای خلوت شدن سرور...',
        'ar': 'Holkimanyus • بانتظار خفوت ضغط الخادم...',
        'de': 'Holkimanyus • Warten auf ausgelasteten Server...',
        'fr': 'Holkimanyus • En attente du serveur...',
        'es': 'Holkimanyus • Esperando servidor ocupado...',
        'zh': 'Holkimanyus • 等待繁忙服务器响应...',
        'ja': 'Holkimanyus • サーバー混雑のため待機中...',
        'ko': 'Holkimanyus • 서버 혼잡 대기 중...',
        'ru': 'Holkimanyus • Ожидание ответа сервера...',
      });

  String get notifWaitRateLimitTitle => _tr(const {
        'en': 'Holkimanyus • Temporary rate limit (429)',
        'fa': 'Holkimanyus • محدودیت موقت سرعت (429)',
        'ar': 'Holkimanyus • حد المعدل المؤقت (429)',
        'de': 'Holkimanyus • Temporäres Rate-Limit (429)',
        'fr': 'Holkimanyus • Limite de débit temporaire (429)',
        'es': 'Holkimanyus • Límite temporal de velocidad (429)',
        'zh': 'Holkimanyus • 临时速率限制 (429)',
        'ja': 'Holkimanyus • 一時的なレート制限 (429)',
        'ko': 'Holkimanyus • 일시적 속도 제한 (429)',
        'ru': 'Holkimanyus • Временный лимит запросов (429)',
      });

  String get notifErrorQuotaTitle => _tr(const {
        'en': 'Translation Paused • Quota Exhausted (429)',
        'fa': 'توقف ترجمه • اتمام سهمیه (429)',
        'ar': 'توقفت الترجمة • نفدت الحصة (429)',
        'de': 'Übersetzung pausiert • Kontingent erschöpft (429)',
        'fr': 'Traduction en pause • Quota épuisé (429)',
        'es': 'Traducción pausada • Cuota agotada (429)',
        'zh': '翻译暂停 • 配额已用尽 (429)',
        'ja': '翻訳一時停止 • クォータ上限 (429)',
        'ko': '번역 일시 중지 • 할당량 소진 (429)',
        'ru': 'Перевод приостановлен • Квота исчерпана (429)',
      });

  String get notifErrorOverloadTitle => _tr(const {
        'en': 'Translation Alert • Server Busy / Timeout',
        'fa': 'هشدار ترجمه • شلوغی / خطای سرور',
        'ar': 'تنبيه الترجمة • ازدحام الخادم / مهلة',
        'de': 'Übersetzungshinweis • Server ausgelastet',
        'fr': 'Alerte traduction • Serveur occupé',
        'es': 'Alerta de traducción • Servidor ocupado',
        'zh': '翻译警报 • 服务器繁忙或超时',
        'ja': '翻訳アラート • サーバー混雑/エラー',
        'ko': '번역 알림 • 서버 혼잡/오류',
        'ru': 'Предупреждение • Сервер перегружен',
      });

  String get notifErrorModelTitle => _tr(const {
        'en': 'Translation Paused • Model Error',
        'fa': 'توقف ترجمه • خطای پردازش مدل',
        'ar': 'توقفت الترجمة • خطأ في النموذج',
        'de': 'Übersetzung pausiert • Modellfehler',
        'fr': 'Traduction en pause • Erreur du modèle',
        'es': 'Traducción pausada • Error del modelo',
        'zh': '翻译暂停 • 模型错误',
        'ja': '翻訳一時停止 • モデルエラー',
        'ko': '번역 일시 중지 • 모델 오류',
        'ru': 'Перевод остановлен • Ошибка модели',
      });

  String notifErrorSavedBody(String summary, int done, int total, int pct) {
    final d = formatDigits(done);
    final t = formatDigits(total);
    final p = formatDigits(pct);
    return _tr({
      'en': '$summary • Saved: $d / $t ($p%)',
      'fa': '$summary • پیشرفت ذخیره شد: $d / $t ($p%)',
      'ar': '$summary • تم الحفظ: $d / $t ($p%)',
      'de': '$summary • Gespeichert: $d / $t ($p%)',
      'fr': '$summary • Enregistré : $d / $t ($p %)',
      'es': '$summary • Guardado: $d / $t ($p%)',
      'zh': '$summary • 已保存进度：$d / $t ($p%)',
      'ja': '$summary • 保存済み: $d / $t ($p%)',
      'ko': '$summary • 저장됨: $d / $t ($p%)',
      'ru': '$summary • Сохранено: $d / $t ($p%)',
    });
  }

  String get notifRetryBtn => _tr(const {
        'en': 'Retry',
        'fa': 'تلاش دوباره',
        'ar': 'إعادة المحاولة',
        'de': 'Erneut versuchen',
        'fr': 'Réessayer',
        'es': 'Reintentar',
        'zh': '重试',
        'ja': '再試行',
        'ko': '다시 시도',
        'ru': 'Повторить',
      });

  String get notifSwitchModelBtn => _tr(const {
        'en': 'Switch Model',
        'fa': 'تغییر مدل',
        'ar': 'تغيير النموذج',
        'de': 'Modell wechseln',
        'fr': 'Changer de modèle',
        'es': 'Cambiar modelo',
        'zh': '切换模型',
        'ja': 'モデル変更',
        'ko': '모델 변경',
        'ru': 'Сменить модель',
      });

  String get notifRetryStartingTitle => _tr(const {
        'en': 'Holkimanyus • Retrying...',
        'fa': 'Holkimanyus • در حال تلاش دوباره...',
        'ar': 'Holkimanyus • جارٍ إعادة المحاولة...',
        'de': 'Holkimanyus • Erneuter Versuch...',
        'fr': 'Holkimanyus • Nouvelle tentative...',
        'es': 'Holkimanyus • Reintentando...',
        'zh': 'Holkimanyus • 正在重试...',
        'ja': 'Holkimanyus • 再試行中...',
        'ko': 'Holkimanyus • 재시도 중...',
        'ru': 'Holkimanyus • Повторная попытка...',
      });

  String get notifRetryStartingBody => _tr(const {
        'en': 'Resuming background translation from last saved checkpoint',
        'fa': 'ادامه ترجمه از آخرین قطعه ذخیره‌شده در پس‌زمینه',
        'ar': 'استئناف الترجمة في الخلفية من آخر نقطة حفظ',
        'de': 'Hintergrundübersetzung wird ab dem letzten Speicherpunkt fortgesetzt',
        'fr': 'Reprise de la traduction en arrière-plan au dernier point',
        'es': 'Reanudando traducción desde el último punto guardado',
        'zh': '正在后台从上次保存的断点继续翻译',
        'ja': '保存済みのチェックポイントからバックグラウンド翻訳を再開中',
        'ko': '마지막 저장 지점부터 백그라운드 번역 재개 중',
        'ru': 'Продолжение перевода в фоне с последней сохранённой точки',
      });

  String get notifChannelProgressName => _tr(const {
        'en': 'Translation Progress',
        'fa': 'پیشرفت ترجمه اسناد',
        'ar': 'تقدم الترجمة',
        'de': 'Übersetzungsfortschritt',
        'fr': 'Progression de la traduction',
        'es': 'Progreso de traducción',
        'zh': '翻译进度',
        'ja': '翻訳の進捗',
        'ko': '번역 진행률',
        'ru': 'Прогресс перевода',
      });

  String get notifChannelProgressDesc => _tr(const {
        'en': 'Shows translation progress while running in background or lock screen',
        'fa': 'نمایش پیشرفت ترجمه هنگام کار در پس‌زمینه یا قفل صفحه',
        'ar': 'عرض تقدم الترجمة أثناء التشغيل في الخلفية أو قفل الشاشة',
        'de': 'Zeigt den Fortschritt im Hintergrund oder auf dem Sperrbildschirm',
        'fr': 'Affiche la progression en arrière-plan',
        'es': 'Muestra el progreso en segundo plano o pantalla bloqueada',
        'zh': '在后台或锁屏时显示翻译进度',
        'ja': 'バックグラウンドまたはロック画面中に翻訳進捗を表示します',
        'ko': '백그라운드 또는 잠금 화면에서 번역 진행 상태를 표시합니다',
        'ru': 'Отображает прогресс перевода в фоновом режиме',
      });

  String get notifChannelAlertName => _tr(const {
        'en': 'Translation Alerts & Errors',
        'fa': 'هشدارها و خطای ترجمه',
        'ar': 'تنبيهات وأخطاء الترجمة',
        'de': 'Übersetzungswarnungen & Fehler',
        'fr': 'Alertes et erreurs de traduction',
        'es': 'Alertas y errores de traducción',
        'zh': '翻译警报与错误',
        'ja': '翻訳アラート・エラー',
        'ko': '번역 알림 및 오류',
        'ru': 'Уведомления и ошибки перевода',
      });

  String get notifChannelAlertDesc => _tr(const {
        'en': 'Alerts on server overload or paused jobs with Retry & Switch Model buttons',
        'fa': 'اطلاع‌رسانی فوری شلوغی سرور یا توقف ترجمه با دکمه تلاش دوباره و تغییر مدل',
        'ar': 'تنبيهات توقف الترجمة مع أزرار إعادة المحاولة وتغيير النموذج',
        'de': 'Hinweise bei Serverlast mit Tasten zum Wiederholen & Modellwechsel',
        'fr': 'Alertes avec boutons Réessayer et Changer de modèle',
        'es': 'Alertas con botones para Reintentar o Cambiar modelo',
        'zh': '服务器繁忙或中断提醒，支持重试和切换模型按钮',
        'ja': 'サーバー混雑や停止時に再試行・モデル変更ボタンで通知します',
        'ko': '서버 과부하 또는 일시 중지 시 재시도 및 모델 변경 버튼 알림',
        'ru': 'Оповещения о сбоях с кнопками Повтор и Смена модели',
      });

  // ── Docs Runtime Status ──
  String docsTranslatingAiStatus(String provider, String model) => _tr({
        'en': 'Translating with $provider ($model)...',
        'fa': 'در حال ترجمه با $provider ($model)...',
        'ar': 'جارٍ الترجمة عبر $provider ($model)...',
        'de': 'Übersetze mit $provider ($model)...',
        'fr': 'Traduction avec $provider ($model)...',
        'es': 'Traduciendo con $provider ($model)...',
        'zh': '正在使用 $provider ($model) 翻译...',
        'ja': '$provider ($model) で翻訳中...',
        'ko': '$provider ($model)(으)로 번역 중...',
        'ru': 'Перевод через $provider ($model)...',
      });

  String get docsTranslatingGoogleStatus => _tr(const {
        'en': 'Translating with Google Translate...',
        'fa': 'در حال ترجمه مستقیم با گوگل ترنسلیت...',
        'ar': 'جارٍ الترجمة عبر ترجمة جوجل...',
        'de': 'Übersetze mit Google Übersetzer...',
        'fr': 'Traduction avec Google Traduction...',
        'es': 'Traduciendo con Google Traductor...',
        'zh': '正在使用 Google 翻译...',
        'ja': 'Google 翻訳で翻訳中...',
        'ko': 'Google 번역으로 번역 중...',
        'ru': 'Перевод через Google Переводчик...',
      });

  String docsPausedSavedStatus(int done, int total) {
    final d = formatDigits(done);
    final t = formatDigits(total);
    return _tr({
      'en': 'Translation paused — progress ($d of $t) saved locally.',
      'fa': 'ترجمه متوقف شد — پیشرفت ($d از $t) در حافظه ذخیره شد.',
      'ar': 'تم إيقاف الترجمة — حُفظ التقدم ($d من $t).',
      'de': 'Übersetzung pausiert — Fortschritt ($d von $t) gespeichert.',
      'fr': 'Traduction en pause — progression ($d sur $t) sauvegardée.',
      'es': 'Traducción pausada — progreso ($d de $t) guardado.',
      'zh': '翻译已暂停 — 进度（$d / $t）已本地保存。',
      'ja': '翻訳停止 — 進捗 ($d / $t) を保存しました。',
      'ko': '번역 일시 중지 — 진행률 ($d / $t) 저장됨.',
      'ru': 'Перевод приостановлен — прогресс ($d из $t) сохранён.',
    });
  }

  String docsQuotaPausedStatus(int done, int total) {
    final d = formatDigits(done);
    final t = formatDigits(total);
    return _tr({
      'en': '⏳ Quota exhausted — progress ($d of $t) saved. Resume or switch model anytime.',
      'fa': '⏳ سهمیه رایگان تمام شد — پیشرفت ($d از $t) در حافظه ذخیره شد. فردا با «ادامه از حافظه» یا تغییر مدل ادامه دهید.',
      'ar': '⏳ نفدت الحصة — حُفظ التقدم ($d من $t). استأنف أو بدّل النموذج لاحقاً.',
      'de': '⏳ Kontingent erschöpft — Fortschritt ($d von $t) gespeichert. Später fortsetzen oder Modell wechseln.',
      'fr': '⏳ Quota épuisé — progression ($d sur $t) sauvegardée. Reprenez ou changez de modèle.',
      'es': '⏳ Cuota agotada — progreso ($d de $t) guardado. Reanuda o cambia de modelo.',
      'zh': '⏳ 配额已用尽 — 进度（$d / $t）已保存，可随时恢复或切换模型。',
      'ja': '⏳ クォータ上限に達しました — 進捗 ($d / $t) を保存しました。モデル変更または後で再開できます。',
      'ko': '⏳ 할당량 소진 — 진행 ($d / $t) 저장됨. 나중에 이어하거나 모델을 변경하세요.',
      'ru': '⏳ Квота исчерпана — прогресс ($d из $t) сохранён. Продолжите позже или смените модель.',
    });
  }

  String docsQuotaShortStatus(int done, int total) => _tr({
        'en': 'Paused waiting for quota ($done/$total)',
        'fa': 'متوقف در انتظار تجدید سهمیه ($done/$total)',
        'ar': 'متوقف بانتظار تجديد الحصة ($done/$total)',
        'de': 'Pausiert bis zur Kontingenterneuerung ($done/$total)',
        'fr': 'En attente de quota ($done/$total)',
        'es': 'Pausado esperando cuota ($done/$total)',
        'zh': '等待配额恢复（$done/$total）',
        'ja': 'クォータ待機中で一時停止 ($done/$total)',
        'ko': '할당량 대기 중 일시 중지 ($done/$total)',
        'ru': 'Пауза до обновления квоты ($done/$total)',
      });

  String docsStoppedBatchStatus(int batchNum) => _tr({
        'en': 'Stopped at batch $batchNum — progress saved locally.',
        'fa': 'ترجمه در بخش $batchNum متوقف شد — پیشرفت در حافظه ذخیره شد.',
        'ar': 'توقفت الترجمة عند الدفعة $batchNum — تم حفظ التقدم.',
        'de': 'Bei Paket $batchNum gestoppt — Fortschritt gespeichert.',
        'fr': 'Arrêté au lot $batchNum — progression sauvegardée.',
        'es': 'Detenido en el lote $batchNum — progreso guardado.',
        'zh': '在第 $batchNum 批停止 — 进度已保存。',
        'ja': 'バッチ $batchNum で停止 — 進捗を保存しました。',
        'ko': '배치 $batchNum 에서 중지됨 — 진행 상태 저장됨.',
        'ru': 'Остановлено на пакете $batchNum — прогресс сохранён.',
      });

  String docsWaitOverloadStatus(int sec) {
    final s = formatDigits(sec);
    return _tr({
      'en': '⏳ Server busy / transient error — waiting ${s}s before retry...',
      'fa': '⏳ مدل روی فشار زیاد است / خطای موقت سرور — صبر برای $s ثانیه و تلاش مجدد...',
      'ar': '⏳ الخادم مزدحم — انتظار $s ثانية قبل إعادة المحاولة...',
      'de': '⏳ Server ausgelastet — warte ${s}s vor erneutem Versuch...',
      'fr': '⏳ Serveur occupé — attente de ${s}s avant nouvel essai...',
      'es': '⏳ Servidor ocupado — esperando ${s}s para reintentar...',
      'zh': '⏳ 服务器繁忙或临时错误 — 等待 $s 秒后重试...',
      'ja': '⏳ サーバー混雑/一時エラー — $s 秒待機して再試行...',
      'ko': '⏳ 서버 과부하 / 일시 오류 — $s초 대기 후 재시도...',
      'ru': '⏳ Сервер перегружен — ожидание $s с перед повтором...',
    });
  }

  String docsWaitRateLimitStatus(int sec) {
    final s = formatDigits(sec);
    return _tr({
      'en': '⏳ Temporary rate limit (429) — waiting ${s}s to resume...',
      'fa': '⏳ محدودیت سرعت موقت (429) — صبر برای $s ثانیه و ادامه خودکار...',
      'ar': '⏳ حد المعدل المؤقت (429) — انتظار $s ثانية للاستئناف...',
      'de': '⏳ Temporäres Rate-Limit (429) — warte ${s}s...',
      'fr': '⏳ Limite de débit (429) — attente de ${s}s...',
      'es': '⏳ Límite temporal (429) — esperando ${s}s...',
      'zh': '⏳ 临时速率限制 (429) — 等待 $s 秒后继续...',
      'ja': '⏳ 一時的レート制限 (429) — $s 秒待機して再開...',
      'ko': '⏳ 일시적 속도 제한 (429) — $s초 후 재개...',
      'ru': '⏳ Временный лимит (429) — ожидание $s с...',
    });
  }

  // ── Manga Studio Details ──
  String mangaLangName(String raw) {
    switch (raw) {
      case 'Auto Detect':
        return _tr(const {
          'en': 'Auto',
          'fa': 'خودکار',
          'ar': 'تلقائي',
          'de': 'Auto',
          'fr': 'Auto',
          'es': 'Auto',
          'zh': '自动',
          'ja': '自動',
          'ko': '자동',
          'ru': 'Авто',
        });
      case 'Persian':
        return _tr(const {
          'en': 'Persian',
          'fa': 'فارسی',
          'ar': 'الفارسية',
          'de': 'Persisch',
          'fr': 'Persan',
          'es': 'Persa',
          'zh': '波斯语',
          'ja': 'ペルシア語',
          'ko': '페르시아어',
          'ru': 'Персидский',
        });
      case 'English':
        return _tr(const {
          'en': 'English',
          'fa': 'انگلیسی',
          'ar': 'الإنجليزية',
          'de': 'Englisch',
          'fr': 'Anglais',
          'es': 'Inglés',
          'zh': '英语',
          'ja': '英語',
          'ko': '영어',
          'ru': 'Английский',
        });
      case 'Arabic':
        return _tr(const {
          'en': 'Arabic',
          'fa': 'عربی',
          'ar': 'العربية',
          'de': 'Arabisch',
          'fr': 'Arabe',
          'es': 'Árabe',
          'zh': '阿拉伯语',
          'ja': 'アラビア語',
          'ko': '아랍어',
          'ru': 'Арабский',
        });
      case 'Japanese':
        return _tr(const {
          'en': 'Japanese',
          'fa': 'ژاپنی',
          'ar': 'اليابانية',
          'de': 'Japanisch',
          'fr': 'Japonais',
          'es': 'Japonés',
          'zh': '日语',
          'ja': '日本語',
          'ko': '일본어',
          'ru': 'Японский',
        });
      case 'Chinese':
        return _tr(const {
          'en': 'Chinese',
          'fa': 'چینی',
          'ar': 'الصينية',
          'de': 'Chinesisch',
          'fr': 'Chinois',
          'es': 'Chino',
          'zh': '中文',
          'ja': '中国語',
          'ko': '중국어',
          'ru': 'Китайский',
        });
      case 'Korean':
        return _tr(const {
          'en': 'Korean',
          'fa': 'کره‌ای',
          'ar': 'الكورية',
          'de': 'Koreanisch',
          'fr': 'Coréen',
          'es': 'Coreano',
          'zh': '韩语',
          'ja': '韓国語',
          'ko': '한국어',
          'ru': 'Корейский',
        });
      case 'French':
        return _tr(const {
          'en': 'French',
          'fa': 'فرانسوی',
          'ar': 'الفرنسية',
          'de': 'Französisch',
          'fr': 'Français',
          'es': 'Francés',
          'zh': '法语',
          'ja': 'フランス語',
          'ko': '프랑스어',
          'ru': 'Французский',
        });
      case 'German':
        return _tr(const {
          'en': 'German',
          'fa': 'آلمانی',
          'ar': 'الألمانية',
          'de': 'Deutsch',
          'fr': 'Allemand',
          'es': 'Alemán',
          'zh': '德语',
          'ja': 'ドイツ語',
          'ko': '독일어',
          'ru': 'Немецкий',
        });
      case 'Spanish':
        return _tr(const {
          'en': 'Spanish',
          'fa': 'اسپانیایی',
          'ar': 'الإسبانية',
          'de': 'Spanisch',
          'fr': 'Espagnol',
          'es': 'Español',
          'zh': '西班牙语',
          'ja': 'スペイン語',
          'ko': '스페인어',
          'ru': 'Испанский',
        });
      case 'Russian':
        return _tr(const {
          'en': 'Russian',
          'fa': 'روسی',
          'ar': 'الروسية',
          'de': 'Russisch',
          'fr': 'Russe',
          'es': 'Ruso',
          'zh': '俄语',
          'ja': 'ロシア語',
          'ko': '러시아어',
          'ru': 'Русский',
        });
      case 'Turkish':
        return _tr(const {
          'en': 'Turkish',
          'fa': 'ترکی',
          'ar': 'التركية',
          'de': 'Türkisch',
          'fr': 'Turc',
          'es': 'Turco',
          'zh': '土耳其语',
          'ja': 'トルコ語',
          'ko': '터키어',
          'ru': 'Турецкий',
        });
      case 'Urdu':
        return _tr(const {
          'en': 'Urdu',
          'fa': 'اردو',
          'ar': 'الأردية',
          'de': 'Urdu',
          'fr': 'Ourdou',
          'es': 'Urdu',
          'zh': '乌尔都语',
          'ja': 'ウルドゥー語',
          'ko': '우르두어',
          'ru': 'Урду',
        });
      case 'Hebrew':
        return _tr(const {
          'en': 'Hebrew',
          'fa': 'عبری',
          'ar': 'العبرية',
          'de': 'Hebräisch',
          'fr': 'Hébreu',
          'es': 'Hebreo',
          'zh': '希伯来语',
          'ja': 'ヘブライ語',
          'ko': '히브리어',
          'ru': 'Иврит',
        });
      case 'Pashto':
        return _tr(const {
          'en': 'Pashto',
          'fa': 'پشتو',
          'ar': 'البشتوية',
          'de': 'Paschtu',
          'fr': 'Pachto',
          'es': 'Pastún',
          'zh': '普什图语',
          'ja': 'パシュトー語',
          'ko': '파슈토어',
          'ru': 'Пушту',
        });
      case 'Kurdish':
        return _tr(const {
          'en': 'Kurdish',
          'fa': 'کردی',
          'ar': 'الكردية',
          'de': 'Kurdisch',
          'fr': 'Kurde',
          'es': 'Kurdo',
          'zh': '库尔德语',
          'ja': 'クルド語',
          'ko': '쿠르드어',
          'ru': 'Курдский',
        });
      default:
        return raw;
    }
  }

  String mangaRegionLabel(String jsonType) {
    switch (jsonType) {
      case 'bubble':
        return _tr(const {
          'en': 'Speech Bubble',
          'fa': 'بالن گفتگو',
          'ar': 'فقاعة حوار',
          'de': 'Sprechblase',
          'fr': 'Bulle',
          'es': 'Globo',
          'zh': '气泡对话',
          'ja': 'フキダシ',
          'ko': '말풍선',
          'ru': 'Баббл',
        });
      case 'narration_box':
        return _tr(const {
          'en': 'Narration Box',
          'fa': 'کادر راوی',
          'ar': 'مربع السرد',
          'de': 'Erzählbox',
          'fr': 'Encadré narratif',
          'es': 'Cuadro narrativo',
          'zh': '旁白框',
          'ja': 'ナレーション枠',
          'ko': '내레이션 박스',
          'ru': 'Нарратив',
        });
      case 'floating':
        return _tr(const {
          'en': 'Overlay Text',
          'fa': 'متن روی تصویر',
          'ar': 'نص عائم',
          'de': 'Schwebender Text',
          'fr': 'Texte flottant',
          'es': 'Texto flotante',
          'zh': '悬浮文本',
          'ja': '描き文字',
          'ko': '배경 텍스트',
          'ru': 'Текст на фоне',
        });
      case 'sfx':
        return _tr(const {
          'en': 'SFX',
          'fa': 'افکت صوتی',
          'ar': 'مؤثر صوتي',
          'de': 'SFX',
          'fr': 'SFX',
          'es': 'SFX',
          'zh': '拟声词',
          'ja': '効果音',
          'ko': '효과음',
          'ru': 'Звук (SFX)',
        });
      case 'title':
      default:
        return _tr(const {
          'en': 'Title / Credits',
          'fa': 'عنوان / تیتراژ',
          'ar': 'عنوان / شارة',
          'de': 'Titel / Credits',
          'fr': 'Titre / Crédits',
          'es': 'Título / Créditos',
          'zh': '标题 / 署名',
          'ja': 'タイトル',
          'ko': '제목 / 크레딧',
          'ru': 'Заголовок',
        });
    }
  }

  String mangaInpaintEngineLabel(String name) {
    switch (name) {
      case 'clipdrop':
        return 'ClipDrop Cleanup API (LaMa)';
      case 'stability':
        return 'Stability AI Inpaint API';
      case 'custom':
        return _tr(const {
          'en': 'Custom Endpoint',
          'fa': 'اندپوینت سفارشی (Custom)',
          'ar': 'نقطة نهاية مخصصة (Custom)',
          'de': 'Benutzerdefiniert (Custom)',
          'fr': 'Endpoint personnalisé',
          'es': 'Endpoint personalizado',
          'zh': '自定义端点 (Custom)',
          'ja': 'カスタムエンドポイント',
          'ko': '사용자 지정 엔드포인트',
          'ru': 'Свой Endpoint',
        });
      case 'geminiAuto':
      default:
        return _tr(const {
          'en': 'Gemini Native Image Edit (Auto)',
          'fa': 'Gemini Native Image Edit (خودکار)',
          'ar': 'Gemini Native Image Edit (تلقائي)',
          'de': 'Gemini Native Image Edit (Auto)',
          'fr': 'Gemini Native Image Edit (Auto)',
          'es': 'Gemini Native Image Edit (Auto)',
          'zh': 'Gemini 原生图像修复（自动）',
          'ja': 'Gemini 画像修復（自動）',
          'ko': 'Gemini 이미지 복원 (자동)',
          'ru': 'Gemini Image Edit (Авто)',
        });
    }
  }

  String get mangaResumeMemoryTitle => _tr(const {
        'en': 'Resume Manga from Memory',
        'fa': 'ادامه ترجمه مانگا از حافظه',
        'ar': 'استئناف المانغا من الذاكرة',
        'de': 'Manga aus Speicher fortsetzen',
        'fr': 'Reprendre le manga',
        'es': 'Reanudar manga guardado',
        'zh': '从本地恢复漫画翻译',
        'ja': '保存済みマンガを再開',
        'ko': '저장된 만화 번역 이어하기',
        'ru': 'Продолжить мангу из памяти',
      });

  String mangaPagesProgress(int done, int total) => _tr({
        'en': '$done of $total pages',
        'fa': '$done از $total صفحه',
        'ar': '$done من $total صفحة',
        'de': '$done von $total Seiten',
        'fr': '$done sur $total pages',
        'es': '$done de $total páginas',
        'zh': '第 $done / $total 页',
        'ja': '$done / $total ページ',
        'ko': '$total쪽 중 $done쪽',
        'ru': '$done из $total стр.',
      });

  String get mangaContinueBtn => _tr(const {
        'en': '▶ Resume',
        'fa': '▶ ادامه',
        'ar': '▶ استئناف',
        'de': '▶ Weiter',
        'fr': '▶ Reprendre',
        'es': '▶ Continuar',
        'zh': '▶ 继续',
        'ja': '▶ 再開',
        'ko': '▶ 이어하기',
        'ru': '▶ Продолжить',
      });

  String get mangaDeleteBtn => _tr(const {
        'en': '🗑 Delete',
        'fa': '🗑 حذف',
        'ar': '🗑 حذف',
        'de': '🗑 Löschen',
        'fr': '🗑 Supprimer',
        'es': '🗑 Eliminar',
        'zh': '🗑 删除',
        'ja': '🗑 削除',
        'ko': '🗑 삭제',
        'ru': '🗑 Удалить',
      });

  String mangaRestoringMsg(String filename) => _tr({
        'en': 'Restoring $filename from manga memory...',
        'fa': 'در حال بازیابی $filename از حافظه مانگا...',
        'ar': 'جارٍ استعادة $filename...',
        'de': 'Stelle $filename wieder her...',
        'fr': 'Restauration de $filename...',
        'es': 'Restaurando $filename...',
        'zh': '正在恢复 $filename...',
        'ja': '$filename を復元中...',
        'ko': '$filename 복원 중...',
        'ru': 'Восстановление $filename...',
      });

  String get mangaMemoryIncompleteMsg => _tr(const {
        'en': 'Incomplete saved manga cache was cleared.',
        'fa': 'فایل‌های حافظه مانگا ناقص بود و پاک شد.',
        'ar': 'تم مسح ملفات ذاكرة المانغا غير المكتملة.',
        'de': 'Unvollständiger Manga-Cache wurde bereinigt.',
        'fr': 'Cache manga incomplet supprimé.',
        'es': 'Caché de manga incompleto eliminado.',
        'zh': '已清理不完整的漫画缓存。',
        'ja': '不完全なキャッシュを消去しました。',
        'ko': '불완전한 만화 캐시를 정리했습니다.',
        'ru': 'Неполный кэш манги очищен.',
      });

  String mangaRestoredMsg(int done, int total) => _tr({
        'en': 'Chapter restored ($done of $total pages done).',
        'fa': 'فصل بازیابی شد ($done از $total صفحه تکمیل شده).',
        'ar': 'تمت استعادة الفصل (اكتمل $done من $total صفحة).',
        'de': 'Kapitel wiederhergestellt ($done von $total Seiten fertig).',
        'fr': 'Chapitre restauré ($done sur $total pages terminées).',
        'es': 'Capítulo restaurado ($done de $total páginas listas).',
        'zh': '已恢复章节（完成 $done/$total 页）。',
        'ja': 'チャプターを復元 ($done/$total ページ完了)。',
        'ko': '챕터 복원됨 ($total쪽 중 $done쪽 완료).',
        'ru': 'Глава восстановлена ($done из $total стр.).',
      });

  String mangaMemoryErrorMsg(String err) => _tr({
        'en': 'Failed to restore manga checkpoint: $err',
        'fa': 'خطا در بازیابی حافظه مانگا: $err',
        'ar': 'خطأ في استعادة الذاكرة: $err',
        'de': 'Fehler beim Laden des Speicherstands: $err',
        'fr': 'Erreur de restauration : $err',
        'es': 'Error al restaurar capítulo: $err',
        'zh': '恢复进度失败：$err',
        'ja': '復元に失敗しました: $err',
        'ko': '복원 오류: $err',
        'ru': 'Ошибка восстановления: $err',
      });

  String get mangaLoadingPagesMsg => _tr(const {
        'en': 'Loading manga/comic pages...',
        'fa': 'در حال بارگذاری صفحات مانگا/کمیک...',
        'ar': 'جارٍ تحميل صفحات المانغا...',
        'de': 'Lade Manga-/Comic-Seiten...',
        'fr': 'Chargement des pages...',
        'es': 'Cargando páginas...',
        'zh': '正在加载漫画页面...',
        'ja': 'ページを読み込み中...',
        'ko': '만화 페이지 불러오는 중...',
        'ru': 'Загрузка страниц...',
      });

  String mangaPagesReadyMsg(int count) => _tr({
        'en': '$count pages ready to translate.',
        'fa': '$count صفحه آماده ترجمه است.',
        'ar': '$count صفحة جاهزة للترجمة.',
        'de': '$count Seiten bereit zur Übersetzung.',
        'fr': '$count pages prêtes à traduire.',
        'es': '$count páginas listas para traducir.',
        'zh': '已就绪 $count 页待翻译。',
        'ja': '$count ページを読み込みました。',
        'ko': '$count쪽 번역 준비 완료.',
        'ru': '$count стр. готово к переводу.',
      });

  String get mangaRarUnsupportedShort => _tr(const {
        'en': 'RAR (.cbr) archives are not supported directly.',
        'fa': 'فرمت آرشیو RAR (.cbr) پشتیبانی نمی‌شود.',
        'ar': 'أرشيفات RAR (.cbr) غير مدعومة.',
        'de': 'RAR-Archive (.cbr) werden nicht unterstützt.',
        'fr': 'Archives RAR (.cbr) non prises en charge.',
        'es': 'No se admiten archivos RAR (.cbr).',
        'zh': '不支持直接读取 RAR (.cbr) 压缩包。',
        'ja': 'RAR (.cbr) 書庫には対応していません。',
        'ko': 'RAR (.cbr) 압축 파일은 지원되지 않습니다.',
        'ru': 'Архивы RAR (.cbr) не поддерживаются.',
      });

  String mangaRarUnsupportedTitle(String fileName) => _tr({
        'en': 'Unsupported RAR Archive ($fileName)',
        'fa': 'آرشیو RAR پشتیبانی نمی‌شود ($fileName)',
        'ar': 'أرشيف RAR غير مدعوم ($fileName)',
        'de': 'RAR-Archiv nicht unterstützt ($fileName)',
        'fr': 'Archive RAR non supportée ($fileName)',
        'es': 'Archivo RAR no compatible ($fileName)',
        'zh': '不支持 RAR 压缩包 ($fileName)',
        'ja': '非対応の RAR 書庫 ($fileName)',
        'ko': '지원하지 않는 RAR 파일 ($fileName)',
        'ru': 'RAR не поддерживается ($fileName)',
      });

  String get mangaTapToSetupApi => _tr(const {
        'en': 'Tap to configure Vision API Key & Model',
        'fa': 'کلید و مدل Vision مانگا را اینجا تنظیم کنید',
        'ar': 'اضغط لإعداد مفتاح ونموذج Vision',
        'de': 'Vision-API-Schlüssel & Modell konfigurieren',
        'fr': 'Configurer la clé & modèle Vision',
        'es': 'Configurar clave y modelo Vision',
        'zh': '点击配置 Vision API 密钥与模型',
        'ja': 'Vision API キーとモデルを設定',
        'ko': '여기를 눌러 Vision API 키와 모델 설정',
        'ru': 'Настройте ключ и модель Vision API',
      });

  String get mangaConfigureApiShort => _tr(const {
        'en': 'API Setup',
        'fa': 'تنظیم API',
        'ar': 'إعداد API',
        'de': 'API-Setup',
        'fr': 'Config API',
        'es': 'Config. API',
        'zh': 'API 设置',
        'ja': 'API設定',
        'ko': 'API 설정',
        'ru': 'Настройка API',
      });

  String get mangaPromptTag => _tr(const {
        'en': 'Prompt',
        'fa': 'پرامپت',
        'ar': 'أمر مخصص',
        'de': 'Prompt',
        'fr': 'Prompt',
        'es': 'Prompt',
        'zh': '提示词',
        'ja': 'プロンプト',
        'ko': '프롬프트',
        'ru': 'Промпт',
      });

  String get mangaReadingRtlLabel => _tr(const {
        'en': '🇯🇵 Manga (RTL)',
        'fa': '🇯🇵 مانگا (راست به چپ)',
        'ar': '🇯🇵 مانغا (من اليمين لليسار)',
        'de': '🇯🇵 Manga (RTL)',
        'fr': '🇯🇵 Manga (Droite à gauche)',
        'es': '🇯🇵 Manga (Dcha. a izq.)',
        'zh': '🇯🇵 日漫（从右到左）',
        'ja': '🇯🇵 マンガ（右→左）',
        'ko': '🇯🇵 만화 (우→좌)',
        'ru': '🇯🇵 Манга (RTL)',
      });

  String get mangaReadingLtrLabel => _tr(const {
        'en': '🇺🇸 Comic (LTR)',
        'fa': '🇺🇸 کمیک (چپ به راست)',
        'ar': '🇺🇸 كوميكس (من اليسار لليمين)',
        'de': '🇺🇸 Comic (LTR)',
        'fr': '🇺🇸 BD / Comics (Gauche à droite)',
        'es': '🇺🇸 Cómic (Izq. a dcha.)',
        'zh': '🇺🇸 美漫（从左到右）',
        'ja': '🇺🇸 コミック（左→右）',
        'ko': '🇺🇸 코믹스 (좌→우)',
        'ru': '🇺🇸 Комикс (LTR)',
      });

  String get mangaStageOcr => _tr(const {
        'en': '1. Vision OCR & Translate',
        'fa': '۱. Vision OCR و ترجمه',
        'ar': '١. Vision OCR والترجمة',
        'de': '1. Vision OCR & Übersetzen',
        'fr': '1. Vision OCR & Traduction',
        'es': '1. OCR y Traducción',
        'zh': '1. 视觉识别与翻译',
        'ja': '1. Vision OCR・翻訳',
        'ko': '1. Vision OCR 및 번역',
        'ru': '1. Vision OCR и перевод',
      });

  String get mangaStageClean => _tr(const {
        'en': '2. Clean Bubbles',
        'fa': '۲. پاک‌سازی بالن',
        'ar': '٢. تنظيف الفقاعات',
        'de': '2. Sprechblasen reinigen',
        'fr': '2. Nettoyage bulles',
        'es': '2. Limpiar globos',
        'zh': '2. 气泡擦除',
        'ja': '2. フキダシ消去',
        'ko': '2. 말풍선 정리',
        'ru': '2. Очистка баллонов',
      });

  String get mangaStageInpaint => _tr(const {
        'en': '3. AI Inpainting',
        'fa': '۳. بازسازی تصویر',
        'ar': '٣. إعادة رسم الخلفية',
        'de': '3. KI-Inpainting',
        'fr': '3. Inpainting IA',
        'es': '3. Inpainting IA',
        'zh': '3. 图像修复',
        'ja': '3. 背景補完',
        'ko': '3. AI 배경 복원',
        'ru': '3. Инпейнтинг',
      });

  String get mangaStageTypeset => _tr(const {
        'en': '4. Auto Typesetting',
        'fa': '۴. حروف‌چینی خودکار',
        'ar': '٤. تنضيد تلقائي',
        'de': '4. Automatischer Satz',
        'fr': '4. Typographie auto',
        'es': '4. Maquetación auto',
        'zh': '4. 自动嵌字排版',
        'ja': '4. 自動写植',
        'ko': '4. 자동 식자',
        'ru': '4. Вёрстка текста',
      });

  String mangaResumeProcessing(int nextPage, int total) => _tr({
        'en': 'Resuming from page $nextPage/$total...',
        'fa': 'ادامه پردازش از صفحه $nextPage/$total...',
        'ar': 'استئناف من الصفحة $nextPage/$total...',
        'de': 'Fortsetzen ab Seite $nextPage/$total...',
        'fr': 'Reprise à la page $nextPage/$total...',
        'es': 'Reanudando en página $nextPage/$total...',
        'zh': '从第 $nextPage/$total 页继续...',
        'ja': '$nextPage/$total ページから再開中...',
        'ko': '$nextPage/$total쪽부터 이어서 처리 중...',
        'ru': 'Продолжение со стр. $nextPage/$total...',
      });

  String mangaStartProcessing(String provider, String model) => _tr({
        'en': 'Starting with $provider ($model)...',
        'fa': 'شروع پردازش با $provider ($model)...',
        'ar': 'البدء عبر $provider ($model)...',
        'de': 'Starte mit $provider ($model)...',
        'fr': 'Démarrage avec $provider ($model)...',
        'es': 'Iniciando con $provider ($model)...',
        'zh': '开始处理：$provider ($model)...',
        'ja': '$provider ($model) で開始中...',
        'ko': '$provider ($model)(으)로 시작 중...',
        'ru': 'Запуск через $provider ($model)...',
      });

  String mangaPageDetecting(int cur, int total, String target) => _tr({
        'en': 'Page $cur/$total: Detecting & translating to $target...',
        'fa': 'صفحه $cur/$total: تشخیص متن و ترجمه به $target...',
        'ar': 'صفحة $cur/$total: اكتشاف وترجمة إلى $target...',
        'de': 'Seite $cur/$total: Erkennen & Übersetzen ins $target...',
        'fr': 'Page $cur/$total : Détection et traduction ($target)...',
        'es': 'Página $cur/$total: Detectando y traduciendo a $target...',
        'zh': '第 $cur/$total 页：识别并翻译为$target...',
        'ja': 'ページ $cur/$total: $targetへ検出・翻訳中...',
        'ko': '페이지 $cur/$total: $target 번역 및 인식 중...',
        'ru': 'Стр. $cur/$total: распознавание и перевод ($target)...',
      });

  String mangaPageDetail(int pageNum, String msg) => _tr({
        'en': 'Page $pageNum: $msg',
        'fa': 'صفحه $pageNum: $msg',
        'ar': 'صفحة $pageNum: $msg',
        'de': 'Seite $pageNum: $msg',
        'fr': 'Page $pageNum : $msg',
        'es': 'Página $pageNum: $msg',
        'zh': '第 $pageNum 页：$msg',
        'ja': 'ページ $pageNum: $msg',
        'ko': '페이지 $pageNum: $msg',
        'ru': 'Стр. $pageNum: $msg',
      });

  String mangaPageCleaning(int cur, int total) => _tr({
        'en': 'Page $cur/$total: Cleaning balloons...',
        'fa': 'صفحه $cur/$total: پاک‌سازی بالن‌ها...',
        'ar': 'صفحة $cur/$total: تنظيف الفقاعات...',
        'de': 'Seite $cur/$total: Blasen werden bereinigt...',
        'fr': 'Page $cur/$total : Nettoyage des bulles...',
        'es': 'Página $cur/$total: Limpiando globos...',
        'zh': '第 $cur/$total 页：正在擦除气泡...',
        'ja': 'ページ $cur/$total: フキダシを消去中...',
        'ko': '페이지 $cur/$total: 말풍선 정리 중...',
        'ru': 'Стр. $cur/$total: очистка баллонов...',
      });

  String mangaPageTypesetting(int cur, int total) => _tr({
        'en': 'Page $cur/$total: Typesetting at native resolution...',
        'fa': 'صفحه $cur/$total: حروف‌چینی در رزولوشن اصلی...',
        'ar': 'صفحة $cur/$total: التنضيد بالدقة الأصلية...',
        'de': 'Seite $cur/$total: Schriftsatz in Originalauflösung...',
        'fr': 'Page $cur/$total : Typographie pleine résolution...',
        'es': 'Página $cur/$total: Maquetando en resolución nativa...',
        'zh': '第 $cur/$total 页：按原始分辨率排版嵌字...',
        'ja': 'ページ $cur/$total: 原寸解像度で写植中...',
        'ko': '페이지 $cur/$total: 원본 해상도 식자 중...',
        'ru': 'Стр. $cur/$total: вёрстка текста...',
      });

  String mangaQuotaPausedMsg(int done, int total, int nextPage) => _tr({
        'en': '⏳ Quota exhausted — saved $done/$total pages. Resume from page $nextPage anytime.',
        'fa': '⏳ سهمیه رایگان تمام شد — پیشرفت ($done از $total صفحه) در حافظه مانگا ذخیره شد. فردا می‌توانید از صفحه $nextPage ادامه دهید.',
        'ar': '⏳ نفدت الحصة — تم حفظ $done/$total صفحة. يمكنك الاستئناف من صفحة $nextPage.',
        'de': '⏳ Kontingent erschöpft — $done/$total Seiten gespeichert. Ab Seite $nextPage fortsetzen.',
        'fr': '⏳ Quota épuisé — $done/$total pages sauvegardées. Reprenez à la page $nextPage.',
        'es': '⏳ Cuota agotada — $done/$total páginas guardadas. Reanuda en página $nextPage.',
        'zh': '⏳ 配额用尽 — 已保存 $done/$total 页，下次可从第 $nextPage 页继续。',
        'ja': '⏳ クォータ上限 — $done/$total ページ保存済み。$nextPage ページ目から再開できます。',
        'ko': '⏳ 할당량 소진 — $done/$total쪽 저장됨. $nextPage쪽부터 이어할 수 있습니다.',
        'ru': '⏳ Квота исчерпана — сохранено $done/$total стр. Продолжите со стр. $nextPage.',
      });

  String mangaPageErrorMsg(int pageNum, String err) => _tr({
        'en': 'Error on page $pageNum: $err',
        'fa': 'خطا در صفحه $pageNum: $err',
        'ar': 'خطأ في صفحة $pageNum: $err',
        'de': 'Fehler auf Seite $pageNum: $err',
        'fr': 'Erreur page $pageNum : $err',
        'es': 'Error en página $pageNum: $err',
        'zh': '第 $pageNum 页出错：$err',
        'ja': 'ページ $pageNum でエラー: $err',
        'ko': '$pageNum페이지 오류: $err',
        'ru': 'Ошибка на стр. $pageNum: $err',
      });

  String get mangaStoppedSavedMsg => _tr(const {
        'en': 'Processing paused — progress saved to memory.',
        'fa': 'پردازش متوقف شد — پیشرفت در حافظه ذخیره شد.',
        'ar': 'توقفت المعالجة — تم حفظ التقدم.',
        'de': 'Verarbeitung pausiert — Fortschritt gespeichert.',
        'fr': 'Traitement arrêté — progression sauvegardée.',
        'es': 'Procesamiento detenido — progreso guardado.',
        'zh': '处理已暂停 — 进度已保存。',
        'ja': '処理を停止 — 進捗を保存しました。',
        'ko': '처리 중지됨 — 진행 상태가 저장되었습니다.',
        'ru': 'Обработка остановлена — прогресс сохранён.',
      });

  String mangaFinishedMsg(int done, int total) => _tr({
        'en': 'Completed $done of $total pages.',
        'fa': 'پایان پردازش $done از $total صفحه.',
        'ar': 'اكتملت معالجة $done من $total صفحة.',
        'de': '$done von $total Seiten fertig.',
        'fr': '$done sur $total pages terminées.',
        'es': 'Completadas $done de $total páginas.',
        'zh': '已完成 $done / $total 页。',
        'ja': '$done / $total ページ完了。',
        'ko': '$total쪽 중 $done쪽 완료.',
        'ru': 'Готово $done из $total стр.',
      });

  String mangaBubbleTextLabel(String langLabel) => _tr({
        'en': 'Bubble Text ($langLabel)',
        'fa': 'متن بالن ($langLabel)',
        'ar': 'نص الفقاعة ($langLabel)',
        'de': 'Blasentext ($langLabel)',
        'fr': 'Texte de bulle ($langLabel)',
        'es': 'Texto del globo ($langLabel)',
        'zh': '气泡文本（$langLabel）',
        'ja': 'セリフ ($langLabel)',
        'ko': '대사 ($langLabel)',
        'ru': 'Текст ($langLabel)',
      });

  String get mangaFontSizeLabel => _tr(const {
        'en': 'Font size:',
        'fa': 'اندازه فونت:',
        'ar': 'حجم الخط:',
        'de': 'Schriftgröße:',
        'fr': 'Taille de police :',
        'es': 'Tamaño de fuente:',
        'zh': '字体大小：',
        'ja': 'フォントサイズ:',
        'ko': '글꼴 크기:',
        'ru': 'Размер шрифта:',
      });

  String get mangaApplyRerenderBtn => _tr(const {
        'en': 'Apply & Re-render',
        'fa': 'اعمال و بازرندر فوری',
        'ar': 'تطبيق وإعادة التصيير',
        'de': 'Anwenden & Neu rendern',
        'fr': 'Appliquer & Actualiser',
        'es': 'Aplicar y renderizar',
        'zh': '应用并重新渲染',
        'ja': '適用して再描画',
        'ko': '적용 및 다시 그리기',
        'ru': 'Применить и обновить',
      });

  String mangaPreparingExport(String fmt) => _tr({
        'en': 'Preparing ${fmt.toUpperCase()} export...',
        'fa': 'در حال آماده‌سازی خروجی ${fmt.toUpperCase()}...',
        'ar': 'جارٍ تجهيز تصدير ${fmt.toUpperCase()}...',
        'de': '${fmt.toUpperCase()}-Export wird vorbereitet...',
        'fr': 'Préparation export ${fmt.toUpperCase()}...',
        'es': 'Preparando exportación ${fmt.toUpperCase()}...',
        'zh': '正在准备导出 ${fmt.toUpperCase()}...',
        'ja': '${fmt.toUpperCase()} 書き出し準備中...',
        'ko': '${fmt.toUpperCase()} 내보내기 준비 중...',
        'ru': 'Подготовка ${fmt.toUpperCase()}...',
      });

  String get mangaShareReadyMsg => _tr(const {
        'en': 'Current page ready to share.',
        'fa': 'صفحه جاری آماده اشتراک‌گذاری شد.',
        'ar': 'الصفحة الحالية جاهزة للمشاركة.',
        'de': 'Aktuelle Seite bereit zum Teilen.',
        'fr': 'Page prête à partager.',
        'es': 'Página lista para compartir.',
        'zh': '当前页已准备好分享。',
        'ja': '現在のページを共有できます。',
        'ko': '현재 페이지 공유 준비 완료.',
        'ru': 'Страница готова к отправке.',
      });

  String mangaSavingImage(int cur, int total) => _tr({
        'en': 'Saving image $cur of $total...',
        'fa': 'ذخیره تصویر $cur از $total...',
        'ar': 'حفظ صورة $cur من $total...',
        'de': 'Speichere Bild $cur von $total...',
        'fr': 'Enregistrement image $cur sur $total...',
        'es': 'Guardando imagen $cur de $total...',
        'zh': '正在保存第 $cur/$total 张图像...',
        'ja': '画像 $cur/$total を保存中...',
        'ko': '이미지 $cur/$total 저장 중...',
        'ru': 'Сохранение $cur из $total...',
      });

  String mangaImagesSavedMsg(int count, String fmt, String folder) => _tr({
        'en': '✅ Saved $count ${fmt.toUpperCase()} images:\n$folder',
        'fa': '✅ $count تصویر ${fmt.toUpperCase()} در پوشه ذخیره شد:\n$folder',
        'ar': '✅ تم حفظ $count صورة ${fmt.toUpperCase()}:\n$folder',
        'de': '✅ $count ${fmt.toUpperCase()}-Bilder gespeichert:\n$folder',
        'fr': '✅ $count images ${fmt.toUpperCase()} enregistrées :\n$folder',
        'es': '✅ Guardadas $count imágenes ${fmt.toUpperCase()}:\n$folder',
        'zh': '✅ 已保存 $count 张 ${fmt.toUpperCase()} 图片：\n$folder',
        'ja': '✅ $count 枚の ${fmt.toUpperCase()} 画像を保存:\n$folder',
        'ko': '✅ ${fmt.toUpperCase()} 이미지 $count장 저장 완료:\n$folder',
        'ru': '✅ Сохранено $count изображений ${fmt.toUpperCase()}:\n$folder',
      });

  String mangaBuildingExport(String fmt, int cur, int total) => _tr({
        'en': 'Building ${fmt.toUpperCase()}: page $cur of $total...',
        'fa': 'ساخت ${fmt.toUpperCase()} مانگا: صفحه $cur از $total...',
        'ar': 'إنشاء ${fmt.toUpperCase()}: صفحة $cur من $total...',
        'de': 'Erstelle ${fmt.toUpperCase()}: Seite $cur von $total...',
        'fr': 'Création ${fmt.toUpperCase()} : page $cur sur $total...',
        'es': 'Creando ${fmt.toUpperCase()}: página $cur de $total...',
        'zh': '生成 ${fmt.toUpperCase()}：第 $cur/$total 页...',
        'ja': '${fmt.toUpperCase()} 作成中: $cur/$total ページ...',
        'ko': '${fmt.toUpperCase()} 생성 중: $cur/$total쪽...',
        'ru': 'Создание ${fmt.toUpperCase()}: стр. $cur из $total...',
      });

  String get mangaOriginalBadge => _tr(const {
        'en': ' • Original',
        'fa': ' • اصلی',
        'ar': ' • الأصلية',
        'de': ' • Original',
        'fr': ' • Original',
        'es': ' • Original',
        'zh': ' • 原图',
        'ja': ' • 原画',
        'ko': ' • 원본',
        'ru': ' • Оригинал',
      });

  String get mangaHoldToCompare => _tr(const {
        'en': 'Hold to Compare',
        'fa': 'نگه‌دار برای مقایسه',
        'ar': 'اضغط مطولاً للمقارنة',
        'de': 'Halten zum Vergleichen',
        'fr': 'Maintenir pour comparer',
        'es': 'Mantén para comparar',
        'zh': '长按对比原图',
        'ja': '長押しで比較',
        'ko': '길게 눌러 비교',
        'ru': 'Удерживайте для сравнения',
      });

  String get mangaInpaintStatsTitle => _tr(const {
        'en': 'Stage 3 Report: Image Inpainting',
        'fa': 'گزارش مرحله ۳: بازسازی تصویر',
        'ar': 'تقرير المرحلة ٣: إعادة رسم الخلفية',
        'de': 'Schritt 3 Bericht: KI-Inpainting',
        'fr': 'Rapport Étape 3 : Inpainting',
        'es': 'Informe Paso 3: Inpainting',
        'zh': '第 3 步报告：图像修复',
        'ja': 'ステップ3報告: 背景補完',
        'ko': '3단계 보고서: 배경 복원',
        'ru': 'Отчёт этапа 3: инпейнтинг',
      });

  String mangaInpaintLocalBadge(int ai, int local) => _tr({
        'en': '$ai AI / $local local',
        'fa': '$ai AI / $local محلی',
        'ar': '$ai AI / $local محلي',
        'de': '$ai KI / $local lokal',
        'fr': '$ai IA / $local local',
        'es': '$ai IA / $local local',
        'zh': '$ai AI / $local 本地',
        'ja': '$ai AI / $local ローカル',
        'ko': '$ai AI / $local 로컬',
        'ru': '$ai AI / $local лок.',
      });

  String get mangaNoKeyBadge => _tr(const {
        'en': 'No Key',
        'fa': 'بدون کلید',
        'ar': 'بدون مفتاح',
        'de': 'Kein Key',
        'fr': 'Sans clé',
        'es': 'Sin clave',
        'zh': '无密钥',
        'ja': 'キーなし',
        'ko': '키 없음',
        'ru': 'Нет ключа',
      });

  String mangaInpaintReport({
    required String engine,
    required String customModel,
    required String geminiModels,
    required int total,
    required int ai,
    required int local,
    String? modelUsed,
    int? errorCode,
    String? errorMessage,
  }) =>
      _tr({
        'en': 'Engine: $engine\nCustom model: $customModel\nGemini chain: $geminiModels\nArt/SFX/Title regions: $total\nAI succeeded: $ai\nLocal soft mask: $local'
            '${modelUsed != null ? '\nModel used: $modelUsed' : ''}'
            '${errorCode != null ? '\nLast error code: HTTP $errorCode' : ''}'
            '${errorMessage?.isNotEmpty == true ? '\nDetails: $errorMessage' : ''}',
        'fa': 'موتور: $engine\nمدل سفارشی: $customModel\nمدل‌های Gemini: $geminiModels\nکل نواحی SFX / شناور / عنوان: $total\nموفق با AI: $ai\nفالبک نرم محلی: $local'
            '${modelUsed != null ? '\nمدل استفاده‌شده: $modelUsed' : ''}'
            '${errorCode != null ? '\nآخرین کد خطا: HTTP $errorCode' : ''}'
            '${errorMessage?.isNotEmpty == true ? '\nجزئیات: $errorMessage' : ''}',
        'ar': 'المحرك: $engine\nالنموذج المخصص: $customModel\nسلسلة Gemini: $geminiModels\nالمناطق: $total\nنجح AI: $ai\nمحلي: $local'
            '${modelUsed != null ? '\nالنموذج المستخدم: $modelUsed' : ''}'
            '${errorCode != null ? '\nآخر خطأ: HTTP $errorCode' : ''}'
            '${errorMessage?.isNotEmpty == true ? '\nالتفاصيل: $errorMessage' : ''}',
      });

  String get mangaSharePageItem => _tr(const {
        'en': 'Share Page',
        'fa': 'اشتراک‌گذاری صفحه',
        'ar': 'مشاركة الصفحة',
        'de': 'Seite teilen',
        'fr': 'Partager la page',
        'es': 'Compartir página',
        'zh': '分享当前页',
        'ja': 'ページを共有',
        'ko': '페이지 공유',
        'ru': 'Поделиться',
      });

  String get mangaApiSettingsTitle => _tr(const {
        'en': 'Manga Studio API & Language Settings',
        'fa': 'تنظیمات API و زبان استودیو مانگا',
        'ar': 'إعدادات API واللغة لاستوديو المانغا',
        'de': 'Manga-Studio API- & Spracheinstellungen',
        'fr': 'Paramètres API et langue Manga Studio',
        'es': 'Ajustes de API e idioma Manga Studio',
        'zh': '漫画工作室 API 与语言设置',
        'ja': 'マンガスタジオ API・言語設定',
        'ko': '만화 스튜디오 API 및 언어 설정',
        'ru': 'Настройки API и языка Manga Studio',
      });

  String get mangaVisionProviderLabel => _tr(const {
        'en': 'Vision Provider (Any Provider)',
        'fa': 'ارائه‌دهنده بینایی (Any Provider)',
        'ar': 'مزود الرؤية (Vision Provider)',
        'de': 'Vision-Anbieter (Any Provider)',
        'fr': 'Fournisseur Vision (Any Provider)',
        'es': 'Proveedor Vision (Any Provider)',
        'zh': '视觉服务商 (Any Provider)',
        'ja': 'Vision プロバイダー',
        'ko': 'Vision 제공자',
        'ru': 'Провайдер Vision',
      });

  String get mangaVisionKeyLabel => _tr(const {
        'en': 'Vision API Key (Saved independently)',
        'fa': 'Vision API Key (ذخیره مستقل)',
        'ar': 'مفتاح Vision API (مستقل)',
        'de': 'Vision API Key (unabhängig gespeichert)',
        'fr': 'Clé Vision API (indépendante)',
        'es': 'Clave Vision API (independiente)',
        'zh': 'Vision API 密钥（独立保存）',
        'ja': 'Vision API キー（個別保存）',
        'ko': 'Vision API 키 (독립 저장)',
        'ru': 'Vision API ключ',
      });

  String get mangaVisionModelLabel => _tr(const {
        'en': 'Vision Model ID (Any model)',
        'fa': 'Vision Model ID (هر مدل دلخواه)',
        'ar': 'معرّف نموذج Vision (أي نموذج)',
        'de': 'Vision Model ID (beliebig)',
        'fr': 'Vision Model ID (au choix)',
        'es': 'Vision Model ID (cualquiera)',
        'zh': 'Vision 模型 ID',
        'ja': 'Vision モデル ID',
        'ko': 'Vision 모델 ID',
        'ru': 'Vision Model ID',
      });

  String get mangaVisionModelHint => _tr(const {
        'en': 'e.g. google/gemma-3-27b-it:free or gemini-2.5-flash',
        'fa': 'مثال: google/gemma-3-27b-it:free یا gemini-2.5-flash',
        'ar': 'مثال: google/gemma-3-27b-it:free أو gemini-2.5-flash',
      });

  String get mangaTestVisionBtn => _tr(const {
        'en': 'Test Vision Key',
        'fa': 'تست کلید Vision',
        'ar': 'اختبار Vision',
        'de': 'Vision testen',
        'fr': 'Tester Vision',
        'es': 'Probar Vision',
        'zh': '测试密钥',
        'ja': 'キーをテスト',
        'ko': '키 테스트',
        'ru': 'Тест Vision',
      });

  String get mangaPromptLabel => _tr(const {
        'en': 'Custom Manga Prompt (Optional)',
        'fa': 'پرامپت دلخواه مانگا (Custom Prompt — اختیاری)',
        'ar': 'أمر مخصص للمانغا (اختياري)',
        'de': 'Eigener Manga-Prompt (Optional)',
        'fr': 'Prompt personnalisé Manga (Optionnel)',
        'es': 'Prompt personalizado Manga (Opcional)',
        'zh': '自定义漫画提示词（可选）',
        'ja': 'カスタムプロンプト（任意）',
        'ko': '사용자 지정 프롬프트 (선택)',
        'ru': 'Свой промпт для манги (опц.)',
      });

  String get mangaPromptHint => _tr(const {
        'en': 'e.g. Keep honorifics (-san/-kun), expressive dialogue, uncensored...',
        'fa': 'مثال: لحن محاوره‌ای، بدون سانسور، حفظ پسوندهای ژاپنی...',
        'ar': 'مثال: حوار طبيعي، بدون رقابة، الحفاظ على الألقاب...',
      });

  String get mangaAiInpaintTitle => _tr(const {
        'en': 'AI Image Inpainting',
        'fa': 'بازسازی تصویر با AI (AI Inpainting)',
        'ar': 'إعادة رسم الخلفية بالذكاء الاصطناعي',
        'de': 'KI-Bild-Inpainting',
        'fr': 'Inpainting d’image par IA',
        'es': 'Inpainting de imagen con IA',
        'zh': 'AI 图像背景修复',
        'ja': 'AI 画像背景補完',
        'ko': 'AI 이미지 배경 복원',
        'ru': 'AI инпейнтинг фона',
      });

  String mangaAiInpaintGeminiDesc(String defaultModel) => _tr({
        'en': 'Default Gemini Image Edit ($defaultModel). Falls back cleanly to local soft mask if key/quota is unavailable.',
        'fa': 'مدل پیش‌فرض Gemini Image Edit ($defaultModel). در نبود کلید یا خطای رایگان/سهمیه، خودکار به پاک‌سازی نرم محلی می‌رود.',
        'ar': 'نموذج Gemini الافتراضي ($defaultModel). ينتقل تلقائياً إلى التنظيف المحلي عند غياب المفتاح.',
        'de': 'Standard Gemini ($defaultModel). Wechselt bei fehlendem Key/Quota automatisch auf lokale Maske.',
        'fr': 'Modèle Gemini par défaut ($defaultModel). Bascule automatiquement vers le nettoyage local si nécessaire.',
        'es': 'Modelo Gemini por defecto ($defaultModel). Usa limpieza local automáticamente si falta clave o cuota.',
        'zh': '默认 Gemini ($defaultModel)，无密钥或超限自动降级为本地柔化擦除。',
        'ja': 'デフォルト Gemini ($defaultModel)。キー不足や上限時は自動でローカル処理へ切り替わります。',
        'ko': '기본 Gemini ($defaultModel). 키/할당량 부족 시 로컬 처리로 자동 전환됩니다.',
        'ru': 'Модель по умолчанию: $defaultModel. Автоматический локальный откат при лимите.',
      });

  String get mangaAiInpaintFallbackDesc => _tr(const {
        'en': 'When disabled or without an API key, uses crisp local soft backdrop & contrast stroke.',
        'fa': 'در صورت خاموش بودن یا نبود کلید اختصاصی، پاک‌سازی نرم محلی + حاشیه پرکنتراست اعمال می‌شود.',
        'ar': 'عند الإيقاف أو عدم وجود مفتاح، يتم استخدام القناع المحلي الناعم.',
        'de': 'Bei deaktivierter Funktion wird eine lokale Maske mit Kontrastkontur verwendet.',
        'fr': 'Sinon, un masque local doux avec contour contrasté est appliqué.',
        'es': 'Si está desactivado o sin clave, aplica máscara local suave y contorno.',
        'zh': '关闭或无密钥时使用本地柔化遮罩与高对比描边。',
        'ja': 'オフまたはキーなしの場合はローカルマスクと縁取りで処理します。',
        'ko': '비활성화 또는 키가 없을 경우 로컬 소프트 마스크와 외곽선을 적용합니다.',
        'ru': 'При отключении применяется локальная маска с контрастной обводкой.',
      });

  String get mangaInpaintEngineTitle => _tr(const {
        'en': 'Inpainting Engine',
        'fa': 'موتور بازسازی تصویر',
        'ar': 'محرك إعادة الرسم',
        'de': 'Inpainting-Engine',
        'fr': 'Moteur d’inpainting',
        'es': 'Motor de inpainting',
        'zh': '图像修复引擎',
        'ja': '補完エンジン',
        'ko': '배경 복원 엔진',
        'ru': 'Движок инпейнтинга',
      });

  String get mangaInpaintKeyLabel => _tr(const {
        'en': 'Inpainting API Key (Optional)',
        'fa': 'کلید API بازسازی تصویر (اختیاری)',
        'ar': 'مفتاح API لإعادة الرسم (اختياري)',
        'de': 'Inpainting API-Key (Optional)',
        'fr': 'Clé API Inpainting (Optionnel)',
        'es': 'Clave API Inpainting (Opcional)',
        'zh': '图像修复 API 密钥（可选）',
        'ja': '補完 API キー（任意）',
        'ko': '배경 복원 API 키 (선택)',
        'ru': 'API-ключ инпейнтинга (опц.)',
      });

  String get mangaInpaintKeyGeminiHint => _tr(const {
        'en': 'Leave empty = reuse Vision Gemini key',
        'fa': 'خالی بماند = استفاده خودکار از کلید Gemini بینایی',
        'ar': 'اتركه فارغاً = استخدام مفتاح Gemini تلقائياً',
      });

  String get mangaInpaintKeyOtherHint => _tr(const {
        'en': 'Dedicated API key for selected engine',
        'fa': 'کلید اختصاصی موتور انتخاب‌شده',
        'ar': 'مفتاح API مخصص للمحرك المختار',
      });

  String get mangaInpaintModelLabel => _tr(const {
        'en': 'Inpainting Model ID (Any model)',
        'fa': 'Inpainting Model ID (هر مدل دلخواه)',
        'ar': 'معرّف نموذج إعادة الرسم',
        'de': 'Inpainting Model ID',
        'fr': 'Inpainting Model ID',
        'es': 'Inpainting Model ID',
        'zh': '修复模型 ID',
        'ja': '補完モデル ID',
        'ko': '복원 모델 ID',
        'ru': 'Inpainting Model ID',
      });

  String mangaInpaintModelHint(String defaultModel) => _tr({
        'en': 'Empty = $defaultModel',
        'fa': 'خالی = $defaultModel',
        'ar': 'فارغ = $defaultModel',
      });

  String get mangaTestInpaintBtn => _tr(const {
        'en': 'Test Inpaint Key',
        'fa': 'تست کلید Inpainting',
        'ar': 'اختبار Inpainting',
        'de': 'Inpaint testen',
        'fr': 'Tester Inpaint',
        'es': 'Probar Inpaint',
        'zh': '测试修复密钥',
        'ja': '補完キーをテスト',
        'ko': '복원 키 테스트',
        'ru': 'Тест Inpaint',
      });

  String get mangaInpaintEndpointLabel => _tr(const {
        'en': 'Inpainting Endpoint URL (Optional)',
        'fa': 'آدرس Endpoint بازسازی (اختیاری)',
        'ar': 'رابط Endpoint لإعادة الرسم (اختياري)',
        'de': 'Inpainting Endpoint URL (Optional)',
        'fr': 'URL Endpoint Inpainting (Optionnel)',
        'es': 'URL Endpoint Inpainting (Opcional)',
        'zh': '修复端点 URL（可选）',
        'ja': '補完エンドポイント URL（任意）',
        'ko': '복원 엔드포인트 URL (선택)',
        'ru': 'URL Endpoint (опц.)',
      });

  String get mangaVisionNotConfiguredErr => _tr(const {
        'en': 'Vision Model ID is not configured. Open Manga Settings or choose a model in Free Models.',
        'fa': 'مدل Vision تنظیم نشده است. لطفاً در تنظیمات مانگا یک Vision Model ID وارد کنید یا از تب «مدل‌های رایگان» انتخاب نمایید.',
        'ar': 'لم يتم تعيين نموذج Vision. أدخل معرّف النموذج في إعدادات المانغا.',
        'de': 'Vision-Modell ist nicht konfiguriert. Bitte in den Manga-Einstellungen eingeben.',
        'fr': 'Modèle Vision non configuré. Renseignez-le dans les paramètres Manga.',
        'es': 'Modelo Vision no configurado. Configúralo en Ajustes de Manga.',
        'zh': '未配置 Vision 模型 ID，请在漫画设置中填写或从免费模型选择。',
        'ja': 'Vision モデル ID が未設定です。マンガ設定で入力してください。',
        'ko': 'Vision 모델 ID가 설정되지 않았습니다. 만화 설정에서 입력하세요.',
        'ru': 'Не задана модель Vision. Укажите ID модели в настройках манги.',
      });

  String mangaVisionKeyMissingErr(String provider) => _tr({
        'en': 'Please enter a Vision API Key for $provider in Manga Settings.',
        'fa': 'کلید Vision API برای $provider وارد نشده است. لطفاً در تنظیمات مانگا کلید خود را وارد کنید.',
        'ar': 'يرجى إدخال مفتاح Vision API لـ $provider في إعدادات المانغا.',
        'de': 'Bitte Vision API-Key für $provider eingeben.',
        'fr': 'Veuillez saisir la clé Vision API pour $provider.',
        'es': 'Introduce la clave Vision API para $provider.',
        'zh': '请输入 $provider 的 Vision API 密钥。',
        'ja': '$provider の Vision API キーを入力してください。',
        'ko': '$provider의 Vision API 키를 입력하세요.',
        'ru': 'Введите ключ Vision API для $provider.',
      });

  String get mangaCustomUrlMissingErr => _tr(const {
        'en': 'Base URL is required for the Custom provider in Manga Settings.',
        'fa': 'آدرس Base URL برای ارائه‌دهنده Custom در تنظیمات مانگا وارد نشده است.',
        'ar': 'يلزم إدخال Base URL للمزود المخصص Custom.',
        'de': 'Base URL ist für den Custom-Anbieter erforderlich.',
        'fr': 'Base URL requis pour le fournisseur personnalisé.',
        'es': 'La URL base es obligatoria para el proveedor personalizado.',
        'zh': 'Custom 服务商必须填写 Base URL。',
        'ja': 'Custom プロバイダーには Base URL が必要です。',
        'ko': 'Custom 제공자에는 Base URL이 필요합니다.',
        'ru': 'Для провайдера Custom требуется Base URL.',
      });

  String get mangaVisionModelMissingErr => _tr(const {
        'en': 'Please enter a Vision Model ID.',
        'fa': 'لطفاً شناسه مدل بینایی (Vision Model ID) را وارد کنید.',
        'ar': 'يرجى إدخال معرّف نموذج Vision.',
        'de': 'Bitte eine Vision Model ID eingeben.',
        'fr': 'Veuillez saisir un Vision Model ID.',
        'es': 'Introduce un Vision Model ID.',
        'zh': '请输入 Vision 模型 ID。',
        'ja': 'Vision モデル ID を入力してください。',
        'ko': 'Vision 모델 ID를 입력하세요.',
        'ru': 'Введите Vision Model ID.',
      });

  String mangaVisionTestOk(String model) => _tr({
        'en': '✅ API key & model ($model) verified!',
        'fa': '✅ کلید و مدل ($model) معتبر هستند و پاسخ دادند!',
        'ar': '✅ المفتاح والنموذج ($model) يعملان بنجاح!',
        'de': '✅ Schlüssel & Modell ($model) verifiziert!',
        'fr': '✅ Clé et modèle ($model) vérifiés !',
        'es': '✅ ¡Clave y modelo ($model) verificados!',
        'zh': '✅ 密钥和模型（$model）测试成功！',
        'ja': '✅ キーとモデル ($model) の接続を確認しました！',
        'ko': '✅ 키와 모델($model) 확인 완료!',
        'ru': '✅ Ключ и модель ($model) проверены!',
      });

  String mangaVisionPreparing(String provider) => _tr({
        'en': 'Preparing image for $provider...',
        'fa': 'آماده‌سازی تصویر برای ارسال به $provider...',
        'ar': 'تجهيز الصورة للإرسال إلى $provider...',
        'de': 'Bild wird für $provider vorbereitet...',
        'fr': 'Préparation de l’image pour $provider...',
        'es': 'Preparando imagen para $provider...',
        'zh': '正在为 $provider 准备图像...',
        'ja': '$provider 用に画像を準備中...',
        'ko': '$provider 전송용 이미지 준비 중...',
        'ru': 'Подготовка изображения для $provider...',
      });

  String mangaVisionSending(String provider, String model) => _tr({
        'en': 'Sending image to $provider ($model)...',
        'fa': 'ارسال تصویر به $provider ($model)...',
        'ar': 'إرسال الصورة إلى $provider ($model)...',
        'de': 'Sende Bild an $provider ($model)...',
        'fr': 'Envoi de l’image à $provider ($model)...',
        'es': 'Enviando imagen a $provider ($model)...',
        'zh': '正发送图像至 $provider ($model)...',
        'ja': '$provider ($model) に画像を送信中...',
        'ko': '$provider ($model)로 이미지 전송 중...',
        'ru': 'Отправка изображения в $provider ($model)...',
      });

  String mangaVisionDone(String secs, int count) => _tr({
        'en': 'Detection & translation finished (${secs}s) — $count regions found.',
        'fa': 'تشخیص و ترجمه کامل شد (${secs}s) — $count بالن/متن یافت شد.',
        'ar': 'اكتمل الاكتشاف والترجمة (${secs}s) — تم العثور على $count مناطق.',
        'de': 'Erkennung & Übersetzung fertig (${secs}s) — $count Bereiche.',
        'fr': 'Détection terminée (${secs}s) — $count zones trouvées.',
        'es': 'Detección completada (${secs}s) — $count regiones.',
        'zh': '识别与翻译完成（${secs}秒）— 共 $count 个文本区。',
        'ja': '検出・翻訳完了 (${secs}秒) — $count 箇所。',
        'ko': '인식 및 번역 완료 (${secs}초) — $count개 영역 발견.',
        'ru': 'Готово (${secs} с) — найдено областей: $count.',
      });

  String mangaVisionInvalidJson(String preview) => _tr({
        'en': 'Vision model did not return valid JSON: $preview',
        'fa': 'پاسخ مدل Vision در قالب JSON معتبر نبود: $preview',
        'ar': 'استجابة نموذج Vision ليست بصيغة JSON صالحة: $preview',
      });

  String get mangaInpaintKeyMissingGeminiErr => _tr(const {
        'en': 'Inpainting API key is empty (leave blank to reuse your Gemini Vision key, or enter a dedicated key).',
        'fa': 'کلید Inpainting خالی است (در صورت Gemini بودن بینایی می‌توانید خالی بگذارید تا کلید Vision استفاده شود).',
        'ar': 'مفتاح Inpainting فارغ (اتركه فارغاً لاستخدام مفتاح Gemini إن كان هو مزود الرؤية).',
      });

  String get mangaInpaintKeyMissingOtherErr => _tr(const {
        'en': 'Please enter a dedicated API key for the selected inpainting engine.',
        'fa': 'لطفاً کلید اختصاصی API بازسازی تصویر را وارد کنید.',
        'ar': 'يرجى إدخال مفتاح API مخصص لمحرك إعادة الرسم.',
      });

  String get mangaInpaintEndpointMissingErr => _tr(const {
        'en': 'Endpoint URL is required for the Custom inpainting engine.',
        'fa': 'برای موتور Custom وارد کردن آدرس Endpoint الزامی است.',
        'ar': 'رابط Endpoint مطلوب لمحرك Custom.',
      });

  String mangaInpaintModelReady(String name) => _tr({
        'en': '✅ Model ready ($name)',
        'fa': '✅ مدل آماده است ($name)',
        'ar': '✅ النموذج جاهز ($name)',
      });

  String mangaInpaint429BillingErr(String raw) => _tr({
        'en': '429 limit: 0 — This key has no free image generation/editing quota and requires Billing enabled.\n($raw)',
        'fa': '429 limit: 0 — این کلید سهمیه رایگان برای تولید/ویرایش تصویر ندارد و نیاز به فعال‌سازی Billing دارد.\n($raw)',
        'ar': '429 limit: 0 — هذا المفتاح لا يملك حصة مجانية لتعديل الصور ويتطلب تفعيل الفوترة.\n($raw)',
      });

  String mangaInpaint429RateErr(String raw) => _tr({
        'en': '429 — Temporary rate limit: $raw',
        'fa': '429 — محدودیت موقت نرخ درخواست (Rate Limit): $raw',
        'ar': '429 — حد معدل الطلبات المؤقت: $raw',
      });

  String mangaInpaint403Err(String raw) => _tr({
        'en': '403 — API key lacks image editing permission: $raw',
        'fa': '403 — کلید فاقد مجوز یا دسترسی تصویر است: $raw',
        'ar': '403 — المفتاح لا يملك صلاحية تعديل الصور: $raw',
      });

  String mangaInpaint404Err(String raw) => _tr({
        'en': '404 — Model not found or unavailable: $raw',
        'fa': '404 — مدل مورد نظر یافت نشد یا در این نسخه در دسترس نیست: $raw',
        'ar': '404 — النموذج غير موجود: $raw',
      });

  String get mangaInpaintCleaningMsg => _tr(const {
        'en': 'Smart cleaning speech bubbles & narration boxes...',
        'fa': 'کلین هوشمند بالن‌های گفتگو و کادرهای راوی...',
        'ar': 'التنظيف الذكي لفقاعات الحوار ومربعات السرد...',
      });

  String get mangaInpaintLocalMaskMsg => _tr(const {
        'en': 'Applied local soft backdrop mask for SFX & floating text.',
        'fa': 'پاک‌سازی محلی افکت‌ها و عناوین با ماسک پس‌زمینه نرم انجام شد.',
        'ar': 'تم تطبيق القناع المحلي الناعم للمؤثرات والنصوص العائمة.',
      });

  String get mangaInpaintNoKeyLocalMsg => _tr(const {
        'en': 'Gemini/Inpainting API key is not configured.',
        'fa': 'کلید Gemini/بازسازی تصویر تنظیم نشده است.',
        'ar': 'لم يتم تعيين مفتاح Gemini/إعادة الرسم.',
      });

  String get mangaInpaintNoEndpointLocalMsg => _tr(const {
        'en': 'Custom inpainting endpoint URL is not set.',
        'fa': 'آدرس Endpoint بازسازی Custom وارد نشده است.',
        'ar': 'لم يتم إدخال رابط Endpoint المخصص.',
      });

  String mangaInpaintLocalAppliedMsg(String reason, int count) => _tr({
        'en': '$reason Applied local soft mask (0 AI / $count local).',
        'fa': '$reason پاک‌سازی نرم محلی اعمال شد (0 AI / $count محلی).',
        'ar': '$reason تم تطبيق التنظيف المحلي الناعم (0 AI / $count محلي).',
      });

  String get mangaInpaintCancelledErr => _tr(const {
        'en': 'Operation cancelled.',
        'fa': 'عملیات لغو شد.',
        'ar': 'تم إلغاء العملية.',
      });

  String mangaInpaintProgress(int cur, int total) => _tr({
        'en': 'Inpainting artwork region ($cur/$total)...',
        'fa': 'بازسازی تصویر روی شخصیت ($cur/$total)...',
        'ar': 'إعادة رسم الخلفية ($cur/$total)...',
      });

  String get mangaInpaintDecodeErr => _tr(const {
        'en': 'Inpainted image from server could not be decoded.',
        'fa': 'تصویر بازسازی‌شده از سرور قابل رمزگشایی نبود.',
        'ar': 'تعذر فك تشفير الصورة المعاد رسمها.',
      });

  String mangaInpaintDoneAiMsg(int done, int total) => _tr({
        'en': 'AI inpainting finished ($done of $total regions).',
        'fa': 'بازسازی AI تکمیل شد ($done از $total ناحیه).',
        'ar': 'اكتملت إعادة الرسم بالذكاء الاصطناعي ($done من $total).',
      });

  String mangaInpaintSummaryMsg(int ai, int local, String codeSuffix) => _tr({
        'en': 'Inpaint: $ai AI / $local local$codeSuffix',
        'fa': 'بازسازی: $ai AI / $local محلی$codeSuffix',
        'ar': 'إعادة الرسم: $ai AI / $local محلي$codeSuffix',
      });

  String mangaInpaintGeminiNoImgErr(String model, String reasonSuffix) => _tr({
        'en': 'Gemini response ($model) contained no image$reasonSuffix.',
        'fa': 'پاسخ Gemini ($model) فاقد تصویر بود$reasonSuffix.',
        'ar': 'استجابة Gemini ($model) لا تحتوي على صورة$reasonSuffix.',
      });

  String mangaInpaintGeminiNoCandErr(String model, String reasonSuffix) => _tr({
        'en': 'Gemini response ($model) had no candidates$reasonSuffix.',
        'fa': 'پاسخ Gemini ($model) بدون candidate بود$reasonSuffix.',
        'ar': 'استجابة Gemini ($model) بدون نتائج$reasonSuffix.',
      });

  String mangaExportArchiveFailed(String ext) => _tr({
        'en': 'Failed to create ${ext.toUpperCase()} archive.',
        'fa': 'ساخت آرشیو ${ext.toUpperCase()} ناموفق بود.',
        'ar': 'فشل إنشاء أرشيف ${ext.toUpperCase()}.',
      });

  String mangaLoaderRarUnsupported(String fileName) => _tr({
        'en': 'File "$fileName" is a RAR archive and direct on-device RAR decoding is not supported.\n\nQuick workaround:\n1. Extract with an archive app and pick the images directly, or re-pack as ZIP/CBZ.\n2. Or import a PDF / CBZ / chapter images.',
        'fa': 'فایل «$fileName» یک آرشیو فشرده RAR است و رمزگشایی مستقیم RAR روی دستگاه پشتیبانی نمی‌شود.\n\nراه‌حل سریع:\n۱. با برنامه ZArchiver فایل را استخراج کنید و تصاویر را مستقیماً انتخاب نمایید، یا با فرمت ZIP/CBZ ذخیره کنید.\n۲. یا فایل PDF / CBZ / تصاویر فصل را وارد کنید.',
        'ar': 'الملف "$fileName" بصيغة RAR غير مدعوم مباشرة.\n\nالحل السريع:\n١. فك الضغط واختر الصور مباشرة أو أعد ضغطه بصيغة ZIP/CBZ.\n٢. أو استورد ملف PDF أو CBZ.',
      });

  String mangaLoaderInvalidArchive(String fileName) => _tr({
        'en': 'Archive "$fileName" does not have a valid format.',
        'fa': 'فایل آرشیو «$fileName» فرمت معتبری ندارد.',
        'ar': 'صيغة الأرشيف "$fileName" غير صالحة.',
      });

  String get mangaLoaderNoImagesFound => _tr(const {
        'en': 'No valid images were found in the selected files.',
        'fa': 'هیچ تصویر معتبری در فایل‌های انتخاب‌شده پیدا نشد.',
        'ar': 'لم يتم العثور على صور صالحة في الملفات المختارة.',
      });

  String mangaLoaderPdfReadFailed(String fileName) => _tr({
        'en': 'Could not read PDF bytes for "$fileName".',
        'fa': 'امکان خواندن بایت‌های PDF «$fileName» وجود نداشت.',
        'ar': 'تعذرت قراءة ملف PDF "$fileName".',
      });

  String mangaLoaderPdfExtractFailed(String fileName) => _tr({
        'en': 'Could not extract pages from PDF "$fileName". Please use CBZ/ZIP or images.',
        'fa': 'امکان استخراج صفحه از PDF «$fileName» وجود نداشت. لطفاً از فایل CBZ/ZIP یا تصاویر استفاده کنید.',
        'ar': 'تعذر استخراج الصفحات من PDF "$fileName". يرجى استخدام CBZ/ZIP أو الصور.',
      });

  // ── Extra UI Strings (v1.0.3 Purge) ──
  String get optionalBadge => _tr(const {
        'en': 'Optional',
        'fa': 'اختیاری',
        'ar': 'اختياري',
        'de': 'Optional',
        'fr': 'Optionnel',
        'es': 'Opcional',
        'zh': '可选',
        'ja': '任意',
        'ko': '선택',
        'ru': 'Необязательно',
      });

  String get activeBadge => _tr(const {
        'en': 'Active',
        'fa': 'فعال',
        'ar': 'نشط',
        'de': 'Aktiv',
        'fr': 'Actif',
        'es': 'Activo',
        'zh': '已启用',
        'ja': '有効',
        'ko': '활성',
        'ru': 'Активно',
      });

  String get actionCancel => _tr(const {
        'en': 'Cancel',
        'fa': 'انصراف',
        'ar': 'إلغاء',
        'de': 'Abbrechen',
        'fr': 'Annuler',
        'es': 'Cancelar',
        'zh': '取消',
        'ja': 'キャンセル',
        'ko': '취소',
        'ru': 'Отмена',
      });

  String get actionClose => _tr(const {
        'en': 'Close',
        'fa': 'بستن',
        'ar': 'إغلاق',
        'de': 'Schließen',
        'fr': 'Fermer',
        'es': 'Cerrar',
        'zh': '关闭',
        'ja': '閉じる',
        'ko': '닫기',
        'ru': 'Закрыть',
      });

  String get actionOpen => _tr(const {
        'en': 'Open',
        'fa': 'باز کردن',
        'ar': 'فتح',
        'de': 'Öffnen',
        'fr': 'Ouvrir',
        'es': 'Abrir',
        'zh': '打开',
        'ja': '開く',
        'ko': '열기',
        'ru': 'Открыть',
      });

  String get actionShare => _tr(const {
        'en': 'Share',
        'fa': 'اشتراک‌گذاری',
        'ar': 'مشاركة',
        'de': 'Teilen',
        'fr': 'Partager',
        'es': 'Compartir',
        'zh': '分享',
        'ja': '共有',
        'ko': '공유',
        'ru': 'Поделиться',
      });

  String get actionResume => _tr(const {
        'en': '▶ Resume',
        'fa': '▶ ادامه',
        'ar': '▶ متابعة',
        'de': '▶ Fortsetzen',
        'fr': '▶ Reprendre',
        'es': '▶ Reanudar',
        'zh': '▶ 继续',
        'ja': '▶ 再開',
        'ko': '▶ 계속하기',
        'ru': '▶ Продолжить',
      });

  String get actionDelete => _tr(const {
        'en': '🗑 Delete',
        'fa': '🗑 حذف',
        'ar': '🗑 حذف',
        'de': '🗑 Löschen',
        'fr': '🗑 Supprimer',
        'es': '🗑 Eliminar',
        'zh': '🗑 删除',
        'ja': '🗑 削除',
        'ko': '🗑 삭제',
        'ru': '🗑 Удалить',
      });

  String get actionGotIt => _tr(const {
        'en': 'Got it',
        'fa': 'متوجه شدم',
        'ar': 'فهمت',
        'de': 'Verstanden',
        'fr': 'Compris',
        'es': 'Entendido',
        'zh': '知道了',
        'ja': '了解',
        'ko': '확인',
        'ru': 'Понятно',
      });

  String get quotaReachedBadge => _tr(const {
        'en': 'Quota reached',
        'fa': 'سهمیه تمام شد',
        'ar': 'انتهت الحصة',
        'de': 'Kontingent erreicht',
        'fr': 'Quota atteint',
        'es': 'Cuota alcanzada',
        'zh': '配额已用尽',
        'ja': '割り当て上限',
        'ko': '할당량 도달',
        'ru': 'Лимит исчерпан',
      });

  String get mangaApiSetupBanner => _tr(const {
        'en': 'Configure Manga Vision API key & model here',
        'fa': 'کلید و مدل Vision مانگا را اینجا تنظیم کنید',
        'ar': 'اضبط مفتاح ونموذج Vision للمانغا هنا',
        'de': 'Manga-Vision-API-Schlüssel & Modell hier einrichten',
        'fr': 'Configurez la clé API et le modèle Vision ici',
        'es': 'Configura la clave y modelo Vision de manga aquí',
        'zh': '在此配置漫画 Vision API 密钥和模型',
        'ja': 'マンガ Vision API キーとモデルを設定',
        'ko': '여기서 만화 Vision API 키 및 모델 설정',
        'ru': 'Настройте ключ и модель Manga Vision здесь',
      });

  String get mangaApiSetupBtn => _tr(const {
        'en': 'API Setup',
        'fa': 'تنظیم API',
        'ar': 'إعداد API',
        'de': 'API-Setup',
        'fr': 'Config API',
        'es': 'Config API',
        'zh': 'API 设置',
        'ja': 'API 設定',
        'ko': 'API 설정',
        'ru': 'Настр. API',
      });

  String get mangaModeRtl => _tr(const {
        'en': '🇯🇵 Manga (RTL)',
        'fa': '🇯🇵 مانگا (راست به چپ)',
        'ar': '🇯🇵 مانغا (RTL)',
        'de': '🇯🇵 Manga (RTL)',
        'fr': '🇯🇵 Manga (RTL)',
        'es': '🇯🇵 Manga (RTL)',
        'zh': '🇯🇵 漫画 (右至左)',
        'ja': '🇯🇵 マンガ (右から左)',
        'ko': '🇯🇵 만화 (오→왼)',
        'ru': '🇯🇵 Манга (RTL)',
      });

  String get mangaModeLtr => _tr(const {
        'en': '🇺🇸 Comic (LTR)',
        'fa': '🇺🇸 کمیک (چپ به راست)',
        'ar': '🇺🇸 كوميكس (LTR)',
        'de': '🇺🇸 Comic (LTR)',
        'fr': '🇺🇸 Comics (LTR)',
        'es': '🇺🇸 Cómic (LTR)',
        'zh': '🇺🇸 漫画 (左至右)',
        'ja': '🇺🇸 コミック (左から右)',
        'ko': '🇺🇸 코믹 (왼→오)',
        'ru': '🇺🇸 Комикс (LTR)',
      });

  String get resumeMangaTitle => _tr(const {
        'en': 'Resume manga translation',
        'fa': 'ادامه ترجمه مانگا از حافظه',
        'ar': 'متابعة ترجمة المانغا',
        'de': 'Manga-Übersetzung fortsetzen',
        'fr': 'Reprendre la traduction manga',
        'es': 'Reanudar traducción de manga',
        'zh': '继续漫画翻译',
        'ja': 'マンガ翻訳を再開',
        'ko': '만화 번역 계속하기',
        'ru': 'Продолжить перевод манги',
      });


  // ── Auto-added missing i18n members for v1.0.3 APK build ──
  String mangaRestoringMemory(String name) => _tr(const {
        'en': 'Restoring session...',
        'fa': 'در حال بازیابی حافظه...',
      }).replaceAll('...', ': $name');

  String get mangaMemoryCorruptCleared => _tr(const {
        'en': 'Corrupt session cleared.',
        'fa': 'حافظه آسیب‌دیده پاک‌سازی شد.',
      });

  String mangaChapterRestored(int done, int total) =>
      'Restored ($done/$total)';

  String mangaRestoreError(String err) => 'Restore error: $err';

  String get mangaLoadingPages => _tr(const {
        'en': 'Loading pages...',
        'fa': 'در حال بارگذاری صفحات...',
      });

  String mangaPagesReady(int count) => '$count pages ready';

  String mangaDetectingPage(int cur, int total, String lang) =>
      'Page $cur/$total ($lang)...';

  String mangaQuotaPaused(int done, int total, int next) =>
      'Quota paused at $done/$total (next: $next)';

  String mangaBuildingPdfPage(int cur, int total) =>
      'Building PDF page $cur/$total...';

  String get liveModelsRequestCancelled => _tr(const {
        'en': 'Request cancelled.',
        'fa': 'درخواست لغو شد.',
      });

  String liveModelsSentToDocs(String id) => 'Sent $id to Docs';
  String liveModelsSentToManga(String id) => 'Sent $id to Manga';
  String liveModelsSearchHint(int count) => 'Search $count models...';
  String liveModelsFilterAll(int count) => 'All ($count)';
  String liveModelsFilterVision(int count) => 'Vision ($count)';
  String liveModelsFilterText(int count) => 'Text ($count)';

  String get liveModelsNoMatch => _tr(const {
        'en': 'No matching models.',
        'fa': 'مدلی یافت نشد.',
      });

  String get liveModelsCopyTooltip => _tr(const {
        'en': 'Copy model ID',
        'fa': 'کپی شناسه مدل',
      });

  String liveModelsCopied(String id) => 'Copied $id';

  String get liveModelsFetchError => _tr(const {
        'en': 'Failed to load models.',
        'fa': 'خطا در دریافت لیست مدل‌ها.',
      });

  String get liveModelsEmptyTitle => _tr(const {
        'en': 'No models loaded',
        'fa': 'مدلی بارگذاری نشده است',
      });

  String get liveModelsEmptyDesc => _tr(const {
        'en': 'Enter your API key and refresh to fetch live models.',
        'fa': 'کلید API را وارد کرده و رفرش کنید.',
      });


  // ── Full 10-language Book Credits & Manga API Settings ──
  String get bookCreditsDesc => _tr(const {
        'en': 'If left blank, no name or handle will appear on the cover, title page, or credits.',
        'fa': 'در صورت خالی گذاشتن، هیچ نام یا شناسه‌ای در جلد، صفحه عنوان و شناسنامه کتاب درج نمی‌شود.',
        'ar': 'إذا تُرك فارغاً، فلن يظهر أي اسم أو معرّف على الغلاف أو صفحة العنوان.',
        'de': 'Wenn leer, erscheint kein Name oder Handle auf dem Cover oder der Titelseite.',
        'fr': 'Si laissé vide, aucun nom ni identifiant n’apparaîtra sur la couverture.',
        'es': 'Si se deja en blanco, no aparecerá ningún nombre en la portada ni en los créditos.',
        'zh': '若留空，封面、扉页和版权页上将不会显示任何名称或账号。',
        'ja': '空欄の場合、表紙・扉・奥付に名前やIDは表示されません。',
        'ko': '비워 두면 표지, 속표지 및 판권면에 이름이나 계정이 표시되지 않습니다.',
        'ru': 'Если оставить пустым, имя не появится на обложке или титульном листе.',
      });

  String get translatorNameLabel => _tr(const {
        'en': 'Translator / Editor Name (Optional)',
        'fa': 'نام مترجم / ویراستار (اختیاری)',
        'ar': 'اسم المترجم / المحرر (اختياري)',
        'de': 'Übersetzer / Herausgeber (Optional)',
        'fr': 'Nom du traducteur / éditeur (Optionnel)',
        'es': 'Nombre del traductor / editor (Opcional)',
        'zh': '译者 / 编辑姓名（可选）',
        'ja': '翻訳者・編集者名（任意）',
        'ko': '번역가 / 편집자 이름 (선택)',
        'ru': 'Имя переводчика / редактора (необяз.)',
      });

  String get channelWebsiteLabel => _tr(const {
        'en': 'Channel / Website / Handle (Optional)',
        'fa': 'کانال / وب‌سایت / نشانی (اختیاری)',
        'ar': 'القناة / الموقع / المعرّف (اختياري)',
        'de': 'Kanal / Website / Handle (Optional)',
        'fr': 'Chaîne / Site web / Identifiant (Optionnel)',
        'es': 'Canal / Sitio web / Usuario (Opcional)',
        'zh': '频道 / 网站 / 账号（可选）',
        'ja': 'チャンネル・サイト・ID（任意）',
        'ko': '채널 / 웹사이트 / 계정 (선택)',
        'ru': 'Канал / Сайт / Никнейм (необяз.)',
      });

  String get genTranslatorNoteTitle => _tr(const {
        'en': 'Generate Translator Note',
        'fa': 'تولید یادداشت مترجم',
        'ar': 'إنشاء ملاحظة المترجم',
        'de': 'Übersetzernotiz erstellen',
        'fr': 'Générer la note du traducteur',
        'es': 'Generar nota del traductor',
        'zh': '生成译者注',
        'ja': '訳者あとがきを生成',
        'ko': '번역가 노트 생성',
        'ru': 'Создать примечание переводчика',
      });

  String get genTranslatorNoteDesc => _tr(const {
        'en': 'When off, the translator note page will not be generated.',
        'fa': 'در صورت خاموش بودن، صفحه یادداشت مترجم تولید و چاپ نمی‌شود.',
        'ar': 'عند الإيقاف، لن يتم إنشاء صفحة ملاحظة المترجم.',
        'de': 'Wenn aus, wird keine Übersetzernotiz-Seite erstellt.',
        'fr': 'Si désactivé, la page de note du traducteur ne sera pas générée.',
        'es': 'Si está desactivado, no se generará la página de nota del traductor.',
        'zh': '关闭后将不会生成译者注页面。',
        'ja': 'オフの場合、訳者あとがきページは作成されません。',
        'ko': '꺼두면 번역가 노트 페이지가 생성되지 않습니다.',
        'ru': 'Если выключено, страница примечаний не создается.',
      });

  String get autoRemoveTocTitle => _tr(const {
        'en': 'Auto-remove duplicate source TOC & credits',
        'fa': 'حذف خودکار فهرست مطالب و شناسنامه‌ی تکراری نسخه اصلی',
        'ar': 'إزالة الفهرس والبيانات المكررة تلقائياً',
        'de': 'Doppeltes Inhaltsverzeichnis automatisch entfernen',
        'fr': 'Supprimer auto. la table des matières en double',
        'es': 'Eliminar automáticamente índices duplicados',
        'zh': '自动移除重复的原版目录与版权页',
        'ja': '元の重複した目次・奥付を自動削除',
        'ko': '중복된 원본 목차 및 판권면 자동 제거',
        'ru': 'Автоудаление дублирующегося оглавления',
      });

  String get autoRemoveTocDesc => _tr(const {
        'en': 'Removes duplicate source TOC and links while keeping the author’s foreword.',
        'fa': 'صفحات فهرست و لینک‌های تکراری منبع را حذف می‌کند؛ مقدمه و پیشگفتار نویسنده حفظ می‌شود.',
        'ar': 'يزيل صفحات الفهرس المكررة مع الحفاظ على مقدمة المؤلف.',
        'de': 'Entfernt doppelte Verzeichnisse, behält aber das Vorwort bei.',
        'fr': 'Supprime les sommaires en double tout en gardant la préface.',
        'es': 'Elimina índices duplicados conservando el prólogo del autor.',
        'zh': '移除重复目录和链接，同时保留作者序言。',
        'ja': '重複する目次やリンクを削除し、著者の序文は保持します。',
        'ko': '중복 목차와 링크를 제거하고 저자 서문은 유지합니다.',
        'ru': 'Удаляет дублирующиеся оглавления, сохраняя предисловие автора.',
      });

  String get mangaSettingsTitle => _tr(const {
        'en': 'Manga Studio API & Language Settings',
        'fa': 'تنظیمات API و زبان استودیو مانگا',
        'ar': 'إعدادات API واللغة لاستوديو المانجا',
        'de': 'Manga Studio API- & Spracheinstellungen',
        'fr': 'Paramètres API et langue Manga Studio',
        'es': 'Ajustes de API e idioma de Manga Studio',
        'zh': '漫画工作室 API 与语言设置',
        'ja': 'マンガスタジオ API・言語設定',
        'ko': '만화 스튜디오 API 및 언어 설정',
        'ru': 'Настройки API и языка Manga Studio',
      });

  String get freeModelsBtn => _tr(const {
        'en': 'Free Models',
        'fa': 'مدل‌های رایگان',
        'ar': 'نماذج مجانية',
        'de': 'Kostenlose Modelle',
        'fr': 'Modèles gratuits',
        'es': 'Modelos gratis',
        'zh': '免费模型',
        'ja': '無料モデル',
        'ko': '무료 모델',
        'ru': 'Бесплатные модели',
      });

  String get visionProviderLabel => _tr(const {
        'en': 'Vision Provider (Any Provider)',
        'fa': 'ارائه‌دهنده بینایی (Any Provider)',
        'ar': 'مزوّد الرؤية (أي مزوّد)',
        'de': 'Vision-Anbieter (Beliebig)',
        'fr': 'Fournisseur Vision (Tout)',
        'es': 'Proveedor Vision (Cualquiera)',
        'zh': '视觉服务商（任意）',
        'ja': 'ビジョンプロバイダー（任意）',
        'ko': '비전 제공자 (아무 제공자)',
        'ru': 'Провайдер Vision (любой)',
      });

  String get visionApiKeyLabel => _tr(const {
        'en': 'Vision API Key (Stored Separately)',
        'fa': 'Vision API Key (ذخیره مستقل)',
        'ar': 'مفتاح Vision API (تخزين منفصل)',
        'de': 'Vision API-Schlüssel (Separat)',
        'fr': 'Clé API Vision (Stockage séparé)',
        'es': 'Clave API Vision (Separada)',
        'zh': 'Vision API 密钥（独立存储）',
        'ja': 'Vision APIキー（個別保存）',
        'ko': 'Vision API 키 (별도 저장)',
        'ru': 'API-ключ Vision (отдельно)',
      });

  String get visionModelIdLabel => _tr(const {
        'en': 'Vision Model ID (Any Model)',
        'fa': 'Vision Model ID (هر مدل دلخواه)',
        'ar': 'معرّف نموذج الرؤية',
        'de': 'Vision-Modell-ID',
        'fr': 'ID du modèle Vision',
        'es': 'ID del modelo Vision',
        'zh': 'Vision 模型 ID',
        'ja': 'Vision モデル ID',
        'ko': 'Vision 모델 ID',
        'ru': 'ID модели Vision',
      });

  String get testVisionKeyBtn => _tr(const {
        'en': 'Test Vision Key',
        'fa': 'تست کلید Vision',
        'ar': 'اختبار مفتاح Vision',
        'de': 'Vision-Schlüssel testen',
        'fr': 'Tester la clé Vision',
        'es': 'Probar clave Vision',
        'zh': '测试 Vision 密钥',
        'ja': 'Visionキーをテスト',
        'ko': 'Vision 키 테스트',
        'ru': 'Проверить ключ Vision',
      });

  String get sourceLangLabel => _tr(const {
        'en': 'Source Language',
        'fa': 'زبان مبدا',
        'ar': 'اللغة المصدر',
        'de': 'Ausgangssprache',
        'fr': 'Langue source',
        'es': 'Idioma de origen',
        'zh': '源语言',
        'ja': '翻訳元の言語',
        'ko': '원본 언어',
        'ru': 'Исходный язык',
      });

  String get targetLangLabel => _tr(const {
        'en': 'Target Language',
        'fa': 'زبان مقصد',
        'ar': 'اللغة الهدف',
        'de': 'Zielsprache',
        'fr': 'Langue cible',
        'es': 'Idioma de destino',
        'zh': '目标语言',
        'ja': '翻訳先の言語',
        'ko': '대상 언어',
        'ru': 'Целевой язык',
      });

  String get customMangaPromptLabel => _tr(const {
        'en': 'Custom Manga Prompt (Optional)',
        'fa': 'پرامپت دلخواه مانگا (اختیاری)',
        'ar': 'أمر مانجا مخصص (اختياري)',
        'de': 'Benutzerdefinierter Manga-Prompt (Optional)',
        'fr': 'Prompt manga personnalisé (Optionnel)',
        'es': 'Prompt de manga personalizado (Opcional)',
        'zh': '自定义漫画提示词（可选）',
        'ja': 'カスタムマンガプロンプト（任意）',
        'ko': '사용자 지정 만화 프롬프트 (선택)',
        'ru': 'Свой промпт для манги (необяз.)',
      });

  String get aiInpaintingTitle => _tr(const {
        'en': 'AI Inpainting',
        'fa': 'بازسازی تصویر با AI',
        'ar': 'ترميم الصور بالذكاء الاصطناعي',
        'de': 'KI-Inpainting',
        'fr': 'Inpainting IA',
        'es': 'Inpainting con IA',
        'zh': 'AI 图像修复',
        'ja': 'AI インペインティング',
        'ko': 'AI 인페인팅',
        'ru': 'AI-восстановление фона',
      });

  String get inpaintingEngineLabel => _tr(const {
        'en': 'Inpainting Engine',
        'fa': 'موتور بازسازی تصویر',
        'ar': 'محرك الترميم',
        'de': 'Inpainting-Engine',
        'fr': 'Moteur d’inpainting',
        'es': 'Motor de inpainting',
        'zh': '修复引擎',
        'ja': 'インペインティングエンジン',
        'ko': '인페인팅 엔진',
        'ru': 'Движок восстановления',
      });

  String get inpaintingApiKeyLabel => _tr(const {
        'en': 'Inpainting API Key (Optional)',
        'fa': 'کلید API بازسازی تصویر (اختیاری)',
        'ar': 'مفتاح API للترميم (اختياري)',
        'de': 'Inpainting API-Schlüssel (Optional)',
        'fr': 'Clé API Inpainting (Optionnel)',
        'es': 'Clave API Inpainting (Opcional)',
        'zh': '修复 API 密钥（可选）',
        'ja': 'インペインティング APIキー（任意）',
        'ko': '인페인팅 API 키 (선택)',
        'ru': 'API-ключ восстановления (необяз.)',
      });

  String get testInpaintingKeyBtn => _tr(const {
        'en': 'Test Inpainting Key',
        'fa': 'تست کلید Inpainting',
        'ar': 'اختبار مفتاح الترميم',
        'de': 'Inpainting-Schlüssel testen',
        'fr': 'Tester la clé Inpainting',
        'es': 'Probar clave Inpainting',
        'zh': '测试修复密钥',
        'ja': 'キーをテスト',
        'ko': '인페인팅 키 테스트',
        'ru': 'Проверить ключ',
      });

  String get saveSettingsBtn => _tr(const {
        'en': 'Save Settings',
        'fa': 'ذخیره تنظیمات',
        'ar': 'حفظ الإعدادات',
        'de': 'Einstellungen speichern',
        'fr': 'Enregistrer',
        'es': 'Guardar ajustes',
        'zh': '保存设置',
        'ja': '設定を保存',
        'ko': '설정 저장',
        'ru': 'Сохранить настройки',
      });

}

final appStringsProvider = Provider<AppStrings>((ref) {
  final code = ref.watch(
    appLocaleControllerProvider.select((s) => s.languageCode),
  );
  return AppStrings(code);



});
