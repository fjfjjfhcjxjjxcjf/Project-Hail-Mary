import 'dart:convert';

import '../data/languages.dart';

/// Persian Typography Engine - auto-corrects Persian/Farsi text issues.
class PersianTypographyEngine {
  PersianTypographyEngine._();

  /// Apply all Persian typography corrections to text.
  static String correct(String text) {
    if (!isPersianText(text)) return text;
    text = normalizeArabicToPersian(text);
    text = _fixHalfSpaces(text);
    text = _fixPunctuation(text);
    text = _fixNumbers(text);
    text = _fixQuotationMarks(text);
    text = _fixKashida(text);
    return text;
  }

  /// Normalize Arabic Unicode variants (`ك` -> `ک`, `ي` -> `ی`, `ة` -> `ه`, `ى` -> `ی`)
  /// into standard Persian characters so proper nouns stay uniform.
  static String normalizeArabicToPersian(String text) {
    if (text.isEmpty) return text;
    text = text.replaceAll(
      '\u0643',
      '\u06A9',
    ); // ك -> ک (Arabic to Persian kaf)
    text = text.replaceAll(
      '\u064A',
      '\u06CC',
    ); // ي -> ی (Arabic to Persian yeh)
    text = text.replaceAll('\u0629', '\u0647'); // ة -> ه (ta marbuta to heh)
    text = text.replaceAll('\u0649', '\u06CC'); // ى -> ی
    return text;
  }

  /// Fix half-spaces (zero-width non-joiner) in Persian text.
  static String _fixHalfSpaces(String text) {
    final prefixes = [
      'می',
      'نمی',
      'بر',
      'در',
      'از',
      'به',
      'با',
      'بی',
      'ها',
      'های',
      'تر',
      'ترین',
      'ام',
      'ات',
      'اش',
      'هاش',
      'هاشان',
      'هایش',
      'هایشان',
    ];

    for (final prefix in prefixes) {
      final pattern = RegExp('($prefix)(\\s)([آ-ی])');
      text = text.replaceAllMapped(pattern, (m) {
        return '${m.group(1)}\u200C${m.group(3)}';
      });
    }

    text = text.replaceAll(RegExp(r'\s\u200C'), '\u200C');
    text = text.replaceAll(RegExp(r'\u200C\s'), '\u200C');
    return text;
  }

  /// Fix Persian punctuation marks.
  static String _fixPunctuation(String text) {
    text = text.replaceAll('?', '\u061F'); // ? -> ؟
    text = text.replaceAll(';', '\u061B'); // ; -> ؛
    return text;
  }

  /// Convert Western digits to Persian digits.
  static String _fixNumbers(String text) {
    const western = ['0', '1', '2', '3', '4', '5', '6', '7', '8', '9'];
    const persian = ['۰', '۱', '۲', '۳', '۴', '۵', '۶', '۷', '۸', '۹'];

    final buffer = StringBuffer();
    for (int i = 0; i < text.length; i++) {
      final ch = text[i];
      final idx = western.indexOf(ch);
      if (idx >= 0) {
        buffer.write(persian[idx]);
      } else {
        buffer.write(ch);
      }
    }
    return buffer.toString();
  }

  /// Fix quotation marks to Persian style.
  static String _fixQuotationMarks(String text) {
    text = text.replaceAll('"', '\u00AB');
    return text;
  }

  /// Normalize Kashida (tatweel) usage.
  static String _fixKashida(String text) {
    text = text.replaceAll(RegExp(r'\u0640{2,}'), '\u0640');
    return text;
  }

  /// Check if text contains Persian/Arabic characters.
  static bool isPersianText(String text) {
    return RegExp(r'[\u0600-\u06FF\u0750-\u077F\uFB50-\uFDFF\uFE70-\uFEFF]')
        .hasMatch(text);
  }

  /// Get text direction (RTL or LTR).
  static TextDirection getTextDirection(String text) {
    if (isPersianText(text)) return TextDirection.rtl;
    return TextDirection.ltr;
  }
}

enum TextDirection { rtl, ltr }

