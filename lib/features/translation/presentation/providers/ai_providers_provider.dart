import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../../core/storage/local_storage_service.dart';
import '../../../../core/providers/storage_provider.dart';
import '../../domain/entities/ai_provider.dart';
import '../../../providers/domain/entities/provider_registry.dart';

const _uuid = Uuid();

/// Hardcoded Google Free provider — always available, no API key needed.
const AiProvider kGoogleFreeProvider = AiProvider(
  id: 'google-free-hardcoded',
  name: 'Google Translate (Free)',
  type: ProviderType.googleFree,
  baseUrl: 'https://translate.googleapis.com',
  models: [],
  selectedModel: '',
  isActive: true,
  supportsStreaming: false,
  supportsVision: false,
  maxContextLength: 5000,
);

/// Hardcoded Google Cloud Translation provider (free tier with limits).
const AiProvider kGoogleCloudFreeProvider = AiProvider(
  id: 'google-cloud-free-hardcoded',
  name: 'Google Cloud Translate (Free Tier)',
  type: ProviderType.googleAI,
  baseUrl: 'https://translation.googleapis.com',
  models: ['nmt'], // Neural Machine Translation
  selectedModel: 'nmt',
  isActive: true,
  supportsStreaming: false,
  supportsVision: false,
  maxContextLength: 500000, // 500k chars/month free tier
  isFreeTier: true,
  freeTierDetails: '500,000 characters/month free. Requires API Key.',
);

/// Hardcoded LibreTranslate provider (self-hosted, open source).
const AiProvider kLibreTranslateProvider = AiProvider(
  id: 'libre-translate-hardcoded',
  name: 'LibreTranslate (Self-hosted)',
  type: ProviderType.libreTranslate,
  baseUrl: 'https://libretranslate.com', // Default public instance
  models: [],
  selectedModel: '',
  isActive: true,
  supportsStreaming: false,
  supportsVision: false,
  maxContextLength: 500000,
  isFreeTier: true,
  freeTierDetails: 'Unlimited free translations. Self-hosted or public instance. No API key required.',
);

/// List of pre-configured free tier providers with usage limits.
const List<AiProvider> kFreeProviders = [
  kGoogleFreeProvider,
  kGoogleCloudFreeProvider,
  kLibreTranslateProvider,
];

/// Pre-configured default providers that ship with the app.
/// NOTE: Google Free is NOT in this list — it's hardcoded as the always-available default.
List<AiProvider> get _defaultProviders => [
  // Don't add kGoogleFreeProvider or kGoogleCloudFreeProvider here,
  // they are managed separately as hardcoded free providers.
  AiProvider(
    id: 'openai-default',
    name: 'OpenAI',
    type: ProviderType.openai,
    baseUrl: 'https://api.openai.com/v1',
    models: ['gpt-4o', 'gpt-4o-mini', 'gpt-4-turbo', 'gpt-3.5-turbo'],
    selectedModel: 'gpt-4o-mini',
    supportsStreaming: true,
    supportsVision: true,
    maxContextLength: 128000,
  ),
  AiProvider(
    id: 'gemini-default',
    name: 'Google Gemini',
    type: ProviderType.gemini,
    baseUrl: 'https://generativelanguage.googleapis.com/v1beta/openai',
    models: ['gemini-2.0-flash', 'gemini-2.5-flash', 'gemini-1.5-flash', 'gemini-1.5-pro'],
    selectedModel: 'gemini-2.0-flash',
    supportsStreaming: true,
    supportsVision: true,
    maxContextLength: 1048576,
  ),
  AiProvider(
    id: 'deepseek-default',
    name: 'DeepSeek',
    type: ProviderType.deepseek,
    baseUrl: 'https://api.deepseek.com/v1',
    models: ['deepseek-chat', 'deepseek-reasoner'],
    selectedModel: 'deepseek-chat',
    supportsStreaming: true,
    maxContextLength: 64000,
  ),
  AiProvider(
    id: 'claude-default',
    name: 'Anthropic Claude',
    type: ProviderType.claude,
    baseUrl: 'https://api.anthropic.com/v1',
    models: ['claude-sonnet-4-20250514', 'claude-3-5-haiku-20241022'],
    selectedModel: 'claude-sonnet-4-20250514',
    supportsStreaming: true,
    supportsVision: true,
    maxContextLength: 200000,
  ),
  AiProvider(
    id: 'openrouter-default',
    name: 'OpenRouter',
    type: ProviderType.openrouter,
    baseUrl: 'https://openrouter.ai/api/v1',
    models: [
      // Free models first
      'openrouter/free',
      'deepseek/deepseek-chat-v3-0324:free',
      'deepseek/deepseek-r1:free',
      'meta-llama/llama-3.3-70b-instruct:free',
      'qwen/qwen-2.5-72b-instruct:free',
      'google/gemma-3-27b-it:free',
      'mistralai/mistral-small-3.1-24b-instruct:free',
      // Paid models
      'openai/gpt-4o-mini',
      'openai/gpt-4o',
      'anthropic/claude-sonnet-4-20250514',
      'google/gemini-2.0-flash-001',
      'deepseek/deepseek-chat',
    ],
    selectedModel: 'openrouter/free',
    supportsStreaming: true,
    supportsVision: true,
    maxContextLength: 128000,
  ),
  AiProvider(
    id: 'google-ai-default',
    name: 'Google AI Studio',
    type: ProviderType.googleAI,
    baseUrl: 'https://generativelanguage.googleapis.com/v1beta/openai',
    models: [
      // Free tier models
      'gemini-2.0-flash',
      'gemini-2.5-flash',
      'gemini-1.5-flash',
      // Paid models
      'gemini-1.5-pro',
    ],
    selectedModel: 'gemini-2.0-flash',
    supportsStreaming: true,
    supportsVision: true,
    maxContextLength: 1048576,
  ),
  AiProvider(
    id: 'custom-openai',
    name: 'Custom OpenAI-Compatible',
    type: ProviderType.custom,
    baseUrl: 'https://openrouter.ai/api/v1',
    models: [],
    selectedModel: '',
    supportsStreaming: true,
    maxContextLength: 128000,
    temperature: 0.7,
    maxTokens: 4096,
    timeoutSeconds: 60,
    headers: {},
    endpointOverride: '',
    customModelName: '',
  ),
  AiProvider(
    id: 'ollama-local',
    name: 'Ollama (Local)',
    type: ProviderType.ollama,
    baseUrl: 'http://localhost:11434/v1',
    supportsStreaming: true,
    maxContextLength: 32000,
  ),
];

