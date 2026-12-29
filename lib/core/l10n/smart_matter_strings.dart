/// Localized UI strings and section headings for Secondary (Backup & Analyst)
/// API Key and optional Front/Back Matter across all 10 supported app locales.
class SmartMatterStrings {
  final String secondaryKeyTitle;
  final String secondaryKeyDesc;
  final String extrasSectionTitle;
  final String includeTranslatorNoteLabel;
  final String includeLiteraryAnalysisLabel;
  final String includeGlossaryLabel;
  final String translatorNoteHeading;
  final String literaryAnalysisHeading;
  final String glossaryHeading;
  final String theEndLabel;

  const SmartMatterStrings({
    required this.secondaryKeyTitle,
    required this.secondaryKeyDesc,
    required this.extrasSectionTitle,
    required this.includeTranslatorNoteLabel,
    required this.includeLiteraryAnalysisLabel,
    required this.includeGlossaryLabel,
    required this.translatorNoteHeading,
    required this.literaryAnalysisHeading,
    required this.glossaryHeading,
    required this.theEndLabel,
  });

  static SmartMatterStrings of(String langCode) {
    switch (langCode.toLowerCase().split('_').first.split('-').first) {
      case 'fa':
        return const SmartMatterStrings(
          secondaryKeyTitle: 'کلید دوم (پشتیبان و تحلیل‌گر)',
          secondaryKeyDesc:
              'این کلید به‌صورت هوشمند به‌عنوان پشتیبان عمل می‌کند: اگر کلید اول با خطا یا محدودیت مواجه شود، ترجمه خودکار روی کلید دوم ادامه پیدا می‌کند. همچنین برای کاهش فشار، بخش‌های تکمیلی و تحلیل‌های غنی‌تر (مقدمه مترجم شامل یادداشت، معرفی و تحلیل اثر) توسط این کلید تولید می‌شوند.',
          extrasSectionTitle: 'بخش‌های تکمیلی کتاب (اختیاری)',
          includeTranslatorNoteLabel: 'افزودن مقدمه مترجم (ابتدای کتاب)',
          includeLiteraryAnalysisLabel:
              'افزودن توضیح و تحلیل ادبی اثر (صفحهٔ جدید در پایان)',
          includeGlossaryLabel:
              'افزودن واژه‌نامه و نمایهٔ نمادها (صفحهٔ جدید در پایان)',
          translatorNoteHeading: 'یادداشت مترجم',
          literaryAnalysisHeading: 'توضیح و تحلیل اثر',
          glossaryHeading: 'واژه‌نامه و نمادها',
          theEndLabel: 'پایان',
        );
      case 'ar':
        return const SmartMatterStrings(
          secondaryKeyTitle: 'المفتاح الثاني (احتياطي ومحلّل)',
          secondaryKeyDesc:
              'يعمل هذا المفتاح كنسخة احتياطية ذكية: إذا تعثّر المفتاح الأول أو وصل إلى حدّ الاستخدام، تنتقل الترجمة تلقائياً إليه. كما يتولّى إنتاج الإضافات والتحليلات الغنية (ملاحظة المترجم، التحليل الأدبي، المسرد) لتخفيف الضغط عن المفتاح الأول.',
          extrasSectionTitle: 'الأقسام التكميلية للكتاب (اختياري)',
          includeTranslatorNoteLabel: 'إضافة ملاحظة المترجم (بداية الكتاب)',
          includeLiteraryAnalysisLabel:
              'إضافة شرح وتحليل أدبي للعمل (صفحة جديدة في النهاية)',
          includeGlossaryLabel:
              'إضافة مسرد المصطلحات والرموز (صفحة جديدة في النهاية)',
          translatorNoteHeading: 'ملاحظة المترجم',
          literaryAnalysisHeading: 'شرح وتحليل العمل',
          glossaryHeading: 'المسرد والرموز',
          theEndLabel: 'النهاية',
        );
      case 'de':
        return const SmartMatterStrings(
          secondaryKeyTitle: 'Zweiter API-Schlüssel (Backup & Analyse)',
          secondaryKeyDesc:
              'Dient als intelligentes Backup: Fällt der erste Schlüssel aus oder erreicht ein Limit, übernimmt dieser automatisch. Zusätzlich erstellt er optionale Analysen und Anhänge (Übersetzernotiz, literarische Analyse, Glossar), um den Hauptschlüssel zu entlasten.',
          extrasSectionTitle: 'Optionale Buchanhänge',
          includeTranslatorNoteLabel: 'Übersetzernotiz hinzufügen (Buchanfang)',
          includeLiteraryAnalysisLabel:
              'Literarische Analyse hinzufügen (neue Seite am Ende)',
          includeGlossaryLabel:
              'Glossar & Symbole hinzufügen (neue Seite am Ende)',
          translatorNoteHeading: 'Anmerkung der Übersetzung',
          literaryAnalysisHeading: 'Erläuterung und literarische Analyse',
          glossaryHeading: 'Glossar und Symbole',
          theEndLabel: 'Ende',
        );
      case 'fr':
        return const SmartMatterStrings(
          secondaryKeyTitle: 'Clé API secondaire (Secours & Analyse)',
          secondaryKeyDesc:
              'Sert de relais intelligent : si la clé principale échoue ou atteint une limite, la traduction bascule automatiquement sur celle-ci. Elle génère aussi les sections enrichies (note du traducteur, analyse littéraire, glossaire) pour alléger la charge.',
          extrasSectionTitle: 'Sections complémentaires (optionnel)',
          includeTranslatorNoteLabel:
              'Ajouter une note du traducteur (début du livre)',
          includeLiteraryAnalysisLabel:
              'Ajouter une analyse littéraire (nouvelle page à la fin)',
          includeGlossaryLabel:
              'Ajouter un glossaire et symboles (nouvelle page à la fin)',
          translatorNoteHeading: 'Note du traducteur',
          literaryAnalysisHeading: 'Explication et analyse littéraire',
          glossaryHeading: 'Glossaire et symboles',
          theEndLabel: 'Fin',
        );
      case 'es':
        return const SmartMatterStrings(
          secondaryKeyTitle: 'Clave API secundaria (Respaldo y Análisis)',
          secondaryKeyDesc:
              'Actúa como respaldo inteligente: si la clave principal falla o llega a su límite, la traducción cambia automáticamente a esta. También genera análisis y notas enriquecidas (nota del traductor, análisis literario, glosario) para reducir la carga.',
          extrasSectionTitle: 'Secciones adicionales del libro (opcional)',
          includeTranslatorNoteLabel: 'Añadir nota del traductor (inicio)',
          includeLiteraryAnalysisLabel:
              'Añadir análisis literario (nueva página al final)',
          includeGlossaryLabel:
              'Añadir glosario y símbolos (nueva página al final)',
          translatorNoteHeading: 'Nota del traductor',
          literaryAnalysisHeading: 'Explicación y análisis literario',
          glossaryHeading: 'Glosario y símbolos',
          theEndLabel: 'Fin',
        );
      case 'zh':
        return const SmartMatterStrings(
          secondaryKeyTitle: '备用 API 密钥（容灾与分析）',
          secondaryKeyDesc:
              '作为智能备用密钥：当主密钥出错或触发限流时，翻译将自动切换至此密钥继续进行。同时它负责生成译者注、文学赏析与术语表等丰富内容，以减轻主密钥压力。',
          extrasSectionTitle: '书籍附加内容（可选）',
          includeTranslatorNoteLabel: '添加译者注（置于开头）',
          includeLiteraryAnalysisLabel: '添加文学分析与赏析（末尾新页）',
          includeGlossaryLabel: '添加术语与象征词汇表（末尾新页）',
          translatorNoteHeading: '译者注',
          literaryAnalysisHeading: '作品解析与文学赏析',
          glossaryHeading: '术语与象征词汇表',
          theEndLabel: '完',
        );
      case 'ja':
        return const SmartMatterStrings(
          secondaryKeyTitle: 'セカンダリ API キー（バックアップ＆分析）',
          secondaryKeyDesc:
              'インテリジェントなバックアップとして機能します。メインキーがエラーや制限に達した場合、翻訳を自動で切り替えて継続します。また、訳者ノートや文学的分析などの補足コンテンツ生成を担当し、負荷を分散します。',
          extrasSectionTitle: '書籍の補足セクション（任意）',
          includeTranslatorNoteLabel: '訳者ノートを追加（冒頭）',
          includeLiteraryAnalysisLabel: '解説と文学的分析を追加（巻末の新ページ）',
          includeGlossaryLabel: '用語・象徴集を追加（巻末の新ページ）',
          translatorNoteHeading: '訳者ノート',
          literaryAnalysisHeading: '作品の解説と文学的分析',
          glossaryHeading: '用語・象徴集',
          theEndLabel: '終',
        );
      case 'ko':
        return const SmartMatterStrings(
          secondaryKeyTitle: '보조 API 키 (백업 및 분석)',
          secondaryKeyDesc:
              '지능형 백업으로 작동합니다. 기본 키가 실패하거나 한도에 도달하면 번역이 자동으로 보조 키로 전환됩니다. 또한 기본 키의 부담을 줄이기 위해 역자 노트, 문학 분석, 용어집 등 심화 설명을 생성합니다.',
          extrasSectionTitle: '도서 부록 섹션 (선택 사항)',
          includeTranslatorNoteLabel: '역자 노트 추가 (책 시작 부분)',
          includeLiteraryAnalysisLabel: '작품 해설 및 문학 분석 추가 (끝 새 페이지)',
          includeGlossaryLabel: '용어 및 상징 사전 추가 (끝 새 페이지)',
          translatorNoteHeading: '역자 노트',
          literaryAnalysisHeading: '작품 해설 및 문학 분석',
          glossaryHeading: '용어 및 상징 사전',
          theEndLabel: '끝',
        );
      case 'ru':
        return const SmartMatterStrings(
          secondaryKeyTitle: 'Второй API-ключ (Резерв и анализ)',
          secondaryKeyDesc:
              'Работает как умный резерв: если основной ключ выдаст ошибку или достигнет лимита, перевод автоматически переключится на него. Также он создаёт дополнительные материалы (примечание переводчика, литературный анализ, глоссарий), снижая нагрузку.',
          extrasSectionTitle: 'Дополнительные разделы книги (опционально)',
          includeTranslatorNoteLabel: 'Добавить примечание переводчика (начало)',
          includeLiteraryAnalysisLabel:
              'Добавить литературный анализ (новая страница в конце)',
          includeGlossaryLabel:
              'Добавить глоссарий и символы (новая страница в конце)',
          translatorNoteHeading: 'Примечание переводчика',
          literaryAnalysisHeading: 'Пояснение и литературный анализ',
          glossaryHeading: 'Глоссарий и символы',
          theEndLabel: 'Конец',
        );
      case 'en':
      default:
        return const SmartMatterStrings(
          secondaryKeyTitle: 'Secondary API Key (Backup & Analyst)',
          secondaryKeyDesc:
              'Acts as a smart backup: if the primary key fails or hits a rate limit, translation seamlessly switches over to keep going. It also handles rich add-ons (translator note, literary analysis, glossary) to keep load off the primary key.',
          extrasSectionTitle: 'Optional Book Add-ons',
          includeTranslatorNoteLabel: 'Include Translator Note (front of book)',
          includeLiteraryAnalysisLabel:
              'Include Literary Analysis (new page at end)',
          includeGlossaryLabel:
              'Include Glossary & Symbols (new page at end)',
          translatorNoteHeading: 'Translator\'s Note',
          literaryAnalysisHeading: 'Commentary & Literary Analysis',
          glossaryHeading: 'Glossary & Symbols',
          theEndLabel: 'The End',
        );
    }
  }
}
