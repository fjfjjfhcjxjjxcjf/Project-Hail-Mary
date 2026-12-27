import 'package:dio/dio.dart';

import '../../../core/data/languages.dart';
import '../../../core/services/persian_typography_engine.dart'
    show cleanExportText, findUntranslatedLatinLineIndices;
import '../../../core/services/simple_translation_engine.dart';
import '../../../core/services/workspace_prefs_provider.dart';
import '../../document_import/domain/entities/book_front_matter.dart';
import '../../document_import/domain/entities/document_element.dart';
import '../../document_import/domain/services/layout_exporter.dart';

/// Generates structured [BookFrontMatter] (translated title/author, series, publication,
/// awards, edition summary, concise author biography, and conditional translator's note).
///
/// Supports both single-call AI JSON extraction and offline/Google Translate fallback,
/// without hardcoding any personal names, handles, emails, or channels.
class BookFrontMatterService {
  const BookFrontMatterService({
    SimpleAiClient? aiClient,
    GoogleTranslateDirectClient? googleClient,
  })  : _aiClient = aiClient,
        _googleClient = googleClient;

  final SimpleAiClient? _aiClient;
  final GoogleTranslateDirectClient? _googleClient;

  static final RegExp _promptNoteRegex = RegExp(
    r"(?:یادداشت\s*مترجم|پیشگفتار\s*مترجم|سخن\s*مترجم|translator(?:'s|s)?\s*note|translator\s*foreword)",
    caseSensitive: false,
  );

  static bool customPromptRequestsNote(String customPrompt) {
    return customPrompt.trim().isNotEmpty &&
        _promptNoteRegex.hasMatch(customPrompt);
  }

  /// Counts universal chapters/sections across a [DocumentLayout] for accurate edition metadata.
  static int countChapters(DocumentLayout layout) {
    int count = 0;
    for (final page in layout.pages) {
      for (final el in page.elements) {
        if (el is! TextBlock) continue;
        final text = el.text.replaceAll(RegExp(r'\s+'), ' ').trim();
        if (text.isEmpty) continue;
        if (LayoutExporter.isUniversalSectionHeading(text, label: el.label)) {
          count++;
        }
      }
    }
    return count;
  }

  static ({String seriesName, String publication, String awards})
      _extractLocalFrontMatterHints(String sampleText) {
    String series = '';
    String publication = '';
    String awards = '';

    final seriesMatch = RegExp(
      r'(?:book\s+(?:one|two|three|four|five|\d+)\s+of\s+(?:the\s+)?([^\n,.]{3,60})|([^\n,.]{3,50}\s+(?:series|trilogy|quartet|saga)))',
      caseSensitive: false,
    ).firstMatch(sampleText);
    if (seriesMatch != null) {
      series = (seriesMatch.group(1) ?? seriesMatch.group(2) ?? '').trim();
    }

    final pubMatch = RegExp(
      r'(?:first\s+published(?:\s+in)?\s+([12]\d{3}[^\n]{0,45})|copyright\s*(?:©|\(c\))?\s*([12]\d{3})[^\n]{0,40})',
      caseSensitive: false,
    ).firstMatch(sampleText);
    if (pubMatch != null) {
      publication = (pubMatch.group(1) ?? pubMatch.group(2) ?? '')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();
    }

    final awardsMatch = RegExp(
      r'([^\n.]{0,50}\b(?:Nobel|Pulitzer|Booker|Hugo|Nebula|Newbery|National\s+Book)\b[^\n.]{0,60})',
      caseSensitive: false,
    ).firstMatch(sampleText);
    if (awardsMatch != null) {
      awards = awardsMatch.group(1)!.replaceAll(RegExp(r'\s+'), ' ').trim();
    }

    return (
      seriesName: series,
      publication: publication,
      awards: awards,
    );
  }

  static String _collectOpeningExcerpt(DocumentLayout layout, {int maxChars = 1600}) {
    final buf = StringBuffer();
    for (final p in layout.pages.take(3)) {
      for (final el in p.elements.whereType<TextBlock>()) {
        final t = el.text.trim();
        if (t.isEmpty) continue;
        if (buf.length + t.length + 2 > maxChars) {
          final rem = maxChars - buf.length;
          if (rem > 40) {
            buf.writeln(t.substring(0, rem));
          }
          return buf.toString().trim();
        }
        buf.writeln(t);
      }
    }
    return buf.toString().trim();
  }

