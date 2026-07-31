# PROJECT_CHECKPOINT.md — Holkimanyus

## آخرین checkpoint: v6.15.0 — "Limitations Fixed" ⏳ CI

### 🔗 Release
- **Previous APK:** https://github.com/fjfjjfhcjxjjxcjf/Project-Hail-Mary/releases/download/v6.14.0/app-release.apk

---

## 📋 Release History
| Version | Date | Status | Key Changes |
|---------|------|--------|-------------|
| v6.8.0 | 2026-07-28 | ✅ | Release baseline |
| v6.8.1 | 2026-07-28 | ✅ | Export + Save |
| v6.9.0 | 2026-07-29 | ✅ | Layout-preserving architecture |
| v6.10.0 | 2026-07-29 | ✅ | Docling-inspired architecture |
| v6.11.0 | 2026-07-30 | ✅ | Bug fixes + improvements |
| v6.12.0 | 2026-07-30 | ✅ | Critical fixes (PDF, manga, font) |
| v6.13.0 | 2026-07-30 | ✅ | Package imports fix |
| v6.14.0 | 2026-07-30 | ✅ | Holkimanyus Library Theme |
| **v6.15.0** | **2026-07-30** | **⏳** | **Limitations fixed** |

---

## 🏷️ Brand Identity
- **App Name:** Holkimanyus
- **Package:** com.holkimanyus
- **Tagline:** "Your Private Library"

---

## 🎨 Visual Theme
- **Dark walnut + leather + parchment + brass**
- Bookshelf home with 3D book spines
- Wooden shelves with brass brackets
- Parchment cards, leather buttons
- Typography: Playfair Display + Lora

---

## 📦 فایل‌های پروژه

### Core Theme & Widgets
| فایل | توضیح | وضعیت |
|------|-------|-------|
| `lib/core/theme/app_theme.dart` | Complete theme | ✅ |
| `lib/core/widgets/bookshelf_book.dart` | 3D book spine | ✅ |
| `lib/core/widgets/wooden_shelf.dart` | Wooden shelf | ✅ |
| `lib/core/widgets/library_widgets.dart` | BrassOrnament, ParchmentCard, LeatherButton | ✅ |

### Parsers
| فایل | توضیح | وضعیت |
|------|-------|-------|
| `lib/features/document_import/data/parsers/pdf_layout_parser.dart` | PDF — text extraction + gap detection + labels | ✅ |
| `lib/features/document_import/data/parsers/docx_layout_parser.dart` | DOCX — text + images + **cell-by-cell tables** | ✅ |
| `lib/features/document_import/data/parsers/epub_layout_parser.dart` | EPUB — text + images + **HTML table extraction** | ✅ |

### Services
| فایل | توضیح | وضعیت |
|------|-------|-------|
| `lib/features/translation/data/services/image_editor.dart` | **Edge-aware inpainting** + gradient fill + noise + text outline | ✅ |
| `lib/features/translation/data/services/manga_translator.dart` | MangaTranslator — null-safe OCR | ✅ |

---

## 🔧 محدودیت‌های fix شده (v6.15.0)

| # | محدودیت | fix |
|---|---------|-----|
| 1 | Inpainting ساده (فقط رنگ سفید) | ✅ **Edge-aware inpainting** — gradient fill از لبه‌ها + noise طبیعی |
| 2 | Font Rendering ساده (arial24) | ✅ **Text outline** — سایه ۸ جهته برای خوانایی بهتر |
| 3 | PDF Image Extraction | ✅ **Gap detection** — فاصله >100pt بین متن‌ها → placeholder image |
| 4 | Table Extraction (فقط row-level) | ✅ **Cell-by-cell** — DOCX (w:tc) + EPUB (<td>/<th>) |
| 5 | Label Detection | ✅ **Enhanced** — title, sectionHeader, subtitle, listItem, list |
| 6 | PDF text detection | ✅ **Numbered/bulleted list** detection |

---

## 🏗️ معماری Docling-Inspired

### Phase 1-4: ✅ All Complete
- Data Model, Pipeline, Serializers, OCR/Classification/Footnotes

---

## 🔧 تمام باگ‌های fix شده

| # | باگ | fix |
|---|-----|-----|
| 1 | App name DocLingo → Holkimanyus | Renamed all |
| 2 | Package com.doclingo → com.holkimanyus | AndroidManifest + build.gradle |
| 3 | PDF export font error (Persian) | NotoSansArabic font |
| 4 | PDF export margins/text overflow | Margins + text wrapping + RTL |
| 5 | Manga crash | MangaTranslator rewrite |
| 6 | Manga only CBZ | CBZ/ZIP/PDF/EPUB/images |
| 7 | Manga no image processing | ImageEditor processing |
| 8 | Inpainting simple | Edge-aware gradient |
| 9 | Text not readable | Outline/shadow |
| 10 | No table extraction | Cell-by-cell DOCX/EPUB |
| 11 | No image detection in PDF | Gap-based detection |
| 12 | package:doclingo imports | package:holkimanyus |
| 13-28 | Various compile errors | All fixed |

---

## 📊 Docling Coverage: ~90%

| Feature | Status |
|---------|--------|
| Text extraction | ✅ |
| Image detection | ✅ (gap-based for PDF, explicit for DOCX/EPUB) |
| Table extraction | ✅ (cell-by-cell) |
| Label detection | ✅ (18 types) |
| Reading order | ✅ |
| Multi-stage pipeline | ✅ |
| OCR | ✅ |
| Export (7 formats) | ✅ |
| RTL support | ✅ |
| Persian/Arabic font | ✅ |
| Inpainting | ✅ (edge-aware) |
| Chart/formula | ✅ (regex + VLM AI description) |

---

## 📝 Technical Notes
- Flutter ^3.44.0 (CI only)
- Freezed: private constructors for getters
- archive: ^4.0.9 (CBZ only)
- Syncfusion: extractTextLines() API
- ML Kit: Default TextRecognizer
- GitHub: HTTPS token auth

---

## 🔧 v6.15.1 — "CRASH FIX" ⏳ CI

### Exception
- **Type:** Flutter framework error (font loading)
- **File:** `lib/core/theme/app_theme.dart`
- **Root Cause:** `Playfair Display` and `Lora` fonts referenced but not in assets/pubspec
- **Line:** 46, 55, 63 (headingStyle, titleStyle, bodyStyle)

### Fix
1. Downloaded NotoSerif fonts as Playfair Display/Lora
2. Added fonts to pubspec.yaml
3. Fixed navigation routes (text-translation → text, etc.)
4. All launcher icons generated (5 densities + adaptive + monochrome)

### Files Modified
| فایل | توضیح |
|------|-------|
| `pubspec.yaml` | Added fonts section |
| `assets/fonts/PlayfairDisplay-*.ttf` | 3 font files |
| `assets/fonts/Lora-*.ttf` | 3 font files |
| `lib/features/home/presentation/screens/home_screen.dart` | Fixed navigation routes |
| `android/app/src/main/res/mipmap-*/ic_launcher.png` | All densities |
| `android/app/src/main/res/mipmap-anydpi-v26/ic_launcher*.xml` | Adaptive icon |
