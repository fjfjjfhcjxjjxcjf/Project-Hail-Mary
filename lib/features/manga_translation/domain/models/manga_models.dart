import 'dart:typed_data';
import 'dart:ui';

import '../../../../core/data/languages.dart';

/// Supported source & target languages for Manga & Comic Studio.
class MangaLanguages {
  MangaLanguages._();

  static const List<String> sourceOptions = [
    'Auto Detect',
    'English',
    'Persian',
    'Arabic',
    'Urdu',
    'Hebrew',
    'Pashto',
    'Kurdish',
    'Japanese',
    'Chinese',
    'Korean',
    'French',
    'German',
    'Spanish',
    'Russian',
    'Turkish',
  ];

  static const List<String> targetOptions = [
    'Persian',
    'English',
    'Arabic',
    'Urdu',
    'Hebrew',
    'Pashto',
    'Kurdish',
    'Japanese',
    'Chinese',
    'Korean',
    'French',
    'German',
    'Spanish',
    'Russian',
    'Turkish',
  ];

  static bool isRtlLanguage(String lang) => Languages.isRtlCode(lang);

  static String fontFamilyForLanguage(String lang) {
    final lower = lang.trim().toLowerCase().split(RegExp(r'[-_\s]')).first;
    switch (lower) {
      case 'persian':
      case 'fa':
      case 'farsi':
      case 'arabic':
      case 'ar':
      case 'urdu':
      case 'ur':
      case 'pashto':
      case 'ps':
      case 'kurdish':
      case 'ku':
        return 'NotoSansArabic';
      case 'hebrew':
      case 'he':
        return 'NotoSansHebrew';
      case 'japanese':
      case 'ja':
        return 'NotoSansJP';
      case 'korean':
      case 'ko':
        return 'NotoSansKR';
      case 'chinese':
      case 'zh':
        return 'NotoSansSC';
      default:
        return 'NotoSans';
    }
  }

  static List<String> fallbackFontFamiliesForLanguage(String lang) {
    if (isRtlLanguage(lang)) {
      return const [
        'NotoSans',
        'Lora',
        'NotoSansSC',
        'NotoSansJP',
        'NotoSansKR',
      ];
    }
    return const [
      'Lora',
      'NotoSans',
      'NotoSansSC',
      'NotoSansJP',
      'NotoSansKR',
      'NotoSansArabic',
    ];
  }

  static String displayLabel(String lang) {
    switch (lang) {
      case 'Auto Detect':
        return 'Auto Detect (تشخیص خودکار)';
      case 'Persian':
        return 'Persian (فارسی)';
      case 'English':
        return 'English (انگلیسی)';
      case 'Arabic':
        return 'Arabic (عربی)';
      case 'Japanese':
        return 'Japanese (ژاپنی)';
      case 'Chinese':
        return 'Chinese (چینی)';
      case 'Korean':
        return 'Korean (کره‌ای)';
      case 'French':
        return 'French (فرانسوی)';
      case 'German':
        return 'German (آلمانی)';
      case 'Spanish':
        return 'Spanish (اسپانیایی)';
      case 'Russian':
        return 'Russian (روسی)';
      case 'Turkish':
        return 'Turkish (ترکی)';
      default:
        return lang;
    }
  }

  static String shortCode(String lang) {
    switch (lang) {
      case 'Auto Detect':
        return 'خودکار';
      case 'Persian':
        return 'فارسی';
      case 'English':
        return 'انگلیسی';
      case 'Arabic':
        return 'عربی';
      case 'Japanese':
        return 'ژاپنی';
      case 'Chinese':
        return 'چینی';
      case 'Korean':
        return 'کره‌ای';
      case 'French':
        return 'فرانسوی';
      case 'German':
        return 'آلمانی';
      case 'Spanish':
        return 'اسپانیایی';
      case 'Russian':
        return 'روسی';
      case 'Turkish':
        return 'ترکی';
      default:
        return lang;
    }
  }
}

/// Reading order for comic/manga page analysis.
enum ReadingDirection {
  mangaRtl,
  comicLtr;

