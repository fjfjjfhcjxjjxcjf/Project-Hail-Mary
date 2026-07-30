# PROJECT_CHECKPOINT.md — Holkimanyus

## آخرین checkpoint: v6.14.0 — "Holkimanyus Library Theme" ✅ CI PASSED

### 🔗 Release
- **APK:** https://github.com/fjfjjfhcjxjjxcjf/Project-Hail-Mary/releases/download/v6.14.0/app-release.apk
- **Release page:** https://github.com/fjfjjfhcjxjjxcjf/Project-Hail-Mary/releases/tag/v6.14.0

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
| v6.12.0 | 2026-07-30 | ✅ | Critical fixes (PDF, manga, font) |
| v6.13.0 | 2026-07-30 | ✅ | Package imports fix |
| **v6.14.0** | **2026-07-30** | **✅** | **Holkimanyus Library Theme** |

---

## 🏷️ Brand Identity
- **App Name:** Holkimanyus (formerly DocLingo)
- **Package:** com.holkimanyus
- **Tagline:** "Your Private Library"
- **Design Philosophy:** Antique European private library + premium digital bookshelf

---

## 🎨 Visual Theme (v6.14.0)

### Color Palette
| Name | Hex | Usage |
|------|-----|-------|
| Primary | #3B2617 | Dark walnut — app bar, headers |
| Secondary | #7B5A39 | Leather brown — secondary elements |
| Accent | #C89B4A | Brass gold — icons, highlights, buttons |
| Paper | #F2E6D3 | Parchment — text on dark backgrounds |
| Ivory | #FFF8F0 | Warm ivory — lightest text |
| Leather | #5C3A1E | Dark leather — buttons, dividers |
| Wood | #2A1A0E | Dark wood — background |
| WoodLight | #4A3425 | Lighter wood — surfaces |
| Brass | #D4A853 | Bright brass — ornaments, icons |
| Parchment | #F5ECD7 | Old parchment — card backgrounds |
| TextDark | #2A1A0E | Dark text on parchment |

