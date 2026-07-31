# Holkimanyus — Professional Document Reconstruction Engine
## نقشه راه معماری حرفه‌ای

> **For Hermes:** This is the master implementation plan for building Holkimanyus into a professional-grade document reconstruction platform. Execute task-by-task.

**Goal:** Build a Calibre-quality Document Reconstruction Engine with professional pipeline architecture

**Architecture:** Multi-stage pipeline (Input → Analysis → Translation → Reconstruction → Export) with Translation Memory, Typography Engine, and Layout Reconstruction

**Tech Stack:** Flutter/Dart, Riverpod, Freezed, Hive, syncfusion_pdf, image package

---

## Current State Analysis

### What We Have (v6.15.1):
```
✅ Document Loaders: PDF, EPUB, DOCX, TXT, CBZ, Image (PNG/JPG)
✅ Basic Pipeline: PagePreprocess → ImageClassify → LayoutPostprocess → OCR → ChartFormula → Footnote
✅ Layout Parser: Basic block detection (text, image, table)
✅ Translation: Google Free API (hardcoded)
✅ Export: PDF, DOCX, EPUB, TXT, JSON, HTML, Markdown
✅ Manga: OCR → Translate → ImageEditor (basic inpainting)
```

### What We're Missing (Critical Gaps):
```
❌ Professional Layout Analysis (region detection, balloon detection)
❌ Text Detection (CRAFT/DBNet style - not just OCR)
❌ Language Detection
❌ Typography Engine (font matching, size detection, RTL handling)
❌ Layout Reconstruction (text fitting, auto-scale, word wrap)
❌ Translation Memory (CAT tool - leverage previous translations)
❌ Terminology Engine (character name consistency)
❌ Reading Order Engine (column detection, comic panel flow)
❌ Character Protection (manga - don't erase faces)
❌ Professional Inpainting (LaMa/OpenCV quality)
```

---

## Implementation Phases

### Phase 1: Foundation (Week 1-2)
**Goal:** Solidify the pipeline architecture

#### Task 1.1: Document Element Model Upgrade
**Objective:** Extend DocumentElement to support professional layout features

**Current:** Basic TextBlock, ImageBlock, TableBlock
**Needed:** BalloonBlock, PanelBlock, CaptionBlock, FooterBlock, MarginBlock

**Files:**
- `lib/features/document_import/domain/entities/document_element.dart` (MODIFY)
- `lib/features/document_import/domain/entities/layout_block.dart` (CREATE)

**New Block Types:**
```dart
class BalloonBlock extends DocumentElement {
  final List<DocumentElement> children; // Text, effects inside balloon
  final BalloonShape shape; // oval, rectangle, cloud, custom
  final Polygon? boundary; // Polygon detection result
}

class PanelBlock extends DocumentElement {
  final List<DocumentElement> children; // Panels contain balloons, images
  final int panelIndex; // Reading order within page
}

class CaptionBlock extends DocumentElement {
  final String? associatedImageId; // Which image this caption belongs to
}

class EffectBlock extends DocumentElement {
  final EffectType type; // sfx, thought, narration, sound
  final String text;
}
```

**Verification:**
- Create test document with balloons, panels, captions
- Verify blocks are created correctly

---

#### Task 1.2: Pipeline Architecture v2
**Objective:** Restructure pipeline to match professional architecture

**New Pipeline Flow:**
```
Input
   ↓
Document Loader (existing)
   ↓
Page Analyzer (NEW)
   ↓
Layout Analysis (UPGRADE)
   ↓
Object Detection (NEW)
   ↓
Text Region Detection (NEW)
   ↓
OCR (existing, enhance)
   ↓
Language Detection (NEW)
   ↓
Translation (existing, add TM)
   ↓
Typography Engine (NEW)
   ↓
Layout Reconstruction (NEW)
   ↓
Renderer (existing, upgrade)
   ↓
Output
```

**Files:**
- `lib/features/document_import/domain/services/pipeline_v2.dart` (CREATE)
- `lib/features/document_import/domain/services/stages/` (CREATE directory)

**New Stages:**
```dart
class PageAnalyzerStage extends PipelineStage { ... }
class LayoutAnalysisStage extends PipelineStage { ... }
class ObjectDetectionStage extends PipelineStage { ... }
class TextRegionDetectionStage extends PipelineStage { ... }
class LanguageDetectionStage extends PipelineStage { ... }
class TypographyStage extends PipelineStage { ... }
class LayoutReconstructionStage extends PipelineStage { ... }
```

**Verification:**
- Run new pipeline on test PDF
- Verify each stage produces correct output
- Compare with old pipeline results

---

