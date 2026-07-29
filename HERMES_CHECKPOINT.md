# HERMES_CHECKPOINT.md — Session Progress Log

## آخرین به‌روزرسانی: 2026-07-29

---

## 📊 خلاصه پیشرفت کلی

### Release History
| Version | Date | Status | Key Changes |
|---------|------|--------|-------------|
| v6.8.0 | 2026-07-28 | ✅ | Release baseline, 9 bugs audit |
| v6.8.1 | 2026-07-28 | ✅ | Export fix, Save/Share, Profiles |
| v6.9.0 | 2026-07-29 | ✅ CI | Layout-preserving architecture |

### Bug Fix Count (v6.9.0)
- **15+ compile errors** fixed across 4 CI attempts
- Key issues: wrong APIs, missing classes, import paths, parameter names

### Files Created (v6.9.0)
- 7 new files (document_element, layout_parser, 3 parsers, pipeline, exporter)
- 5 files rewritten (3 screens, home, router)

### Research Completed
- Docling deep architecture: 1035 lines
- Docling export/OCR: 668 lines
- Translation app comparison: 20KB report
- Flutter PDF parsing: API research

---

## 🎯 Next Steps ( prioritized)

### Immediate (this session)
1. ✅ v6.9.0 CI passed
2. ✅ PROJECT_CHECKPOINT.md updated
3. ✅ Docling research completed
4. ⏳ Commit checkpoint files to git

### Short-term (next sessions)
1. ✅ ProvenanceItem + orig field (Data Model v2) — DONE
2. ✅ JSON Export serializer — DONE
3. ✅ HTML Export serializer — DONE
4. ✅ Markdown Export serializer — DONE
5. ✅ Multi-stage pipeline — DONE
6. ✅ Reading order detection — DONE
7. OCR for scanned PDF (Phase 4)

### Medium-term
1. Multi-stage pipeline
2. Reading order detection
3. Markdown export
4. OCR for scanned PDF

### Long-term
1. Image classification
2. Chart/formula extraction
3. VLM integration

---

## 📝 Technical Notes

### CI Pattern
- 3-stage CI: build → analyze → release
- `flutter analyze --no-fatal-infos --no-fatal-warnings`
- Tag v* triggers release workflow
- No local Flutter — CI only

### Key APIs
- `PdfTextExtractor.extractTextLines()` — PDF text with positions
- `LayoutParser.parseLayout(File)` → `DocumentLayout`
- `LayoutExporter.exportDocument(DocumentLayout, path, format)`
- `TranslationDataSource.translateChunk(text, source, target, profile, providerId)`

### Common Pitfalls
- `Uint8List` can't be serialized by `json_serializable`
- Import paths in `data/parsers/` need `../../domain/entities/`
- `LanguagePicker` is a function, not a widget
- `Icons.comic_bubble` doesn't exist — use `Icons.auto_stories`
- `AiProvider` requires `baseUrl` parameter