  String get labelFa => this == mangaRtl
      ? 'مانگا (راست به چپ)'
      : 'کمیک (چپ به راست)';

  String get promptRule => this == mangaRtl
      ? 'Right-to-Left, Top-to-Bottom (Japanese Manga reading order)'
      : 'Left-to-Right, Top-to-Bottom (Western Comic reading order)';
}

/// Visual classification of a detected comic text region.
enum TextRegionType {
  bubble,
  narrationBox,
  floating,
  sfx,
  title;

  static TextRegionType fromString(String raw) {
    final lower = raw.toLowerCase().replaceAll('-', '_').trim();
    switch (lower) {
      case 'narration_box':
      case 'narrationbox':
      case 'narration':
      case 'box':
      case 'caption':
        return TextRegionType.narrationBox;
      case 'title':
      case 'chapter_title':
      case 'credit':
      case 'credits':
      case 'heading':
      case 'logo':
        return TextRegionType.title;
      case 'sfx':
      case 'sound_effect':
      case 'soundeffect':
        return TextRegionType.sfx;
      case 'bubble':
      case 'speech':
      case 'speech_bubble':
      case 'dialogue':
      case 'thought':
      case 'shout':
        return TextRegionType.bubble;
      case 'floating':
      case 'overlay':
      case 'text_over_art':
      default:
        // Ambiguous or unrecognized object labels never trigger enclosed flood-fill.
        return TextRegionType.floating;
    }
  }

  String toJsonValue() {
    switch (this) {
      case TextRegionType.bubble:
        return 'bubble';
      case TextRegionType.narrationBox:
        return 'narration_box';
      case TextRegionType.floating:
        return 'floating';
      case TextRegionType.sfx:
        return 'sfx';
      case TextRegionType.title:
        return 'title';
    }
  }

  String get labelFa {
    switch (this) {
      case TextRegionType.bubble:
        return 'بالن گفتگو';
      case TextRegionType.narrationBox:
        return 'کادر راوی';
      case TextRegionType.floating:
        return 'متن روی تصویر';
      case TextRegionType.sfx:
        return 'افکت صوتی';
      case TextRegionType.title:
        return 'عنوان / تیتراژ';
    }
  }

  bool get isEnclosed =>
      this == TextRegionType.bubble || this == TextRegionType.narrationBox;

  bool get needsArtworkInpaint =>
      this == TextRegionType.floating ||
      this == TextRegionType.sfx ||
      this == TextRegionType.title;
}

/// Optional dedicated cloud inpainting backend.
enum InpaintEngineType {
  geminiAuto,
  clipdrop,
  stability,
  custom;

  String get labelFa {
    switch (this) {
      case InpaintEngineType.geminiAuto:
        return 'Gemini Native Image Edit (خودکار)';
      case InpaintEngineType.clipdrop:
        return 'ClipDrop Cleanup API (LaMa)';
      case InpaintEngineType.stability:
        return 'Stability AI Inpaint API';
      case InpaintEngineType.custom:
        return 'اندپوینت سفارشی (Custom)';
    }
  }
}

/// Page pipeline lifecycle statuses.
class MangaPageStatus {
  MangaPageStatus._();

  static const String pending = 'pending';
  static const String detecting = 'detecting';
  static const String cleaning = 'cleaning';
  static const String inpainting = 'inpainting';
  static const String typesetting = 'typesetting';
  static const String done = 'done';
  static const String error = 'error';
}

/// Detected & translated text region with normalized 0..1000 coordinates.
class MangaTextRegion {
  final String id;
  final int order;
  final double ymin;
  final double xmin;
  final double ymax;
  final double xmax;
  final TextRegionType type;
  final String originalText;
  String translatedText;
  final bool isBold;
  final bool isShout;
  final bool isWhisper;
  final double angleDeg;
  final String textColorHex;
  final String strokeColorHex;
  final String bgColorHex;
  double fontScaleOverride;
  bool needsStrongOutline;
  bool isInvertedDarkBubble;

