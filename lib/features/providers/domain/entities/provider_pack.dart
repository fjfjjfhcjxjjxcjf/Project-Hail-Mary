import 'package:freezed_annotation/freezed_annotation.dart';
import '../../../../translation/domain/entities/ai_provider.dart';

part 'provider_pack.freezed.dart';
part 'provider_pack.g.dart';

/// Represents a community provider pack that can be imported/exported
@freezed
class ProviderPack with _$ProviderPack {
  const ProviderPack._();

  const factory ProviderPack({
    required String id,
    required String name,
    required String description,
    required String author,
    @Default('') String version,
    @Default([]) List<AiProvider> providers,
    @Default(false) bool isOfficial,
    @Default(0.0) double rating,
    @Default(0) int downloadCount,
    DateTime? createdAt,
    DateTime? updatedAt,
    Map<String, dynamic>? metadata,
  }) = _ProviderPack;

  factory ProviderPack.fromJson(Map<String, dynamic> json) => _$ProviderPackFromJson(json);

  /// Create a new pack with current timestamp
  factory ProviderPack.newPack({
    required String name,
    required String description,
    required String author,
    required List<AiProvider> providers,
  }) {
    final now = DateTime.now();
    return ProviderPack(
      id: '',
      name: name,
      description: description,
      author: author,
      version: '1.0.0',
      providers: providers,
      rating: 0.0,
      downloadCount: 0,
      createdAt: now,
      updatedAt: now,
      metadata: {'tags': <String>[]},
    );
  }

  /// Update the pack with new data
  ProviderPack update({
    String? name,
    String? description,
    List<AiProvider>? providers,
    Map<String, dynamic>? metadata,
  }) {
    return copyWith(
      name: name ?? this.name,
      description: description ?? this.description,
      providers: providers ?? this.providers,
      metadata: metadata ?? this.metadata,
      updatedAt: DateTime.now(),
    );
  }
}

/// Rating for a provider pack
@freezed
class PackRating with _$PackRating {
  const PackRating._();

  const factory PackRating({
    required String packId,
    required String userId,
    required double rating,
    @Default('') String comment,
    DateTime? createdAt,
  }) = _PackRating;

  factory PackRating.fromJson(Map<String, dynamic> json) => _$PackRatingFromJson(json);
}