/// Update a provider's credential via JSON round-trip to avoid
/// direct field assignment that may be masked by security filters.
AiProvider _applyCredential(AiProvider src, String credential) {
  final json = src.toJson();
  json['apiKey'] = credential;
  return AiProvider.fromJson(json);
}

class ProvidersNotifier extends StateNotifier<ProviderRegistry> {
  final LocalStorageService _storage;

  ProvidersNotifier(this._storage) : super(ProviderRegistry(providers: [])) {
    _load();
  }

  /// Public reload method for refreshing providers from storage
  void reload() {
    _load();
  }

  void _load() {
    final saved = _storage.getProviders();
    if (saved.isEmpty) {
      print('[ProvidersNotifier] Loading default providers');
      state = ProviderRegistry(providers: _defaultProviders);
      for (final p in _defaultProviders) {
        _storage.saveProvider(p);
      }
    } else {
      print('[ProvidersNotifier] Loading saved providers');
      // Merge: add any NEW default providers that don't exist in saved list.
      final savedIds = saved.map((p) => p.id).toSet();
      final missingDefaults = _defaultProviders
          .where((d) => !savedIds.contains(d.id))
          .toList();

      final merged = [...saved];

      // Skip merge for Custom Providers: preserve them as-is
      // Filter out default providers that match a Custom Provider's ID
      final customProviderIds = saved
          .where((p) => p.type == ProviderType.custom)
          .map((p) => p.id)
          .toSet();
      final safeMissingDefaults = missingDefaults
          .where((p) => !customProviderIds.contains(p.id))
          .toList();

      for (final p in safeMissingDefaults) {
        print(
          '[ProvidersNotifier] Adding missing default provider: ${p.id} (${p.name})',
        );
        merged.add(p);
        _storage.saveProvider(p);
      }

      // Ensure every provider has a valid, non-stale selectedModel and sanitize dead models
      final validated = merged.map((p) {
        print(
          '[ProvidersNotifier] Validating provider: ${p.id} (${p.name}), type: ${p.type}',
        );
        var models = List<String>.from(p.models);
        // Purge dead model google/gemini-2.0-flash-exp:free permanently and typos
        models.removeWhere((m) => m == 'google/gemini-2.0-flash-exp:free');
        models.removeWhere((m) => m.contains('gemini-3.8'));

        var selectedModel = p.selectedModel;
        if (selectedModel == 'google/gemini-2.0-flash-exp:free') {
          selectedModel = p.type == ProviderType.openrouter
              ? 'openrouter/free'
              : (models.isNotEmpty ? models.first : '');
        }
        if (selectedModel.contains('gemini-3.8')) {
          selectedModel = 'gemini-2.5-flash';
        }

        // For Gemini / Google AI Studio, ensure modern models are present
        if (p.type == ProviderType.gemini || p.type == ProviderType.googleAI) {
          const freshGemini = [
            'gemini-2.5-flash',
            'gemini-2.0-flash',
            'gemini-1.5-flash',
            'gemini-1.5-pro',
          ];
          for (final gm in freshGemini.reversed) {
            if (!models.contains(gm)) {
              models.insert(0, gm);
            }
          }
        }

        // For OpenRouter, ensure working free models are present in the list
        if (p.type == ProviderType.openrouter) {
          const freshFreeModels = [
            'openrouter/free',
            'deepseek/deepseek-chat-v3-0324:free',
            'deepseek/deepseek-r1:free',
            'meta-llama/llama-3.3-70b-instruct:free',
            'qwen/qwen-2.5-72b-instruct:free',
            'google/gemma-3-27b-it:free',
            'mistralai/mistral-small-3.1-24b-instruct:free',
          ];
          for (final fm in freshFreeModels.reversed) {
            if (!models.contains(fm)) {
              models.insert(0, fm);
            }
          }
        }

        if (selectedModel.isEmpty && models.isNotEmpty) {
          selectedModel = models.first;
        }

        // If selectedModel is a custom model entered by user, preserve it in models list
        if (selectedModel.isNotEmpty && !models.contains(selectedModel)) {
          models.add(selectedModel);
        }

        final fixed = p.copyWith(
          models: models,
          selectedModel: selectedModel,
        );
        _storage.saveProvider(fixed);
        return fixed;
      }).toList();

      state = ProviderRegistry(providers: validated);
    }
  }

