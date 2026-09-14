import 'package:freezed_annotation/freezed_annotation.dart';

part 'style.freezed.dart';
part 'style.g.dart';

/// Detected writing styles.
enum WritingStyle {
  formal,
  casual,
  literary,
  manga,
  lightNovel,
  movieSubtitle,
  darkFantasy,
  comedy,
  horror,
  sciFi,
  academic,
  business,
  poetic,
  auto,
}

/// Style profile for a project.
@freezed
class StyleProfile with _$StyleProfile {
  const factory StyleProfile({
    required String projectId,
    @Default(WritingStyle.auto) WritingStyle detectedStyle,
    @Default(WritingStyle.auto) WritingStyle appliedStyle,
    @Default(0.0) double confidence,
    @Default({}) Map<String, double> styleScores,
    @Default('') String description,
    DateTime? detectedAt,
  }) = _StyleProfile;

  factory StyleProfile.fromJson(Map<String, dynamic> json) =>
      _$StyleProfileFromJson(json);
}

/// Style detection result.
@freezed
class StyleDetectionResult with _$StyleDetectionResult {
  const factory StyleDetectionResult({
    required WritingStyle primaryStyle,
    required double confidence,
    @Default({}) Map<String, double> allScores,
    @Default([]) List<String> indicators,
  }) = _StyleDetectionResult;

  factory StyleDetectionResult.fromJson(Map<String, dynamic> json) =>
      _$StyleDetectionResultFromJson(json);
}
