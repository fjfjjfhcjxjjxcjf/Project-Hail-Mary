import 'package:freezed_annotation/freezed_annotation.dart';

import 'document_block.dart';

part 'document_page.freezed.dart';
part 'document_page.g.dart';

/// An image extracted from a document page.
@freezed
class DocumentImage with _$DocumentImage {
  const factory DocumentImage({
    required String id,
    @Default('') String imagePath,
    BoundingBox? boundingBox,
    @Default('') String altText,
    @Default('') String caption,
    @Default('') String originalText,
  }) = _DocumentImage;

  factory DocumentImage.fromJson(Map<String, dynamic> json) =>
      _$DocumentImageFromJson(json);
}

/// A single page of a document with its blocks and images.
@freezed
class DocumentPage with _$DocumentPage {
  @JsonSerializable(explicitToJson: true)
  const factory DocumentPage({
    required String id,
    @Default(0) int pageNumber,
    @Default(0.0) double width,
    @Default(0.0) double height,
    @Default([]) List<DocumentBlock> blocks,
    @Default([]) List<DocumentImage> images,
    @Default('') String backgroundColor,
    @Default(ReadingDirection.auto) ReadingDirection readingDirection,
    @Default({}) Map<String, String> metadata,
  }) = _DocumentPage;

  factory DocumentPage.fromJson(Map<String, dynamic> json) =>
      _$DocumentPageFromJson(json);
}