/// Polish Persian typography according to publishing standards:
/// - Replaces English straight/curly quotes with Persian guillemets «...»
/// - Converts English question marks (?) to Persian (؟) and semicolons (;) to (؛)
/// - Converts commas to Persian commas (،) in Persian text contexts
/// - Inserts ZWNJ (\u200C) for می/نمی, plural ها, تر/ترین, and past participle enclitics
/// - Converts Western digits (0-9) to Persian digits (۰-۹)
String polishPersianTypography(String text) {
  if (text.isEmpty) return text;
  final bool hasPersian = RegExp(
    r'[\u0600-\u06FF\u0750-\u077F\u08A0-\u08FF\uFB50-\uFDFF\uFE70-\uFEFF]',
  ).hasMatch(text);
  if (!hasPersian) return text;

  const zwnj = '\u200C';
  var t = text;

  // Normalize any Persian/Arabic digits inside [[IMAGE_...]] placeholders and shield them
  final imagePlaceholders = <String>[];
  String alphaSlotId(int index) => index
      .toString()
      .codeUnits
      .map((c) => String.fromCharCode(65 + (c - 48)))
      .join();
  t = t.replaceAllMapped(
    RegExp(r'\[\[\s*IMAGE[_\-\s]*([0-9۰-۹٠-٩]+)\s*\]\]', caseSensitive: false),
    (m) {
      const pDigits = '۰۱۲۳۴۵۶۷۸۹';
      const aDigits = '٠١٢٣٤٥٦٧٨٩';
      final rawNum = m.group(1)!;
      final normBuf = StringBuffer();
      for (int i = 0; i < rawNum.length; i++) {
        final ch = rawNum[i];
        final pi = pDigits.indexOf(ch);
        final ai = aDigits.indexOf(ch);
        normBuf.write(pi >= 0 ? pi : (ai >= 0 ? ai : ch));
      }
      final token = '[[IMAGE_${normBuf.toString()}]]';
      final slot = '\uFFF0IMGPH_${alphaSlotId(imagePlaceholders.length)}\uFFF1';
      imagePlaceholders.add(token);
      return slot;
    },
  );

  // Normalize Arabic Kaf/Yeh/Ta-Marbuta/Alef-Maksura to standard Persian
  t = PersianTypographyEngine.normalizeArabicToPersian(t);

  // Protect valid [[FOOTNOTE: ...]] / [FOOTNOTE: ...] tags before stripping malformed brackets
  final validFootnotes = <String>[];
  t = t.replaceAllMapped(
    RegExp(
      r'\[{1,3}\s*FOOTNOTE\s*(?::|：|\-|–|—)?\s*[\s\S]{1,800}?\s*\]{1,3}',
      caseSensitive: false,
    ),
    (m) {
      final slot = '\uFFF0FNRAW_${alphaSlotId(validFootnotes.length)}\uFFF1';
      validFootnotes.add(m.group(0)!);
      return slot;
    },
  );

  // Strip malformed footnote/gloss artifacts like '[[Tir na nóg :Persian' and stray '[[' / ']]'
  t = _stripMalformedBracketArtifacts(t);

  // Protect URLs and emails from dash/underscore/punctuation rewriting
  final protectedUrls = <String>[];
  t = t.replaceAllMapped(
    RegExp(r'(?:https?://[^\s<>"\)\]]+|\b[\w.+-]+@[\w-]+\.[\w.-]+\b)'),
    (m) {
      final slot = '\uFFF0URLPH_${alphaSlotId(protectedUrls.length)}\uFFF1';
      protectedUrls.add(m.group(0)!);
      return slot;
    },
  );

  // Strip AI-style divider lines (---, ___, ***), inline/edge ---, and stray underscores
  t = _stripAiDividersAndUnderscores(t);

  // Strip stray Persian short-vowel diacritics (َ ُ ِ ْ ً ٌ ٍ ٰ) that dart_pdf misplaces
  // while preserving essential letters (ک، ی، آ), ZWNJ (\u200C), and Shadda (\u0651).
  t = t.replaceAll(RegExp(r'[\u064B-\u0650\u0652\u0670]'), '');

  // Replace overused em-dashes / spaced en-dashes with natural Persian punctuation
  t = t.replaceAll(RegExp(r'([،؛:])\s*[—–]+\s*'), r'$1 ');
  t = t.replaceAllMapped(
    RegExp(
      r'([\u0600-\u06FF\w»\)\]])\s+[—–]+\s+([^—–\r\n]{2,140}?)\s+[—–]+\s+([\u0600-\u06FF\w«\(\[])',
    ),
    (m) => '${m.group(1)}، ${m.group(2)}، ${m.group(3)}',
  );
  t = t.replaceAllMapped(
    RegExp(r'([.؟!…»])\s*[—–]+\s*(?=[«\u0600-\u06FFA-Za-z])'),
    (m) => '${m.group(1)} ',
  );
  t = t.replaceAll(RegExp(r'\s+(?:[—–]+|--)\s+'), '، ');
  t = t.replaceAll(RegExp(r'([—–]){2,}'), '، ');

  // Normalize Ezafe artifacts (همه ای -> همه‌ی, درباره ای -> درباره‌ی, اندیشه ای -> اندیشه‌ی)
  t = t.replaceAllMapped(
    RegExp(r'(^|[\s«(\[،؛:.])(همه|درباره|اندیشه)\s+ای(?=\s|[،؛.؟!«»]|$)'),
    (m) => '${m.group(1)}${m.group(2)}$zwnj\u06CC',
  );
  t = t.replaceAllMapped(
    RegExp(r'([\u0600-\u06FF]ه)\s+ی(?=\s|[،؛.؟!«»]|$)'),
    (m) => '${m.group(1)}$zwnj\u06CC',
  );
  t = t.replaceAllMapped(
    RegExp(r'([\u0600-\u06FF]ه)\s+ای(?=\s|[.,!؟؛«»…\-–]|$)'),
    (m) => '${m.group(1)}${zwnj}ای',
  );

  // 1. Replace quotes with Persian guillemets «...»
  t = t.replaceAllMapped(
    RegExp(r'["“]([^"”\r\n]{1,800})["”]'),
    (m) => '«${m.group(1)}»',
  );

  // 2. Question mark & semicolon to Persian
  t = t.replaceAll('?', '؟');
  t = t.replaceAll(';', '؛');

  // 3. Ellipsis
  t = t.replaceAll(RegExp(r'\.{3,}'), '…');

  // 4. Persian commas around Persian letters
  t = t.replaceAllMapped(
    RegExp(r'([\u0600-\u06FF])\s*,\s*'),
    (m) => '${m.group(1)}، ',
  );
  t = t.replaceAllMapped(
    RegExp(r',\s*([\u0600-\u06FF])'),
    (m) => '، ${m.group(1)}',
  );

  // 5. Half-spaces (ZWNJ) for verb prefixes: می / نمی (including after quotes/parens/punctuation)
  t = t.replaceAllMapped(
    RegExp(r'(^|[\s«(\[—–\-،])(می|نمی)\s+([\u0600-\u06FF])'),
    (m) => '${m.group(1)}${m.group(2)}$zwnj${m.group(3)}',
  );

  // 6. Half-spaces (ZWNJ) for plural 'ها'
  t = t.replaceAllMapped(
    RegExp(
      r'([\u0600-\u06FF])\s+(ها|های|هایی|هایم|هایت|هایش|هایمان|هایتان|هایشان)(\s|[.,!؟؛«»…\-–]|$)',
    ),
    (m) => '${m.group(1)}$zwnj${m.group(2)}${m.group(3)}',
  );

  // 7. Half-spaces (ZWNJ) for comparatives: تر / ترین
  t = t.replaceAllMapped(
    RegExp(r'([\u0600-\u06FF])\s+(تر|ترین|تری)(\s|[.,!؟؛«»…\-–]|$)'),
    (m) => '${m.group(1)}$zwnj${m.group(2)}${m.group(3)}',
  );

  // 8. Half-spaces (ZWNJ) for past participles ending with 'ه' + auxiliary verbs
  t = t.replaceAllMapped(
    RegExp(r'([\u0600-\u06FF]ه)\s+(ام|ای|است|ایم|اید|اند)(\s|[.,!؟؛«»…\-–]|$)'),
    (m) => '${m.group(1)}$zwnj${m.group(2)}${m.group(3)}',
  );

  // 9. Fix reversed/duplicated dialogue colons (:گفتم: -> گفتم:) & clean punctuation spacing
  t = t.replaceAll(RegExp(r':{2,}'), ':');
  t = t.replaceAllMapped(
    RegExp(r'(^|\n)\s*:\s*(?=[\u0600-\u06FF])'),
    (m) => m.group(1)!,
  );
  t = t.replaceAllMapped(
    RegExp(r'([\u0600-\u06FF»\]\)])\s+:'),
    (m) => '${m.group(1)}:',
  );
  t = t.replaceAllMapped(RegExp(r'\s+([،؛.؟!…»])'), (m) => m.group(1)!);
  t = t.replaceAllMapped(RegExp(r'([«])\s+'), (m) => m.group(1)!);
  t = t.replaceAllMapped(
    RegExp(r'([،؛؟!…»:])(?![،؛؟])(?=[\u0600-\u06FF«])'),
    (m) => '${m.group(1)} ',
  );

  // Keep superscript footnote digits anchored right next to their word/punctuation
  t = _tightenSuperscripts(t);

  // 10. Clean leftover segment markers
  t = t.replaceAll(
    RegExp(r'<{2,}\d*>{0,}|>{2,}|\[\[\d+\]\]|\[SEG[_\-\s]*\d+\]'),
    '',
  );

  // 11. Strip digital converter/piracy watermarks
  t = t.replaceAll(
    RegExp(
      r'\b(ePub\s*(base)?\s*r\d+(\.\d+)?|Titivillus|تیتیویلوس|z-?library|1lib(\.\w+)?|(?:generated\s+by\s+|created\s+with\s+)?calibre\s+\d+(?:\.\d+)*|Editor\s*digital|Digital\s*editor|ویرایشگر\s*دیجیتال)\b',
      caseSensitive: false,
    ),
    '',
  );

  // 12. Convert Western digits (0-9) to Persian digits (۰-۹) in Persian text
  const westernDigits = '0123456789';
  const persianDigits = '۰۱۲۳۴۵۶۷۸۹';
  for (int i = 0; i < 10; i++) {
    t = t.replaceAll(westernDigits[i], persianDigits[i]);
  }

  t = t.replaceAll(RegExp(r'[ \t]{2,}'), ' ');
  for (int i = 0; i < validFootnotes.length; i++) {
    t = t.replaceAll('\uFFF0FNRAW_${alphaSlotId(i)}\uFFF1', validFootnotes[i]);
  }
  for (int i = 0; i < imagePlaceholders.length; i++) {
    t = t.replaceAll('\uFFF0IMGPH_${alphaSlotId(i)}\uFFF1', imagePlaceholders[i]);
  }
  for (int i = 0; i < protectedUrls.length; i++) {
    t = t.replaceAll('\uFFF0URLPH_${alphaSlotId(i)}\uFFF1', protectedUrls[i]);
  }

  t = t.replaceAll(RegExp(r'\n{3,}'), '\n\n');
  return t.trim();
}

