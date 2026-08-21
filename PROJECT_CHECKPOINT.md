# PROJECT_CHECKPOINT.md — Project Hail Mary (DocLingo)

## Current Status: ✅ Active Development
### Date: 2026-08-21
### Repository: fjfjjfhcjxjjxcjf/Project-Hail-Mary
### Latest Commit: `69dc893`

---

## 🎯 Recent Milestones Completed

### Hybrid Memory System with TranslationOrchestrator Integration ✅
**Commits:** `97e9038`, `0d6321b`, `677a084`, `4e401b9` (pushed to `origin main`)

1. **`TranslationContextManager`** (`lib/features/translation/domain/services/translation_context_manager.dart`):
   - Implemented sliding window short-term memory (`_recentTranslatedChunks` - last 2 chunks)
   - Implemented rolling long-term memory (`_runningSummary`)
   - Added automated summary triggers (`_summaryUpdateInterval = 20`)
   - Prevents token overflow and context loss during massive book translations

2. **`TranslationOrchestrator`** (`lib/features/translation/domain/services/translation_orchestrator.dart`):
   - Integrated `TranslationContextManager` for context-aware translation
   - Sequential processing when `profile.useContextAwareness = true`
   - Parallel processing for isolated texts (UI strings, short docs)
   - Auto-generates compressed summaries every 20 chunks
   - Maintains sliding window of recent translations for continuity
   - Fixed `TranslationMemoryService` method name (`cache` → `store`)

3. **`PromptTemplateEngine`** (`lib/features/translation/domain/services/prompt_template_engine.dart`):
   - Added `previousContext` parameter to `buildSystemPrompt()`
   - Injects story context, tone, and character pronouns seamlessly
   - Prevents re-translation of previous text

### Rich Text & Formatting Preservation ✅
**Commit:** `69dc893` (pushed to `origin main`)

1. **`PromptTemplateEngine`** — Added Formatting Constraints:
   - When `profile.preserveFormatting = true`, adds explicit instruction to preserve Markdown tags
   - Instructs AI to keep `**bold**`, `*italic*`, `# headers` in translation output

2. **`LayoutExporter`** — Markdown Rendering:
   - Added bold font caching (`_cachedBoldFonts`)
   - Added Markdown parsing regex (`_markdownBoldRegex`, `_markdownItalicRegex`, `_markdownHeaderRegex`)
   - Detects `**bold**` and applies bold font style
   - Detects `# headers` and increases font size by 1.5x
   - Strips Markdown syntax before PDF rendering
   - Uses Lora-Bold.ttf for Persian bold text

---

### Subtitle Translation Pipeline with Inline AI Notes
1. **`SubtitlePipeline`** (`lib/features/subtitles/domain/services/subtitle_pipeline.dart`):
   - Implemented robust SRT parser that preserves timestamps and extracts text blocks safely.
   - Integrated parallel chunk translation via `TranslationOrchestrator`.
   - Added regex extraction of `[FOOTNOTE: ...]` tags and converted them to on-screen `(TL Note: ...)` subtitles.
   - Implemented automated SRT file export (`_translated.srt`).

### Uncensored & Tone Profiles
1. **`ProfileEngine` & `PromptTemplateEngine`** (`lib/features/translation/domain/services/`):
   - Added `isUncensored` flag for bypassing safety filters on raw/explicit literary text.
   - Added `tone` customization (`basic`, `academic`, `poetry`, `literary`).
- **Commit:** `5ab1ac7` (pushed to `origin main`).

### Google Translate Batchexecute RPC Integration
1. **`ProviderDataSourceImpl`** (`lib/features/translation/data/sources/provider_data_source.dart`):
   - Replaced basic Google `gtx` single endpoint with internal RPC Batchexecute API (Calibre Method).
   - Added nested `MkEWBc` payload envelope and deep JSON response segment extraction.
   - Handled anti-hijacking `)]}'` header parsing and segment assembly.
- **Commit:** `f03fdd8` (pushed to `origin main`).

---

## 🚀 Next Steps / Plan
1. Integrate enterprise AI feature switches and localization level dropdown into the prompt/translation settings UI.
2. Phase 2A: Provider Registry (see [PHASE2_PLAN.md](PHASE2_PLAN.md))
3. Phase 2B: Automatic Model Discovery
4. Phase 2C: Community Provider Catalog
5. Phase 2D: Automatic Free Provider Discovery