  MangaTextRegion({
    required this.id,
    required this.order,
    required this.ymin,
    required this.xmin,
    required this.ymax,
    required this.xmax,
    required this.type,
    required this.originalText,
    required this.translatedText,
    this.isBold = false,
    this.isShout = false,
    this.isWhisper = false,
    this.angleDeg = 0.0,
    this.textColorHex = '#000000',
    this.strokeColorHex = '#FFFFFF',
    this.bgColorHex = '#FFFFFF',
    this.fontScaleOverride = 1.0,
    this.needsStrongOutline = false,
    this.isInvertedDarkBubble = false,
  });

  double get normWidth => (xmax - xmin).clamp(1.0, 1000.0);
  double get normHeight => (ymax - ymin).clamp(1.0, 1000.0);

  Rect toPixelRect(double imageWidth, double imageHeight) {
    final left = (xmin.clamp(0.0, 1000.0) / 1000.0) * imageWidth;
    final top = (ymin.clamp(0.0, 1000.0) / 1000.0) * imageHeight;
    final right = (xmax.clamp(0.0, 1000.0) / 1000.0) * imageWidth;
    final bottom = (ymax.clamp(0.0, 1000.0) / 1000.0) * imageHeight;
    return Rect.fromLTRB(
      left,
      top,
      right > left + 1 ? right : left + 1,
      bottom > top + 1 ? bottom : top + 1,
    );
  }

  MangaTextRegion copyWith({
    String? id,
    int? order,
    double? ymin,
    double? xmin,
    double? ymax,
    double? xmax,
    TextRegionType? type,
    String? originalText,
    String? translatedText,
    bool? isBold,
    bool? isShout,
    bool? isWhisper,
    double? angleDeg,
    String? textColorHex,
    String? strokeColorHex,
    String? bgColorHex,
    double? fontScaleOverride,
    bool? needsStrongOutline,
    bool? isInvertedDarkBubble,
  }) {
    return MangaTextRegion(
      id: id ?? this.id,
      order: order ?? this.order,
      ymin: ymin ?? this.ymin,
      xmin: xmin ?? this.xmin,
      ymax: ymax ?? this.ymax,
      xmax: xmax ?? this.xmax,
      type: type ?? this.type,
      originalText: originalText ?? this.originalText,
      translatedText: translatedText ?? this.translatedText,
      isBold: isBold ?? this.isBold,
      isShout: isShout ?? this.isShout,
      isWhisper: isWhisper ?? this.isWhisper,
      angleDeg: angleDeg ?? this.angleDeg,
      textColorHex: textColorHex ?? this.textColorHex,
      strokeColorHex: strokeColorHex ?? this.strokeColorHex,
      bgColorHex: bgColorHex ?? this.bgColorHex,
      fontScaleOverride: fontScaleOverride ?? this.fontScaleOverride,
      needsStrongOutline: needsStrongOutline ?? this.needsStrongOutline,
      isInvertedDarkBubble:
          isInvertedDarkBubble ?? this.isInvertedDarkBubble,
    );
  }

