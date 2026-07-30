# PROJECT_CHECKPOINT.md — Holkimanyus

## آخرین checkpoint: v6.12.0 — "Rename + Critical Fixes" ✅ CI PASSED

### 🔗 Release
- **APK:** https://github.com/fjfjjfhcjxjjxcjf/Project-Hail-Mary/releases/download/v6.12.0/app-release.apk
- **Release page:** https://github.com/fjfjjfhcjxjjxcjf/Project-Hail-Mary/releases/tag/v6.12.0

---

## 📋 وضعیت کلی پروژه

### Release History
| Version | Date | Status | Key Changes |
|---------|------|--------|-------------|
| v6.8.0 | 2026-07-28 | ✅ | Release baseline |
| v6.8.1 | 2026-07-28 | ✅ | Export + Save |
| v6.9.0 | 2026-07-29 | ✅ | Layout-preserving architecture |
| v6.10.0 | 2026-07-29 | ✅ | Docling-inspired architecture |
| v6.11.0 | 2026-07-30 | ✅ | Bug fixes + improvements |
| **v6.12.0** | **2026-07-30** | **✅** | **Rename to Holkimanyus + critical fixes** |

---

## 📦 فایل‌های پروژه

### Core Architecture
| فایل | توضیح | وضعیت |
|------|-------|-------|
| `lib/features/document_import/domain/entities/document_element.dart` | DocumentElement (TextBlock, ImageBlock, TableBlock), PageLayout, DocumentLayout, BoundingBox, ProvenanceItem, DocItemLabel, ContentLayer | ✅ |
| `lib/features/document_import/domain/services/pipeline_stages.dart` | PipelineStage interface, MultiStagePipeline, PagePreprocessingStage, LayoutPostprocessStage, ReadingOrderStage, createDefaultPipeline(), createSimplePipeline() | ✅ |
| `lib/features/document_import/domain/services/document_serializers.dart` | DocumentSerializer interface, JsonSerializer, HtmlSerializer, MarkdownSerializer, SerializerParams, Serializer Registry | ✅ |
| `lib/features/document_import/domain/services/layout_translation_pipeline.dart` | LayoutTranslationPipeline — translates TextBlocks with orig field preservation | ✅ |
| `lib/features/document_import/domain/services/layout_exporter.dart` | LayoutExporter — export to PDF, DOCX, EPUB, JSON, HTML, Markdown (RTL support, Persian font) | ✅ |
| `lib/features/document_import/domain/services/ocr_classification_stages.dart` | OcrStage (google_mlkit), ImageClassificationStage (heuristic) | ✅ |
| `lib/features/document_import/domain/services/footnote_stage.dart` | FootnoteStage (auto-detect terms, wire FootnoteService) | ✅ |

### Parsers
| فایل | توضیح | وضعیت |
|------|-------|-------|
| `lib/features/document_import/data/parsers/pdf_layout_parser.dart` | PDF parser — syncfusion text extraction, font size/style detection, label detection | ✅ |
| `lib/features/document_import/data/parsers/docx_layout_parser.dart` | DOCX parser — XML parsing, image extraction from DrawingML (cx/cy EMU), text formatting | ✅ |
| `lib/features/document_import/data/parsers/epub_layout_parser.dart` | EPUB parser — XHTML parsing, image extraction from style/attributes, mimeType detection | ✅ |

### Services
| فایل | توضیح | وضعیت |
|------|-------|-------|
| `lib/features/translation/data/services/manga_translator.dart` | MangaTranslator — null-safe OCR, fallback ML Kit scripts, region classification | ✅ |
| `lib/features/translation/data/services/image_editor.dart` | ImageEditor — smart inpainting (surrounding pixel sampling), contrast-aware text, TextRegion with regionType | ✅ |
| `lib/features/translation/data/services/footnote_service.dart` | FootnoteService — addDefinition, addReference, addCulturalNote, generateFootnotesSection | ✅ |