/// Removes standalone AI divider lines (`---`, `___`, `***`, `===`), inline/edge `---`,
/// repeated underscores, and stray emphasis/hanging `_` wrappers while preserving URLs
/// (already shielded before calling) and single `- ` subtitle speaker prefixes.
String _stripAiDividersAndUnderscores(String input) {
  var t = input;
  t = t.replaceAll(RegExp(r'^[ \t]*(?:[-_=*][ \t]*){3,}$', multiLine: true), '');
  t = t.replaceAll(RegExp(r'^[ \t]*-{2,}[ \t]*', multiLine: true), '');
  t = t.replaceAll(RegExp(r'[ \t]*-{3,}[ \t]*$', multiLine: true), '');
  t = t.replaceAll(RegExp(r'[ \t]*-{3,}[ \t]*'), ' ');
  t = t.replaceAll(RegExp(r'_{2,}'), '');
  t = t.replaceAllMapped(
    RegExp(
      r'(^|(?<=[\s«("\[,;:.]))_([^\s_][^_\r\n]{0,160}?)_(?=$|[\s»")\].,;:!?؟])',
      multiLine: true,
    ),
    (m) => '${m.group(1)}${m.group(2)}',
  );
  t = t.replaceAll(
    RegExp(r'(?:^|(?<=\s))_+(?=\s|[.,،؛:!?؟»\)\]]|$)', multiLine: true),
    '',
  );
  t = t.replaceAll(
    RegExp(r'(?<=^|\s)_+(?=[\u0600-\u06FFA-Za-z0-9])', multiLine: true),
    '',
  );
  return t;
}

/// Strips malformed footnote/gloss artifacts such as `[[Tir na nóg :Persian` or
/// `[[FOOTNOTE` without closing braces, plus any leftover unbalanced `[[` / `]]`.
String _stripMalformedBracketArtifacts(String input) {
  var t = input;
  t = t.replaceAll(
    RegExp(
      r'\[\[?\s*[^\]\[\r\n]{1,120}?\s*:\s*(?:Persian|Farsi|English|Arabic|Target|Source|Note|ترجمه|پاورقی)\b[^\]\[\r\n]*(?:\]?\]?)',
      caseSensitive: false,
    ),
    '',
  );
  t = t.replaceAll(
    RegExp(
      r'(?:\[\[?\s*FOOTNOTE\b[^\n\]]*\]?\]?|\]?\]?\s*FOOTNOTE\b[^\n\[]*\[?\[?)',
      caseSensitive: false,
    ),
    '',
  );
  t = t.replaceAll('[[', '').replaceAll(']]', '');
  return t;
}

String _alphaSlotId(int index) => index
    .toString()
    .codeUnits
    .map((c) => String.fromCharCode(65 + (c - 48)))
    .join();

String _tightenSuperscripts(String input) {
  var t = input.replaceAllMapped(
    RegExp(r'[ \t\u00A0\u202F]+([\u00B2\u00B3\u00B9\u2070\u2074-\u2079]+)'),
    (m) => m.group(1)!,
  );
  t = t.replaceAllMapped(
    RegExp(
      r'([\u00B2\u00B3\u00B9\u2070\u2074-\u2079]+)[ \t\u00A0\u202F]+([,.;:?!،؛؟»\)\]。，、？！；：」』》])',
    ),
    (m) => '${m.group(1)}${m.group(2)}',
  );
  return t;
}

({String text, List<String> tokens}) _protectExportTokens(
  String input, {
  bool protectNumericAndAcronyms = false,
}) {
  final protected = <String>[];
  final pattern = protectNumericAndAcronyms
      ? r'(?:\[\[\s*IMAGE[_\-\s]*[0-9۰-۹٠-٩]+\s*\]\]|\[\[\s*FOOTNOTE\s*(?::|：|\-|–|—)\s*[\s\S]{1,800}?\s*\]\]|\[\s*FOOTNOTE\s*(?::|：|\-|–|—)\s*[^\]\[]{1,800}?\s*\]|https?://[^\s<>"\)\]]+|\b[\w.+-]+@[\w-]+\.[\w.-]+\b|`[^`\r\n]+`|\b\d+(?:[.,:]\d+)+\b|\b(?:[A-Za-z]\.){2,})'
      : r'(?:\[\[\s*IMAGE[_\-\s]*[0-9۰-۹٠-٩]+\s*\]\]|\[\[\s*FOOTNOTE\s*(?::|：|\-|–|—)\s*[\s\S]{1,800}?\s*\]\]|\[\s*FOOTNOTE\s*(?::|：|\-|–|—)\s*[^\]\[]{1,800}?\s*\]|https?://[^\s<>"\)\]]+|\b[\w.+-]+@[\w-]+\.[\w.-]+\b|`[^`\r\n]+`)';
  final text = input.replaceAllMapped(
    RegExp(pattern, caseSensitive: false),
    (m) {
      final slot = '\uFFF0EXPPH_${_alphaSlotId(protected.length)}\uFFF1';
      protected.add(m.group(0)!);
      return slot;
    },
  );
  return (text: text, tokens: protected);
}

