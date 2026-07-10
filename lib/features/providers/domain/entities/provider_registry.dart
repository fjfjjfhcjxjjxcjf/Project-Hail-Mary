import 'package:freezed_annotation/freezed_annotation.dart';
import '../../../translation/domain/entities/ai_provider.dart';

part 'provider_registry.freezed.dart';
part 'provider_registry.g.dart';

@freezed
class ProviderRegistry with _$ProviderRegistry {
  const ProviderRegistry._();

  const factory ProviderRegistry({
    required List<AiProvider> providers,
  }) = _ProviderRegistry;

  factory ProviderRegistry.fromJson(Map<String, dynamic> json) => _$ProviderRegistryFromJson(json);

  // Expose providers for filtering
  List<AiProvider> toList() => providers;

  // Validation: No duplicate provider IDs
  bool get isValid =>
      providers.map((p) => p.id).toSet().length == providers.length;

  // Get provider by ID (null-safe)
  AiProvider? getProvider(String id) {
    for (final provider in providers) {
      if (provider.id == id) return provider;
    }
    return null;
  }

  // Check if provider exists
  bool hasProvider(String id) =>
      providers.any((p) => p.id == id);
}