import 'package:freezed_annotation/freezed_annotation.dart';

part 'document_block.freezed.dart';
part 'document_block.g.dart';

/// The type of content block extracted from a document.
enum BlockType {
  paragraph,
  title,
  subtitle,
  caption,
  speechBubble,
  narrationBox,
  pageNumber,
  footnote,
  header,
  footer,
  table,
  codeBlock,
  dialogueBlock,
  image,
  sfx,
  unknown;

  String get displayName {
    switch (this) {
      case BlockType.paragraph:
        return 'Paragraph';
      case BlockType.title:
        return 'Title';
      case BlockType.subtitle:
        return 'Subtitle';
      case BlockType.caption:
        return 'Caption';
      case BlockType.speechBubble:
        return 'Speech Bubble';
      case BlockType.narrationBox:
        return 'Narration Box';
      case BlockType.pageNumber:
        return 'Page Number';
      case BlockType.footnote:
        return 'Footnote';
      case BlockType.header:
        return 'Header';
      case BlockType.footer:
        return 'Footer';
      case BlockType.table:
        return 'Table';
      case BlockType.codeBlock:
        return 'Code Block';
      case BlockType.dialogueBlock:
        return 'Dialogue Block';
      case BlockType.image:
        return 'Image';
      case BlockType.sfx:
        return 'Sound Effect';
      case BlockType.unknown:
        return 'Unknown';
    }
  }
}

/// The semantic role a block plays in the document structure.
enum BlockRole {
  text,
  heading,
  list,
  table,
  code,
  image,
  decoration,
  metadata;

  String get displayName {
    switch (this) {
      case BlockRole.text:
        return 'Text';
      case BlockRole.heading:
        return 'Heading';
      case BlockRole.list:
        return 'List';
      case BlockRole.table:
        return 'Table';
      case BlockRole.code:
        return 'Code';
      case BlockRole.image:
        return 'Image';
      case BlockRole.decoration:
        return 'Decoration';
      case BlockRole.metadata:
        return 'Metadata';
    }
  }
}

/// Reading direction for a block or its parent context.
enum ReadingDirection {
  auto,
  ltr,
  rtl,
  vertical;

  String get displayName {
    switch (this) {
      case ReadingDirection.auto:
        return 'Auto';
      case ReadingDirection.ltr:
        return 'Left-to-Right';
      case ReadingDirection.rtl:
        return 'Right-to-Left';
      case ReadingDirection.vertical:
        return 'Vertical';
    }
  }
}

/// Confidence level of the OCR / text extraction result.
enum ConfidenceLevel {
  high,
  medium,
  low,
  none;

  String get displayName {
    switch (this) {
      case ConfidenceLevel.high:
        return 'High';
      case ConfidenceLevel.medium:
        return 'Medium';
      case ConfidenceLevel.low:
        return 'Low';
      case ConfidenceLevel.none:
        return 'None';
    }
  }
}

/// Bounding box for a block or image within a page.
@freezed
class BoundingBox with _$BoundingBox {
  const factory BoundingBox({
    required double x,
    required double y,
    required double width,
    required double height,
    @Default(0.0) double pageWidth,
    @Default(0.0) double pageHeight,
  }) = _BoundingBox;

  factory BoundingBox.fromJson(Map<String, dynamic> json) =>
      _$BoundingBoxFromJson(json);
}

/// Text styling attributes for a block.
@freezed
class TextAttributes with _$TextAttributes {
  const factory TextAttributes({
    @Default('') String fontFamily,
    @Default(14.0) double fontSize,
    @Default(400) int fontWeight,
    @Default(false) bool isBold,
    @Default(false) bool isItalic,
    @Default(false) bool isUnderlined,
    @Default('') String color,
    @Default('') String backgroundColor,
    @Default(0.0) double letterSpacing,
    @Default(1.5) double lineHeight,
    @Default(ReadingDirection.auto) ReadingDirection writingDirection,
  }) = _TextAttributes;

  factory TextAttributes.fromJson(Map<String, dynamic> json) =>
      _$TextAttributesFromJson(json);
}

/// A single extracted content block from a document page.
@freezed
class DocumentBlock with _$DocumentBlock {
  @JsonSerializable(explicitToJson: true)
  const factory DocumentBlock({
    required String id,
    @Default(BlockType.unknown) BlockType type,
    @Default(BlockRole.text) BlockRole role,
    @Default('') String text,
    @Default('') String originalText,
    @Default('') String translatedText,
    BoundingBox? boundingBox,
    TextAttributes? textAttributes,
    @Default(ConfidenceLevel.none) ConfidenceLevel confidence,
    @Default(0) int readingOrder,
    @Default(0) int pageNumber,
    @Default('') String sourceFormat,
    @Default({}) Map<String, String> metadata,
    @Default([]) List<DocumentBlock> children,
    @Default(false) bool isTranslated,
    @Default({}) Map<String, String> glossaryTerms,
  }) = _DocumentBlock;

  factory DocumentBlock.fromJson(Map<String, dynamic> json) =>
      _$DocumentBlockFromJson(json);
}
