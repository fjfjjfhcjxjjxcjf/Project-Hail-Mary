# PROJECT_CHECKPOINT.md — DocLingo (Project-Hail-Mary)

## آخرین checkpoint: v6.10.0 — "DocLingo Docling-Inspired Architecture" ✅ CI PASSED

### 🔗 Release
- **APK:** https://github.com/fjfjjfhcjxjjxcjf/Project-Hail-Mary/releases/download/v6.10.0/app-release.apk
- **Release page:** https://github.com/fjfjjfhcjxjjxcjf/Project-Hail-Mary/releases/tag/v6.10.0

---

## 📋 فاز فعلی: بهبود معماری بر اساس Docling

### هدف نهایی
ترجمه باید **جایگزینی متن در جای اصلی** باشه، نه ساخت فایل جدید از صفر.
- صفحه ۳ فایل اصلی = صفحه ۳ فایل ترجمه‌شده (با همون layout)
- عکس‌ها سر جاشون بمونن
- متن دقیقاً جای متن اصلی قرار بگیره
- فونت، سایز، Bold/Italic حفظ بشه
- رفرنس‌ها و پاورقی‌ها نوشته بشن
- **مثل کتاب اصلی درست بشه**

---

## ✅ checkpointهای تأیید شده

### v6.8.0 — Release baseline
- APK: https://github.com/fjfjjfhcjxjjxcjf/Project-Hail-Mary/releases/download/v6.8.0/app-release.apk
- 9 critical bugs identified in audit
- See CHECKPOINT_v6.8.0.md for full audit

### v6.8.1 — Export + Save + Profile Prompts
- PDF/DOCX/EPUB export fixed (but still "from scratch" architecture)
- Save + Share buttons added
- Recent Translations with Resume/View/Start Over
- TranslationProfile prompts rewritten (11 profiles)
- Glossary text error fixed
- APK: https://github.com/fjfjjfhcjxjjxcjf/Project-Hail-Mary/releases/download/v6.8.1/app-release.apk

### v6.9.0 — Layout-Preserving Architecture ✅ CI PASSED
**تاریخ:** 2026-07-29
**وضعیت:** CI passed

**فایل‌های جدید:**
- `lib/features/document_import/domain/entities/document_element.dart`
- `lib/features/document_import/domain/entities/layout_parser.dart`
- `lib/features/document_import/data/parsers/pdf_layout_parser.dart`
- `lib/features/document_import/data/parsers/docx_layout_parser.dart`
- `lib/features/document_import/data/parsers/epub_layout_parser.dart`
- `lib/features/document_import/domain/services/layout_translation_pipeline.dart`
- `lib/features/document_import/domain/services/layout_exporter.dart`
- `lib/features/document_import/domain/services/pipeline_stages.dart`
- `lib/features/document_import/domain/services/document_serializers.dart`
- `lib/features/document_import/domain/services/ocr_classification_stages.dart`
- `lib/features/document_import/domain/services/footnote_stage.dart`

### v6.10.0 — Docling-Inspired Architecture ✅ CI PASSED
**تاریخ:** 2026-07-29
**وضعیت:** CI passed, APK released
**APK:** https://github.com/fjfjjfhcjxjjxcjf/Project-Hail-Mary/releases/download/v6.10.0/app-release.apk

**Phase 1: Data Model ✅**
- ProvenanceItem (page_no, bbox, charspan)
- BoundingBox class with overlaps/merge
- DocItemLabel enum (18 types)
- ContentLayer enum (body, furniture, notes)
- TableCellPosition class
- `orig` field on TextBlock
- `selfRef` + `readingOrder` on all elements
- Label detection in PDF/DOCX/EPUB parsers

**Phase 2: Multi-stage Pipeline ✅**
- PipelineStage interface + PipelineContext
- MultiStagePipeline orchestrator
- PagePreprocessingStage
- LayoutPostprocessStage (reading order within page)
- ReadingOrderStage (cross-page, LTR/RTL)
- createDefaultPipeline() with 5 stages
- createSimplePipeline() without OCR

**Phase 3: Export Serializers ✅**
- DocumentSerializer interface + SerializerParams
- JsonSerializer (structured JSON with positions)
- HtmlSerializer (semantic HTML with styles)
- MarkdownSerializer (headings, lists, tables, code)
- Serializer Registry (getSerializer, availableFormats)
- LayoutExporter: exportToJson, exportToHtml, exportToMarkdown

**Phase 4: Advanced Features ✅**
- OcrStage (google_mlkit for scanned pages)
- ImageClassificationStage (heuristic: icon/banner/sidebar/chart)
- FootnoteStage (wire FootnoteService, auto-detect terms)
- All compile errors fixed

**UI Updates ✅**
- Export dialog: 7 formats (txt, pdf, docx, epub, json, html, md)
- Settings: Document Processing section (Auto OCR, Auto Footnotes)
- Settings: Glossary links to /glossaries
- Settings: Version updated to 6.10.0
- Duplicate Translation Memory section removed