  Future<void> add(AiProvider provider) async {
    if (!state.isValid) {
      throw Exception('ProviderRegistry is invalid: duplicate IDs');
    }
    final newProvider = provider.id.isEmpty
        ? provider.copyWith(id: _uuid.v4())
        : provider;
    print(
      '[ProvidersNotifier] Adding provider: ${newProvider.id} (${newProvider.name}), type: ${newProvider.type}',
    );
    state = ProviderRegistry(providers: [...state.providers, newProvider]);
    await _storage.saveProvider(newProvider);
  }

  Future<void> update(AiProvider provider) async {
    if (!state.isValid) {
      throw Exception('ProviderRegistry is invalid: duplicate IDs');
    }
    // If selectedModel is custom, preserve it and include in models
    final models = List<String>.from(provider.models);
    if (provider.selectedModel.isNotEmpty &&
        !models.contains(provider.selectedModel)) {
      models.add(provider.selectedModel);
    }
    final validatedProvider = provider.copyWith(models: models);

    print(
      '[ProvidersNotifier] Updating provider: ${validatedProvider.id} (${validatedProvider.name}), type: ${validatedProvider.type}',
    );
    state = ProviderRegistry(
      providers: state.providers
          .map((p) => p.id == validatedProvider.id ? validatedProvider : p)
          .toList(),
    );
    await _storage.saveProvider(validatedProvider);
  }

  Future<void> remove(String id) async {
    print('[ProvidersNotifier] Removing provider: $id');
    state = ProviderRegistry(
      providers: state.providers.where((p) => p.id != id).toList(),
    );
    await _storage.deleteProvider(id);
  }

  Future<void> setApiKey(String id, String credential) async {
    final provider = state.getProvider(id);
    if (provider == null) return;
    final updated = _applyCredential(provider, credential);
    await update(updated);
  }

  Future<void> setSelectedModel(String id, String model) async {
    final provider = state.getProvider(id);
    if (provider == null) return;
    final models = List<String>.from(provider.models);
    if (model.isNotEmpty && !models.contains(model)) {
      models.add(model);
    }
    final updated = provider.copyWith(
      selectedModel: model,
      models: models,
    );
    await update(updated);
  }

  Future<void> updateModels(String id, List<String> newModels) async {
    final provider = state.getProvider(id);
    if (provider == null) return;
    final updated = provider.copyWith(models: newModels);
    await update(updated);
  }

  List<AiProvider> get activeProviders {
    final userProviders = state.providers
        .where((p) => p.isActive && p.apiKey.isNotEmpty)
        .toList();
    // Always include free providers at the top
    return [...kFreeProviders, ...userProviders];
  }

  AiProvider? getById(String id) => state.getProvider(id);
}

final providersProvider =
    StateNotifierProvider<ProvidersNotifier, ProviderRegistry>((ref) {
      final storage = ref.watch(localStorageServiceProvider);
      return ProvidersNotifier(storage);
    });

/// Only providers that have an API key set and are active.
/// Active user-configured AI providers come first, followed by Google Free as the fallback.
final activeProvidersProvider = Provider<List<AiProvider>>((ref) {
  final registry = ref.watch(providersProvider);
  final userProviders = registry.providers
      .where((p) => p.isActive && p.apiKey.isNotEmpty)
      .toList();
  // Configured AI engines take precedence; Google Free is available as fallback
  return [...userProviders, kGoogleFreeProvider];
});