#### Task 1.3: Page Analyzer
**Objective:** Analyze page properties before layout detection

**Output per page:**
```dart
class PageAnalysis {
  final double width;
  final double height;
  final double dpi;
  final ColorSpace colorSpace;
  final Orientation orientation;
  final ReadingDirection direction; // LTR, RTL, Vertical
  final bool isScanned; // True if image-based PDF
  final double textDensity; // Ratio of text area to total area
}
```

**Files:**
- `lib/features/document_import/domain/services/page_analyzer.dart` (CREATE)

**Detection Logic:**
- DPI: From PDF metadata or calculate from page size + image resolution
- Color: RGB vs Grayscale vs CMYK
- Scanned: If no text layer → scanned document
- Direction: Sample text blocks, check if RTL characters dominate

**Verification:**
- Test with 5 different PDFs (scanned, digital, RTL, landscape, multi-column)
- Verify correct analysis output

---

#### Task 1.4: Text Region Detection
**Objective:** Detect text regions without OCR (just location)

**Approach:**
1. **For digital PDFs:** Extract text positions from PDF content stream
2. **For scanned images:** Edge detection → contour finding → bounding boxes
3. **For manga/comics:** Balloon detection (closed contours + white fill)

**Files:**
- `lib/features/document_import/domain/services/text_region_detector.dart` (CREATE)

**Output:**
```dart
class TextRegion {
  final int id;
  final Polygon boundingBox; // Rectangle or Polygon
  final double confidence; // 0.0 - 1.0
  final RegionType type; // text, caption, header, footer, sfx
  final bool isBalloon; // Inside a balloon
}
```

**Verification:**
- Test with manga page → detect balloons
- Test with book page → detect paragraphs
- Test with newspaper → detect columns

---

### Phase 2: Intelligence (Week 3-4)
**Goal:** Add AI-powered features

#### Task 2.1: Translation Memory System
**Objective:** Store and leverage previous translations (CAT tool feature)

**Architecture:**
```
Translation Memory (TM)
   ├── Source Text → Target Text mappings
   ├── Fuzzy match threshold (80% similarity)
   ├── Context tags (character, scene, document)
   └── Confidence scores
```

**Files:**
- `lib/features/translation/domain/services/translation_memory_service.dart` (UPGRADE)
- `lib/features/translation/data/repositories/tm_repository.dart` (CREATE)

**Features:**
- Store every translation with source text, target text, context
- Fuzzy match: Find similar previous translations
- Leverage: Before calling AI, check TM first
- Consistency: Same source → same translation (unless context differs)

**Hive Box:**
```dart
class TranslationMemoryEntry {
  final String id;
  final String sourceText;
  final String targetText;
  final String sourceLang;
  final String targetLang;
  final String? characterName; // For manga consistency
  final String? documentId;
  final double confidence;
  final DateTime createdAt;
}
```

**Verification:**
- Translate same sentence twice → second time uses TM
- Translate similar sentence → fuzzy match offered
- Translate with character context → consistent naming

---

#### Task 2.2: Terminology Engine
**Objective:** Maintain consistent character names, terms across document

**Files:**
- `lib/features/translation/domain/services/terminology_service.dart` (CREATE)
- `lib/features/translation/data/repositories/terminology_repository.dart` (CREATE)

**Features:**
- User-defined glossary (character names, technical terms)
- Auto-detect names from context
- Force consistent translation for terms
- Export/import glossary

**Verification:**
- Add "スライム" → "اسلایم" to glossary
- Translate document with this term → consistent translation
- Export glossary → import on another device

---

#### Task 2.3: Language Detection
**Objective:** Detect language of each text block

**Approach:**
1. Character range analysis (CJK, Arabic, Latin, Cyrillic)
2. Statistical model (n-gram frequencies)
3. API fallback (Google Translate detect)

**Files:**
- `lib/features/document_import/domain/services/language_detector.dart` (CREATE)

**Output:**
```dart
class LanguageDetection {
  final String languageCode; // 'ja', 'en', 'ar', etc.
  final double confidence;
  final bool isRTL;
  final ScriptType script; // CJK, Arabic, Latin, etc.
}
```

**Verification:**
- Test with Japanese manga → 'ja'
- Test with Arabic book → 'ar'
- Test with English novel → 'en'
- Mixed content → detect per block

---

#### Task 2.4: Reading Order Engine
**Objective:** Determine correct reading order for complex layouts

**Algorithms:**
1. **Simple:** Top-to-bottom, left-to-right (LTR) or right-to-left (RTL)
2. **Column detection:** Detect multi-column layouts
3. **Comic/Manga:** Panel-by-panel, right-to-left
4. **Mixed:** Text + images interleaved correctly

