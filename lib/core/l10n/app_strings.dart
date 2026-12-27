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

  // ── Background Keep-Alive Notifications ──
  String get bgTranslatingTitle => _tr(const {
        'en': 'Holkimanyus • Background translation',
        'fa': 'Holkimanyus • ترجمه در پس‌زمینه',
        'ar': 'Holkimanyus • ترجمة في الخلفية',
        'de': 'Holkimanyus • Hintergrundübersetzung',
        'fr': 'Holkimanyus • Traduction en arrière-plan',
        'es': 'Holkimanyus • Traducción en segundo plano',
        'zh': 'Holkimanyus • 后台翻译',
        'ja': 'Holkimanyus • バックグラウンド翻訳',
        'ko': 'Holkimanyus • 백그라운드 번역',
        'ru': 'Holkimanyus • Фоновый перевод',
      });

  String bgTranslatingProgress(String done, String total, String pct) => _tr({
        'en': 'Translating: $done / $total ($pct%)',
        'fa': 'در حال ترجمه: $done / $total ($pct%)',
        'ar': 'جارٍ الترجمة: $done / $total ($pct%)',
        'de': 'Übersetzen: $done / $total ($pct%)',
        'fr': 'Traduction : $done / $total ($pct%)',
        'es': 'Traduciendo: $done / $total ($pct%)',
        'zh': '正在翻译：$done / $total ($pct%)',
        'ja': '翻訳中: $done / $total ($pct%)',
        'ko': '번역 중: $done / $total ($pct%)',
        'ru': 'Перевод: $done / $total ($pct%)',
      });

  String bgTranslatingBatch(String pct, String done, String total) => _tr({
        'en': 'Translating: $pct% — batch $done of $total',
        'fa': 'در حال ترجمه: $pct% — بسته $done از $total',
        'ar': 'جارٍ الترجمة: $pct% — الدفعة $done من $total',
        'de': 'Übersetzen: $pct% — Stapel $done von $total',
        'fr': 'Traduction : $pct% — lot $done sur $total',
        'es': 'Traduciendo: $pct% — lote $done de $total',
        'zh': '正在翻译：$pct% — 第 $done/$total 批',
        'ja': '翻訳中: $pct% — バッチ $done/$total',
        'ko': '번역 중: $pct% — 배치 $done/$total',
        'ru': 'Перевод: $pct% — пакет $done из $total',
      });

  String bgTranslatingPercent(String pct) => _tr({
        'en': 'Translating: $pct%',
        'fa': 'در حال ترجمه: $pct%',
        'ar': 'جارٍ الترجمة: $pct%',
        'de': 'Übersetzen: $pct%',
        'fr': 'Traduction : $pct%',
        'es': 'Traduciendo: $pct%',
        'zh': '正在翻译：$pct%',
        'ja': '翻訳中: $pct%',
        'ko': '번역 중: $pct%',
        'ru': 'Перевод: $pct%',
      });

  String get bgRetryLabel => _tr(const {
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

  String get bgSwitchModelLabel => _tr(const {
        'en': 'Switch Model',
        'fa': 'تغییر مدل',
        'ar': 'تبديل النموذج',
        'de': 'Modell wechseln',
        'fr': 'Changer de modèle',
        'es': 'Cambiar modelo',
        'zh': '切换模型',
        'ja': 'モデル切替',
        'ko': '모델 변경',
        'ru': 'Сменить модель',
      });

  // ── Manga Studio Status Lines ──
  String mangaRestoringMemory(String filename) => _tr({
        'en': 'Restoring $filename from manga memory...',
        'fa': 'در حال بازیابی $filename از حافظه مانگا...',
        'ar': 'جارٍ استعادة $filename من ذاكرة المانغا...',
        'de': '$filename wird aus dem Manga-Speicher wiederhergestellt...',
        'fr': 'Restauration de $filename depuis la mémoire manga...',
        'es': 'Restaurando $filename desde la memoria de manga...',
        'zh': '正在从漫画缓存恢复 $filename...',
        'ja': '$filename をマンガメモリから復元中...',
        'ko': '만화 메모리에서 $filename 복원 중...',
        'ru': 'Восстановление $filename из памяти манги...',
      });

  String get mangaMemoryCorruptCleared => _tr(const {
        'en': 'Manga memory files were incomplete and cleared.',
        'fa': 'فایل‌های حافظه مانگا ناقص بود و پاک شد.',
        'ar': 'كانت ملفات ذاكرة المانغا غير مكتملة وتم مسحها.',
        'de': 'Manga-Speicherdateien waren unvollständig und wurden gelöscht.',
        'fr': 'Les fichiers mémoire manga étaient incomplets et ont été effacés.',
        'es': 'Los archivos de memoria de manga estaban incompletos y se borraron.',
        'zh': '漫画缓存文件不完整，已清除。',
        'ja': 'マンガメモリが不完全だったため削除しました。',
        'ko': '만화 메모리 파일이 불완전하여 삭제했습니다.',
        'ru': 'Файлы памяти манги были повреждены и очищены.',
      });

  String mangaChapterRestored(int done, int total) => _tr({
        'en': 'Chapter restored ($done of $total pages completed).',
        'fa': 'فصل بازیابی شد ($done از $total صفحه تکمیل شده).',
        'ar': 'تمت استعادة الفصل ($done من $total صفحة مكتملة).',
        'de': 'Kapitel wiederhergestellt ($done von $total Seiten fertig).',
        'fr': 'Chapitre restauré ($done sur $total pages terminées).',
        'es': 'Capítulo restaurado ($done de $total páginas completadas).',
        'zh': '章节已恢复（已完成 $done/$total 页）。',
        'ja': 'チャプターを復元しました（$done/$total ページ完了）。',
        'ko': '챕터가 복원되었습니다 ($done/$total 페이지 완료).',
        'ru': 'Глава восстановлена (готово $done из $total стр.).',
      });

  String mangaRestoreError(String error) => _tr({
        'en': 'Error restoring manga memory: $error',
        'fa': 'خطا در بازیابی حافظه مانگا: $error',
        'ar': 'خطأ في استعادة ذاكرة المانغا: $error',
        'de': 'Fehler beim Wiederherstellen des Manga-Speichers: $error',
        'fr': 'Erreur lors de la restauration de la mémoire manga : $error',
        'es': 'Error al restaurar la memoria de manga: $error',
        'zh': '恢复漫画缓存出错：$error',
        'ja': 'マンガメモリの復元エラー: $error',
        'ko': '만화 메모리 복원 오류: $error',
        'ru': 'Ошибка восстановления памяти манги: $error',
      });

  String get mangaLoadingPages => _tr(const {
        'en': 'Loading manga/comic pages...',
        'fa': 'در حال بارگذاری صفحات مانگا/کمیک...',
        'ar': 'جارٍ تحميل صفحات المانغا...',
        'de': 'Manga-/Comic-Seiten werden geladen...',
        'fr': 'Chargement des pages manga/BD...',
        'es': 'Cargando páginas de manga/cómic...',
        'zh': '正在加载漫画页面...',
        'ja': 'マンガページを読み込み中...',
        'ko': '만화 페이지 로드 중...',
        'ru': 'Загрузка страниц манги/комикса...',
      });

  String mangaPagesReady(int count) => _tr({
        'en': '$count pages ready to translate.',
        'fa': '$count صفحه آماده ترجمه است.',
        'ar': '$count صفحة جاهزة للترجمة.',
        'de': '$count Seiten bereit zur Übersetzung.',
        'fr': '$count pages prêtes à être traduites.',
        'es': '$count páginas listas para traducir.',
        'zh': '$count 页已就绪，可以翻译。',
        'ja': '$count ページの翻訳準備ができました。',
        'ko': '$count 페이지 번역 준비 완료.',
        'ru': 'Готово к переводу: $count стр.',
      });

  String mangaDetectingPage(int current, int total, String langCode) => _tr({
        'en': 'Page $current/$total: Detecting text & translating to $langCode...',
        'fa': 'صفحه $current/$total: تشخیص متن و ترجمه به $langCode...',
        'ar': 'الصفحة $current/$total: اكتشاف النص والترجمة إلى $langCode...',
        'de': 'Seite $current/$total: Text erkennen & nach $langCode übersetzen...',
        'fr': 'Page $current/$total : détection du texte et traduction en $langCode...',
        'es': 'Página $current/$total: detectando texto y traduciendo a $langCode...',
        'zh': '第 $current/$total 页：正在识别文本并翻译为 $langCode...',
        'ja': '$current/$total ページ: テキスト検出・$langCode へ翻訳中...',
        'ko': '$current/$total 페이지: 텍스트 감지 및 $langCode 번역 중...',
        'ru': 'Стр. $current/$total: распознавание и перевод на $langCode...',
      });

  String mangaQuotaPaused(int done, int total, int nextPage) => _tr({
        'en': '⏳ Free quota reached — progress ($done of $total pages) saved in manga memory. Resume tomorrow from page $nextPage.',
        'fa': '⏳ سهمیه رایگان تمام شد — پیشرفت ($done از $total صفحه) در حافظه مانگا ذخیره شد. فردا می‌توانید از صفحه $nextPage ادامه دهید.',
        'ar': '⏳ تم بلوغ الحصة المجانية — تم حفظ التقدم ($done من $total). يمكنك المتابعة غدًا من الصفحة $nextPage.',
        'de': '⏳ Gratis-Kontingent erreicht — Fortschritt ($done von $total Seiten) gespeichert. Morgen ab Seite $nextPage fortsetzen.',
        'fr': '⏳ Quota gratuit atteint — progression ($done/$total pages) sauvegardée. Reprenez demain à la page $nextPage.',
        'es': '⏳ Cuota gratuita agotada — progreso ($done de $total páginas) guardado. Continúa mañana desde la página $nextPage.',
        'zh': '⏳ 免费配额已用完 — 进度（$done/$total 页）已保存，明天可从第 $nextPage 页继续。',
        'ja': '⏳ 無料枠の上限に達しました — 進捗（$done/$total ページ）を保存しました。明日は $nextPage ページ目から再開できます。',
        'ko': '⏳ 무료 할당량 소진 — 진행률($done/$total 페이지)이 저장되었습니다. 내일 $nextPage페이지부터 이어할 수 있습니다.',
        'ru': '⏳ Бесплатная квота исчерпана — прогресс ($done из $total стр.) сохранён. Продолжите завтра со стр. $nextPage.',
      });

  String mangaPreparingExport(String format) => _tr({
        'en': 'Preparing $format export...',
        'fa': 'در حال آماده‌سازی خروجی $format...',
        'ar': 'جارٍ تجهيز تصدير $format...',
        'de': '$format-Export wird vorbereitet...',
        'fr': 'Préparation de l’export $format...',
        'es': 'Preparando exportación $format...',
        'zh': '正在准备 $format 导出...',
        'ja': '$format エクスポートを準備中...',
        'ko': '$format 내보내기 준비 중...',
        'ru': 'Подготовка экспорта $format...',
      });

  String mangaBuildingPdfPage(int current, int total) => _tr({
        'en': 'Building manga PDF: page $current of $total...',
        'fa': 'ساخت PDF مانگا: صفحه $current از $total...',
        'ar': 'جارٍ إنشاء PDF المانغا: صفحة $current من $total...',
        'de': 'Manga-PDF wird erstellt: Seite $current von $total...',
        'fr': 'Création du PDF manga : page $current sur $total...',
        'es': 'Creando PDF de manga: página $current de $total...',
        'zh': '正在生成漫画 PDF：第 $current/$total 页...',
        'ja': 'マンガ PDF 作成中: $current/$total ページ...',
        'ko': '만화 PDF 생성 중: $current/$total 페이지...',
        'ru': 'Создание PDF манги: стр. $current из $total...',
      });

  // ── Manga Studio Top Banner & Chips ──
  String get mangaConfigureVisionBanner => _tr(const {
        'en': 'Configure manga Vision API key & model here',
        'fa': 'کلید و مدل Vision مانگا را اینجا تنظیم کنید',
        'ar': 'اضبط مفتاح ونموذج Vision للمانغا هنا',
        'de': 'Manga-Vision-API-Schlüssel & Modell hier einrichten',
        'fr': 'Configurer la clé et le modèle Vision manga ici',
        'es': 'Configura la clave y el modelo Vision de manga aquí',
        'zh': '在此配置漫画 Vision API 密钥与模型',
        'ja': 'マンガ Vision API キーとモデルをここで設定',
        'ko': '만화 Vision API 키 및 모델 설정',
        'ru': 'Настройте ключ и модель Vision для манги',
      });

  String get mangaSetupApiBtn => _tr(const {
        'en': 'API Setup',
        'fa': 'تنظیم API',
        'ar': 'إعداد API',
        'de': 'API-Setup',
        'fr': 'Config API',
        'es': 'Config API',
        'zh': '设置 API',
        'ja': 'API設定',
        'ko': 'API 설정',
        'ru': 'Настройка API',
      });

  String get mangaPromptTag => _tr(const {
        'en': 'Prompt',
        'fa': 'پرامپت',
        'ar': 'توجيه',
        'de': 'Prompt',
        'fr': 'Prompt',
        'es': 'Prompt',
        'zh': '提示词',
        'ja': 'プロンプト',
        'ko': '프롬프트',
        'ru': 'Промпт',
      });

  String get mangaRtlChipLabel => _tr(const {
        'en': '🇯🇵 Manga (RTL)',
        'fa': '🇯🇵 مانگا (راست به چپ)',
        'ar': '🇯🇵 مانغا (من اليمين لليسار)',
        'de': '🇯🇵 Manga (RTL)',
        'fr': '🇯🇵 Manga (RTL)',
        'es': '🇯🇵 Manga (RTL)',
        'zh': '🇯🇵 漫画（右→左）',
        'ja': '🇯🇵 マンガ (右→左)',
        'ko': '🇯🇵 만화 (오른쪽→왼쪽)',
        'ru': '🇯🇵 Манга (RTL)',
      });

  // ── Docs Studio Optional Badge ──
  String get badgeActive => _tr(const {
        'en': 'Active',
        'fa': 'فعال',
        'ar': 'مفعّل',
        'de': 'Aktiv',
        'fr': 'Actif',
        'es': 'Activo',
        'zh': '已启用',
        'ja': '有効',
        'ko': '활성',
        'ru': 'Активно',
      });

  String get badgeOptional => _tr(const {
        'en': 'Optional',
        'fa': 'اختیاری',
        'ar': 'اختياري',
        'de': 'Optional',
        'fr': 'Optionnel',
        'es': 'Opcional',
        'zh': '可选',
        'ja': '任意',
        'ko': '선택 사항',
        'ru': 'Необязательно',
      });

  // ── Live Free Models Finder ──
  String get liveModelsEmptyTitle => _tr(const {
        'en': 'Live list of currently active free models',
        'fa': 'فهرست زنده و لحظه‌ای مدل‌های فعال',
        'ar': 'قائمة مباشرة للنماذج المجانية النشطة',
        'de': 'Live-Liste aktiver kostenloser Modelle',
        'fr': 'Liste en direct des modèles gratuits actifs',
        'es': 'Lista en vivo de modelos gratuitos activos',
        'zh': '当前活跃免费模型实时列表',
        'ja': '現在利用可能な無料モデルのライブ一覧',
        'ko': '현재 활성 무료 모델 실시간 목록',
        'ru': 'Актуальный список бесплатных моделей',
      });

  String get liveModelsEmptyDesc => _tr(const {
        'en': 'No hardcoded or outdated paid models are shown.\nSelect a provider and API key, then tap "Find Free Models".',
        'fa': 'هیچ لیست از‌پیش‌نوشته یا مدل پولی قدیمی نمایش داده نمی‌شود.\nسرویس‌دهنده و کلید را انتخاب کنید و «پیدا کردن مدل‌های رایگان» را بزنید.',
        'ar': 'لا يتم عرض قوائم مسبقة أو نماذج مدفوعة قديمة.\nاختر المزوّد والمفتاح ثم اضغط على البحث عن النماذج المجانية.',
        'de': 'Keine statischen oder veralteten Bezahlmodelle.\nAnbieter und Schlüssel wählen und auf Suche tippen.',
        'fr': 'Aucun modèle préconfiguré ou payant obsolète.\nChoisissez un fournisseur et une clé puis lancez la recherche.',
        'es': 'No se muestran listas fijas ni modelos de pago antiguos.\nElige proveedor y clave y pulsa buscar.',
        'zh': '不显示预置列表或过时付费模型。\n选择提供商和密钥后点击查找免费模型。',
        'ja': '固定リストや古い有料モデルは表示しません。\nプロバイダとキーを選び検索を押してください。',
        'ko': '고정 목록이나 구형 유료 모델은 표시하지 않습니다.\n제공자와 키를 선택하고 검색을 누르세요.',
        'ru': 'Устаревшие платные или статические списки не отображаются.\nВыберите провайдера и ключ, затем нажмите поиск.',
      });

  String liveModelsSearchHint(int count) => _tr({
        'en': 'Search $count live models (e.g. flash, gemma, llama, vl)...',
        'fa': 'جستجو در $count مدل زنده (مثلاً flash, gemma, llama, vl)...',
        'ar': 'ابحث في $count نموذج مباشر...',
        'de': 'In $count Live-Modellen suchen...',
        'fr': 'Rechercher dans $count modèles en direct...',
        'es': 'Buscar en $count modelos en vivo...',
        'zh': '在 $count 个实时模型中搜索...',
        'ja': '$count 件のライブモデルを検索...',
        'ko': '$count개 실시간 모델 검색...',
        'ru': 'Поиск среди $count моделей...',
      });

  String liveModelsFilterAll(int count) => _tr({
        'en': 'All ($count)',
        'fa': 'همه ($count)',
        'ar': 'الكل ($count)',
        'de': 'Alle ($count)',
        'fr': 'Tous ($count)',
        'es': 'Todos ($count)',
        'zh': '全部 ($count)',
        'ja': 'すべて ($count)',
        'ko': '전체 ($count)',
        'ru': 'Все ($count)',
      });

  String liveModelsFilterVision(int count) => _tr({
        'en': '👁 Vision / Manga ($count)',
        'fa': '👁 تصویر / مانگا ($count)',
        'ar': '👁 رؤية / مانغا ($count)',
        'de': '👁 Vision / Manga ($count)',
        'fr': '👁 Vision / Manga ($count)',
        'es': '👁 Visión / Manga ($count)',
        'zh': '👁 视觉 / 漫画 ($count)',
        'ja': '👁 画像 / マンガ ($count)',
        'ko': '👁 비전 / 만화 ($count)',
        'ru': '👁 Vision / Манга ($count)',
      });

  String liveModelsFilterText(int count) => _tr({
        'en': '📝 Text ($count)',
        'fa': '📝 متن ($count)',
        'ar': '📝 نص ($count)',
        'de': '📝 Text ($count)',
        'fr': '📝 Texte ($count)',
        'es': '📝 Texto ($count)',
        'zh': '📝 文本 ($count)',
        'ja': '📝 テキスト ($count)',
        'ko': '📝 텍스트 ($count)',
        'ru': '📝 Текст ($count)',
      });

  String get liveModelsNoMatch => _tr(const {
        'en': 'No models match your search filter.',
        'fa': 'مدلی مطابق فیلتر جستجو یافت نشد.',
        'ar': 'لم يتم العثور على نماذج مطابقة للبحث.',
        'de': 'Keine Modelle entsprechen dem Suchfilter.',
        'fr': 'Aucun modèle ne correspond à la recherche.',
        'es': 'Ningún modelo coincide con la búsqueda.',
        'zh': '未找到匹配的模型。',
        'ja': '条件に一致するモデルが見つかりません。',
        'ko': '검색 필터와 일치하는 모델이 없습니다.',
        'ru': 'Подходящих моделей не найдено.',
      });

  String get liveModelsCopyTooltip => _tr(const {
        'en': 'Copy model ID',
        'fa': 'کپی شناسه مدل',
        'ar': 'نسخ معرّف النموذج',
        'de': 'Modell-ID kopieren',
        'fr': 'Copier l’ID du modèle',
        'es': 'Copiar ID del modelo',
        'zh': '复制模型 ID',
        'ja': 'モデル ID をコピー',
        'ko': '모델 ID 복사',
        'ru': 'Копировать ID модели',
      });

  String liveModelsCopied(String id) => _tr({
        'en': 'Copied $id',
        'fa': 'شناسه $id کپی شد',
        'ar': 'تم نسخ $id',
        'de': '$id kopiert',
        'fr': '$id copié',
        'es': '$id copiado',
        'zh': '已复制 $id',
        'ja': '$id をコピーしました',
        'ko': '$id 복사됨',
        'ru': 'Скопировано: $id',
      });

  String liveModelsSentToDocs(String id) => _tr({
        'en': '✅ Sent $id to Docs Studio',
        'fa': '✅ مدل $id به بخش اسناد ارسال شد',
        'ar': '✅ تم إرسال $id إلى المستندات',
        'de': '✅ $id an Dokumente gesendet',
        'fr': '✅ $id envoyé vers Docs',
        'es': '✅ $id enviado a Docs',
        'zh': '✅ 已将 $id 发送到文档工作室',
        'ja': '✅ $id を文書スタジオへ送信しました',
        'ko': '✅ $id 를 문서 스튜디오로 전송함',
        'ru': '✅ $id отправлена в Документы',
      });

  String liveModelsSentToManga(String id) => _tr({
        'en': '✅ Sent $id to Manga Studio',
        'fa': '✅ مدل $id به استودیو مانگا ارسال شد',
        'ar': '✅ تم إرسال $id إلى استوديو المانغا',
        'de': '✅ $id an Manga-Studio gesendet',
        'fr': '✅ $id envoyé vers Manga',
        'es': '✅ $id enviado a Manga',
        'zh': '✅ 已将 $id 发送到漫画工作室',
        'ja': '✅ $id をマンガスタジオへ送信しました',
        'ko': '✅ $id 를 만화 스튜디오로 전송함',
        'ru': '✅ $id отправлена в студию манги',
      });

  String get liveModelsFetchError => _tr(const {
        'en': 'Failed to fetch live model list',
        'fa': 'خطا در دریافت لیست زنده مدل‌ها',
        'ar': 'تعذر جلب قائمة النماذج المباشرة',
        'de': 'Live-Modellliste konnte nicht geladen werden',
        'fr': 'Échec de récupération des modèles en direct',
        'es': 'Error al obtener la lista de modelos',
        'zh': '获取实时模型列表失败',
        'ja': 'ライブモデル一覧の取得に失敗しました',
        'ko': '실시간 모델 목록 가져오기 실패',
        'ru': 'Не удалось загрузить список моделей',
      });

  String get liveModelsRequestCancelled => _tr(const {
        'en': 'Request cancelled.',
        'fa': 'درخواست لغو شد.',
        'ar': 'تم إلغاء الطلب.',
        'de': 'Anfrage abgebrochen.',
        'fr': 'Requête annulée.',
        'es': 'Solicitud cancelada.',
        'zh': '请求已取消。',
        'ja': 'リクエストがキャンセルされました。',
        'ko': '요청이 취소되었습니다.',
        'ru': 'Запрос отменён.',
      });
}

final appStringsProvider = Provider<AppStrings>((ref) {
  final code = ref.watch(
    appLocaleControllerProvider.select((s) => s.languageCode),
  );
  return AppStrings(code);
});
