import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:uuid/uuid.dart';

part 'character.freezed.dart';
part 'character.g.dart';

const _uuid = Uuid();

/// Represents a character detected in a document.
@freezed
class Character with _$Character {
  const factory Character({
    required String id,
    required String name,
    @Default('') String gender,
    @Default('') String pronouns,
    @Default([]) List<String> aliases,
    @Default([]) List<String> nicknames,
    @Default('') String honorific,
    @Default('') String translatedName,
    @Default({}) Map<String, String> relationships,
    @Default(0) int mentionCount,
    @Default('') String speechStyle,
    @Default(false) bool isNameLocked,
    DateTime? firstSeen,
    DateTime? lastSeen,
  }) = _Character;

  factory Character.fromJson(Map<String, dynamic> json) => _$CharacterFromJson(json);
}

/// Collection of characters for a project.
@freezed
class CharacterDatabase with _$CharacterDatabase {
  const factory CharacterDatabase({
    required String projectId,
    @Default([]) List<Character> characters,
    @Default(0) int totalMentions,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) = _CharacterDatabase;

  factory CharacterDatabase.fromJson(Map<String, dynamic> json) => _$CharacterDatabaseFromJson(json);
}