### Screens
| فایل | توضیح | وضعیت |
|------|-------|-------|
| `lib/features/document_translation/presentation/screens/document_translation_screen.dart` | Layout-preserving document translation — provider selector, pipeline integration, 7 export formats | ✅ |
| `lib/features/text_translation/presentation/screens/text_translation_screen.dart` | Simple text translation | ✅ |
| `lib/features/manga_translation/presentation/screens/manga_translation_screen.dart` | Manga/comic translation — import CBZ/ZIP/PDF/EPUB/images, OCR, translate, ImageEditor processing | ✅ |
| `lib/features/settings/presentation/screens/settings_screen.dart` | Settings — provider, theme, export format, font picker, Document Processing section | ✅ |
| `lib/features/home/presentation/screens/home_screen.dart` | Home screen — 4 Quick Actions | ✅ |

### Settings
| فایل | توضیح | وضعیت |
|------|-------|-------|
| `lib/features/settings/domain/entities/app_settings.dart` | AppSettings — mangaFont, autoOcr, autoFootnotes fields | ✅ |
| `lib/features/settings/presentation/providers/settings_provider.dart` | Settings provider — updateMangaFont method | ✅ |

### Assets
| فایل | توضیح | وضعیت |
|------|-------|-------|
| `assets/fonts/NotoSansArabic-Regular.ttf` | Persian/Arabic font for PDF export | ✅ |

---

## 🏗️ معماری Docling-Inspired

### Phase 1: Data Model ✅
- **ProvenanceItem** — page_no + BoundingBox + charspan
- **BoundingBox** — left, top, width, height + overlaps/merge
- **DocItemLabel** — 18 types (text, title, sectionHeader, listItem, code, picture, table, etc.)
- **ContentLayer** — body, furniture, notes
- **TableCellPosition** — row, col, BoundingBox
- **orig field** — preserves original text during translation
- **selfRef + readingOrder** — on every element
- **Label detection** — PDF (title, header, list, code), DOCX (heading), EPUB (h1-h6)

### Phase 2: Multi-stage Pipeline ✅
- **PipelineStage interface** — process(PageLayout, PipelineContext) → PageLayout
- **PipelineContext** — shared state, warnings, stage index
- **MultiStagePipeline** — orchestrates stages per page
- **PagePreprocessingStage** — clean empty/zero-size elements
- **LayoutPostprocessStage** — sort by position, assign reading order within page
- **ReadingOrderStage** — cross-page reading order, LTR/RTL support
- **createDefaultPipeline()** — 5 stages (Preprocess → Classify → Order → OCR → Footnotes)
- **createSimplePipeline()** — 3 stages without OCR

### Phase 3: Export Serializers ✅
- **DocumentSerializer interface** — serialize(DocumentLayout, SerializerParams) → String
- **JsonSerializer** — structured JSON with positions, metadata, imageMode
- **HtmlSerializer** — semantic HTML with styles, tables, headings
- **MarkdownSerializer** — headings, lists, tables, code blocks
- **SerializerParams** — includeImages, includePositions, includeMetadata, imageMode
- **Serializer Registry** — getSerializer(format), availableFormats

### Phase 4: Advanced Features ✅
- **OcrStage** — google_mlkit text recognition, auto-detect scanned pages
- **ImageClassificationStage** — heuristic (icon/banner/sidebar/chart)
- **FootnoteStage** — auto-detect unfamiliar terms, append footnotes section

---

## 🔧 باگ‌های fix شده (v6.12.0)

| # | باگ | fix |
|---|-----|-----|
| 1 | App name DocLingo → Holkimanyus | Renamed in all files (pubspec, AndroidManifest, build.gradle, main.dart, settings, etc.) |
| 2 | PDF export font error (Persian not supported) | NotoSansArabic font loading from assets |
| 3 | PDF export margins = 0 | 0.5 inch margins |
| 4 | PDF export text overflow | Text wrapping with measureString |
| 5 | PDF export RTL not supported | RTL alignment for Persian/Arabic |
| 6 | Manga "detect text" crash | MangaTranslator rewrite — null-safe, removed invalid scripts |
| 7 | Manga only supports CBZ | Expanded: CBZ, ZIP, PDF, EPUB, images |
| 8 | Manga translation doesn't process images | Added ImageEditor processing after translation |
| 9 | num to double cast in PDF exporter | Added .toDouble() |
| 10 | Rect undefined in manga_translator | Added dart:ui import |
| 11 | PDF parser pdfrx wrong API | Rewritten with syncfusion |
| 12 | EPUB image dimensions hardcoded | Extract from style/attributes |
| 13 | DOCX image dimensions hardcoded | Extract from DrawingML (cx/cy EMU) |
| 14 | ImageEditor white fill | Smart inpainting (sampling surrounding pixels) |
| 15 | ImageEditor bad text color | Contrast-aware text (dark on light, light on dark) |
| 16 | MangaTranslator duplicate rect/text | Removed duplicate block |
| 17 | Settings provider missing updateMangaFont | Added method |