**Files:**
- `lib/features/document_import/domain/services/reading_order_engine.dart` (CREATE)

**Output:**
```dart
class ReadingOrderResult {
  final List<int> orderedBlockIds; // IDs in reading order
  final LayoutType layoutType; // single-column, multi-column, comic, etc.
  final ReadingDirection direction;
}
```

**Verification:**
- Test with single-column book → linear order
- Test with newspaper → column detection
- Test with manga → panel order (RTL)
- Test with mixed layout → correct interleaving

---

### Phase 3: Typography & Reconstruction (Week 5-6)
**Goal:** Professional text rendering

#### Task 3.1: Typography Engine
**Objective:** Analyze and replicate original typography

**Files:**
- `lib/features/document_import/domain/services/typography_engine.dart` (CREATE)

**Analysis Output:**
```dart
class TypographyProfile {
  final String fontFamily;
  final double fontSize;
  final FontWeight fontWeight;
  final FontStyle fontStyle;
  final double letterSpacing;
  final double lineHeight;
  final TextAlign alignment;
  final Color color;
  final bool isVertical; // Japanese vertical text
}
```

**Features:**
- Detect font properties from PDF/DOCX
- Match equivalent fonts (source → target language)
- Handle CJK vertical text
- RTL text shaping

**Verification:**
- Extract typography from styled PDF
- Render translated text with matched typography
- Compare visual similarity

---

#### Task 3.2: Layout Reconstruction Engine
**Objective:** Fit translated text back into original layout

**Algorithm:**
```
For each text block:
  1. Calculate available space
  2. If translated text fits → render directly
  3. If too long:
     a. Try word wrap
     b. Try font size reduction (min 60% of original)
     c. Try letter spacing reduction
     d. Try line height reduction
     e. If still doesn't fit → overflow with ellipsis
  4. Handle RTL text shaping
  5. Handle vertical text rotation
```

**Files:**
- `lib/features/document_import/domain/services/layout_reconstructor.dart` (CREATE)

**Verification:**
- Short text → fits perfectly
- Long text → auto-scales down
- RTL text → correct shaping
- Vertical text → rotated correctly
- Balloon text → stays within balloon

---

#### Task 3.3: Professional Renderer
**Objective:** High-quality output rendering

**Files:**
- `lib/features/document_import/domain/services/professional_renderer.dart` (CREATE)

**Features:**
- PDF: Vector text, embedded fonts, exact positioning
- DOCX: Word-compatible formatting
- EPUB: Responsive layout
- Image: Pixel-perfect recreation (manga)

**Verification:**
- Render translated PDF → open in Adobe Acrobat
- Render translated DOCX → open in Microsoft Word
- Compare visual quality with original

---

### Phase 4: Manga/Comic Specialization (Week 7-8)
**Goal:** Professional manga translation

#### Task 4.1: Balloon Detection
**Objective:** Detect speech balloons in manga/comics

**Approach:**
1. Edge detection (Canny)
2. Contour finding (OpenCV-style)
3. Filter by shape (oval, rectangle, cloud)
4. Check for text inside
5. Associate with character

**Files:**
- `lib/features/document_import/domain/services/balloon_detector.dart` (CREATE)

**Verification:**
- Test with 10 manga pages
- Accuracy > 90% balloon detection
- Correct character association

---

#### Task 4.2: Character Protection
**Objective:** Don't erase character faces when removing text

**Approach:**
1. Detect faces (ML Kit or similar)
2. Create protection mask
3. Only remove text outside mask
4. Inpaint only text regions

**Files:**
- `lib/features/document_import/domain/services/character_protector.dart` (CREATE)

**Verification:**
- Text on face → face protected
- Text on background → only text removed
- Text overlapping face edge → partial protection

---

#### Task 4.3: Professional Inpainting
**Objective:** High-quality text removal

**Approach:**
1. **OpenCV Inpaint:** Fast, good for simple backgrounds
2. **Edge-aware gradient:** Current implementation (improve)
3. **AI Inpainting:** LaMa or Stable Diffusion (API)

**Files:**
- `lib/features/translation/data/services/image_editor.dart` (UPGRADE)

**Verification:**
- Simple background → seamless removal
- Complex background → acceptable quality
- Character art → no damage

---

#### Task 4.4: Text Rendering (Manga Style)
**Objective:** Render translated text like original manga

**Features:**
- Match original font style (bold, outlined, etc.)
- Handle vertical text (Japanese style)
- Text effects (shadow, outline, glow)
- Balloon fitting (auto-scale to balloon size)

