import 'dart:convert';

import '../../../../core/data/languages.dart';
import '../../../../core/services/persian_typography_engine.dart'
    show cleanExportText, polishPersianTypography;
import 'document_element.dart';

/// Structured front-matter & optional book credits rendered across PDF/EPUB/DOCX/HTML exports.
///
/// Privacy invariant: [translatorName] and [channelHandle] are blank by default and MUST ONLY
/// reflect explicit user-provided inputs (never hardcoded identities).
class BookFrontMatter {
  final String titleTranslated;
  final String titleOriginal;
  final String seriesName;
  final String authorTranslated;
  final String authorOriginal;
  final String originalPublication;
  final String awards;
  final String editionSummary;
  final String aboutAuthor;
  final String translatorNote;
  final String translatorName;
  final String channelHandle;
  final bool translatorNoteFromPrompt;
  final String targetLanguage;
  final Map<String, String> localizedLabels;

  const BookFrontMatter({
    this.titleTranslated = '',
    this.titleOriginal = '',
    this.seriesName = '',
    this.authorTranslated = '',
    this.authorOriginal = '',
    this.originalPublication = '',
    this.awards = '',
    this.editionSummary = '',
    this.aboutAuthor = '',
    this.translatorNote = '',
    this.translatorName = '',
    this.channelHandle = '',
    this.translatorNoteFromPrompt = false,
    this.targetLanguage = 'fa',
    this.localizedLabels = const {},
  });

  bool get hasTranslatorNote => translatorNote.trim().isNotEmpty;

  BookFrontMatter copyWith({
    String? titleTranslated,
    String? titleOriginal,
    String? seriesName,
    String? authorTranslated,
    String? authorOriginal,
    String? originalPublication,
    String? awards,
    String? editionSummary,
    String? aboutAuthor,
    String? translatorNote,
    String? translatorName,
    String? channelHandle,
    bool? translatorNoteFromPrompt,
    String? targetLanguage,
    Map<String, String>? localizedLabels,
  }) {
    return BookFrontMatter(
      titleTranslated: titleTranslated ?? this.titleTranslated,
      titleOriginal: titleOriginal ?? this.titleOriginal,
      seriesName: seriesName ?? this.seriesName,
      authorTranslated: authorTranslated ?? this.authorTranslated,
      authorOriginal: authorOriginal ?? this.authorOriginal,
      originalPublication: originalPublication ?? this.originalPublication,
      awards: awards ?? this.awards,
      editionSummary: editionSummary ?? this.editionSummary,
      aboutAuthor: aboutAuthor ?? this.aboutAuthor,
      translatorNote: translatorNote ?? this.translatorNote,
      translatorName: translatorName ?? this.translatorName,
      channelHandle: channelHandle ?? this.channelHandle,
      translatorNoteFromPrompt:
          translatorNoteFromPrompt ?? this.translatorNoteFromPrompt,
      targetLanguage: targetLanguage ?? this.targetLanguage,
      localizedLabels: localizedLabels ?? this.localizedLabels,
    );
  }

  /// Applies optional user-entered credits & note visibility without fabricating values.
  BookFrontMatter withUserCredits({
    required String translatorName,
    required String channelHandle,
    required bool includeTranslatorNote,
  }) {
    final cleanTranslator = translatorName.trim();
    final cleanChannel = channelHandle.trim();
    final keepNote = includeTranslatorNote || translatorNoteFromPrompt;
    return copyWith(
      translatorName: cleanTranslator,
      channelHandle: cleanChannel,
      translatorNote: keepNote ? translatorNote : '',
    );
  }

  static final RegExp _emptyPlaceholderRegex = RegExp(
    r'^(?:null|none|n/a|na|unknown|not\s+known|unspecified|نامشخص|ندارد|-+)$',
    caseSensitive: false,
  );