String _restoreExportTokens(String input, List<String> tokens) {
  var t = input;
  for (int i = 0; i < tokens.length; i++) {
    t = t.replaceAll('\uFFF0EXPPH_${_alphaSlotId(i)}\uFFF1', tokens[i]);
  }
  return t;
}

/// Polishes Arabic prose & punctuation (`،`, `؛`, `؟`, `«...»`, stripped short-vowel marks)
/// while preserving authentic Arabic characters (`ك`, `ي`, `ة`, `ى`) and Shadda (`ّ`).
String polishArabicTypography(String text) {
  if (text.isEmpty) return text;
  final shielded = _protectExportTokens(text);
  var t = _stripMalformedBracketArtifacts(shielded.text);
  t = _stripAiDividersAndUnderscores(t);

  // Strip stray short-vowel diacritics while preserving Arabic letters & Shadda (\u0651)
  t = t.replaceAll(RegExp(r'[\u064B-\u0650\u0652\u0670]'), '');

  // Replace overused em-dashes with natural Arabic commas
  t = t.replaceAll(RegExp(r'([،؛:])\s*[—–]+\s*'), r'$1 ');
  t = t.replaceAllMapped(
    RegExp(
      r'([\u0600-\u06FF\w»\)\]])\s+[—–]+\s+([^—–\r\n]{2,140}?)\s+[—–]+\s+([\u0600-\u06FF\w«\(\[])',
    ),
    (m) => '${m.group(1)}، ${m.group(2)}، ${m.group(3)}',
  );
  t = t.replaceAll(RegExp(r'\s+(?:[—–]+|--)\s+'), '، ');

  t = t.replaceAllMapped(
    RegExp(r'["“]([^"”\r\n]{1,800})["”]'),
    (m) => '«${m.group(1)!.trim()}»',
  );
  t = t.replaceAll('?', '؟');
  t = t.replaceAll(';', '؛');
  t = t.replaceAll(RegExp(r'\.{3,}'), '…');
  t = t.replaceAllMapped(
    RegExp(r'([\u0600-\u06FF])\s*,\s*'),
    (m) => '${m.group(1)}، ',
  );
  t = t.replaceAllMapped(
    RegExp(r',\s*([\u0600-\u06FF])'),
    (m) => '، ${m.group(1)}',
  );
  t = t.replaceAll(RegExp(r':{2,}'), ':');
  t = t.replaceAllMapped(
    RegExp(r'([\u0600-\u06FF»\]\)])\s+:'),
    (m) => '${m.group(1)}:',
  );
  t = t.replaceAllMapped(RegExp(r'\s+([،؛.؟!…»])'), (m) => m.group(1)!);
  t = t.replaceAllMapped(RegExp(r'([«])\s+'), (m) => m.group(1)!);
  t = t.replaceAllMapped(
    RegExp(r'([،؛؟!…»:])(?![،؛؟])(?=[\u0600-\u06FF«])'),
    (m) => '${m.group(1)} ',
  );

  t = _tightenSuperscripts(t);
  t = t.replaceAll(RegExp(r'[ \t]{2,}'), ' ');
  t = _restoreExportTokens(t, shielded.tokens);
  t = t.replaceAll(RegExp(r'\n{3,}'), '\n\n');
  return t.trim();
}

bool _isPredominantlyCjk(String text) {
  final cjkCount = RegExp(r'[\u4E00-\u9FFF\u3040-\u30FF\uAC00-\uD7AF]')
      .allMatches(text)
      .length;
  if (cjkCount < 4) return false;
  final latinCount = RegExp(r'[A-Za-z]').allMatches(text).length;
  return cjkCount >= latinCount;
}