**Files:**
- `lib/features/document_import/domain/services/manga_text_renderer.dart` (CREATE)

**Verification:**
- Render Japanese-style vertical text
- Render English horizontal text in same balloon
- Match original text effects

---

### Phase 5: Export & Polish (Week 9-10)
**Goal:** Production-ready output

#### Task 5.1: PDF Export (Professional)
**Objective:** High-quality PDF output with embedded fonts

**Features:**
- Embedded fonts (no missing font issues)
- Vector text (crisp at any zoom)
- Exact page size matching
- Metadata preservation
- Bookmark/TOC preservation

**Files:**
- `lib/features/document_import/domain/services/layout_exporter.dart` (UPGRADE)

**Verification:**
- Open in Adobe Acrobat → fonts embedded
- Print → crisp text
- Compare page count with original

---

#### Task 5.2: Project Management
**Objective:** Manage multi-document translation projects

**Features:**
- Create project (multiple files)
- Shared glossary per project
- Progress tracking
- Batch translate
- Quality reports

**Files:**
- `lib/features/project/domain/services/project_service.dart` (UPGRADE)
- `lib/features/project/presentation/screens/project_screen.dart` (CREATE)

**Verification:**
- Create project with 5 manga volumes
- Translate all → consistent terminology
- Export progress report

---

## Critical Path (Must-Do First)

1. **Translation Memory** (Task 2.1) - Biggest ROI
2. **Typography Engine** (Task 3.1) - Professional quality
3. **Layout Reconstruction** (Task 3.2) - Core feature
4. **Language Detection** (Task 2.3) - Required for pipeline
5. **Reading Order** (Task 2.4) - Required for complex docs

---

## Files to Create/Modify

### New Files (Phase 1-2):
```
lib/features/document_import/domain/entities/layout_block.dart
lib/features/document_import/domain/services/pipeline_v2.dart
lib/features/document_import/domain/services/page_analyzer.dart
lib/features/document_import/domain/services/text_region_detector.dart
lib/features/translation/domain/services/translation_memory_service.dart (UPGRADE)
lib/features/translation/data/repositories/tm_repository.dart
lib/features/translation/domain/services/terminology_service.dart
lib/features/translation/data/repositories/terminology_repository.dart
lib/features/document_import/domain/services/language_detector.dart
lib/features/document_import/domain/services/reading_order_engine.dart
```

### New Files (Phase 3-4):
```
lib/features/document_import/domain/services/typography_engine.dart
lib/features/document_import/domain/services/layout_reconstructor.dart
lib/features/document_import/domain/services/professional_renderer.dart
lib/features/document_import/domain/services/balloon_detector.dart
lib/features/document_import/domain/services/character_protector.dart
lib/features/document_import/domain/services/manga_text_renderer.dart
```

---

## Validation Criteria

### Minimum Viable Product (MVP):
- [ ] Pipeline processes PDF → translated PDF with correct layout
- [ ] Translation Memory stores and reuses translations
- [ ] Typography matches original document
- [ ] RTL text renders correctly
- [ ] Export to PDF/DOCX/EPUB works

### Professional Quality:
- [ ] Layout reconstruction preserves original formatting
- [ ] Reading order correct for multi-column documents
- [ ] Manga balloon detection > 90% accuracy
- [ ] Character protection prevents face erasure
- [ ] Terminology consistency across document

### Production Ready:
- [ ] All export formats work correctly
- [ ] No crashes on edge cases
- [ ] Performance < 2 seconds per page
- [ ] Memory usage < 100MB for 100-page document

---

## Risks & Mitigations

| Risk | Impact | Mitigation |
|------|--------|------------|
| OCR accuracy | High | Multiple OCR engines, fallback |
| Layout detection | High | Heuristics + ML models |
| Font matching | Medium | Common font fallbacks |
| Performance | Medium | Background processing, caching |
| Memory usage | Medium | Streaming, pagination |

---

## Next Steps

**Immediate (This Week):**
1. Upgrade DocumentElement model (Task 1.1)
2. Implement Translation Memory (Task 2.1)
3. Add Language Detection (Task 2.3)

**Short Term (Next 2 Weeks):**
4. Typography Engine (Task 3.1)
5. Layout Reconstruction (Task 3.2)
6. Reading Order Engine (Task 2.4)

**Medium Term (Month 2):**
7. Balloon Detection (Task 4.1)
8. Character Protection (Task 4.2)
9. Professional Renderer (Task 3.3)

---

**Plan saved:** `.hermes/plans/2026-07-31_professional-pipeline.md`

**Ready to execute:** Starting with Phase 1 (Foundation) - Document Element Model Upgrade and Pipeline Architecture v2.