  factory MangaTextRegion.fromJson(Map<String, dynamic> json, int fallbackOrder) {
    final rawBox = json['box_2d'];
    double y0 = 0, x0 = 0, y1 = 100, x1 = 100;
    if (rawBox is List && rawBox.length >= 4) {
      y0 = _toDouble(rawBox[0], 0).clamp(0.0, 1000.0);
      x0 = _toDouble(rawBox[1], 0).clamp(0.0, 1000.0);
      y1 = _toDouble(rawBox[2], 100).clamp(0.0, 1000.0);
      x1 = _toDouble(rawBox[3], 100).clamp(0.0, 1000.0);
      if (y1 < y0) {
        final t = y0;
        y0 = y1;
        y1 = t;
      }
      if (x1 < x0) {
        final t = x0;
        x0 = x1;
        x1 = t;
      }
    }

    final orderVal = _toInt(json['order'], fallbackOrder);
    final orig = (json['original_text'] ?? json['originalText'] ?? '').toString().trim();
    final trans = (json['persian_translation'] ??
            json['translated_text'] ??
            json['translatedText'] ??
            json['translation'] ??
            '')
        .toString()
        .trim();

    return MangaTextRegion(
      id: (json['id']?.toString().isNotEmpty == true)
          ? json['id'].toString()
          : 'r_${orderVal}_${y0.round()}_${x0.round()}',
      order: orderVal,
      ymin: y0,
      xmin: x0,
      ymax: y1,
      xmax: x1,
      type: TextRegionType.fromString(
        json['type'] == null ? 'bubble' : json['type'].toString(),
      ),
      originalText: orig,
      translatedText: trans,
      isBold: _toBool(json['is_bold'] ?? json['isBold']),
      isShout: _toBool(json['is_shout'] ?? json['isShout']),
      isWhisper: _toBool(json['is_whisper'] ?? json['isWhisper']),
      angleDeg: _toDouble(json['angle_deg'] ?? json['angleDeg'], 0.0).clamp(-90.0, 90.0),
      textColorHex: _normalizeHex(json['text_color']?.toString(), '#000000'),
      strokeColorHex: _normalizeHex(json['stroke_color']?.toString(), '#FFFFFF', allowEmpty: true),
      bgColorHex: _normalizeHex(json['bg_color']?.toString(), '#FFFFFF'),
      fontScaleOverride: _toDouble(json['font_scale'], 1.0).clamp(0.4, 3.0),
      needsStrongOutline: _toBool(json['needs_strong_outline']),
      isInvertedDarkBubble: _toBool(json['is_inverted_dark_bubble']),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'order': order,
        'box_2d': [ymin, xmin, ymax, xmax],
        'type': type.toJsonValue(),
        'original_text': originalText,
        'persian_translation': translatedText,
        'is_bold': isBold,
        'is_shout': isShout,
        'is_whisper': isWhisper,
        'angle_deg': angleDeg,
        'text_color': textColorHex,
        'stroke_color': strokeColorHex,
        'bg_color': bgColorHex,
        'font_scale': fontScaleOverride,
        'needs_strong_outline': needsStrongOutline,
        'is_inverted_dark_bubble': isInvertedDarkBubble,
      };

  static double _toDouble(dynamic v, double fallback) {
    if (v is num) return v.toDouble();
    return double.tryParse(v?.toString() ?? '') ?? fallback;
  }

  static int _toInt(dynamic v, int fallback) {
    if (v is int) return v;
    if (v is num) return v.round();
    return int.tryParse(v?.toString() ?? '') ?? fallback;
  }

  static bool _toBool(dynamic v) {
    if (v is bool) return v;
    if (v is num) return v != 0;
    final s = v?.toString().toLowerCase().trim() ?? '';
    return s == 'true' || s == '1' || s == 'yes';
  }

  static String _normalizeHex(String? raw, String fallback, {bool allowEmpty = false}) {
    if (raw == null) return fallback;
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return allowEmpty ? '' : fallback;
    final hex = trimmed.startsWith('#') ? trimmed.substring(1) : trimmed;
    if (RegExp(r'^[0-9a-fA-F]{6}$').hasMatch(hex)) return '#${hex.toUpperCase()}';
    if (RegExp(r'^[0-9a-fA-F]{3}$').hasMatch(hex)) {
      final expanded = '${hex[0]}${hex[0]}${hex[1]}${hex[1]}${hex[2]}${hex[2]}';
      return '#${expanded.toUpperCase()}';
    }
    return fallback;
  }

  /// Parses `#RRGGBB` string into a Flutter [Color].
  static Color parseHexColor(String hex, {Color fallback = const Color(0xFF000000)}) {
    final cleaned = hex.replaceAll('#', '').trim();
    if (cleaned.length == 6) {
      final val = int.tryParse('FF$cleaned', radix: 16);
      if (val != null) return Color(val);
    } else if (cleaned.length == 8) {
      final val = int.tryParse(cleaned, radix: 16);
      if (val != null) return Color(val);
    }
    return fallback;
  }
}

/// Execution summary for Stage 3 (`sfx` / `floating` / `title` image inpainting).
class MangaInpaintStats {
  final int totalArtRegions;
  final int aiSucceeded;
  final int localFallback;
  final int? lastErrorCode;
  final String? lastErrorMessage;
  final bool skippedNoKey;
  final bool aiEnabled;
  final String? modelUsed;