**Bug Fixes ✅**
- Provider selection UI added to DocumentTranslationScreen
- MangaTranslator crash fix: null-safe bounding box, fallback ML Kit scripts
- Document translation uses active providers (not hardcoded Google Free)
- PDF parser rewritten with pdfrx for robust image + text extraction
- EPUB parser extracts image dimensions from style/attributes
- ImageEditor smarter inpainting (sampling surrounding pixels, not just white)
- ImageEditor contrast-aware text color (dark on light, light on dark)
- TextRegion class updated with regionType field
- DOCX parser extracts image dimensions from DrawingML (cx/cy EMU to points)
- Font selection in settings (NotoSans, NotoSerif, OpenSans, Roboto, Lato, ComicNeue)
- AppSettings: mangaFont, autoOcr, autoFootnotes fields added
- Settings provider: updateMangaFont method added

---

## 🔬 تحقیق Docling — Gap Analysis

### فایل‌های تحقیق:
- `/data/workspace/docling-deep-research.md` — 1035 خط (معماری + gap analysis + plan)
- `/data/workspace/docling-export-ocr-research.md` — 668 خط (export + OCR + tables)

### یافته‌های کلیدی Docling:

#### 1. Tree-based Document Model
Docling از `DoclingDocument` استفاده می‌کنه — درختی با parent-child relationships.
هر element داره: `self_ref` (مسیر), `parent`, `children`, `prov` (provenance).
**ما نداریم:** لیست ساده `List<PageLayout>` بدون parent-child.

#### 2. Provenance Tracking
هر element داره: `page_no`, `charspan` (بازه کاراکتر), `bbox` (موقعیت).
**ما نداریم:** فقط position داریم، charspan نداریم.

#### 3. `orig` + `text` Pattern
`TextItem` دوتا فیلد داره: `orig` (متن اصلی محفوظ) و `text` (متن ترجمه شده).
**ما نداریم:** متن اصلی overwrite میشه.

#### 4. Multi-stage Pipeline
Docling 8 مرحله داره: Preprocess → Layout → OCR → Postprocess → Table → Assemble → ReadingOrder → Enrichment.
**ما داریم:** 1 مرحله ساده (parse → translate → export).

#### 5. Reading Order
بین صفحات reading order تشخیص داده میشه.
**ما نداریم:** هر صفحه مستقل پردازش میشه.

#### 6. Serializer Pattern
هر فرمت خروجی یه serializer جداگانه داره (Markdown, HTML, JSON, YAML).
**ما داریم:** فقط PDF/DOCX/EPUB/TXT.

#### 7. Table Cell Extraction
سلول به سلول با position و row/column index.
**ما داریم:** فقط rows ساده.

#### 8. OCR
6 OCR engine پشتیبانی میشه (Tesseract, EasyOCR, ...).
**ما داریم:** فقط google_mlkit برای manga.

---

## 🎯 برنامه اجرا (بر اساس Docling)

### فاز 1: Data Model بهبود (هفته ۱-۲) 🔴 P0
| # | کار | وضعیت |
|---|-----|-------|
| 1.1 | اضافه کردن `ProvenanceItem` (page_no, charspan, bbox) | ✅ |
| 1.2 | اضافه کردن `orig` field به TextBlock | ✅ |
| 1.3 | `BoundingBox` class | ✅ |
| 1.4 | `DocItemLabel` enum (text, paragraph, title, listItem, code, ...) | ✅ |
| 1.5 | `ContentLayer` enum (body, furniture, notes) | ✅ |
| 1.6 | `TableCellPosition` class | ✅ |
| 1.7 | `selfRef` + `readingOrder` در هر element | ✅ |
| 1.8 | Label detection در PDF parser (title, header, list, code) | ✅ |
| 1.9 | Label detection در DOCX parser (heading, text) | ✅ |
| 1.10 | Label detection در EPUB parser (h1-title, h2-h6-header) | ✅ |
| 1.11 | Pipeline: orig field + table cell translation | ✅ |
| 1.12 | Tree-based document model (parent-child) | ⏳ فاز ۲ |

### فاز 2: Pipeline چند مرحله‌ای (هفته ۳-۴) 🟡 P1
| # | کار | وضعیت |
|---|-----|-------|
| 2.1 | PipelineStage interface | ✅ |
| 2.2 | PipelineContext (shared state between stages) | ✅ |
| 2.3 | PagePreprocessingStage (clean empty/zero-size elements) | ✅ |
| 2.4 | LayoutPostprocessStage (sort by position, assign reading order) | ✅ |
| 2.5 | ReadingOrderStage (cross-page, LTR/RTL support) | ✅ |
| 2.6 | MultiStagePipeline (orchestrator) | ✅ |
| 2.7 | createDefaultPipeline() factory | ✅ |

