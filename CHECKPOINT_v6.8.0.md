# DocLingo v6.8.0 — Checkpoint: Audit & Research Report
## Date: 2026-07-28

---

## 🔴 CRITICAL BUGS (Blocking Core Functionality)

### BUG-1: PDF Export is Empty/Unreadable
- **File:** `lib/features/translation/data/services/export_service.dart`
- **Root Cause:** Uses `PdfStandardFont(PdfFontFamily.helvetica, 12)` — Helvetica **cannot display Arabic/Persian/Japanese characters**
- **Result:** PDF renders blank or shows boxes for RTL languages
- **Also:** RTL direction is commented out (line 76-77)
- **Fix Needed:** Use Unicode TTF font (e.g., Noto Sans) embedded in PDF, or use `PdfTrueTypeFont` with a loaded TTF

### BUG-2: DOCX Export is Corrupt
- **Root Cause:** Creates raw XML and saves as `.docx` — but DOCX requires a ZIP archive with `content_types.xml`, `document.xml`, etc.
- **Result:** No word processor can open the file
- **Fix Needed:** Use `archive` package to create proper OOXML ZIP structure

### BUG-3: EPUB Export is Corrupt
- **Root Cause:** Creates bare HTML and saves as `.epub` — EPUB requires ZIP with `mimetype`, `META-INF/container.xml`, `content.opf`, etc.
- **Result:** No e-reader can open the file
- **Fix Needed:** Use `archive` package to create valid EPUB structure

### BUG-4: Manga/Comic "No Text to Translate"
- **Files:** `comic_parser.dart` → `translation_screen.dart`
- **Root Cause:** Comic parser returns placeholder text `[Page 1: image001.jpg]` — no OCR is performed. `TranslationScreen._importDocument()` only reads `content.extractedText` and **completely ignores `DocumentContent.images`**
- **Result:** Any image-based file (manga, comic, scanned PDF) shows "no text"
- **Fix Needed:** Trigger OCR on extracted images → translate OCR text → clean images → overlay translated text

### BUG-5: TranslationProfile Changes Have No Visible Effect
- **Root Cause:** Profile prompts (`balanced`, `natural`, `literary`, `novel`) are **nearly identical** — same anti-censorship rules, same instructions. Only subtle wording differences.
- **Also:** `academic`, `technical`, `children`, `poetry` prompts are one-liners with no anti-censorship rule (inconsistent)
- **Google Free:** Ignores profiles entirely (no system prompt sent)
- **Fix Needed:** Make each profile truly distinct (different tone, formality, style instructions, temperature)

### BUG-6: No Save/Download Option
- **All exports use** `Share.shareXFiles()` — no file browser, no direct save
- **Fix Needed:** Add `file.saveTo()` or platform SAF (Storage Access Framework) picker

### BUG-7: Recent Translations Not Properly Resumable
- **Root Cause:** Tapping a recent job only restores source text to text field — does NOT restore translation, does NOT load the file/document, does NOT resume failed jobs
- **Also:** Duplicate history button in app bar
- **Fix Needed:** Store full job state (source + translation + file path + settings). Resume/View/Start Over options. Remove duplicate button.

### BUG-8: Footnotes Not Generated
- **Root Cause:** `FootnoteService` exists but is **never called** — instantiated in `TranslationDataSourceImpl` but never referenced after initialization
- **Also:** No LLM prompt requests footnotes
- **Fix Needed:** Wire `FootnoteService` into translation pipeline. Add footnote generation prompt. Include footnotes in export.

### BUG-9: Glossary Text Error
- **Issue:** "نارUTO" should be "ناروتو"
- **Fix Needed:** Correct glossary entry

---

## 🟡 IMPORTANT MISSING FEATURES

### 1. No Separate Screens for Different Content Types
- Document Translation, Text Translation, Manga/Comic Translation all share ONE screen
- User wants separate dedicated screens for each

### 2. No Custom Font Selection
- No UI for choosing translation fonts
- PDF/DOCX exports use hardcoded fonts only

### 3. PDF Parser Doesn't Extract Images
- Only extracts text from PDF — embedded images (scanned pages) are ignored
- Returns "no extractable text" error for scanned PDFs without attempting OCR

### 4. MangaTranslator Not Wired Into Pipeline
- `MangaTranslator` service exists with OCR + text replacement
- But it's never called during document import or translation

### 5. ImageEditor Not Used
- `ImageEditor` service exists for cleaning/replacing text on images
- Never called in the translation flow

### 6. Translation Cache Doesn't Persist
- No SQLite/DB cache for translations — crash = lost work
- Calibre uses SQLite cache for crash recovery and resume

