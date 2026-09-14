import 'package:freezed_annotation/freezed_annotation.dart';

part 'terminology.freezed.dart';
part 'terminology.g.dart';

/// Types of terminology entries.
enum TermType {
  characterName,
  placeName,
  organizationName,
  title,
  weapon,
  skill,
  magic,
  item,
  properNoun,
  repeatedPhrase,
  fictionalTerm,
  custom,
}

/// A single terminology entry.
@freezed
class TermEntry with _$TermEntry {
  const factory TermEntry({
    required String id,
    required String sourceTerm,
    required String translatedTerm,
    @Default(TermType.custom) TermType type,
    @Default(false) bool isLocked,
    @Default('') String context,
    @Default(1) int occurrenceCount,
    DateTime? firstSeen,
    DateTime? lastSeen,
    @Default({}) Map<String, String> metadata,
  }) = _TermEntry;

  factory TermEntry.fromJson(Map<String, dynamic> json) =>
      _$TermEntryFromJson(json);
}

/// Complete terminology glossary.
@freezed
class TerminologyGlossary with _$TerminologyGlossary {
  const factory TerminologyGlossary({
    required String id,
    required String projectId,
    @Default([]) List<TermEntry> entries,
    @Default(0) int totalTerms,
    @Default(0) int lockedTerms,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) = _TerminologyGlossary;

  factory TerminologyGlossary.fromJson(Map<String, dynamic> json) =>
      _$TerminologyGlossaryFromJson(json);
}

/// Result of terminology consistency check.
@freezed
class TerminologyReport with _$TerminologyReport {
  const factory TerminologyReport({
    @Default([]) List<TermInconsistency> inconsistencies,
    @Default(0) int totalTerms,
    @Default(0) int consistentTerms,
    @Default(0) int inconsistentTerms,
  }) = _TerminologyReport;

  factory TerminologyReport.fromJson(Map<String, dynamic> json) =>
      _$TerminologyReportFromJson(json);
}

/// A detected inconsistency.
@freezed
class TermInconsistency with _$TermInconsistency {
  const factory TermInconsistency({
    required String sourceTerm,
    @Default([]) List<String> translations,
    @Default([]) List<int> pageNumbers,
    @Default('') String suggestedFix,
  }) = _TermInconsistency;

  factory TermInconsistency.fromJson(Map<String, dynamic> json) =>
      _$TermInconsistencyFromJson(json);
}