  static String _cleanField(dynamic raw) {
    if (raw == null) return '';
    final s = raw.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
    if (s.isEmpty || _emptyPlaceholderRegex.hasMatch(s)) return '';
    return s;
  }

  static String _cleanMultilineField(dynamic raw) {
    if (raw == null) return '';
    final s = raw
        .toString()
        .replaceAll('\r', '')
        .replaceAll(RegExp(r'\n{3,}'), '\n\n')
        .trim();
    if (s.isEmpty || _emptyPlaceholderRegex.hasMatch(s)) return '';
    return s;
  }

  static const List<String> localizedLabelKeys = [
    'toc_title',
    'book_info_title',
    'title_label',
    'original_title_label',
    'series_label',
    'author_label',
    'publication_label',
    'awards_label',
    'edition_label',
    'translator_label',
    'channel_label',
    'about_author_title',
    'translator_note_title',
    'the_end',
  ];

  static Map<String, String>? _cleanLocalizedLabels(dynamic raw) {
    if (raw is! Map) return null;
    final out = <String, String>{};
    for (final key in localizedLabelKeys) {
      final val = _cleanField(raw[key]);
      if (val.isNotEmpty) out[key] = val;
    }
    return out.isEmpty ? null : out;
  }

  factory BookFrontMatter.fromJson(
    Map<String, dynamic> json, {
    String targetLanguage = 'fa',
  }) {
    return BookFrontMatter(
      titleTranslated:
          _cleanField(json['title_translated'] ?? json['titleTranslated']),
      titleOriginal:
          _cleanField(json['title_original'] ?? json['titleOriginal']),
      seriesName: _cleanField(json['series_name'] ?? json['seriesName']),
      authorTranslated:
          _cleanField(json['author_translated'] ?? json['authorTranslated']),
      authorOriginal:
          _cleanField(json['author_original'] ?? json['authorOriginal']),
      originalPublication: _cleanField(
        json['original_publication'] ?? json['originalPublication'],
      ),
      awards: _cleanField(json['awards']),
      editionSummary:
          _cleanField(json['edition_summary'] ?? json['editionSummary']),
      aboutAuthor:
          _cleanMultilineField(json['about_author'] ?? json['aboutAuthor']),
      translatorNote: _cleanMultilineField(
        json['translator_note'] ?? json['translatorNote'],
      ),
      translatorName:
          _cleanField(json['translator_name'] ?? json['translatorName']),
      channelHandle:
          _cleanField(json['channel_handle'] ?? json['channelHandle']),
      translatorNoteFromPrompt: json['translator_note_from_prompt'] == true ||
          json['translatorNoteFromPrompt'] == true,
      targetLanguage:
          _cleanField(json['target_language'] ?? json['targetLanguage'])
                  .isNotEmpty
              ? _cleanField(json['target_language'] ?? json['targetLanguage'])
              : targetLanguage,
      localizedLabels: _parseLocalizedLabels(
        json['localized_labels'] ?? json['localizedLabels'],
      ),
    );
  }

  static Map<String, String> _parseLocalizedLabels(dynamic raw) {
    if (raw is! Map) return const {};
    final out = <String, String>{};
    raw.forEach((k, v) {
      final key = k.toString().trim();
      final val = _cleanField(v);
      if (key.isNotEmpty && val.isNotEmpty) {
        out[key] = val;
      }
    });
    return out.isEmpty ? const {} : Map<String, String>.unmodifiable(out);
  }

  Map<String, dynamic> toJson() => {
        'title_translated': titleTranslated,
        'title_original': titleOriginal,
        'series_name': seriesName,
        'author_translated': authorTranslated,
        'author_original': authorOriginal,
        'original_publication': originalPublication,
        'awards': awards,
        'edition_summary': editionSummary,
        'about_author': aboutAuthor,
        'translator_note': translatorNote,
        if (translatorName.isNotEmpty) 'translator_name': translatorName,
        if (channelHandle.isNotEmpty) 'channel_handle': channelHandle,
        if (translatorNoteFromPrompt) 'translator_note_from_prompt': true,
        'target_language': targetLanguage,
        if (localizedLabels.isNotEmpty) 'localized_labels': localizedLabels,
      };