---

## 📊 Docling Coverage: ~85%

| ویژگی | Docling | Holkimanyus | Status |
|--------|---------|-------------|--------|
| Tree-based document model | ✅ | ⚠️ Flat list | Partial |
| Provenance tracking | ✅ | ✅ | Done |
| orig + text field | ✅ | ✅ | Done |
| Reading order (cross-page) | ✅ | ✅ | Done |
| Multi-stage pipeline | ✅ | ✅ | Done |
| Heading hierarchy | ✅ | ✅ | Done |
| Table cell extraction | ✅ | ⚠️ Row-level | Partial |
| Image classification | ✅ | ✅ | Done |
| Markdown export | ✅ | ✅ | Done |
| HTML export | ✅ | ✅ | Done |
| JSON export | ✅ | ✅ | Done |
| OCR scanned PDF | ✅ | ✅ | Done |
| Persian/Arabic font | ❌ | ✅ | Done |
| Manga image processing | ❌ | ✅ | Done |

---

## 🎯 محدودیت‌های فعلی

1. **Inpainting:** حذف متن از تصویر با رنگ متوسط پیکسل‌های اطراف (نه ML-based inpainting)
2. **Font Rendering:** از `img.arial24` برای تصاویر استفاده می‌کنه (نه custom font)
3. **PDF Image Extraction:** Syncfusion فقط text extraction داره (نه image extraction با boundingBox)
4. **Table Extraction:** سطح row-level (نه cell-by-cell با ML)
5. **Chart/Formulas:** VLM-based extraction هنوز پیاده‌سازی نشده

---

## 📝 Technical Notes

- **Flutter/Dart NOT installed locally** — all builds via CI only
- **CI workflow:** `flutter analyze --no-fatal-infos --no-fatal-warnings`
- **Freezed classes** با getter نیاز به `const ClassName._()` دارن
- **archive package:** ^4.0.9 — CBR unsupported, only CBZ
- **Syncfusion PDF:** `extractTextLines()` API, `PdfTextLine.fontStyle` is enum
- **google_mlkit:** Default TextRecognizer (most reliable across devices)
- **GitHub:** HTTPS token auth only (SSH blocked)
- **App Name:** Holkimanyus (formerly DocLingo)
- **Package:** com.holkimanyus

---

## 🎨 v6.14.0 — Holkimanyus Library Theme

### Files Modified
| فایل | توضیح |
|------|-------|
| `lib/core/theme/app_theme.dart` | Complete theme — colors, typography, card/button/input/dialog themes |
| `lib/core/widgets/bookshelf_book.dart` | 3D book spine widget with hover animation, gold details, progress |
| `lib/core/widgets/wooden_shelf.dart` | Wooden shelf with brass brackets, section labels |
| `lib/core/widgets/library_widgets.dart` | BrassOrnament, ParchmentCard, LeatherButton |
| `lib/features/home/presentation/screens/home_screen.dart` | Bookshelf home with wooden shelves, quick actions |
| `lib/features/settings/presentation/screens/settings_screen.dart` | Library-themed settings with parchment cards |
| `lib/main.dart` | Updated to use new theme |

### Theme Colors
- Primary: #3B2617 (dark walnut)
- Secondary: #7B5A39 (leather brown)
- Accent: #C89B4A (brass gold)
- Paper: #F2E6D3 (parchment)
- Background: #2A1A0E (dark wood)
- Cards: #F5ECD7 (old parchment)
- Buttons: #5C3A1E (dark leather)

### Animations
- Book hover lift (300ms easeOutCubic)
- Shelf scrolling (horizontal)
- Soft fade transitions
- Gold glow on hover
