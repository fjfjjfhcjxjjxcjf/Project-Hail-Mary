import 'dart:convert';

import '../../../../core/data/languages.dart';
import '../../../../core/services/persian_typography_engine.dart'
    show PersianTypographyEngine, cleanExportText;

/// A single subtitle cue parsed from `.srt` or `.vtt` with exact original timestamp preserved.
class SubtitleCue {
  final int index;
  final String identifier;
  final String timecode;
  final String text;
  String translatedText;

  SubtitleCue({
    required this.index,
    this.identifier = '',
    required this.timecode,
    required this.text,
    this.translatedText = '',
  });

  SubtitleCue copy() => SubtitleCue(
        index: index,
        identifier: identifier,
        timecode: timecode,
        text: text,
        translatedText: translatedText,
      );
}

/// Clean parser & exporter for `.srt` (SubRip) and `.vtt` (WebVTT) subtitles.
/// Separates timestamps from dialogue so timestamps remain 100% unchanged during translation.
class SubtitleParser {
  SubtitleParser._();

  static final RegExp _timestampLineRegex = RegExp(
    r'^(?:\d{1,2}:)?\d{2}:\d{2}[.,]\d{3}\s*-->\s*(?:\d{1,2}:)?\d{2}:\d{2}[.,]\d{3}(?:[ \t]+.*)?$',
  );

  static String decodeBytesUtf8OrLatin1(List<int> bytes) {
    var list = bytes;
    if (list.length >= 3 &&
        list[0] == 0xEF &&
        list[1] == 0xBB &&
        list[2] == 0xBF) {
      list = list.sublist(3);
    }
    try {
      return utf8.decode(list, allowMalformed: false);
    } on FormatException {
      return latin1.decode(list, allowInvalid: true);
    }
  }

  static List<SubtitleCue> parse(String raw, {required String ext}) {
    if (ext.toLowerCase() == 'vtt') {
      return parseVtt(raw);
    }
    return parseSrt(raw);
  }

  static List<SubtitleCue> parseSrt(String raw) {
    final lines =
        raw.replaceAll('\r\n', '\n').replaceAll('\r', '\n').split('\n');
    final cues = <SubtitleCue>[];
    int idx = -1;
    String timecode = '';
    final buf = StringBuffer();

    void flush() {
      if (timecode.isNotEmpty && buf.isNotEmpty) {
        cues.add(
          SubtitleCue(
            index: idx > 0 ? idx : cues.length + 1,
            timecode: timecode,
            text: buf.toString().trim(),
          ),
        );
      }
      idx = -1;
      timecode = '';
      buf.clear();
    }

    for (final line in lines) {
      final t = line.trim();
      if (t.isEmpty) {
        flush();
        continue;
      }
      if (idx == -1 && timecode.isEmpty && RegExp(r'^\d+$').hasMatch(t)) {
        idx = int.parse(t);
      } else if (timecode.isEmpty && _timestampLineRegex.hasMatch(t)) {
        timecode = t;
      } else if (timecode.isNotEmpty) {
        if (buf.isNotEmpty) buf.write('\n');
        buf.write(t);
      }
    }
    flush();
    return cues;
  }

  static List<SubtitleCue> parseVtt(String raw) {
    final normalized =
        raw.replaceAll('\r\n', '\n').replaceAll('\r', '\n').trim();
    if (normalized.isEmpty) return <SubtitleCue>[];

    final blocks = normalized.split(RegExp(r'\n\s*\n+'));
    final cues = <SubtitleCue>[];

    for (final block in blocks) {
      final lines = block
          .split('\n')
          .map((l) => l.trimRight())
          .where((l) => l.trim().isNotEmpty)
          .toList();
      if (lines.isEmpty) continue;

      final first = lines.first.trim();
      if (first.startsWith('WEBVTT') ||
          first.startsWith('NOTE') ||
          first.startsWith('STYLE') ||
          first.startsWith('REGION')) {
        continue;
      }

      int tcLineIdx = -1;
      for (int i = 0; i < lines.length; i++) {
        if (_timestampLineRegex.hasMatch(lines[i].trim())) {
          tcLineIdx = i;
          break;
        }
      }
      if (tcLineIdx == -1) continue;

      final identifier =
          tcLineIdx > 0 ? lines.sublist(0, tcLineIdx).join(' ').trim() : '';
      final timecode = lines[tcLineIdx].trim();
      final text = lines.sublist(tcLineIdx + 1).join('\n').trim();
      if (text.isEmpty) continue;

      cues.add(
        SubtitleCue(
          index: int.tryParse(identifier) ?? (cues.length + 1),
          identifier: identifier,
          timecode: timecode,
          text: text,
        ),
      );
    }

    return cues;
  }

  static bool isRtlTargetLang(String targetLang) =>
      Languages.isRtlCode(targetLang);

