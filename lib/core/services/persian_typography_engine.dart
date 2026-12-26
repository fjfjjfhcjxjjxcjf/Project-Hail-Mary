import 'dart:convert';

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
  t = t.replaceAllMapped(
    RegExp(r'([\u0600-\u06FF]ه)(ام|ای|است|ایم|اید|اند)(\s|[.,!؟؛«»…\-–]|$)'),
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
    RegExp(r'([،؛؟!…»:])(?=[\u0600-\u06FF«])'),
    (m) => '${m.group(1)} ',
  );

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

  for (int i = 0; i < imagePlaceholders.length; i++) {
    t = t.replaceAll('\uFFF0IMGPH_${alphaSlotId(i)}\uFFF1', imagePlaceholders[i]);
  }

  return t.trim();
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
  // Collapse repeated horizontal spaces per line while preserving line breaks
  t = t.replaceAll(RegExp(r'[ \t]{2,}'), ' ');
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