  /// Parses an LLM response into [BookFrontMatter], tolerating fenced JSON or surrounding prose.
  static BookFrontMatter? tryParseLlmJson(
    String rawResponse, {
    String targetLanguage = 'fa',
  }) {
    var trimmed = rawResponse.trim();
    if (trimmed.isEmpty) return null;

    // Strip markdown fences if present
    trimmed = trimmed
        .replaceAll(RegExp(r'^```(?:json)?\s*', caseSensitive: false), '')
        .replaceAll(RegExp(r'\s*```\s*$'), '')
        .trim();

    String? extractBalancedObject(String source) {
      int start = -1;
      int depth = 0;
      bool inString = false;
      bool escape = false;
      for (int i = 0; i < source.length; i++) {
        final ch = source[i];
        if (escape) {
          escape = false;
          continue;
        }
        if (inString) {
          if (ch == r'\') {
            escape = true;
          } else if (ch == '"') {
            inString = false;
          }
          continue;
        }
        if (ch == '"') {
          inString = true;
        } else if (ch == '{') {
          if (depth == 0) start = i;
          depth++;
        } else if (ch == '}') {
          depth--;
          if (depth == 0 && start >= 0) {
            return source.substring(start, i + 1);
          }
        }
      }
      return null;
    }

    final jsonSlice = extractBalancedObject(trimmed);
    if (jsonSlice == null) return null;

    try {
      final decoded = jsonDecode(jsonSlice);
      if (decoded is! Map) return null;
      return BookFrontMatter.fromJson(
        Map<String, dynamic>.from(decoded),
        targetLanguage: targetLanguage,
      );
    } catch (_) {
      return null;
    }
  }

  /// Formats ASCII digits using Persian digits when rendering Persian text.
  static String toPersianDigits(int value) {
    const digits = ['۰', '۱', '۲', '۳', '۴', '۵', '۶', '۷', '۸', '۹'];
    return value
        .toString()
        .split('')
        .map((c) {
          final d = int.tryParse(c);
          return d == null ? c : digits[d];
        })
        .join();
  }