### فاز 3: Export Serializers (هفته ۵-۶) 🟢 P2
| # | کار | وضعیت | پیچیدگی |
|---|-----|-------|---------|
| 3.1 | DocumentSerializer interface + SerializerParams | ✅ | Easy |
| 3.2 | JsonSerializer (structured JSON with positions) | ✅ | Easy |
| 3.3 | HtmlSerializer (semantic HTML with styles) | ✅ | Easy |
| 3.4 | MarkdownSerializer (headings, lists, tables, code) | ✅ | Easy |
| 3.5 | Serializer Registry (getSerializer, availableFormats) | ✅ | Easy |
| 3.6 | LayoutExporter: exportToJson, exportToHtml, exportToMarkdown | ✅ | Easy |
| 3.7 | Table structure در exports | ✅ | Medium |
| 3.8 | Heading hierarchy detection (title/h1, section/h2-h6) | ✅ | Medium |

### فاز 4: Advanced Features (هفته ۷+) ⚪ P3
| # | کار | وضعیت | پیچیدگی |
|---|-----|-------|---------|
| 4.1 | OcrStage (google_mlkit, auto-detect scanned pages) | ✅ | Medium |
| 4.2 | ImageClassificationStage (heuristic: icon/banner/sidebar/chart) | ✅ | Easy |
| 4.3 | FootnoteStage (wire FootnoteService, auto-detect terms) | ✅ | Easy |
| 4.4 | createDefaultPipeline() with all 5 stages | ✅ | Easy |
| 4.5 | createSimplePipeline() without OCR | ✅ | Easy |
| 4.6 | Chart data extraction (VLM-based) | ⏳ | Hard |
| 4.7 | Code/formula extraction (VLM-based) | ⏳ | Hard |

---

## 📚 منابع معماری

### Docling (IBM Research)
- **Repo**: https://github.com/docling-project/docling
- **Data Model**: `DoclingDocument` tree با `TextItem`, `Picture`, `Table` — هرکدام با provenance
- **Pipeline**: 8 مرحله (Preprocess → Layout → OCR → Postprocess → Table → Assemble → ReadingOrder → Enrichment)
- **Export**: Serializer pattern — `MarkdownDocSerializer`, `HTMLDocSerializer`, `JsonDocSerializer`
- **Key pattern**: `element.text` mutable, `element.orig` preserved
- **Key classes**: `DoclingDocument`, `NodeItem`, `ProvenanceItem`, `BoundingBox`, `ReadingOrderModel`
- **Translation example**: `docs/examples/translate.py`

### تحقیقات تکمیلی
- `/data/workspace/docling-deep-research.md` — معماری کامل Docling + gap analysis
- `/data/workspace/docling-export-ocr-research.md` — export formats + OCR + tables
- `/data/workspace/translation-app-research.md` — بررسی DeepL, manga-image-translator

---

## 🏗️ ساختار فایل‌های فعلی

```
lib/features/document_import/
├── domain/
│   ├── entities/
│   │   ├── document_element.dart     ← DocumentElement, PageLayout, DocumentLayout
│   │   ├── layout_parser.dart        ← LayoutParser interface
│   │   ├── document_content.dart     ← DocumentContent, DocumentPage (قدیمی)
│   │   └── document_parser.dart      ← ParserResult, ImportError (قدیمی)
│   └── services/
│       ├── layout_translation_pipeline.dart  ← translate text elements
│       ├── layout_exporter.dart              ← rebuild PDF/DOCX/EPUB
│       ├── document_processor.dart           ← قدیمی
│       └── document_import_pipeline.dart     ← قدیمی
├── data/
│   ├── parsers/
│   │   ├── pdf_layout_parser.dart    ← PDF با position extraction
│   │   ├── docx_layout_parser.dart   ← DOCX با image extraction
│   │   ├── epub_layout_parser.dart   ← EPUB با content extraction
│   │   ├── pdf_parser.dart           ← قدیمی
│   │   ├── docx_parser.dart          ← قدیمی
│   │   ├── epub_parser.dart          ← قدیمی
│   │   ├── txt_parser.dart           ← قدیمی
│   │   └── comic_parser.dart         ← قدیمی
│   ├── file_type_detector.dart
│   └── parser_registry.dart
```

---

## 🔧 مشکلات شناخته شده

1. **Google Free ignores TranslationProfile** — محدودیت ذاتی API
2. **FootnoteService وجود داره ولی وصل نیست** — نیاز به wiring
3. **Font Selection UI نیست** — فقط Noto Sans Arabic در export
4. **Manga layout parser نیست** — فقط comic_parser قدیمی
5. **TextTranslationScreen و MangaTranslationScreen هنوز layout-preserving نیستن** — از translationJobProvider ساده استفاده می‌کنن

---

## 📊 آمار release ها

| Version | تاریخ | وضعیت | توضیح |
|---------|-------|-------|-------|
| v6.8.0 | 2026-07-28 | ✅ | Release baseline |
| v6.8.1 | 2026-07-28 | ✅ | Export + Save + Profiles |
| v6.9.0 | 2026-07-29 | ✅ CI | Layout-preserving architecture |
| v6.10.0 | - | ⏳ | Docling-inspired improvements |