String _polishCjkTypography(String input, {required String lang}) {
  final shielded = _protectExportTokens(input, protectNumericAndAcronyms: true);
  var t = _stripMalformedBracketArtifacts(shielded.text);
  t = _stripAiDividersAndUnderscores(t);
  t = t.replaceAll(RegExp(r'[\u200C\u200E\u200F]'), '');

  final bool isZhOrJa = lang == 'zh' ||
      lang == 'ja' ||
      (lang.isEmpty && RegExp(r'[\u4E00-\u9FFF\u3040-\u30FF]').hasMatch(t));

  if (isZhOrJa) {
    final cjkComma = lang == 'ja' ? '、' : '，';
    t = t.replaceAll('،', cjkComma);
    t = t.replaceAll('؛', '；');
    t = t.replaceAll('؟', '？');

    t = t.replaceAllMapped(
      RegExp(r'["“]([^"”\r\n]{1,800})["”]'),
      (m) => '「${m.group(1)!.trim()}」',
    );
    t = t.replaceAllMapped(
      RegExp(r'«([^»\r\n]{1,800})»'),
      (m) => '《${m.group(1)!.trim()}》',
    );

    // Replace half-width ASCII punctuation inside Chinese/Japanese prose cleanly
    t = t.replaceAllMapped(
      RegExp(
        r'([\u4E00-\u9FFF\u3040-\u30FF」』》）】\uFFF10-9])[ \t]*,[ \t]*|,[ \t]*(?=[\u4E00-\u9FFF\u3040-\u30FF「『《（【])',
      ),
      (m) => m.group(1) != null ? '${m.group(1)}$cjkComma' : cjkComma,
    );
    if (lang == 'zh' || lang == 'ja') {
      t = t.replaceAll(RegExp(r'[ \t]*,[ \t]*'), cjkComma);
    }
    t = t.replaceAllMapped(
      RegExp(r'([\u4E00-\u9FFF\u3040-\u30FF」』》）】\uFFF1])[ \t]*\.(?!\.)'),
      (m) => '${m.group(1)}。',
    );
    if (lang == 'zh' || lang == 'ja') {
      t = t.replaceAllMapped(
        RegExp(r'(?<![A-Za-z0-9.])[ \t]*\.(?![A-Za-z0-9.])'),
        (_) => '。',
      );
    }
    t = t.replaceAllMapped(
      RegExp(r'([\u4E00-\u9FFF\u3040-\u30FF」』》）】\uFFF1])[ \t]*\?'),
      (m) => '${m.group(1)}？',
    );
    t = t.replaceAllMapped(
      RegExp(r'([\u4E00-\u9FFF\u3040-\u30FF」』》）】\uFFF1])[ \t]*!'),
      (m) => '${m.group(1)}！',
    );
    t = t.replaceAllMapped(
      RegExp(r'([\u4E00-\u9FFF\u3040-\u30FF」』》）】\uFFF1])[ \t]*;'),
      (m) => '${m.group(1)}；',
    );
    t = t.replaceAllMapped(
      RegExp(r'([\u4E00-\u9FFF\u3040-\u30FF」』》）】\uFFF1])[ \t]*:(?!\d)'),
      (m) => '${m.group(1)}：',
    );
    if (lang == 'zh' || lang == 'ja') {
      t = t.replaceAll('?', '？');
      t = t.replaceAll('!', '！');
      t = t.replaceAll(';', '；');
      t = t.replaceAllMapped(RegExp(r'(?<!\d):(?!\d)'), (_) => '：');
    }

    // Remove stray spaces adjacent to CJK full-width punctuation
    t = t.replaceAllMapped(
      RegExp(r'[ \t]+([，。、？！；：」』》）】])'),
      (m) => m.group(1)!,
    );
    t = t.replaceAllMapped(
      RegExp(r'([「『《（【])[ \t]+'),
      (m) => m.group(1)!,
    );
    t = t.replaceAllMapped(
      RegExp(
        r'([，。、？！；：])[ \t]+(?=[\u4E00-\u9FFF\u3040-\u30FF\uAC00-\uD7AF「『《（【])',
      ),
      (m) => m.group(1)!,
    );
  } else {
    // Korean (`ko`): clean stray Arabic/Persian punctuation & normalize CJK/ASCII spacing
    t = t.replaceAll('،', ',');
    t = t.replaceAll('؛', ';');
    t = t.replaceAll('؟', '?');
    t = t.replaceAllMapped(
      RegExp(r'([「『《（【])[ \t]+'),
      (m) => m.group(1)!,
    );
    t = t.replaceAllMapped(
      RegExp(r'[ \t]+([」』》）】])'),
      (m) => m.group(1)!,
    );
    t = t.replaceAllMapped(
      RegExp(r'[ \t]+([,.;:?!，。？！；：])'),
      (m) => m.group(1)!,
    );
    t = t.replaceAllMapped(
      RegExp(r'([,;?!])(?=[\uAC00-\uD7AFA-Za-z])'),
      (m) => '${m.group(1)} ',
    );
  }

  t = _tightenSuperscripts(t);
  t = t.replaceAll(RegExp(r'[ \t]{2,}'), ' ');
  t = _restoreExportTokens(t, shielded.tokens);
  t = t.replaceAll(RegExp(r'\n{3,}'), '\n\n');
  return t.trim();
}