  /// Deterministic, zero-network fallback front matter when AI JSON metadata is absent.
  static BookFrontMatter fallbackFromLayout(
    DocumentLayout layout, {
    String originalTitle = '',
    String originalAuthor = '',
    String targetLang = 'fa',
    int chapterCount = 0,
    String translatorName = '',
    String channelHandle = '',
    bool includeTranslatorNote = false,
  }) {
    final String normLang = targetLang.trim().toLowerCase().split(RegExp(r'[-_]')).first;
    final bool isRtl = normLang.isNotEmpty
        ? Languages.isRtlCode(normLang)
        : layout.defaultDirection == 'rtl';
    final bool isPersian = normLang == 'fa' || (normLang.isEmpty && isRtl);

    String normalizeMetaTitle(String raw) => raw
        .replaceAll(
          RegExp(r'\.(pdf|epub|docx?|txt|md|srt|vtt|cbz|cbr)$', caseSensitive: false),
          '',
        )
        .replaceAll('_', ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();

    String resolvedTitle = normalizeMetaTitle(layout.title);
    if (resolvedTitle == 'ترجمه کتاب' || resolvedTitle == 'Translation') {
      resolvedTitle = '';
    }
    if (resolvedTitle.isEmpty && layout.pages.isNotEmpty) {
      for (final el in layout.pages.first.elements.whereType<TextBlock>().take(6)) {
        if (el.label == DocItemLabel.title && el.text.trim().isNotEmpty) {
          resolvedTitle = normalizeMetaTitle(el.text);
          break;
        }
      }
    }
    if (resolvedTitle.isNotEmpty) {
      resolvedTitle = cleanExportText(
        resolvedTitle,
        isRtl: isRtl,
        targetLang: normLang,
      );
    }

    final cleanOrigTitle = normalizeMetaTitle(originalTitle);
    String resolvedOrigTitle = '';
    if (cleanOrigTitle.isNotEmpty &&
        cleanOrigTitle.toLowerCase() != resolvedTitle.toLowerCase()) {
      resolvedOrigTitle = cleanOrigTitle;
    }

    String resolvedAuthor = normalizeMetaTitle(layout.author);
    if (resolvedAuthor.isNotEmpty) {
      resolvedAuthor = cleanExportText(
        resolvedAuthor,
        isRtl: isRtl,
        targetLang: normLang,
      );
    }
    final cleanOrigAuthor = normalizeMetaTitle(originalAuthor);
    final resolvedOrigAuthor = (cleanOrigAuthor.isNotEmpty &&
            cleanOrigAuthor.toLowerCase() != resolvedAuthor.toLowerCase())
        ? cleanOrigAuthor
        : '';

    final String effectiveEdition = isPersian
        ? (chapterCount > 0
            ? 'ترجمه کامل و بدون حذفیات (${toPersianDigits(chapterCount)} بخش)'
            : 'ترجمه کامل و بدون حذفیات')
        : (chapterCount > 0
            ? 'Complete unabridged translation ($chapterCount sections)'
            : 'Complete unabridged translation');

    final authorDisplay =
        resolvedAuthor.isNotEmpty ? resolvedAuthor : resolvedOrigAuthor;
    final titleDisplay =
        resolvedTitle.isNotEmpty ? resolvedTitle : resolvedOrigTitle;

    final String defaultBio;
    if (isPersian) {
      if (authorDisplay.isNotEmpty && titleDisplay.isNotEmpty) {
        defaultBio = polishPersianTypography(
          '$authorDisplay نویسنده و پدیدآورنده‌ی اثر «$titleDisplay» است. اطلاعات بیشتر درباره پیشینه و آثار این نویسنده در منبع اصلی ذکر نشده است.',
        );
      } else if (authorDisplay.isNotEmpty) {
        defaultBio = polishPersianTypography(
          '$authorDisplay نویسنده و پدیدآورنده‌ی این اثر است.',
        );
      } else {
        defaultBio = polishPersianTypography(
          'اطلاعات زندگی‌نامه‌ای نویسنده در فایل منبع این کتاب درج نشده است.',
        );
      }
    } else {
      if (authorDisplay.isNotEmpty && titleDisplay.isNotEmpty) {
        defaultBio =
            '$authorDisplay is the author of "$titleDisplay". Additional biographical details were not supplied in the source document.';
      } else if (authorDisplay.isNotEmpty) {
        defaultBio = '$authorDisplay is the author of this work.';
      } else {
        defaultBio =
            'Author biographical details were not included in the source document.';
      }
    }

    final String defaultTranslatorNote = !includeTranslatorNote
        ? ''
        : (isPersian
            ? polishPersianTypography(
                'این ترجمه با رویکرد امانت‌داری در انتقال مفهوم، لحن و ساختار اثر اصلی انجام شده است و کوشش شده متنی روان، دقیق و خواندنی در اختیار خوانندگان فارسی‌زبان قرار گیرد.',
              )
            : 'This translation aims to preserve the tone, structure, and meaning of the original work while providing a clear and natural reading experience.');

    return BookFrontMatter(
      titleTranslated: resolvedTitle,
      titleOriginal: resolvedOrigTitle,
      authorTranslated: resolvedAuthor,
      authorOriginal: resolvedOrigAuthor,
      editionSummary: effectiveEdition,
      aboutAuthor: defaultBio,
      translatorNote: defaultTranslatorNote,
      translatorName: translatorName.trim(),
      channelHandle: channelHandle.trim(),
      translatorNoteFromPrompt: false,
      targetLanguage: targetLang,
    );
  }
}