  Future<BookFrontMatter> generate({
    required DocumentLayout translatedLayout,
    DocumentLayout? originalLayout,
    required DocsEngineMode engine,
    required SimpleProviderType provider,
    required String baseUrl,
    required String apiKey,
    required String modelId,
    required String customPrompt,
    required String sourceLang,
    required String targetLang,
    String translatorName = '',
    String channelHandle = '',
    bool includeTranslatorNote = false,
    CancelToken? cancelToken,
  }) async {
    final bool promptWantsNote = customPromptRequestsNote(customPrompt);
    final bool wantsNote = includeTranslatorNote || promptWantsNote;
    final int chapterCount = countChapters(translatedLayout);
    final bool isRtlTarget = Languages.isRtlCode(targetLang) ||
        translatedLayout.defaultDirection == 'rtl';
    final String targetName = Languages.findByCode(targetLang)?.name ?? targetLang;

    final origTitle = originalLayout?.title ?? translatedLayout.title;
    final origAuthor = originalLayout?.author ?? translatedLayout.author;

    final fallback = BookFrontMatter.fallbackFromLayout(
      translatedLayout,
      originalTitle: origTitle,
      originalAuthor: origAuthor,
      targetLang: targetLang,
      chapterCount: chapterCount,
      translatorName: translatorName,
      channelHandle: channelHandle,
      includeTranslatorNote: wantsNote,
    );

    final excerpt = _collectOpeningExcerpt(
      originalLayout ?? translatedLayout,
    );
    final localHints = _extractLocalFrontMatterHints(excerpt);

    String sanitizeFieldForTarget(String text) {
      final cleaned = cleanExportText(
        text,
        isRtl: isRtlTarget,
        targetLang: targetLang,
      ).trim();
      return cleaned;
    }

    final cleanKey = SimpleAiClient.sanitizeApiKey(apiKey);
    final canUseAi = engine == DocsEngineMode.aiApi &&
        modelId.trim().isNotEmpty &&
        baseUrl.trim().isNotEmpty &&
        (provider == SimpleProviderType.custom || cleanKey.isNotEmpty);

    if (canUseAi) {
      try {
        final ai = _aiClient ?? SimpleAiClient();
        final systemPrompt = '''
You are a literary book publishing metadata assistant.
Return ONLY a valid JSON object (no markdown commentary) with these exact keys:
{
  "title_translated": "",
  "title_original": "",
  "series_name": "",
  "author_translated": "",
  "author_original": "",
  "original_publication": "",
  "awards": "",
  "edition_summary": "",
  "about_author": "",
  "translator_note": "",
  "localized_labels": {
    "toc_title": "",
    "book_info_title": "",
    "title_label": "",
    "original_title_label": "",
    "series_label": "",
    "author_label": "",
    "publication_label": "",
    "awards_label": "",
    "edition_label": "",
    "translator_label": "",
    "channel_label": "",
    "about_author_title": "",
    "translator_note_title": "",
    "the_end": ""
  }
}

Strict Rules:
1. Write "title_translated", "series_name", "author_translated", "original_publication", "awards", "edition_summary", and "about_author" in natural $targetName.
2. Fill EVERY key inside "localized_labels" with its concise, natural publishing/book translation in $targetName matching these English meanings:
   - toc_title: "Table of Contents"
   - book_info_title: "Book Information"
   - title_label: "Title"
   - original_title_label: "Original Title"
   - series_label: "Series"
   - author_label: "Author"
   - publication_label: "Original Publication"
   - awards_label: "Awards"
   - edition_label: "Edition"
   - translator_label: "Translator"
   - channel_label: "Channel / Website"
   - about_author_title: "About the Author"
   - translator_note_title: "Translator's Note"
   - the_end: "The End"
3. Keep "title_original" and "author_original" in their original source script when known; leave "" if identical or unknown.
4. If "series_name", "original_publication", or "awards" are not reliably known, return "" — do NOT fabricate facts.
5. Keep "edition_summary" concise (mentioning complete unabridged translation${chapterCount > 0 ? ' and $chapterCount chapters/sections' : ''}).
6. Keep "about_author" a clear, concise 2-4 sentence literary biography in $targetName.
7. ${wantsNote ? 'Write a warm, concise 2-4 sentence literary "translator_note" in $targetName (never invent or include any translator name, email, website, or channel handle).' : 'MUST set "translator_note" strictly to "" (empty string).'}
8. NEVER invent personal translator names, social handles, emails, or Telegram channels anywhere.
''';
        final userPrompt = '''
Book Metadata:
- Current Translated Title: ${fallback.titleTranslated}
- Source Title: $origTitle
- Source Author: $origAuthor
- Chapter/Section Count: $chapterCount
- Custom User Prompt: ${customPrompt.trim().isEmpty ? '(none)' : customPrompt.trim()}

Opening Excerpt:
$excerpt
''';

        final rawJson = await ai.completeText(
          provider: provider,
          baseUrl: baseUrl.trim(),
          apiKey: cleanKey,
          model: modelId.trim(),
          systemPrompt: systemPrompt,
          userPrompt: userPrompt,
          temperature: 0.2,
          cancelToken: cancelToken,
        );

        final parsed = BookFrontMatter.tryParseLlmJson(
          rawJson,
          targetLanguage: targetLang,
        );
        if (parsed != null) {
          final mergedTitle = parsed.titleTranslated.isNotEmpty
              ? sanitizeFieldForTarget(parsed.titleTranslated)
              : fallback.titleTranslated;
          final mergedAuthor = parsed.authorTranslated.isNotEmpty
              ? sanitizeFieldForTarget(parsed.authorTranslated)
              : fallback.authorTranslated;
          final mergedAbout = parsed.aboutAuthor.isNotEmpty
              ? sanitizeFieldForTarget(parsed.aboutAuthor)
              : fallback.aboutAuthor;
          final mergedNote = wantsNote
              ? (parsed.translatorNote.isNotEmpty
                  ? sanitizeFieldForTarget(parsed.translatorNote)
                  : fallback.translatorNote)
              : '';

          final cleanLocalizedLabels = parsed.localizedLabels.map(
            (k, v) => MapEntry(k, sanitizeFieldForTarget(v)),
          )..removeWhere((_, v) => v.isEmpty);

          return BookFrontMatter(
            titleTranslated: mergedTitle,
            titleOriginal: parsed.titleOriginal.isNotEmpty
                ? parsed.titleOriginal
                : fallback.titleOriginal,
            seriesName: parsed.seriesName.isNotEmpty
                ? sanitizeFieldForTarget(parsed.seriesName)
                : localHints.seriesName,
            authorTranslated: mergedAuthor,
            authorOriginal: parsed.authorOriginal.isNotEmpty
                ? parsed.authorOriginal
                : fallback.authorOriginal,
            originalPublication: parsed.originalPublication.isNotEmpty
                ? sanitizeFieldForTarget(parsed.originalPublication)
                : localHints.publication,
            awards: parsed.awards.isNotEmpty
                ? sanitizeFieldForTarget(parsed.awards)
                : localHints.awards,
            editionSummary: parsed.editionSummary.isNotEmpty
                ? sanitizeFieldForTarget(parsed.editionSummary)
                : fallback.editionSummary,
            aboutAuthor: mergedAbout,
            translatorNote: mergedNote,
            translatorName: translatorName.trim(),
            channelHandle: channelHandle.trim(),
            translatorNoteFromPrompt: promptWantsNote,
            targetLanguage: targetLang,
            localizedLabels: cleanLocalizedLabels,
          );
        }
      } catch (_) {
        // Fall through cleanly to non-AI/offline metadata construction
      }
    }

    // Google Translate / local fallback: translate short metadata fields if present & Latin
    String resolvedAuthor = fallback.authorTranslated;
    String resolvedSeries = localHints.seriesName;
    String resolvedPub = localHints.publication;
    String resolvedAwards = localHints.awards;

    if (engine == DocsEngineMode.googleFree) {
      final toTranslate = <String>[];
      final slotKeys = <String>[];
      void queueIfNeeded(String key, String value) {
        if (value.trim().isNotEmpty &&
            findUntranslatedLatinLineIndices(value, targetLang: targetLang)
                .isNotEmpty) {
          slotKeys.add(key);
          toTranslate.add(value.trim());
        }
      }

      queueIfNeeded('author', resolvedAuthor);
      queueIfNeeded('series', resolvedSeries);
      queueIfNeeded('pub', resolvedPub);
      queueIfNeeded('awards', resolvedAwards);

      if (toTranslate.isNotEmpty) {
        try {
          final gClient = _googleClient ?? GoogleTranslateDirectClient();
          final res = await gClient.translateParagraphs(
            toTranslate,
            sourceLang: sourceLang,
            targetLang: targetLang,
            concurrency: 1,
            cancelToken: cancelToken,
          );
          for (int i = 0; i < slotKeys.length && i < res.length; i++) {
            final clean = sanitizeFieldForTarget(res[i]);
            if (clean.isEmpty) continue;
            switch (slotKeys[i]) {
              case 'author':
                resolvedAuthor = clean;
                break;
              case 'series':
                resolvedSeries = clean;
                break;
              case 'pub':
                resolvedPub = clean;
                break;
              case 'awards':
                resolvedAwards = clean;
                break;
            }
          }
        } catch (_) {
          // Offline / test fallback: keep clean non-network fallback metadata
        }
      }
    }

    final finalFallback = BookFrontMatter.fallbackFromLayout(
      translatedLayout.copyWith(author: resolvedAuthor),
      originalTitle: origTitle,
      originalAuthor: origAuthor,
      targetLang: targetLang,
      chapterCount: chapterCount,
      translatorName: translatorName,
      channelHandle: channelHandle,
      includeTranslatorNote: wantsNote,
    );

    return finalFallback.copyWith(
      seriesName: resolvedSeries,
      originalPublication: resolvedPub,
      awards: resolvedAwards,
      translatorNoteFromPrompt: promptWantsNote,
    );
  }
}
