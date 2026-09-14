# Holkimanyus

AI-powered document translator — translate books, documents, comics/manga, and files while preserving formatting and layout.

## Features

### 📄 Document Translation
- **PDF, DOCX, EPUB** — Full layout-preserving translation
- **Text extraction** with font size, style, and position detection
- **Image extraction** from documents with bounding box
- **Structure detection** — chapters, headings, lists, code blocks
- **7 export formats**: PDF, DOCX, EPUB, TXT, JSON, HTML, Markdown
- **RTL support** — Persian, Arabic, Hebrew translations

### 🖼️ Image/Manga Translation
- **OCR text detection** — Google ML Kit text recognition
- **Text region classification** — speech bubbles, character names, narration
- **Smart inpainting** — removes original text, fills with sampled background
- **Text placement** — translated text at exact original positions
- **Supports**: CBZ, ZIP, PDF, EPUB, individual images (PNG/JPG)

### 📝 Text Translation
- **Simple text translation** with multiple provider support
- **Translation profiles**: casual, formal, academic, literary, manga
- **Glossary support** — custom terminology
- **Footnotes** — auto-detect unfamiliar terms

### 🔧 Provider System
- **Google Free** — No API key required (default)
- **OpenAI-compatible** — Any OpenAI API endpoint
- **Anthropic** — Claude models
- **Multiple providers** — Fallback system if one fails

### ⚙️ Settings
- **Theme** — System, Light, Dark
- **Font selection** — For manga/image text placement
- **Document Processing** — Auto OCR, Auto Footnotes
- **Export defaults** — Format, direction (LTR/RTL)
- **Glossary management**

## Architecture

### Docling-Inspired Pipeline
```
Input → Parser → PageLayout → Pipeline Stages → Translation → Export
```

**Pipeline Stages:**
1. Page Preprocessing — Clean empty elements
2. Image Classification — Identify cover, figure, diagram
3. Reading Order — Cross-page text flow
4. OCR — Extract text from scanned pages
5. Footnotes — Auto-generate term definitions
6. Layout Postprocess — Sort by position

### Data Model
- **DocumentLayout** → PageLayout[] → DocumentElement[]
- **DocumentElement**: TextBlock | ImageBlock | TableBlock
- **ProvenanceItem** — Source tracking (page, position, char span)
- **BoundingBox** — Precise positioning
- **DocItemLabel** — 18 element types

## Tech Stack
- **Flutter/Dart** — Cross-platform
- **Riverpod** — State management
- **Freezed** — Immutable data classes
- **Hive** — Local storage
- **GoRouter** — Navigation
- **Syncfusion PDF** — PDF generation
- **Google ML Kit** — Text recognition
- **image** — Image processing

## Building
- CI/CD via GitHub Actions
- Push `v*` tag to create release with APK
- `flutter analyze --no-fatal-infos --no-fatal-warnings`

## License
MIT
# CI Storage Cleaned
