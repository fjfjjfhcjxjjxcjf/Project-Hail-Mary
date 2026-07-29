# PROJECT_CHECKPOINT.md — DocLingo (Project-Hail-Mary)

## آخرین checkpoint: v6.9.0-rc1 — "Layout-Preserving Translation Architecture"

---

## 📋 فاز فعلی: بازسازی معماری Export + Parser

### هدف
ترجمه باید **جایگزینی متن در جای اصلی** باشه، نه ساخت فایل جدید از صفر.
- صفحه ۳ فایل اصلی = صفحه ۳ فایل ترجمه‌شده (با همون layout)
- عکس‌ها سر جاشون بمونن
- متن دقیقاً جای متن اصلی قرار بگیره
- فونت، سایز، Bold/Italic حفظ بشه
- رفرنس‌ها و پاورقی‌ها نوشته بشن
- **مثل کتاب اصلی درست بشه**

### معماری جدید (Plan)

#### 1. Data Model — DocumentElement
```
DocumentElement (abstract)
  ├── TextBlock(text, x, y, width, height, fontSize, fontWeight, fontStyle, fontFamily, color)
  ├── ImageBlock(x, y, width, height, bytes, mimeType)
  ├── TableBlock(rows, x, y, width, height)
  └── PageLayout(elements: List<DocumentElement>, width, height)
```

#### 2. Parser Pipeline — Page-by-page
```
File → FileTypeDetector → ParserRegistry → Parser.parseLayout()
  → List<PageLayout>
    → Each page has List<DocumentElement> with positions
```

#### 3. Translation Pipeline
```
List<PageLayout> → for each page:
  → Extract TextBlocks only → Translate text
  → Replace original text with translated text (keep position, font)
  → Keep ImageBlocks unchanged
```

#### 4. Export Pipeline
```
Translated pages → Exporter.export()
  → PDF: draw text at original positions + embed images
  → DOCX: rebuild OOXML with translated text + original images
  → EPUB: rebuild XHTML with translated text + original images
```

---

## ✅ checkpointهای قبلی

### v6.8.0 — Release baseline
- APK released: https://github.com/fjfjjfhcjxjjxcjf/Project-Hail-Mary/releases/download/v6.8.0/app-release.apk
- 9 critical bugs identified in audit
- See CHECKPOINT_v6.8.0.md for full audit

### v6.8.1 — Export + Save + Profile Prompts
- PDF/DOCX/EPUB export fixed (but still "from scratch" architecture)
- Save + Share buttons added
- Recent Translations with Resume/View/Start Over
- TranslationProfile prompts rewritten (11 profiles)
- Glossary text error fixed
- APK: https://github.com/fjfjjfhcjxjjxcjf/Project-Hail-Mary/releases/download/v6.8.1/app-release.apk

### v6.9.0 — UI Redesign (attempted)
### v6.9.0-rc2 — Layout-Preserving Architecture (IN PROGRESS)
- **DocumentElement data model** created: TextBlock, ImageBlock, TableBlock with positions
- **PageLayout** model: page → elements → positions preserved
- **DocumentLayout** model: full document with pages
- **LayoutParser interface** defined
- **PDF Layout Parser** — extracts text blocks with (x,y,w,h) + images
- **DOCX Layout Parser** — extracts runs with formatting + inline images from ZIP
- **EPUB Layout Parser** — extracts content with tags + images from ZIP
- **LayoutTranslationPipeline** — translates text blocks, keeps positions + images
- **LayoutExporter** — exports to PDF/DOCX/EPUB with translated text at original positions + images embedded
- New files:
  - `lib/features/document_import/domain/entities/document_element.dart`
  - `lib/features/document_import/domain/entities/layout_parser.dart`
  - `lib/features/document_import/data/parsers/pdf_layout_parser.dart`
  - `lib/features/document_import/data/parsers/docx_layout_parser.dart`
  - `lib/features/document_import/data/parsers/epub_layout_parser.dart`
  - `lib/features/document_import/domain/services/layout_translation_pipeline.dart`
  - `lib/features/document_import/domain/services/layout_exporter.dart`
- **Status:** Core architecture built, needs CI verification + integration into screens

- 4-tab navigation: Home, Translate, Settings
- 3 dedicated screens: TextTranslationScreen, DocumentTranslationScreen, MangaTranslationScreen
- HomeScreen: 4 quick action cards
- **NOT YET RELEASED** — architecture rebuild in progress

---

## 🔧 فایل‌های در حال تغییر (uncommitted)

| فایل | وضعیت | توضیح |
|------|-------|-------|
| `lib/features/translation/data/services/export_service.dart` | بازنویسی شده | UTF-8 encoding, image extraction from DOCX/EPUB |
| `lib/features/translation/domain/entities/translation_job.dart` | اضافه شده | `originalFilePath` field |
| `lib/features/translation/presentation/providers/translation_job_provider.dart` | آپدیت شده | `documentName`, `originalFilePath` params |
| `lib/core/router/app_router.dart` | آپدیت شده | 4-tab navigation |
| `lib/features/text_translation/presentation/screens/text_translation_screen.dart` | جدید | Dedicated text translation |
| `lib/features/document_translation/presentation/screens/document_translation_screen.dart` | جدید | Dedicated document translation |
| `lib/features/manga_translation/presentation/screens/manga_translation_screen.dart` | جدید | Dedicated manga translation |
| `lib/features/home/presentation/screens/home_screen.dart` | آپدیت شده | 4 quick action cards |
| Parsers (future) | plan | Layout-preserving parsers |

---

## 📚 منابع معماری

### Docling (IBM Research)
- **Repo**: https://github.com/docling-project/docling
- **Data Model**: `DoclingDocument` with `TextItem`, `Picture`, `Table`, etc. — each with bounding box (coordinates)
- **Pipeline**: File → Pipeline (with page limits, OCR options) → `DoclingDocument`
- **Export**: `ExportItem` with `ExportItemKind.TEXT`, `ExportItemKind.PICTURE`, `ExportItemKind.TABLE`
- **Key pattern**: Two-phase — first extract all elements with positions, then export with layout preservation
- **Key classes**: `DoclingDocument`, `ExportItem`, `PipelineOptions`, `Picture`, `Table`, `TextItem`

### Translation Apps Research
- **DeepL**: Upload → Parse → Translate → Reassemble (format-aware)
- **manga-image-translator**: 6-stage pipeline (Detect → OCR → Translate → Inpaint → Colorize → Render)
- See `/data/workspace/translation-app-research.md` for full report

---

## 🎯 مراحل بعدی

1. ~~Define DocumentElement data model~~ ✅ DONE
2. ~~Upgrade PDF parser~~ ✅ DONE (pdf_layout_parser.dart)
3. ~~Upgrade DOCX parser~~ ✅ DONE (docx_layout_parser.dart)
4. ~~Upgrade EPUB parser~~ ✅ DONE (epub_layout_parser.dart)
5. **Upgrade Comic parser** — OCR text regions with positions (next)
6. ~~Build PageLayout-based translation pipeline~~ ✅ DONE (layout_translation_pipeline.dart)
7. ~~Rewrite Export service~~ ✅ DONE (layout_exporter.dart)
8. **Test with real PDF/EPUB/DOCX** — verify layout preservation (next)
9. **Commit + CI + Release v6.10.0** (pending)