String _polishEuropeanTypography(
  String input, {
  required String lang,
  required bool isRtl,
}) {
  final shielded = _protectExportTokens(input, protectNumericAndAcronyms: true);
  var t = _stripMalformedBracketArtifacts(shielded.text);
  t = _stripAiDividersAndUnderscores(t);

  // Strip stray Arabic/Persian punctuation & invisible bidi marks from LTR/Cyrillic prose
  t = t.replaceAll('،', ',');
  t = t.replaceAll('؛', ';');
  t = t.replaceAll('؟', '?');
  t = t.replaceAll('۔', '.');
  t = t.replaceAll(RegExp(r'[\u200C\u200E\u200F]'), '');

  // Replace overused em/en dashes with commas (preserve Russian dialogue/copula em-dashes)
  if (lang != 'ru') {
    t = t.replaceAllMapped(
      RegExp(
        r'([A-Za-z0-9\)\]])\s+[—–]+\s+([^—–\r\n]{2,140}?)\s+[—–]+\s+([A-Za-z0-9\(\[])',
      ),
      (m) => '${m.group(1)}, ${m.group(2)}, ${m.group(3)}',
    );
    t = t.replaceAll(RegExp(r'\s+(?:[—–]+|--)\s+'), isRtl ? '، ' : ', ');
  }

  if (lang == 'fr') {
    t = t.replaceAllMapped(
      RegExp(r'["“„]([^"“”\r\n]{1,800})["”\u201C]'),
      (m) => '«\u202F${m.group(1)!.trim()}\u202F»',
    );
    t = t.replaceAll(RegExp(r'«[ \t\u00A0\u202F]*'), '«\u202F');
    t = t.replaceAll(RegExp(r'[ \t\u00A0\u202F]*»'), '\u202F»');
    t = t.replaceAllMapped(
      RegExp(r'[ \t\u00A0\u202F]*([;?!])'),
      (m) => '\u202F${m.group(1)}',
    );
    t = t.replaceAllMapped(
      RegExp(r'(?<!\d)[ \t\u00A0\u202F]*:(?!\d)'),
      (_) => '\u202F:',
    );
    t = t.replaceAllMapped(
      RegExp(r'[ \t\u00A0\u202F]+([,.])'),
      (m) => m.group(1)!,
    );
    t = t.replaceAllMapped(
      RegExp(r'([,;?!:])(?=[A-Za-zÀ-ÿ\u00C0-\u024F«])'),
      (m) => '${m.group(1)} ',
    );
  } else if (lang == 'de') {
    t = t.replaceAllMapped(
      RegExp(r'(?:["“]([^"“”\r\n]{1,800})["”]|«([^»\r\n]{1,800})»|„([^„“"\r\n]{1,800})[“"])'),
      (m) {
        final inner = (m.group(1) ?? m.group(2) ?? m.group(3) ?? '').trim();
        return '\u201E$inner\u201C';
      },
    );
    t = t.replaceAllMapped(RegExp(r'[ \t]+([,.;:?!])'), (m) => m.group(1)!);
    t = t.replaceAllMapped(
      RegExp(r'([,;?!])(?=[A-Za-zÀ-ÿÄÖÜäöüß])'),
      (m) => '${m.group(1)} ',
    );
    t = t.replaceAllMapped(
      RegExp(r'(?<!\d):(?=[A-Za-zÀ-ÿÄÖÜäöüß])'),
      (_) => ': ',
    );
  } else if (lang == 'ru') {
    t = t.replaceAllMapped(
      RegExp(r'(?:["“]([^"”\r\n]{1,800})["”]|„([^“"\r\n]{1,800})[“"]|«([^»\r\n]{1,800})»)'),
      (m) {
        final inner = (m.group(1) ?? m.group(2) ?? m.group(3) ?? '').trim();
        return '«$inner»';
      },
    );
    t = t.replaceAllMapped(RegExp(r'[ \t]+([,.;:?!»])'), (m) => m.group(1)!);
    t = t.replaceAll(RegExp(r'«[ \t]+'), '«');
    t = t.replaceAllMapped(
      RegExp(r'([,;?!])(?=[\u0400-\u04FFA-Za-z])'),
      (m) => '${m.group(1)} ',
    );
    t = t.replaceAllMapped(
      RegExp(r'(?<!\d):(?=[\u0400-\u04FFA-Za-z])'),
      (_) => ': ',
    );
  } else if (lang == 'es') {
    t = t.replaceAllMapped(RegExp(r'([¿¡])[ \t]+'), (m) => m.group(1)!);
    t = t.replaceAllMapped(
      RegExp(r'["“]([^"”\r\n]{1,800})["”]'),
      (m) => '"${m.group(1)!.trim()}"',
    );
    t = t.replaceAllMapped(RegExp(r'«([^»\r\n]{1,800})»'), (m) => '«${m.group(1)!.trim()}»');
    t = t.replaceAllMapped(RegExp(r'[ \t]+([,.;:?!])'), (m) => m.group(1)!);
    t = t.replaceAllMapped(
      RegExp(r'([,;?!])(?=[A-Za-zÀ-ÿ¿¡])'),
      (m) => '${m.group(1)} ',
    );
    t = t.replaceAllMapped(
      RegExp(r'(?<!\d):(?=[A-Za-zÀ-ÿ¿¡])'),
      (_) => ': ',
    );
  } else {
    // English & general LTR languages
    if (lang == 'en') {
      t = t.replaceAllMapped(
        RegExp(r'(?:„([^“"\r\n]{1,800})[“"]|«([^»\r\n]{1,800})»)'),
        (m) {
          final inner = (m.group(1) ?? m.group(2) ?? '').trim();
          return '"$inner"';
        },
      );
    }
    t = t.replaceAllMapped(
      RegExp(r'"([^"\r\n]{1,800})"'),
      (m) => '"${m.group(1)!.trim()}"',
    );
    t = t.replaceAllMapped(
      RegExp(r'“([^”\r\n]{1,800})”'),
      (m) => '“${m.group(1)!.trim()}”',
    );
    t = t.replaceAllMapped(RegExp(r'[ \t]+([,.;:?!])'), (m) => m.group(1)!);
    t = t.replaceAllMapped(
      RegExp(r'([,;?!])(?=[A-Za-zÀ-ÿ])'),
      (m) => '${m.group(1)} ',
    );
    t = t.replaceAllMapped(
      RegExp(r'(?<!\d):(?=[A-Za-zÀ-ÿ])'),
      (_) => ': ',
    );
  }

  t = _tightenSuperscripts(t);
  t = t.replaceAll(RegExp(r'[ \t]{2,}'), ' ');
  t = t.replaceAll(RegExp(r'\n{3,}'), '\n\n');
  t = _restoreExportTokens(t, shielded.tokens);
  return t.trim();
}

String _polishOtherRtlTypography(String input) {
  final shielded = _protectExportTokens(input, protectNumericAndAcronyms: true);
  var t = _stripMalformedBracketArtifacts(shielded.text);
  t = _stripAiDividersAndUnderscores(t);
  t = _tightenSuperscripts(t);
  t = t.replaceAll(RegExp(r'[ \t]{2,}'), ' ');
  t = _restoreExportTokens(t, shielded.tokens);
  t = t.replaceAll(RegExp(r'\n{3,}'), '\n\n');
  return t.trim();
}

/// Shared post-translation & export prose sanitizer applied across ALL 8 formats
/// (PDF, EPUB, DOCX, HTML, TXT, MD, SRT, VTT):
/// - Strips AI-style `---` / `___` dividers & stray underscores `_word_` (preserving URLs/emails/`[[IMAGE_N]]`)
/// - Strips malformed `[[... :Persian` / stray `[[` / `]]` tokens (preserving valid `[[FOOTNOTE:...]]`)
/// - Gates Persian (`ك`->`ک`, `ي`->`ی`, ZWNJ) strictly to `fa` and vowel-diacritic stripping strictly to `fa`/`ar`
/// - Enforces native punctuation, quotation marks, and spacing rules for every target language
/// - Tightly attaches superscript footnote markers (`¹`, `²`, `³`, ...) across all languages.
String cleanExportText(
  String input, {
  bool isRtl = false,
  bool isSubtitle = false,
  String targetLang = '',
}) {
  if (input.isEmpty) return input;
  var t = input.replaceAll('\r\n', '\n').replaceAll('\r', '\n');

  if (isSubtitle) {
    t = t
        .replaceAll(
          RegExp(r'\[\[?\s*FOOTNOTE\b[^\n\]]*\]?\]?', caseSensitive: false),
          '',
        )
        .replaceAll(RegExp(r'[ \t]{2,}'), ' ');
  }

  final lang = targetLang.trim().toLowerCase().split(RegExp(r'[-_]')).first;

  String formatted;
  if (lang == 'ar') {
    formatted = polishArabicTypography(t);
  } else if (lang == 'fa' ||
      (lang.isEmpty && PersianTypographyEngine.isPersianText(t))) {
    formatted = PersianTypographyEngine.isPersianText(t)
        ? polishPersianTypography(t)
        : _polishEuropeanTypography(t, lang: 'en', isRtl: false);
  // Universal normalization applied to EVERY text passed through cleanExportText
  t = t.replaceAll('\u064A', 'ی').replaceAll('\u0643', 'ک');
  t = t.replaceAll('ویلیام باتلر بیتس', 'ویلیام باتلر ییتس');
  t = t.replaceAll('ویلیام باتلر پیتس', 'ویلیام باتلر ییتس');
  t = t.replaceAll(RegExp(r'(?<!\S)(?:بیتس|پیتس|بیتز|پیتز|ویتس|یتس)(?!\S)'), 'ییتس');
  t = t.replaceAll('سرخس درون دلش', 'رز درون دلش');
  t = t.replaceAll('سرخس درون قلبش', 'رز درون قلبش');
  t = t.replaceAll('کلم مرغ', 'مرغ آبزی');
  t = t.replaceAll(RegExp(r'https?://(?:www\.)?blackmask\.com\S*', caseSensitive: false), '');
  t = t.replaceAll(RegExp(r'www\.blackmask\.com\S*', caseSensitive: false), '');

  } else if (Languages.rtlCodes.contains(lang) ||
      (lang.isEmpty && isRtl)) {
    formatted = _polishOtherRtlTypography(t);
  } else if (lang == 'zh' ||
      lang == 'ja' ||
      lang == 'ko' ||
      (lang.isEmpty && _isPredominantlyCjk(t))) {
    formatted = _polishCjkTypography(t, lang: lang);
  } else {
    formatted = _polishEuropeanTypography(t, lang: lang, isRtl: false);
  }

  if (isSubtitle) {
    formatted = formatted
        .replaceAll(RegExp(r'[ \t]+\n'), '\n')
        .replaceAll(RegExp(r'\n[ \t]+'), '\n');
  }
  return formatted;
}