### 7. No Progress During Translation
- Progress callback exists but parsers don't update it
- CancellationToken accepted but never passed to parsers

---

## 📊 Architecture Analysis (from Calibre & Manga Translator Research)

### What Calibre Does Right
1. **Plumber Pipeline:** Converts any format → intermediate OEB → extract text + images → translate → reassemble
2. **Placeholder System:** Replace non-translatable elements (images, code, `<br>`) with `{{id_NNNNN}}` tokens → translate → restore originals
3. **SQLite Cache:** Paragraph-level cache keyed by (file + engine + language + settings) — enables crash recovery
4. **Position Control:** Configurable translation placement (above, below, left, right, replace-only)
5. **Merge Mode:** Batches short paragraphs (up to 1800 chars) for efficient API calls, then splits back
6. **Metadata Preservation:** Updates title, language, tags after translation
7. **Engine Abstraction:** Standardized API interface with streaming, batch, multi-key rotation, proxy support

### What Manga Translator Does Right
1. **OCR Pipeline:** ML Kit TextRecognizer with language-specific scripts (Japanese, Korean, etc.)
2. **Region Classification:** speechBubble, narrationBox, sfx, panel, background, character
3. **Reading Order:** RTL sorting for manga (right-to-left, top-to-bottom)
4. **Batch Translation:** All text across pages translated together for context consistency
5. **Image Cleaning:** White-fill detected text regions before overlay
6. **Smart Text Replacement:** Font size = 60% region height, contrast color sampling, centered placement
7. **SFX Handling:** Configurable behavior (translate, keep original, custom)

### DocLingo's Current Architecture
- **ParserRegistry** ✅ (good pattern)
- **DocumentContent model** ✅ (pages + images + metadata)
- **But:** Images are extracted but never used in translation
- **But:** OCR exists but never triggered
- **But:** Reconstruction exists but never produces valid output files
- **But:** No caching, no progress, no resume

---

## 🎯 Recommended Architecture (v7.0.0 Roadmap)

### Phase A: Fix Foundation (Critical Bugs)
1. Fix PDF export (Unicode fonts)
2. Fix DOCX export (proper ZIP structure)
3. Fix EPUB export (proper ZIP structure)
4. Add Save button (not just Share)
5. Fix Glossary text error

### Phase B: Image/Manga Pipeline
1. Wire OCR into document import (auto-detect scanned pages)
2. Wire MangaTranslator into translation flow
3. Wire ImageEditor for text cleaning + replacement
4. Separate UI for manga/comic translation
5. Manga-specific settings (bubble detection, SFX handling)

### Phase C: Translation Quality
1. Rewrite all TranslationProfile prompts (truly distinct)
2. Wire FootnoteService into translation pipeline
3. Add footnote generation to LLM prompts
4. Include footnotes in export
5. Add custom font selection

### Phase D: UX & Persistence
1. Separate screens: Text Translation, Document Translation, Manga
2. Fix Recent Translations (full resume capability)
3. Add translation cache (SQLite)
4. Add progress during translation
5. Remove duplicate history button

### Phase E: Advanced Features
1. Placeholder system for layout preservation (like Calibre)
2. Bilingual mode (original + translation side by side)
3. Translation position control
4. Merge mode for efficient API calls
5. Engine abstraction (unified API interface)

---

## 📁 Key Files to Modify

| File | Changes Needed |
|------|---------------|
| `export_service.dart` | Unicode fonts, proper DOCX/EPUB, Save option |
| `translation_screen.dart` | Separate screens, recent jobs resume, Save button |
| `translation_data_source.dart` | Wire footnotes, fix timeout, profile prompts |
| `document_import_pipeline.dart` | Wire OCR, pass cancellation, progress |
| `pdf_parser.dart` | Extract images, not just text |
| `comic_parser.dart` | Trigger OCR on extracted images |
| `translation_job.dart` | Rewrite profile prompts |
| `document_content.dart` | Add persistence, OCR status |
| `glossary_service.dart` | Fix text error |
| `manga_translator.dart` | Wire into pipeline |
| `image_editor.dart` | Wire into pipeline |
| `footnote_service.dart` | Wire into pipeline |

---

## ✅ What's Working
- Text Translation (raw text input)
- Google Free basic translation
- AI providers (OpenRouter, OpenAI, etc) with system prompt
- Glossary storage (Hive)
- Export Dialog UI
- Document Import (TXT, EPUB, DOCX, PDF text, CBZ images)
- Language selection
- Provider management
- Recent jobs list (basic)

---

## 📊 Statistics
- Total bugs found: 9 critical, 7 important missing features
- Files needing modification: ~12
- Estimated effort: 3-5 sessions for Phase A-D
