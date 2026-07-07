import 'package:freezed_annotation/freezed_annotation.dart';
import '../../../translation/domain/entities/ai_provider.dart';

part 'provider_registry.freezed.dart';

@freezed
class ProviderRegistry with _$ProviderRegistry {
  const ProviderRegistry._();

  const factory ProviderRegistry({
    required List<AiProvider> providers,
  }) = _ProviderRegistry;

  // Validation: No duplicate provider IDs
  bool get isValid =>
      providers.map((p) => p.id).toSet().length == providers.length;

  // Get provider by ID
  AiProvider? getProvider(String id) =>
      providers.firstWhere((p) => p.id == id, orElse: () => null as AiProvider);

  // Check if provider exists
  bool hasProvider(String id) =>
      providers.any((p) => p.id == id);
}