  /// Cleans subtitle cue dialogue (strips AI dashes/underscores, applies target-aware
  /// typography, and prefixes Unicode RLM `\u200F` ONLY for RTL targets) without ever
  /// altering cue timestamps or VTT headers.
  static String cleanSubtitleCueText(
    String raw, {
    String targetLang = '',
  }) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '';
    final cleanLang = targetLang.trim();
    final isRtl = cleanLang.isNotEmpty
        ? isRtlTargetLang(cleanLang)
        : PersianTypographyEngine.isPersianText(trimmed);
    var cleaned = cleanExportText(
      trimmed,
      isRtl: isRtl,
      isSubtitle: true,
      targetLang: cleanLang,
    );
    if (cleaned.isEmpty) cleaned = trimmed;
    if (isRtl) {
      if (!cleaned.startsWith('\u200F')) {
        cleaned = '\u200F$cleaned';
      }
    } else {
      cleaned = cleaned.replaceAll(RegExp(r'[\u200E\u200F]'), '');
    }
    return cleaned;
  }

  static String formatSrt(
    List<SubtitleCue> cues, {
    List<String> fallbackBlocks = const [],
    String targetLang = '',
  }) {
    final buf = StringBuffer();
    if (cues.isNotEmpty) {
      for (int i = 0; i < cues.length; i++) {
        final cue = cues[i];
        buf.writeln(cue.index > 0 ? cue.index : i + 1);
        buf.writeln(_toSrtTimecode(cue.timecode));
        final rawText = cue.translatedText.trim().isNotEmpty
            ? cue.translatedText.trim()
            : cue.text;
        buf.writeln(cleanSubtitleCueText(rawText, targetLang: targetLang));
        buf.writeln();
      }
      return buf.toString();
    }

    for (int i = 0; i < fallbackBlocks.length; i++) {
      final startSec = i * 4;
      final endSec = startSec + 4;
      buf.writeln(i + 1);
      buf.writeln(
        '${_formatTimestamp(startSec, ',')} --> ${_formatTimestamp(endSec, ',')}',
      );
      buf.writeln(cleanSubtitleCueText(fallbackBlocks[i], targetLang: targetLang));
      buf.writeln();
    }
    return buf.toString();
  }

  static String formatVtt(
    List<SubtitleCue> cues, {
    List<String> fallbackBlocks = const [],
    String targetLang = '',
  }) {
    final buf = StringBuffer();
    buf.writeln('WEBVTT');
    buf.writeln();

    if (cues.isNotEmpty) {
      for (final cue in cues) {
        if (cue.identifier.isNotEmpty) {
          buf.writeln(cue.identifier);
        }
        buf.writeln(_toVttTimecode(cue.timecode));
        final rawText = cue.translatedText.trim().isNotEmpty
            ? cue.translatedText.trim()
            : cue.text;
        buf.writeln(cleanSubtitleCueText(rawText, targetLang: targetLang));
        buf.writeln();
      }
      return buf.toString();
    }

    for (int i = 0; i < fallbackBlocks.length; i++) {
      final startSec = i * 4;
      final endSec = startSec + 4;
      buf.writeln(
        '${_formatTimestamp(startSec, '.')} --> ${_formatTimestamp(endSec, '.')}',
      );
      buf.writeln(cleanSubtitleCueText(fallbackBlocks[i], targetLang: targetLang));
      buf.writeln();
    }
    return buf.toString();
  }

  static String _toSrtTimecode(String raw) {
    final m = RegExp(
      r'^((?:\d{1,2}:)?\d{2}:\d{2}[.,]\d{3})\s*-->\s*((?:\d{1,2}:)?\d{2}:\d{2}[.,]\d{3})',
    ).firstMatch(raw.trim());
    if (m == null) return raw;
    String norm(String t) {
      var out = t.replaceAll('.', ',');
      if (out.split(':').length == 2) out = '00:$out';
      return out;
    }

    final start = norm(m.group(1)!);
    final end = norm(m.group(2)!);
    // Keep original verbatim if already SRT format
    if (raw.trim() == '$start --> $end') return raw;
    return '$start --> $end';
  }

  static String _toVttTimecode(String raw) {
    // Preserve VTT cue settings if present and convert SRT ',' to '.'
    final trimmed = raw.trim();
    return trimmed.replaceAllMapped(
      RegExp(r'(\d{2}:\d{2}),(\d{3})'),
      (m) => '${m.group(1)}.${m.group(2)}',
    );
  }

  static String _formatTimestamp(int totalSeconds, String msSep) {
    final h = (totalSeconds ~/ 3600).toString().padLeft(2, '0');
    final m = ((totalSeconds % 3600) ~/ 60).toString().padLeft(2, '0');
    final s = (totalSeconds % 60).toString().padLeft(2, '0');
    return '$h:$m:$s${msSep}000';
  }
}