  const MangaInpaintStats({
    this.totalArtRegions = 0,
    this.aiSucceeded = 0,
    this.localFallback = 0,
    this.lastErrorCode,
    this.lastErrorMessage,
    this.skippedNoKey = false,
    this.aiEnabled = false,
    this.modelUsed,
  });

  MangaInpaintStats merge(MangaInpaintStats other) {
    return MangaInpaintStats(
      totalArtRegions: totalArtRegions + other.totalArtRegions,
      aiSucceeded: aiSucceeded + other.aiSucceeded,
      localFallback: localFallback + other.localFallback,
      lastErrorCode: other.lastErrorCode ?? lastErrorCode,
      lastErrorMessage: (other.lastErrorMessage?.isNotEmpty == true)
          ? other.lastErrorMessage
          : lastErrorMessage,
      skippedNoKey: skippedNoKey || other.skippedNoKey,
      aiEnabled: aiEnabled || other.aiEnabled,
      modelUsed: other.modelUsed ?? modelUsed,
    );
  }
}

/// A single imported/processed comic or manga page.
class MangaPageItem {
  final int pageIndex;
  final String filename;
  final Uint8List originalBytes;
  final int width;
  final int height;
  Uint8List? cleanedBytes;
  Uint8List? renderedBytes;
  List<MangaTextRegion> regions;
  String status;
  String? errorMessage;
  MangaInpaintStats? inpaintStats;

  MangaPageItem({
    required this.pageIndex,
    required this.filename,
    required this.originalBytes,
    this.width = 0,
    this.height = 0,
    this.cleanedBytes,
    this.renderedBytes,
    List<MangaTextRegion>? regions,
    this.status = MangaPageStatus.pending,
    this.errorMessage,
    this.inpaintStats,
  }) : regions = regions ?? [];

  Uint8List get displayBytes => renderedBytes ?? cleanedBytes ?? originalBytes;
}

/// Configuration for the BYOK Manga & Comic AI Studio pipeline.
class MangaStudioConfig {
  final ReadingDirection readingDirection;
  final String sourceLanguage;
  final String targetLanguage;
  final String customPrompt;
  final bool enableAiInpainting;
  final InpaintEngineType inpaintEngine;
  final String inpaintApiKey;
  final String inpaintEndpoint;
  final String? selectedVisionProviderId;
  final String? customVisionModel;

  const MangaStudioConfig({
    this.readingDirection = ReadingDirection.mangaRtl,
    this.sourceLanguage = 'Auto Detect',
    this.targetLanguage = 'Persian',
    this.customPrompt = '',
    this.enableAiInpainting = true,
    this.inpaintEngine = InpaintEngineType.geminiAuto,
    this.inpaintApiKey = '',
    this.inpaintEndpoint = '',
    this.selectedVisionProviderId,
    this.customVisionModel,
  });

  MangaStudioConfig copyWith({
    ReadingDirection? readingDirection,
    String? sourceLanguage,
    String? targetLanguage,
    String? customPrompt,
    bool? enableAiInpainting,
    InpaintEngineType? inpaintEngine,
    String? inpaintApiKey,
    String? inpaintEndpoint,
    String? selectedVisionProviderId,
    String? customVisionModel,
  }) {
    return MangaStudioConfig(
      readingDirection: readingDirection ?? this.readingDirection,
      sourceLanguage: sourceLanguage ?? this.sourceLanguage,
      targetLanguage: targetLanguage ?? this.targetLanguage,
      customPrompt: customPrompt ?? this.customPrompt,
      enableAiInpainting: enableAiInpainting ?? this.enableAiInpainting,
      inpaintEngine: inpaintEngine ?? this.inpaintEngine,
      inpaintApiKey: inpaintApiKey ?? this.inpaintApiKey,
      inpaintEndpoint: inpaintEndpoint ?? this.inpaintEndpoint,
      selectedVisionProviderId:
          selectedVisionProviderId ?? this.selectedVisionProviderId,
      customVisionModel: customVisionModel ?? this.customVisionModel,
    );
  }
}
