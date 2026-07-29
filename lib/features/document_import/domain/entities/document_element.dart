import 'dart:typed_data';
import 'package:freezed_annotation/freezed_annotation.dart';

part 'document_element.freezed.dart';

/// Represents a single element on a page with its position and properties.
/// This is the core data model for layout-preserving translation.
@freezed
class DocumentElement with _$DocumentElement {
  const DocumentElement._();

  const factory DocumentElement.textBlock({
    required String text,
    @Default(0.0) double x,
    @Default(0.0) double y,
    @Default(0.0) double width,
    @Default(0.0) double height,
    @Default(12.0) double fontSize,
    @Default('normal') String fontWeight,
    @Default('normal') String fontStyle,
    @Default('serif') String fontFamily,
    @Default(0xFF000000) int color,
    @Default('') String language,
  }) = TextBlock;

  const factory DocumentElement.imageBlock({
    required Uint8List imageBytes,
    @Default(0.0) double x,
    @Default(0.0) double y,
    @Default(0.0) double width,
    @Default(0.0) double height,
    @Default('image/png') String mimeType,
    @Default('') String altText,
  }) = ImageBlock;

  const factory DocumentElement.tableBlock({
    required List<List<String>> rows,
    @Default(0.0) double x,
    @Default(0.0) double y,
    @Default(0.0) double width,
    @Default(0.0) double height,
  }) = TableBlock;
}

/// Represents a page layout with all its elements and their positions.
@freezed
class PageLayout with _$PageLayout {
  const factory PageLayout({
    required int pageNumber,
    required List<DocumentElement> elements,
    @Default(612.0) double pageWidth,
    @Default(792.0) double pageHeight,
  }) = _PageLayout;
}

/// Represents a full document layout containing multiple pages.
@freezed
class DocumentLayout with _$DocumentLayout {
  const factory DocumentLayout({
    required List<PageLayout> pages,
    @Default('') String title,
    @Default('') String author,
    @Default('ltr') String defaultDirection,
  }) = _DocumentLayout;
}