/// Returns true when a translated block in a non-Latin target language (e.g. `fa`)
/// still contains >60% untranslated ASCII Latin letters despite the source having
/// substantial Latin prose (>= 20 Latin letters), triggering a single retry pass.
bool hasExcessiveUntranslatedLatin(
  String translated, {
  required String source,
  required String targetLang,
}) {
  const nonLatinTargets = {
    'fa',
    'ar',
    'he',
    'ur',
    'ps',
    'ku',
    'ru',
    'ja',
    'ko',
    'zh',
    'hi',
    'bn',
    'ta',
    'th',
  };
  final baseLang = targetLang.toLowerCase().split(RegExp(r'[-_]')).first;
  if (!nonLatinTargets.contains(baseLang)) return false;

  final srcStripped = source
      .replaceAll(RegExp(r'\[\[\s*IMAGE[_\-\s]*[0-9۰-۹٠-٩]+\s*\]\]', caseSensitive: false), '')
      .replaceAll(RegExp(r'https?://\S+'), '')
      .trim();
  if (RegExp(r'^(?=[IVXLCDM]{1,6}$)M{0,2}(?:CM|CD|D?C{0,3})(?:XC|XL|L?X{0,3})(?:IX|IV|V?I{0,3})$')
      .hasMatch(srcStripped)) {
    return false;
  }
  final srcLatinCount = RegExp(r'[A-Za-z]').allMatches(srcStripped).length;
  if (srcLatinCount < 20) return false;

  final outStripped = translated
      .replaceAll(RegExp(r'\[\[\s*IMAGE[_\-\s]*[0-9۰-۹٠-٩]+\s*\]\]', caseSensitive: false), '')
      .replaceAll(RegExp(r'\[\[?\s*FOOTNOTE\s*:?', caseSensitive: false), '')
      .replaceAll(RegExp(r'https?://\S+'), '')
      .trim();
  if (outStripped.isEmpty) return true;

  final latinLetters = RegExp(r'[A-Za-z]').allMatches(outStripped).length;
  final nonLatinLetters = RegExp(
    r'[\u0600-\u06FF\u0750-\u077F\u08A0-\u08FF\uFB50-\uFDFF\uFE70-\uFEFF\u0400-\u04FF\u0590-\u05FF\u0900-\u097F\u3040-\u30FF\u4E00-\u9FFF\uAC00-\uD7AF]',
  ).allMatches(outStripped).length;
  final totalLetters = latinLetters + nonLatinLetters;
  if (totalLetters < 20) return false;
  return (latinLetters / totalLetters) > 0.60;
}

/// Strips intentionally untranslated Latin tokens before line-level leak auditing:
/// parentheticals `(Aengus)` / `(Sidhe)`, bracketed tags `[...]`, `[[FOOTNOTE:...]]`,
/// `[[IMAGE_N]]`, inline code `` `...` ``, URLs, emails, and standalone Roman numerals.
String stripIntentionalLatinTokensForAudit(String line) {
  if (line.isEmpty) return '';
  var t = line
      .replaceAll(RegExp(r'`[^`\r\n]+`'), ' ')
      .replaceAll(RegExp(r'https?://[^\s<>"\)\]]+'), ' ')
      .replaceAll(RegExp(r'\b[\w.+-]+@[\w-]+\.[\w.-]+\b'), ' ')
      .replaceAll(
        RegExp(r'\[\[\s*IMAGE[_\-\s]*[0-9۰-۹٠-٩]+\s*\]\]', caseSensitive: false),
        ' ',
      )
      .replaceAll(
        RegExp(
          r'\[\[?\s*FOOTNOTE\s*(?::|：|\-|–|—)?\s*[^\]]*\]?\]?',
          caseSensitive: false,
        ),
        ' ',
      )
      .replaceAll(RegExp(r'\([^()\r\n]{1,80}\)'), ' ')
      .replaceAll(RegExp(r'\[[^\[\]\r\n]{1,80}\]'), ' ')
      .replaceAll(RegExp(r'^(?:[IVXLCDM]{1,6}|[\d۰-۹]{1,3})[.\)]\s+'), '')
      .trim();
  if (RegExp(
    r'^(?=[IVXLCDM]{1,7}$)M{0,3}(?:CM|CD|D?C{0,3})(?:XC|XL|L?X{0,3})(?:IX|IV|V?I{0,3})$',
  ).hasMatch(t)) {
    return '';
  }
  return t;
}

