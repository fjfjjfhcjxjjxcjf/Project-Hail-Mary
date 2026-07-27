import 'package:freezed_annotation/freezed_annotation.dart';

import 'document_block.dart';
import 'document_page.dart';

part 'document_analysis.freezed.dart';
part 'document_analysis.g.dart';

/// Reading direction for a document.
enum ReadingDirection { ltr, rtl, vertical, auto }

/// Supported document formats.
enum SupportedFormat {
  pdf,
  epub,
  docx,
  html,
  plainText,
  markdown,
  unknown,
}

/// Complete analysis of a document.
@freezed
class DocumentAnalysis with _$DocumentAnalysis {
  @JsonSerializable(explicitToJson: true)
  const factory DocumentAnalysis({
    required String documentId,
    required String filePath,
    required SupportedFormat format,
    required DateTime analyzedAt,
    @Default(<DocumentPage>[]) List<DocumentPage> pages,
    @Default(ReadingDirection.auto) ReadingDirection detectedDirection,
    @Default(<String, String>{}) Map<String, String> metadata,
    String? errorMessage,
  }) = _DocumentAnalysis;

  factory DocumentAnalysis.fromJson(Map<String, dynamic> json) =>
      _$DocumentAnalysisFromJson(json);

  /// Total number of blocks across all pages.
  int get totalBlocks => pages.fold(0, (sum, page) => sum + page.blocks.length);

  /// Total number of image blocks across all pages.
  int get totalImages => pages.fold(
      0,
      (sum, page) =>
          sum + page.blocks.where((b) => b.type == BlockType.image).length);
}