### Book Spine Colors (10 variations)
- Dark red leather (#8B2500)
- Dark green (#1B4332)
- Navy blue (#1A1A5C)
- Burgundy (#5C1A1A)
- Walnut brown (#3B2617)
- Dark brown (#2C1810)
- Deep purple (#4A1942)
- Royal blue (#0D3B66)
- Russet (#6B4226)
- Forest green (#2D4A22)

### Typography
- **Headings:** Playfair Display (serif, elegant)
- **Body:** Lora (readable serif)
- **RTL/LTR:** Both supported

---

## 📦 فایل‌های پروژه

### Core Theme & Widgets
| فایل | توضیح | وضعیت |
|------|-------|-------|
| `lib/core/theme/app_theme.dart` | Complete theme — colors, typography, card/button/input/dialog/snackBar/bottomNav themes | ✅ |
| `lib/core/widgets/bookshelf_book.dart` | 3D book spine widget — hover lift animation, gold details, progress bar, leather gradient | ✅ |
| `lib/core/widgets/wooden_shelf.dart` | Wooden shelf — brass brackets, section labels, wood plank surface | ✅ |
| `lib/core/widgets/library_widgets.dart` | BrassOrnament divider, ParchmentCard, LeatherButton | ✅ |

### Core Architecture
| فایل | توضیح | وضعیت |
|------|-------|-------|
| `lib/features/document_import/domain/entities/document_element.dart` | DocumentElement, PageLayout, DocumentLayout, BoundingBox, ProvenanceItem, DocItemLabel, ContentLayer | ✅ |
| `lib/features/document_import/domain/services/pipeline_stages.dart` | PipelineStage, MultiStagePipeline, 5 stages, createDefaultPipeline() | ✅ |
| `lib/features/document_import/domain/services/document_serializers.dart` | JsonSerializer, HtmlSerializer, MarkdownSerializer | ✅ |
| `lib/features/document_import/domain/services/layout_translation_pipeline.dart` | LayoutTranslationPipeline — orig field preservation | ✅ |
| `lib/features/document_import/domain/services/layout_exporter.dart` | Export to PDF/DOCX/EPUB/JSON/HTML/Markdown (RTL, Persian font, text wrapping) | ✅ |
| `lib/features/document_import/domain/services/ocr_classification_stages.dart` | OcrStage, ImageClassificationStage | ✅ |
| `lib/features/document_import/domain/services/footnote_stage.dart` | FootnoteStage | ✅ |

### Parsers
| فایل | توضیح | وضعیت |
|------|-------|-------|
| `lib/features/document_import/data/parsers/pdf_layout_parser.dart` | PDF — syncfusion text extraction, font/style detection | ✅ |
| `lib/features/document_import/data/parsers/docx_layout_parser.dart` | DOCX — DrawingML image dimensions (cx/cy EMU) | ✅ |
| `lib/features/document_import/data/parsers/epub_layout_parser.dart` | EPUB — image extraction from style/attributes | ✅ |

### Services
| فایل | توضیح | وضعیت |
|------|-------|-------|
| `lib/features/translation/data/services/manga_translator.dart` | MangaTranslator — null-safe OCR, fallback scripts, region classification | ✅ |
| `lib/features/translation/data/services/image_editor.dart` | ImageEditor — smart inpainting, contrast-aware text, TextRegion | ✅ |
| `lib/features/translation/data/services/footnote_service.dart` | FootnoteService | ✅ |

### Screens
| فایل | توضیح | وضعیت |
|------|-------|-------|
| `lib/features/home/presentation/screens/home_screen.dart` | Bookshelf home — wooden shelves, quick actions, brass ornaments | ✅ |
| `lib/features/document_translation/presentation/screens/document_translation_screen.dart` | Document translation — provider selector, pipeline, 7 exports | ✅ |
| `lib/features/text_translation/presentation/screens/text_translation_screen.dart` | Text translation | ✅ |
| `lib/features/manga_translation/presentation/screens/manga_translation_screen.dart` | Manga — CBZ/ZIP/PDF/EPUB/images, OCR, ImageEditor processing | ✅ |
| `lib/features/settings/presentation/screens/settings_screen.dart` | Settings — library theme, parchment cards, brass ornaments | ✅ |

### Settings
| فایل | توضیح | وضعیت |
|------|-------|-------|
| `lib/features/settings/domain/entities/app_settings.dart` | AppSettings — mangaFont, autoOcr, autoFootnotes | ✅ |
| `lib/features/settings/presentation/providers/settings_provider.dart` | SettingsNotifier — updateTheme, updateMangaFont, etc. | ✅ |

### Assets
| فایل | توضیح | وضعیت |
|------|-------|-------|
| `assets/fonts/NotoSansArabic-Regular.ttf` | Persian/Arabic font for PDF export | ✅ |

---

## 🏗️ معماری Docling-Inspired

### Phase 1: Data Model ✅
- ProvenanceItem, BoundingBox, DocItemLabel (18 types), ContentLayer
- orig field, selfRef, readingOrder
- Label detection: PDF/DOCX/EPUB

### Phase 2: Multi-stage Pipeline ✅
- 5 stages: Preprocess → Classify → Order → OCR → Footnotes
- PipelineContext, createDefaultPipeline(), createSimplePipeline()

### Phase 3: Export Serializers ✅
- JsonSerializer, HtmlSerializer, MarkdownSerializer
- SerializerParams, Serializer Registry

### Phase 4: Advanced Features ✅
- OcrStage (google_mlkit), ImageClassificationStage (heuristic)
- FootnoteStage (auto-detect terms)

---

## 🔧 تمام باگ‌های fix شده

| # | باگ | fix |
|---|-----|-----|
| 1 | App name DocLingo → Holkimanyus | Renamed in all files |
| 2 | Package com.doclingo → com.holkimanyus | AndroidManifest + build.gradle |
| 3 | PDF export font error (Persian) | NotoSansArabic font loading |
| 4 | PDF export margins = 0 | 0.5 inch margins |
| 5 | PDF export text overflow | Text wrapping with measureString |
| 6 | PDF export RTL not supported | RTL alignment |
| 7 | Manga "detect text" crash | MangaTranslator rewrite |
| 8 | Manga only supports CBZ | CBZ/ZIP/PDF/EPUB/images |
| 9 | Manga no image processing | ImageEditor processing added |
| 10 | num to double cast | .toDouble() |
| 11 | Rect undefined | dart:ui import |
| 12 | PDF parser pdfrx wrong API | Rewritten with syncfusion |
| 13 | EPUB image dimensions hardcoded | Extract from style/attributes |
| 14 | DOCX image dimensions hardcoded | DrawingML cx/cy EMU |
| 15 | ImageEditor white fill | Smart inpainting |
| 16 | ImageEditor bad text color | Contrast-aware text |
| 17 | MangaTranslator duplicate rect/text | Removed duplicate block |
| 18 | Settings duplicate sections | Removed |
| 19 | Icons.footnotes undefined | Icons.short_text |
| 20 | PdfFontStyle.contains() | PdfFontStyle.== |
| 21 | BoundingBox.merge height bug | other.bottom |
| 22 | package:doclingo imports | package:holkimanyus |
| 23 | CardTheme → CardThemeData | Fixed type |
| 24 | DialogTheme → DialogThemeData | Fixed type |
| 25 | AnimatedBuilder API | animation param |
| 26 | Icons.comic_bubble | Icons.menu_book |
| 27 | SettingsNotifier missing methods | Used existing methods |
| 28 | AppThemeMode not imported | Added import |

---

## 🎨 UI Widgets Added

| Widget | Description |
|--------|-------------|
| `BookshelfBook` | 3D book spine with hover lift, gold details, progress |
| `WoodenShelf` | Wooden shelf with brass brackets, section label |
| `BrassOrnament` | Decorative brass divider with center circle |
| `ParchmentCard` | Parchment-styled card for content areas |
| `LeatherButton` | Dark leather button with brass border |

---

## 📊 Docling Coverage: ~85%

| Feature | Docling | Holkimanyus | Status |
|---------|---------|-------------|--------|
| Tree-based model | ✅ | ⚠️ Flat | Partial |
| Provenance tracking | ✅ | ✅ | Done |
| orig + text | ✅ | ✅ | Done |
| Reading order | ✅ | ✅ | Done |
| Multi-stage pipeline | ✅ | ✅ | Done |
| Heading hierarchy | ✅ | ✅ | Done |
| Table extraction | ✅ | ⚠️ Row-level | Partial |
| Image classification | ✅ | ✅ | Done |
| Markdown/HTML/JSON export | ✅ | ✅ | Done |
| OCR scanned PDF | ✅ | ✅ | Done |
| Persian/Arabic font | ❌ | ✅ | Done |
| Manga image processing | ❌ | ✅ | Done |
| Antique library UI | ❌ | ✅ | Done |

---

## 🎯 محدودیت‌های فعلی

1. **Inpainting:** Smart color sampling (نه ML-based)
2. **Font Rendering:** img.arial24 برای تصاویر
3. **PDF Image Extraction:** Syncfusion فقط text
4. **Table Extraction:** Row-level
5. **Chart/Formulas:** Not yet

---

## 📝 Technical Notes

- **Flutter:** ^3.44.0 (CI only, no local SDK)
- **CI:** flutter analyze --no-fatal-infos --no-fatal-warnings
- **Freezed:** Private constructors for getters
- **archive:** ^4.0.9 (CBZ only, no CBR)
- **Syncfusion:** extractTextLines() API
- **ML Kit:** Default TextRecognizer
- **GitHub:** HTTPS token auth
- **App Name:** Holkimanyus
- **Package:** com.holkimanyus