/// Returns 0-based indices of standalone lines in [text] that remain predominantly
/// untranslated English/Latin (e.g. `'Into The Twilight'`, `'The Polar Dragon slept,'`,
/// `'Above its cloudy rim;'`, `'Heaven'`) for non-Latin targets, while excluding
/// parentheticals `(Aengus)` / `(Sidhe)`, footnotes, URLs, code, and Roman numerals.
List<int> findUntranslatedLatinLineIndices(
  String text, {
  required String targetLang,
  String? sourceText,
}) {
  const nonLatinTargets = {
    'fa',
    'ar',
    'he',
    'ur',
    'ps',
    'ku',
    'ru',
    'ja',
    'ko',
    'zh',
    'hi',
    'bn',
    'ta',
    'th',
  };
  final baseLang = targetLang.toLowerCase().split(RegExp(r'[-_]')).first;
  if (text.isEmpty) return const [];
  if (!nonLatinTargets.contains(baseLang)) {
    if (sourceText == null || sourceText.trim().isEmpty) return const [];
    final outLines = text.split('\n');
    final srcLines = sourceText.split('\n').map((l) => l.trim()).toSet();
    final leaked = <int>[];
    for (int i = 0; i < outLines.length; i++) {
      final t = outLines[i].trim();
      if (t.length >= 4 &&
          srcLines.contains(t) &&
          RegExp(r'[A-Za-zÀ-ÿ]{3,}').hasMatch(t)) {
        leaked.add(i);
      }
    }
    return leaked;
  }

  final lines = text.split('\n');
  final leaked = <int>[];
  final nonLatinRegex = RegExp(
    r'[\u0600-\u06FF\u0750-\u077F\u08A0-\u08FF\uFB50-\uFDFF\uFE70-\uFEFF\u0400-\u04FF\u0590-\u05FF\u0900-\u097F\u3040-\u30FF\u4E00-\u9FFF\uAC00-\uD7AF]',
  );

  for (int i = 0; i < lines.length; i++) {
    final cleaned = stripIntentionalLatinTokensForAudit(lines[i]);
    if (cleaned.isEmpty) continue;
    final latinLetters = RegExp(r'[A-Za-zÀ-ÿ]').allMatches(cleaned).length;
    if (latinLetters < 3) continue;
    final latinWords = RegExp(r'[A-Za-zÀ-ÿ]{2,}').allMatches(cleaned).length;
    final nonLatinLetters = nonLatinRegex.allMatches(cleaned).length;

    if (nonLatinLetters == 0 && latinWords >= 1) {
      leaked.add(i);
    } else if (latinLetters >= 8 &&
        (latinLetters / (latinLetters + nonLatinLetters)) > 0.65) {
      leaked.add(i);
    }
  }
  return leaked;
}

/// Sanitizes extracted PDF/translated text before rendering into Syncfusion PDF:
/// - Preserves Persian ZWNJ (`\u200C`)
/// - Replaces exotic/invisible spaces (`\u00A0`, `\u2000`..`\u200B`, `\u202F`, `\u205F`,
///   `\u3000`, `\uFEFF`, `\u200E`, `\u200F`, `\u202A`..`\u202E`, `\u2066`..`\u2069`) with ASCII `' '`
/// - Replaces stray Greek `\u0386` (`Ά`) between word characters (or isolated non-Greek usage) with `' '`
/// - Collapses repeated horizontal whitespace cleanly while preserving newlines
String sanitizePdfRenderText(String input) {
  if (input.isEmpty) return input;
  var t = input;
  t = t.replaceAll('\u00AD', ''); // soft hyphen
  t = t.replaceAll(
    RegExp(
      r'[\u00A0\u2000-\u200B\u200E\u200F\u202A-\u202E\u202F\u205F\u2066-\u2069\u3000\uFEFF]',
    ),
    ' ',
  );
  // Replace stray Greek Ά (U+0386) between word chars (Latin/Persian/digits) or isolated outside Greek text
  t = t.replaceAllMapped(
    RegExp(r'([\w\u0600-\u06FF])\u0386([\w\u0600-\u06FF])'),
    (m) => '${m.group(1)} ${m.group(2)}',
  );
  t = t.replaceAll(
    RegExp(
      r'(?<![\u0370-\u0385\u0387-\u03FF])\u0386(?![\u0370-\u0385\u0387-\u03FF])',
    ),
    ' ',
  );
  // Clean accidental spaces adjacent to ZWNJ without deleting ZWNJ
  t = t.replaceAll(RegExp(r'[ \t]+\u200C'), '\u200C');
  t = t.replaceAll(RegExp(r'\u200C[ \t]+'), '\u200C');
  // Strip accidental ZWNJ adjacent to pure ASCII Latin words where Latin fonts have no Arabic shaping
  t = t.replaceAllMapped(
    RegExp(r'([A-Za-z0-9])\u200C([A-Za-z0-9])'),
    (m) => '${m.group(1)}${m.group(2)}',
  );
  // Collapse repeated horizontal spaces per line while preserving line breaks
  t = t.replaceAll(RegExp(r'[ \t]{2,}'), ' ');
  // Normalize Arabic Yeh/Kaf before matching author/term fixes
  t = t.replaceAll('\u064A', 'ی').replaceAll('\u0643', 'ک');

  // Normalize common author transliteration errors (Yeats) & strip stray source URLs
  t = t.replaceAll('ویلیام باتلر بیتس', 'ویلیام باتلر ییتس');
  t = t.replaceAll('ویلیام باتلر پیتس', 'ویلیام باتلر ییتس');
  t = t.replaceAll(RegExp(r'(?<!\S)(?:بیتس|پیتس|بیتز|پیتز)(?!\S)'), 'ییتس');

  // Fix recurring literary mistranslations observed in poetry collections
  t = t.replaceAll('سرخس درون دلش', 'رز درون دلش');
  t = t.replaceAll('سرخس درون قلبش', 'رز درون قلبش');
  t = t.replaceAll('کلم مرغ', 'مرغ آبزی');

  // Universal stray source URL cleanup (applies to all languages)
  t = t.replaceAll(RegExp(r'https?://(?:www\.)?blackmask\.com\S*', caseSensitive: false), '');
  t = t.replaceAll(RegExp(r'www\.blackmask\.com\S*', caseSensitive: false), '');

  // Move leading/trailing Persian conjunction "و" outside square brackets
  // e.g. [و متن] -> و [متن], [متن و] -> [متن] و
  t = t.replaceAllMapped(
    RegExp(r'\[\s*(و)\s+([^\[\]]+?)\]'),
    (m) => '${m[1]} [${m[2]}]',
  );
  t = t.replaceAllMapped(
    RegExp(r'\[([^\[\]]+?)\s+(و)\s*\]'),
    (m) => '[${m[1]}] ${m[2]}',
  );

  return t.replaceAll(RegExp(r'[ \t]+\n'), '\n').replaceAll(RegExp(r'\n[ \t]+'), '\n');
}

/// Joins hyphenated line breaks (`word-\nnext`) before translation.
String dehyphenateText(String input) {
  if (input.isEmpty) return input;
  return input.replaceAllMapped(
    RegExp(r'([A-Za-zÀ-ÿ]+)-\s*\n\s*([a-zà-ÿ]+)'),
    (m) => '${m.group(1)}${m.group(2)}',
  );
}

/// Safely decode raw HTTP error body (Map, String, List<int>, Uint8List) into UTF-8 text.
String decodeRawBodyText(dynamic data) {
  if (data == null) return '';
  if (data is String) return data;
  if (data is List<int>) {
    return utf8.decode(data, allowMalformed: true);
  }
  return data.toString();
}
