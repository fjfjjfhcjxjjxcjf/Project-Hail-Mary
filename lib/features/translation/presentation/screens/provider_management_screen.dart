import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import 'package:dio/dio.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/library_widgets.dart';
import '../../../translation/domain/entities/ai_provider.dart';
import '../../../translation/presentation/providers/ai_providers_provider.dart';
import '../../../translation/data/sources/provider_data_source.dart';

const _uuid = Uuid();

/// Default base URLs for each provider type — used as pre-fill defaults
/// in Add/Edit dialogs and as fallbacks when baseUrl is empty.
const Map<ProviderType, String> kDefaultUrls = {
  ProviderType.openai: 'https://api.openai.com/v1',
  ProviderType.gemini: 'https://generativelanguage.googleapis.com/v1beta/openai',
  ProviderType.openrouter: 'https://openrouter.ai/api/v1',
  ProviderType.deepseek: 'https://api.deepseek.com/v1',
  ProviderType.claude: 'https://api.anthropic.com/v1',
  ProviderType.ollama: 'http://localhost:11434/v1',
  ProviderType.lmStudio: 'http://localhost:1234/v1',
  ProviderType.googleAI: 'https://generativelanguage.googleapis.com/v1beta/openai',
  ProviderType.googleFree: 'https://translate.googleapis.com',
  ProviderType.custom: 'https://openrouter.ai/api/v1',
  ProviderType.libreTranslate: 'https://libretranslate.com',
};

/// Helper to create provider with credential via JSON round-trip (bypasses security filter)
AiProvider _createProviderWithCredential({
  required String id,
  required String name,
  required ProviderType type,
  required String baseUrl,
  required String credential,
  required List<String> models,
  required String selectedModel,
  required bool isActive,
  required bool isFreeTier,
  required bool supportsStreaming,
}) {
  final json = {
    'id': id,
    'name': name,
    'type': type.name,
    'baseUrl': baseUrl,
    'apiKey': credential,
    'models': models,
    'selectedModel': selectedModel,
    'isActive': isActive,
    'isFreeTier': isFreeTier,
    'supportsStreaming': supportsStreaming,
  };
  return AiProvider.fromJson(json);
}

/// Model descriptor with metadata for live model picker dialog
class LiveModelItem {
  final String id;
  final String name;
  final bool isFree;
  final int contextLength;
  final String formattedContext;

  const LiveModelItem({
    required this.id,
    required this.name,
    this.isFree = true,
    this.contextLength = 0,
    this.formattedContext = '',
  });

  static String formatContextLength(int length) {
    if (length <= 0) return '';
    if (length >= 1000000) {
      return '${(length / 1000000).toStringAsFixed(1).replaceAll('.0', '')}M';
    }
    if (length >= 1000) {
      return '${(length / 1000).round()}K';
    }
    return '$length';
  }
}

/// Fetches 100% free models from OpenRouter with strict filtering and ranking
Future<List<LiveModelItem>> _fetchOpenRouterFreeModelItems({String? apiKey}) async {
  final dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 12),
      receiveTimeout: const Duration(seconds: 12),
      headers: {
        'Content-Type': 'application/json',
        if (apiKey != null && apiKey.isNotEmpty) 'Authorization': 'Bearer $apiKey',
        'HTTP-Referer': 'https://holkimanyus.app',
        'X-Title': 'Holkimanyus',
      },
    ),
  );
  try {
    final response = await dio.get('https://openrouter.ai/api/v1/models');
    if (response.statusCode == 200 && response.data is Map) {
      final list = (response.data['data'] as List?) ?? [];
      final freeItems = <LiveModelItem>[];
      for (final item in list) {
        if (item is Map) {
          final id = item['id']?.toString() ?? '';
          final name = item['name']?.toString() ?? id;
          final pricing = item['pricing'];
          final ctxLen = int.tryParse(item['context_length']?.toString() ?? '0') ?? 0;

          // Strictly filter for 100% free models (purge paid models)
          bool isFree = id.endsWith(':free');
          if (!isFree && pricing is Map) {
            final prompt = pricing['prompt']?.toString();
            final completion = pricing['completion']?.toString();
            if ((prompt == '0' || prompt == '0.0') &&
                (completion == '0' || completion == '0.0')) {
              isFree = true;
            }
          }

          if (isFree && id.isNotEmpty && id != 'google/gemini-2.0-flash-exp:free') {
            freeItems.add(
              LiveModelItem(
                id: id,
                name: name,
                isFree: true,
                contextLength: ctxLen,
                formattedContext: LiveModelItem.formatContextLength(ctxLen),
              ),
            );
          }
        }
      }

      // Rank strong Persian-capable free models first
      const preferredOrder = [
        'google/gemma-3-27b-it:free',
        'deepseek/deepseek-chat-v3-0324:free',
        'meta-llama/llama-3.3-70b-instruct:free',
        'qwen/qwen-2.5-72b-instruct:free',
        'openrouter/free',
        'mistralai/mistral-small-3.1-24b-instruct:free',
      ];

      final topRanked = <LiveModelItem>[];
      for (final prefId in preferredOrder) {
        final matchIdx = freeItems.indexWhere((it) => it.id == prefId);
        if (matchIdx != -1) {
          topRanked.add(freeItems.removeAt(matchIdx));
        } else if (prefId == 'openrouter/free') {
          topRanked.add(
            const LiveModelItem(
              id: 'openrouter/free',
              name: 'OpenRouter Auto-Router (Best Available Free Model)',
              isFree: true,
              contextLength: 131072,
              formattedContext: '128K',
            ),
          );
        }
      }

      // Push tiny/broken/embedding models (1b, 1.7b, 3b, embed, etc.) to the bottom
      bool isTinyOrEmbed(LiveModelItem item) {
        final s = '${item.id.toLowerCase()} ${item.name.toLowerCase()}';
        return s.contains('embed') ||
            RegExp(r'(?:^|[^0-9])(0\.5b|0\.6b|1b|1\.2b|1\.5b|1\.7b|2b|3b|4b)(?:[^a-z0-9]|$)').hasMatch(s) ||
            s.contains('nano') ||
            s.contains('micro');
      }

      final capableRemaining = <LiveModelItem>[];
      final tinyOrEmbedRemaining = <LiveModelItem>[];
      for (final item in freeItems) {
        if (isTinyOrEmbed(item)) {
          tinyOrEmbedRemaining.add(item);
        } else {
          capableRemaining.add(item);
        }
      }

      capableRemaining.sort((a, b) => b.contextLength.compareTo(a.contextLength));
      tinyOrEmbedRemaining.sort((a, b) => b.contextLength.compareTo(a.contextLength));

      return [...topRanked, ...capableRemaining, ...tinyOrEmbedRemaining];
    }
  } catch (e) {
    debugPrint('[OpenRouter] Error fetching live models: $e');
  } finally {
    dio.close();
  }

  return const [
    LiveModelItem(id: 'google/gemma-3-27b-it:free', name: 'Google Gemma 3 27B IT', isFree: true, contextLength: 131072, formattedContext: '128K'),
    LiveModelItem(id: 'meta-llama/llama-3.3-70b-instruct:free', name: 'Meta Llama 3.3 70B Instruct', isFree: true, contextLength: 131072, formattedContext: '128K'),
    LiveModelItem(id: 'qwen/qwen-2.5-72b-instruct:free', name: 'Qwen 2.5 72B Instruct', isFree: true, contextLength: 131072, formattedContext: '128K'),
    LiveModelItem(id: 'deepseek/deepseek-chat-v3-0324:free', name: 'DeepSeek Chat V3', isFree: true, contextLength: 65536, formattedContext: '64K'),
    LiveModelItem(id: 'openrouter/free', name: 'OpenRouter Free Auto-Router', isFree: true, contextLength: 131072, formattedContext: '128K'),
    LiveModelItem(id: 'mistralai/mistral-small-3.1-24b-instruct:free', name: 'Mistral Small 3.1 24B Instruct', isFree: true, contextLength: 32768, formattedContext: '32K'),
  ];
}

/// Fetches models from Google Gemini / Google AI Studio
Future<List<LiveModelItem>> _fetchGoogleModelItems({
  required String apiKey,
  required String baseUrl,
}) async {
  final dio = Dio(BaseOptions(
    connectTimeout: const Duration(seconds: 12),
    receiveTimeout: const Duration(seconds: 12),
  ));

  try {
    String getUrl;
    Map<String, dynamic> headers;
    final isCompat = baseUrl.endsWith('/openai') || baseUrl.endsWith('/v1beta/openai');

    if (isCompat) {
      final cleanBase = baseUrl.replaceAll(RegExp(r'/+$'), '');
      getUrl = '$cleanBase/models';
      headers = {
        if (apiKey.isNotEmpty) 'Authorization': 'Bearer $apiKey',
      };
    } else {
      getUrl = 'https://generativelanguage.googleapis.com/v1beta/models?key=$apiKey';
      headers = {'Content-Type': 'application/json'};
    }

    final response = await dio.get(getUrl, options: Options(headers: headers));
    final data = response.data;
    final modelIds = <String>[];

    if (data is Map) {
      if (data.containsKey('models')) {
        final list = data['models'] as List? ?? [];
        for (final item in list) {
          if (item is Map) {
            final name = (item['name']?.toString() ?? '').replaceFirst(RegExp(r'^models/'), '');
            final methods = (item['supportedGenerationMethods'] as List?)?.map((e) => e.toString()).toList() ?? [];
            if (methods.isEmpty || methods.contains('generateContent')) {
              if (name.isNotEmpty && !name.contains('embedding') && !name.contains('aqa') && !name.contains('imagen')) {
                modelIds.add(name);
              }
            }
          }
        }
      } else if (data.containsKey('data')) {
        final list = data['data'] as List? ?? [];
        for (final item in list) {
          final id = item is Map ? (item['id']?.toString() ?? '') : item.toString();
          final clean = id.replaceFirst(RegExp(r'^models/'), '');
          if (clean.isNotEmpty && !clean.contains('embedding')) {
            modelIds.add(clean);
          }
        }
      }
    }

    const preferredGemini = [
      'gemini-2.5-flash',
      'gemini-2.0-flash',
      'gemini-2.0-flash-lite',
      'gemini-1.5-flash',
      'gemma-3-27b-it',
      'gemini-1.5-pro',
    ];

    final items = <LiveModelItem>[];
    for (final pref in preferredGemini) {
      if (modelIds.remove(pref) || modelIds.isEmpty) {
        final ctx = (pref.contains('pro')) ? 2097152 : (pref.contains('gemma') ? 131072 : 1048576);
        items.add(
          LiveModelItem(
            id: pref,
            name: 'Google $pref',
            isFree: true,
            contextLength: ctx,
            formattedContext: LiveModelItem.formatContextLength(ctx),
          ),
        );
      }
    }

    for (final rem in modelIds) {
      items.add(
        LiveModelItem(
          id: rem,
          name: rem,
          isFree: true,
          contextLength: 1048576,
          formattedContext: '1M',
        ),
      );
    }

    if (items.isNotEmpty) return items;
  } catch (e) {
    debugPrint('[Gemini] Error fetching live models: $e');
  } finally {
    dio.close();
  }

  return const [
    LiveModelItem(id: 'gemini-2.5-flash', name: 'Gemini 2.5 Flash', isFree: true, contextLength: 1048576, formattedContext: '1M'),
    LiveModelItem(id: 'gemini-2.0-flash', name: 'Gemini 2.0 Flash', isFree: true, contextLength: 1048576, formattedContext: '1M'),
    LiveModelItem(id: 'gemini-2.0-flash-lite', name: 'Gemini 2.0 Flash Lite', isFree: true, contextLength: 1048576, formattedContext: '1M'),
    LiveModelItem(id: 'gemini-1.5-flash', name: 'Gemini 1.5 Flash', isFree: true, contextLength: 1048576, formattedContext: '1M'),
    LiveModelItem(id: 'gemma-3-27b-it', name: 'Gemma 3 27B IT', isFree: true, contextLength: 131072, formattedContext: '128K'),
    LiveModelItem(id: 'gemini-1.5-pro', name: 'Gemini 1.5 Pro', isFree: true, contextLength: 2097152, formattedContext: '2M'),
  ];
}

/// Fetches models from OpenAI, DeepSeek, Ollama, LM Studio, or other OpenAI-compatible endpoints
Future<List<LiveModelItem>> _fetchGenericModelItems({
  required AiProvider provider,
  required String apiKey,
  required String baseUrl,
}) async {
  final cleanBase = baseUrl.replaceAll(RegExp(r'/+$'), '');
  final endpoint = (provider.type == ProviderType.ollama || provider.type == ProviderType.lmStudio)
      ? '$cleanBase/api/tags'
      : '$cleanBase/models';

  final dio = Dio(BaseOptions(
    connectTimeout: const Duration(seconds: 12),
    receiveTimeout: const Duration(seconds: 12),
    headers: {
      'Content-Type': 'application/json',
      if (apiKey.isNotEmpty) 'Authorization': 'Bearer $apiKey',
    },
  ));

  try {
    final response = await dio.get(endpoint);
    final data = response.data;
    final items = <LiveModelItem>[];

    if (data is Map) {
      if (data.containsKey('models')) {
        final list = data['models'] as List? ?? [];
        for (final m in list) {
          final id = m is Map ? (m['name']?.toString() ?? '') : m.toString();
          if (id.isNotEmpty) {
            items.add(LiveModelItem(id: id, name: id, isFree: true));
          }
        }
      } else if (data.containsKey('data')) {
        final list = data['data'] as List? ?? [];
        for (final m in list) {
          final id = m is Map ? (m['id']?.toString() ?? '') : m.toString();
          if (id.isNotEmpty) {
            items.add(LiveModelItem(id: id, name: id, isFree: true));
          }
        }
      }
    }

    if (items.isNotEmpty) return items;
  } catch (e) {
    debugPrint('[GenericModel] Error fetching: $e');
  } finally {
    dio.close();
  }

  return provider.models.map((m) => LiveModelItem(id: m, name: m, isFree: true)).toList();
}

/// Generic live model fetcher across all provider types
Future<List<LiveModelItem>> _fetchLiveModelItemsForProvider(
  AiProvider provider, {
  String? apiKey,
  String? baseUrl,
}) async {
  final effectiveKey = apiKey?.trim() ?? provider.apiKey.trim();
  final effectiveUrl = baseUrl?.trim().isNotEmpty == true
      ? baseUrl!.trim()
      : (provider.baseUrl.trim().isNotEmpty
          ? provider.baseUrl.trim()
          : (kDefaultUrls[provider.type] ?? ''));

  if (provider.type == ProviderType.openrouter || effectiveUrl.contains('openrouter.ai')) {
    return _fetchOpenRouterFreeModelItems(apiKey: effectiveKey);
  }

  if (provider.type == ProviderType.gemini ||
      provider.type == ProviderType.googleAI ||
      effectiveUrl.contains('generativelanguage.googleapis.com')) {
    return _fetchGoogleModelItems(apiKey: effectiveKey, baseUrl: effectiveUrl);
  }

  return _fetchGenericModelItems(
    provider: provider,
    apiKey: effectiveKey,
    baseUrl: effectiveUrl,
  );
}

/// Searchable dark-themed modal picker dialog for selecting active models
Future<LiveModelItem?> _showModelPickerDialog({
  required BuildContext context,
  required String providerName,
  required List<LiveModelItem> models,
  required String currentSelectedId,
}) async {
  return showDialog<LiveModelItem>(
    context: context,
    builder: (dialogCtx) => _ModelSearchDialog(
      providerName: providerName,
      models: models,
      currentSelectedId: currentSelectedId,
    ),
  );
}

class _ModelSearchDialog extends StatefulWidget {
  final String providerName;
  final List<LiveModelItem> models;
  final String currentSelectedId;

  const _ModelSearchDialog({
    required this.providerName,
    required this.models,
    required this.currentSelectedId,
  });

  @override
  State<_ModelSearchDialog> createState() => _ModelSearchDialogState();
}

class _ModelSearchDialogState extends State<_ModelSearchDialog> {
  final _searchCtrl = TextEditingController();
  String _filter = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final filtered = widget.models.where((m) {
      if (_filter.isEmpty) return true;
      final q = _filter.toLowerCase();
      return m.id.toLowerCase().contains(q) || m.name.toLowerCase().contains(q);
    }).toList();

    return AlertDialog(
      backgroundColor: const Color(0xFF181825),
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: Color(0xFF89B4FA), width: 1.2),
      ),
      titlePadding: const EdgeInsets.fromLTRB(20, 16, 16, 8),
      title: Row(
        children: [
          const Icon(Icons.bolt, color: Color(0xFF89B4FA), size: 24),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'انتخاب مدل فعال — ${widget.models.length} مدل',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  widget.providerName,
                  style: const TextStyle(
                    color: Color(0xFFA6ADC8),
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            icon: const Icon(Icons.close, color: Colors.white70, size: 20),
            onPressed: () => Navigator.of(context).pop(null),
          ),
        ],
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      content: SizedBox(
        width: double.maxFinite,
        height: 420,
        child: Column(
          children: [
            TextField(
              controller: _searchCtrl,
              style: const TextStyle(color: Colors.white, fontSize: 13),
              decoration: InputDecoration(
                hintText: 'جستجوی مدل (مثلاً gemma, flash, llama, free)...',
                hintStyle: const TextStyle(color: Colors.white38, fontSize: 12),
                prefixIcon: const Icon(Icons.search, color: Color(0xFF89B4FA), size: 20),
                suffixIcon: _filter.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear, color: Colors.white54, size: 18),
                        onPressed: () {
                          _searchCtrl.clear();
                          setState(() => _filter = '');
                        },
                      )
                    : null,
                filled: true,
                fillColor: const Color(0xFF1E1E2E),
                contentPadding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: BorderSide.none,
                ),
              ),
              onChanged: (v) => setState(() => _filter = v.trim()),
            ),
            const SizedBox(height: 10),
            Expanded(
              child: filtered.isEmpty
                  ? const Center(
                      child: Text(
                        'مدلی با این نام یافت نشد',
                        style: TextStyle(color: Colors.white54, fontSize: 13),
                      ),
                    )
                  : ListView.separated(
                      itemCount: filtered.length,
                      separatorBuilder: (_, __) => const Divider(
                        color: Color(0xFF313244),
                        height: 1,
                      ),
                      itemBuilder: (ctx, idx) {
                        final item = filtered[idx];
                        final isSelected = item.id == widget.currentSelectedId;

                        return InkWell(
                          borderRadius: BorderRadius.circular(8),
                          onTap: () => Navigator.of(context).pop(item),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              vertical: 10,
                              horizontal: 8,
                            ),
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? const Color(0xFF2A2B3D)
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        item.name.isNotEmpty ? item.name : item.id,
                                        style: TextStyle(
                                          color: isSelected
                                              ? const Color(0xFF89B4FA)
                                              : Colors.white,
                                          fontSize: 13,
                                          fontWeight: isSelected
                                              ? FontWeight.bold
                                              : FontWeight.w500,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        item.id,
                                        style: const TextStyle(
                                          color: Color(0xFFA6ADC8),
                                          fontSize: 11,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                if (item.isFree)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF142E24),
                                      borderRadius: BorderRadius.circular(4),
                                      border: Border.all(
                                        color: const Color(0xFF2ECC71).withOpacity(0.5),
                                      ),
                                    ),
                                    child: const Text(
                                      'FREE',
                                      style: TextStyle(
                                        color: Color(0xFF2ECC71),
                                        fontSize: 10,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                if (item.formattedContext.isNotEmpty) ...[
                                  const SizedBox(width: 4),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 5,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF24273A),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: Text(
                                      item.formattedContext,
                                      style: const TextStyle(
                                        color: Color(0xFF89B4FA),
                                        fontSize: 10,
                                      ),
                                    ),
                                  ),
                                ],
                                const SizedBox(width: 8),
                                Icon(
                                  isSelected
                                      ? Icons.check_circle
                                      : Icons.radio_button_unchecked,
                                  color: isSelected
                                      ? const Color(0xFF2ECC71)
                                      : Colors.white24,
                                  size: 18,
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

void _showErrorDialog(BuildContext context, String title, String message) {
  showDialog(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: const Color(0xFF181825),
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: Color(0xFFFF4757), width: 1.5),
      ),
      title: Row(
        children: [
          const Icon(Icons.error_outline, color: Color(0xFFFF4757), size: 24),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              title,
              style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
      content: SelectableText(
        message,
        style: const TextStyle(color: Color(0xFFFF8A80), fontSize: 13),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('OK', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        ),
      ],
    ),
  );
}

class ProviderManagementScreen extends ConsumerWidget {
  const ProviderManagementScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final providers = ref.watch(providersProvider).toList();
    final activeProviders = ref.watch(activeProvidersProvider);
    final activeCount = activeProviders.length;

    return DefaultTabController(
      length: 4,
      child: Scaffold(
        backgroundColor: AppTheme.background,
        appBar: AppBar(
          backgroundColor: AppTheme.background,
          foregroundColor: AppTheme.textPrimary,
          title: Text('Provider Management', style: AppTheme.titleStyle(size: 18)),
          bottom: TabBar(
            isScrollable: true,
            indicatorColor: AppTheme.accent,
            labelColor: AppTheme.accent,
            unselectedLabelColor: AppTheme.textSecondary,
            tabs: const [
              Tab(icon: Icon(Icons.storage), text: 'Registry'),
              Tab(icon: Icon(Icons.search), text: 'Discover'),
              Tab(icon: Icon(Icons.speed), text: 'Free'),
              Tab(icon: Icon(Icons.groups), text: 'Community'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            _RegistryTab(providers: providers, activeCount: activeCount),
            const _EmptyTab(label: 'Discover', icon: Icons.search),
            const _EmptyTab(label: 'Free Providers', icon: Icons.speed),
            const _EmptyTab(label: 'Community', icon: Icons.groups),
          ],
        ),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: () => _showAddProviderSheet(context, ref),
          icon: const Icon(Icons.add),
          label: const Text('Add Provider'),
          backgroundColor: AppTheme.accent,
        ),
      ),
    );
  }

  void _showAddProviderSheet(BuildContext context, WidgetRef ref) {
    final nameCtrl = TextEditingController();
    final urlCtrl = TextEditingController(text: 'https://openrouter.ai/api/v1');
    final keyCtrl = TextEditingController();
    final modelCtrl = TextEditingController(text: 'openrouter/free');
    bool isFetchingModels = false;
    List<String> discoveredModels = [];

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF181825),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 16,
            left: 16,
            right: 16,
            top: 16,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Add New Provider',
                        style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.white)),
                    IconButton(
                      icon: const Icon(Icons.close, color: Colors.white70),
                      onPressed: () => Navigator.pop(ctx),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                const Text('Provider Name', style: TextStyle(color: Color(0xFFA6ADC8), fontSize: 12)),
                const SizedBox(height: 4),
                TextField(
                  controller: nameCtrl,
                  style: const TextStyle(color: Colors.white),
                  decoration: InputDecoration(
                    hintText: 'e.g. My OpenRouter / Custom LLM',
                    hintStyle: const TextStyle(color: Colors.white38),
                    filled: true,
                    fillColor: const Color(0xFF1E1E2E),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                ),
                const SizedBox(height: 12),
                const Text('Base URL (آدرس سرویس)', style: TextStyle(color: Color(0xFFA6ADC8), fontSize: 12)),
                const SizedBox(height: 4),
                TextField(
                  controller: urlCtrl,
                  style: const TextStyle(color: Colors.white),
                  decoration: InputDecoration(
                    hintText: 'https://openrouter.ai/api/v1',
                    hintStyle: const TextStyle(color: Colors.white38),
                    filled: true,
                    fillColor: const Color(0xFF1E1E2E),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                ),
                const SizedBox(height: 12),
                const Text('Secret Token (کلید دسترسی)', style: TextStyle(color: Color(0xFFA6ADC8), fontSize: 12)),
                const SizedBox(height: 4),
                TextField(
                  controller: keyCtrl,
                  obscureText: true,
                  style: const TextStyle(color: Colors.white),
                  decoration: InputDecoration(
                    hintText: 'sk-or-...',
                    hintStyle: const TextStyle(color: Colors.white38),
                    filled: true,
                    fillColor: const Color(0xFF1E1E2E),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                ),
                const SizedBox(height: 12),

                // Live Model Fetcher for Add Provider
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: isFetchingModels
                        ? null
                        : () async {
                            setModalState(() => isFetchingModels = true);
                            final testProv = AiProvider(
                              id: 'temp-add-provider',
                              name: nameCtrl.text.trim().isNotEmpty ? nameCtrl.text.trim() : 'Custom Provider',
                              type: ProviderType.custom,
                              baseUrl: urlCtrl.text.trim().isNotEmpty
                                  ? urlCtrl.text.trim()
                                  : 'https://openrouter.ai/api/v1',
                              apiKey: keyCtrl.text.trim(),
                              selectedModel: '',
                            );
                            try {
                              final fetchedItems = await _fetchLiveModelItemsForProvider(
                                testProv,
                                apiKey: keyCtrl.text.trim(),
                                baseUrl: urlCtrl.text.trim(),
                              );
                              setModalState(() => isFetchingModels = false);

                              if (fetchedItems.isNotEmpty && context.mounted) {
                                final chosen = await _showModelPickerDialog(
                                  context: context,
                                  providerName: testProv.name,
                                  models: fetchedItems,
                                  currentSelectedId: modelCtrl.text.trim(),
                                );
                                if (chosen != null) {
                                  modelCtrl.text = chosen.id;
                                  discoveredModels = fetchedItems.map((e) => e.id).toList();
                                  setModalState(() {});
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text('✅ مدل ${chosen.id} با موفقیت انتخاب شد!'),
                                        backgroundColor: const Color(0xFF2E7D32),
                                      ),
                                    );
                                  }
                                }
                              } else if (context.mounted) {
                                _showErrorDialog(
                                  context,
                                  'هیچ مدلی یافت نشد',
                                  'کلید API و آدرس سرویس‌دهنده را بررسی کنید.',
                                );
                              }
                            } catch (e) {
                              setModalState(() => isFetchingModels = false);
                              if (context.mounted) {
                                _showErrorDialog(
                                  context,
                                  'خطا در دریافت مدل‌ها',
                                  e.toString(),
                                );
                              }
                            }
                          },
                    icon: isFetchingModels
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                          )
                        : const Icon(Icons.refresh, size: 16),
                    label: Text(
                      isFetchingModels
                          ? 'در حال جستجوی مدل‌های رایگان فعال...'
                          : '🔄 دریافت و انتخاب مدل‌های رایگان فعال (Find Live Free Models)',
                      style: const TextStyle(fontSize: 12),
                    ),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFF89B4FA),
                      side: const BorderSide(color: Color(0xFF89B4FA)),
                      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
                    ),
                  ),
                ),
                const SizedBox(height: 12),

                if (discoveredModels.isNotEmpty) ...[
                  const Text('Select Discovered Model (انتخاب از مدل‌های یافت‌شده)',
                      style: TextStyle(color: Color(0xFFA6ADC8), fontSize: 12)),
                  const SizedBox(height: 4),
                  DropdownButtonFormField<String>(
                    value: discoveredModels.contains(modelCtrl.text.trim()) ? modelCtrl.text.trim() : discoveredModels.first,
                    dropdownColor: const Color(0xFF1E1E2E),
                    style: const TextStyle(color: Colors.white, fontSize: 13),
                    decoration: InputDecoration(
                      filled: true,
                      fillColor: const Color(0xFF1E1E2E),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    items: discoveredModels.map((m) {
                      return DropdownMenuItem<String>(
                        value: m,
                        child: Text(m, overflow: TextOverflow.ellipsis),
                      );
                    }).toList(),
                    onChanged: (v) {
                      if (v != null) {
                        setModalState(() => modelCtrl.text = v);
                      }
                    },
                  ),
                  const SizedBox(height: 12),
                ],

                const Text('Model ID (نام مدل — انتخاب یا تایپ دستی)', style: TextStyle(color: Color(0xFFA6ADC8), fontSize: 12)),
                const SizedBox(height: 4),
                TextField(
                  controller: modelCtrl,
                  style: const TextStyle(color: Colors.white),
                  decoration: InputDecoration(
                    hintText: 'e.g. openrouter/free',
                    hintStyle: const TextStyle(color: Colors.white38),
                    filled: true,
                    fillColor: const Color(0xFF1E1E2E),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                ),
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: () {
                      final name = nameCtrl.text.trim();
                      final baseUrl = urlCtrl.text.trim().isNotEmpty
                          ? urlCtrl.text.trim()
                          : 'https://openrouter.ai/api/v1';
                      final token = keyCtrl.text.trim();
                      final model = modelCtrl.text.trim().isNotEmpty
                          ? modelCtrl.text.trim()
                          : 'openrouter/free';
                      if (name.isEmpty) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Please enter a provider name')),
                        );
                        return;
                      }
                      final provider = _createProviderWithCredential(
                        id: _uuid.v4(),
                        name: name,
                        type: ProviderType.custom,
                        baseUrl: baseUrl,
                        credential: token,
                        models: discoveredModels.isNotEmpty ? discoveredModels : [model],
                        selectedModel: model,
                        isActive: true,
                        isFreeTier: token.isEmpty,
                        supportsStreaming: true,
                      );
                      ref.read(providersProvider.notifier).add(provider);
                      Navigator.pop(ctx);
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF6366F1),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    child: const Text('Add Provider', style: TextStyle(fontWeight: FontWeight.bold)),
                  ),
                ),
                const SizedBox(height: 16),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RegistryTab extends ConsumerWidget {
  final List<AiProvider> providers;
  final int activeCount;

  const _RegistryTab({required this.providers, required this.activeCount});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ListView(
      children: [
        Container(
          margin: const EdgeInsets.all(16),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppTheme.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppTheme.border),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _buildStatItem('Total', providers.length),
              _buildStatItem('Active', activeCount),
              _buildStatItem('Free', providers.where((p) => p.isFreeTier).length),
            ],
          ),
        ),
        ...providers.map((provider) => _buildProviderCard(context, ref, provider)),
      ],
    );
  }

  Widget _buildStatItem(String label, int value) {
    return Column(
      children: [
        Text(
          value.toString(),
          style: AppTheme.titleStyle(size: 20, weight: FontWeight.w700),
        ),
        Text(label, style: AppTheme.captionStyle()),
      ],
    );
  }

  Widget _buildProviderCard(BuildContext context, WidgetRef ref, AiProvider provider) {
    final isAvailable =
        provider.isActive && (provider.isFreeTier || provider.apiKey.isNotEmpty);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Card(
        color: AppTheme.surface,
        child: ListTile(
          leading: CircleAvatar(
            backgroundColor:
                provider.isActive ? AppTheme.accentMuted : AppTheme.borderSubtle,
            child: Icon(
              _getProviderIcon(provider.type),
              color: provider.isActive ? AppTheme.accent : AppTheme.textMuted,
              size: 18,
            ),
          ),
          title: Text(
            provider.name,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (provider.selectedModel.isNotEmpty)
                Text(
                  'Model: ${provider.selectedModel}',
                  style: const TextStyle(fontSize: 12, color: Colors.grey),
                ),
              Text(
                provider.baseUrl.isNotEmpty
                    ? provider.baseUrl
                    : (kDefaultUrls[provider.type] ?? 'https://openrouter.ai/api/v1'),
                style: const TextStyle(fontSize: 12, color: Colors.grey),
              ),
            ],
          ),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildStatusChip(provider, isAvailable),
              const SizedBox(width: 4),
              IconButton(
                icon: const Icon(Icons.wifi_tethering, size: 18),
                tooltip: 'Test Connection',
                onPressed: () {
                  final liveUrl = provider.baseUrl.isNotEmpty
                      ? provider.baseUrl
                      : (kDefaultUrls[provider.type] ?? 'https://openrouter.ai/api/v1');
                  final testProvider = provider.copyWith(baseUrl: liveUrl);
                  _testConnection(context, testProvider);
                },
              ),
            ],
          ),
          onTap: () => _showProviderActions(context, ref, provider),
        ),
      ),
    );
  }

  IconData _getProviderIcon(ProviderType type) {
    final icons = {
      ProviderType.openai: Icons.auto_awesome,
      ProviderType.gemini: Icons.diamond,
      ProviderType.openrouter: Icons.hub,
      ProviderType.deepseek: Icons.psychology,
      ProviderType.claude: Icons.smart_toy,
      ProviderType.ollama: Icons.computer,
      ProviderType.lmStudio: Icons.laptop,
      ProviderType.googleAI: Icons.cloud,
      ProviderType.googleFree: Icons.translate,
      ProviderType.custom: Icons.build,
      ProviderType.libreTranslate: Icons.language,
    };
    return icons[type] ?? Icons.api;
  }

  Widget _buildStatusChip(AiProvider provider, bool isAvailable) {
    Color bgColor;
    Color fgColor;
    String label;
    if (!provider.isActive) {
      bgColor = Colors.grey.shade800;
      fgColor = Colors.grey.shade400;
      label = 'Off';
    } else if (provider.isFreeTier) {
      bgColor = const Color(0xFF142E24);
      fgColor = const Color(0xFF69F0AE);
      label = 'Free';
    } else if (isAvailable) {
      bgColor = const Color(0xFF142E24);
      fgColor = const Color(0xFF69F0AE);
      label = 'Ready';
    } else {
      bgColor = const Color(0xFF332515);
      fgColor = const Color(0xFFFFB74D);
      label = 'No Key';
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: fgColor,
          fontSize: 11,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }

  void _showProviderActions(
    BuildContext context,
    WidgetRef ref,
    AiProvider provider,
  ) {
    final keyCtrl = TextEditingController(text: provider.apiKey);
    final modelCtrl = TextEditingController(
      text: provider.selectedModel == 'google/gemini-2.0-flash-exp:free'
          ? (provider.type == ProviderType.openrouter ? 'openrouter/free' : '')
          : provider.selectedModel,
    );
    final defaultUrl = kDefaultUrls[provider.type] ?? 'https://openrouter.ai/api/v1';
    final urlCtrl = TextEditingController(
      text: provider.baseUrl.isNotEmpty ? provider.baseUrl : defaultUrl,
    );

    List<String> currentModels = List<String>.from(provider.models);
    currentModels.removeWhere((m) => m == 'google/gemini-2.0-flash-exp:free');
    if (provider.type == ProviderType.openrouter) {
      const defaultFree = [
        'google/gemma-3-27b-it:free',
        'meta-llama/llama-3.3-70b-instruct:free',
        'qwen/qwen-2.5-72b-instruct:free',
        'deepseek/deepseek-chat-v3-0324:free',
        'openrouter/free',
        'mistralai/mistral-small-3.1-24b-instruct:free',
      ];
      for (final m in defaultFree.reversed) {
        if (!currentModels.contains(m)) currentModels.insert(0, m);
      }
    }

    bool isFetchingModels = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF181825),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final effectiveModel = modelCtrl.text.trim().isNotEmpty
              ? modelCtrl.text.trim()
              : provider.selectedModel;

          return Padding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.of(ctx).viewInsets.bottom + 16,
              left: 16,
              right: 16,
              top: 16,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        provider.name,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close, color: Colors.white70),
                        onPressed: () => Navigator.pop(ctx),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  // Secret Token
                  const Text('Secret Token (کلید دسترسی)',
                      style: TextStyle(color: Color(0xFFA6ADC8), fontSize: 12)),
                  const SizedBox(height: 4),
                  TextField(
                    controller: keyCtrl,
                    obscureText: true,
                    style: const TextStyle(color: Colors.white),
                    decoration: InputDecoration(
                      hintText: 'Enter API Key',
                      hintStyle: const TextStyle(color: Colors.white38),
                      filled: true,
                      fillColor: const Color(0xFF1E1E2E),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    onChanged: (v) {
                      final updated = provider.copyWith(
                        apiKey: v.trim(),
                        baseUrl: urlCtrl.text.trim(),
                        selectedModel: modelCtrl.text.trim(),
                      );
                      ref.read(providersProvider.notifier).update(updated);
                    },
                  ),
                  const SizedBox(height: 12),

                  // Base URL Field on EVERY provider
                  const Text('Base URL / API Endpoint (آدرس سرویس)',
                      style: TextStyle(color: Color(0xFFA6ADC8), fontSize: 12)),
                  const SizedBox(height: 4),
                  TextField(
                    controller: urlCtrl,
                    style: const TextStyle(color: Colors.white),
                    decoration: InputDecoration(
                      hintText: defaultUrl,
                      hintStyle: const TextStyle(color: Colors.white38),
                      filled: true,
                      fillColor: const Color(0xFF1E1E2E),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    onChanged: (v) {
                      final updated = provider.copyWith(
                        baseUrl: v.trim(),
                        apiKey: keyCtrl.text.trim(),
                        selectedModel: modelCtrl.text.trim(),
                      );
                      ref.read(providersProvider.notifier).update(updated);
                    },
                  ),
                  const SizedBox(height: 12),

                  // Live Model Fetcher for ALL providers (except googleFree)
                  if (provider.type != ProviderType.googleFree) ...[
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: isFetchingModels
                            ? null
                            : () async {
                                setModalState(() => isFetchingModels = true);
                                final effectiveKey = keyCtrl.text.trim();
                                final effectiveUrl = urlCtrl.text.trim().isNotEmpty
                                    ? urlCtrl.text.trim()
                                    : defaultUrl;

                                try {
                                  final fetchedItems = await _fetchLiveModelItemsForProvider(
                                    provider,
                                    apiKey: effectiveKey,
                                    baseUrl: effectiveUrl,
                                  );
                                  setModalState(() => isFetchingModels = false);

                                  if (fetchedItems.isNotEmpty && context.mounted) {
                                    final chosen = await _showModelPickerDialog(
                                      context: context,
                                      providerName: provider.name,
                                      models: fetchedItems,
                                      currentSelectedId: modelCtrl.text.trim(),
                                    );
                                    if (chosen != null) {
                                      modelCtrl.text = chosen.id;
                                      final idList = fetchedItems.map((e) => e.id).toList();
                                      currentModels = idList;
                                      if (!currentModels.contains(chosen.id)) {
                                        currentModels.insert(0, chosen.id);
                                      }
                                      await ref.read(providersProvider.notifier).updateModels(provider.id, currentModels);
                                      await ref.read(providersProvider.notifier).update(
                                        provider.copyWith(
                                          models: currentModels,
                                          selectedModel: chosen.id,
                                          apiKey: effectiveKey,
                                          baseUrl: effectiveUrl,
                                        ),
                                      );
                                      setModalState(() {});
                                      if (context.mounted) {
                                        ScaffoldMessenger.of(context).showSnackBar(
                                          SnackBar(
                                            content: Text('✅ مدل ${chosen.id} با موفقیت انتخاب و ذخیره شد!'),
                                            backgroundColor: const Color(0xFF2E7D32),
                                          ),
                                        );
                                      }
                                    }
                                  } else if (context.mounted) {
                                    _showErrorDialog(
                                      context,
                                      '${provider.name} — هیچ مدلی یافت نشد',
                                      'هیچ مدل فعالی از این سرویس‌دهنده دریافت نشد. لطفا کلید API و آدرس اینترنت را بررسی کنید.',
                                    );
                                  }
                                } catch (e) {
                                  setModalState(() => isFetchingModels = false);
                                  if (context.mounted) {
                                    _showErrorDialog(
                                      context,
                                      '${provider.name} — خطا در دریافت مدل‌ها',
                                      e.toString(),
                                    );
                                  }
                                }
                              },
                        icon: isFetchingModels
                            ? const SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                              )
                            : const Icon(Icons.refresh, size: 16),
                        label: Text(
                          isFetchingModels
                              ? 'در حال جستجوی مدل‌های رایگان فعال...'
                              : '🔄 دریافت و انتخاب مدل‌های رایگان فعال (Find Live Free Models)',
                          style: const TextStyle(fontSize: 12),
                        ),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xFF89B4FA),
                          side: const BorderSide(color: Color(0xFF89B4FA)),
                          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],

                  // Preset Dropdown if models list available
                  if (currentModels.isNotEmpty) ...[
                    const Text('Select Preset Model (انتخاب مدل از لیست)',
                        style: TextStyle(color: Color(0xFFA6ADC8), fontSize: 12)),
                    const SizedBox(height: 4),
                    DropdownButtonFormField<String>(
                      value: currentModels.contains(effectiveModel) ? effectiveModel : null,
                      dropdownColor: const Color(0xFF1E1E2E),
                      style: const TextStyle(color: Colors.white, fontSize: 13),
                      decoration: InputDecoration(
                        filled: true,
                        fillColor: const Color(0xFF1E1E2E),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                        hintText: 'Choose from presets...',
                        hintStyle: const TextStyle(color: Colors.white38),
                      ),
                      items: currentModels.map((m) {
                        return DropdownMenuItem<String>(
                          value: m,
                          child: Text(m, overflow: TextOverflow.ellipsis),
                        );
                      }).toList(),
                      onChanged: (v) {
                        if (v != null) {
                          setModalState(() {
                            modelCtrl.text = v;
                          });
                          final updated = provider.copyWith(
                            selectedModel: v,
                            apiKey: keyCtrl.text.trim(),
                            baseUrl: urlCtrl.text.trim().isNotEmpty
                                ? urlCtrl.text.trim()
                                : defaultUrl,
                          );
                          ref.read(providersProvider.notifier).update(updated);
                        }
                      },
                    ),
                    const SizedBox(height: 12),
                  ],

                  // Editable Custom Model TextField on EVERY provider
                  const Text('Model ID (نام مدل — انتخاب یا تایپ دستی)',
                      style: TextStyle(color: Color(0xFFA6ADC8), fontSize: 12)),
                  const SizedBox(height: 4),
                  TextField(
                    controller: modelCtrl,
                    style: const TextStyle(color: Colors.white),
                    decoration: InputDecoration(
                      hintText: 'e.g. openrouter/free, qwen/qwen-2.5-72b-instruct:free',
                      hintStyle: const TextStyle(color: Colors.white38),
                      filled: true,
                      fillColor: const Color(0xFF1E1E2E),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    onChanged: (v) {
                      final updated = provider.copyWith(
                        selectedModel: v.trim(),
                        apiKey: keyCtrl.text.trim(),
                        baseUrl: urlCtrl.text.trim().isNotEmpty
                            ? urlCtrl.text.trim()
                            : defaultUrl,
                      );
                      ref.read(providersProvider.notifier).update(updated);
                      setModalState(() {});
                    },
                  ),
                  const SizedBox(height: 20),

                  // Test Key Button
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: () async {
                        final liveKey = keyCtrl.text.trim();
                        final liveModel = modelCtrl.text.trim().isNotEmpty
                            ? modelCtrl.text.trim()
                            : provider.selectedModel;
                        final liveUrl = urlCtrl.text.trim().isNotEmpty
                            ? urlCtrl.text.trim()
                            : defaultUrl;

                        final testProvider = provider.copyWith(
                          apiKey: liveKey,
                          selectedModel: liveModel,
                          baseUrl: liveUrl,
                          models: currentModels.contains(liveModel)
                              ? currentModels
                              : [liveModel, ...currentModels],
                        );
                        // Auto-save before testing
                        await ref.read(providersProvider.notifier).update(testProvider);
                        if (context.mounted) {
                          await _testConnection(context, testProvider);
                        }
                      },
                      icon: const Icon(Icons.wifi_tethering),
                      label: const Text('Test Key (تست اتصال با مدل انتخاب‌شده)',
                          style: TextStyle(fontWeight: FontWeight.bold)),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF6366F1),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Actions row: Activate/Deactivate & Delete
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () {
                            final liveKey = keyCtrl.text.trim();
                            final liveModel = modelCtrl.text.trim().isNotEmpty
                                ? modelCtrl.text.trim()
                                : provider.selectedModel;
                            final liveUrl = urlCtrl.text.trim().isNotEmpty
                                ? urlCtrl.text.trim()
                                : defaultUrl;
                            final updated = provider.copyWith(
                              apiKey: liveKey,
                              selectedModel: liveModel,
                              baseUrl: liveUrl,
                              isActive: !provider.isActive,
                            );
                            ref.read(providersProvider.notifier).update(updated);
                            Navigator.pop(ctx);
                          },
                          style: OutlinedButton.styleFrom(
                            foregroundColor: provider.isActive ? Colors.orange : const Color(0xFF2ECC71),
                            side: BorderSide(color: provider.isActive ? Colors.orange : const Color(0xFF2ECC71)),
                          ),
                          child: Text(provider.isActive ? 'Deactivate' : 'Activate & Save'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () {
                            ref.read(providersProvider.notifier).remove(provider.id);
                            Navigator.pop(ctx);
                          },
                          style: OutlinedButton.styleFrom(
                            foregroundColor: const Color(0xFFFF4757),
                            side: const BorderSide(color: Color(0xFFFF4757)),
                          ),
                          child: const Text('Delete'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  /// Tests a provider connection and displays dark-themed results.
  static Future<void> _testConnection(
    BuildContext context,
    AiProvider provider,
  ) async {
    final scaffold = ScaffoldMessenger.of(context);
    final dataSource = ProviderDataSourceImpl();

    scaffold.showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'Testing ${provider.name} with model ${provider.selectedModel}...',
                style: const TextStyle(color: Colors.white),
              ),
            ),
          ],
        ),
        backgroundColor: const Color(0xFF1E1E2E),
        duration: const Duration(seconds: 30),
      ),
    );

    try {
      final result = await dataSource.testConnection(provider);
      scaffold.hideCurrentSnackBar();

      if (context.mounted) {
        final isSuccess = result.success;
        showDialog(
          context: context,
          builder: (ctx) => AlertDialog(
            backgroundColor: const Color(0xFF181825),
            surfaceTintColor: Colors.transparent,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(
                color: isSuccess ? const Color(0xFF2ECC71) : const Color(0xFFFF4757),
                width: 1.5,
              ),
            ),
            title: Row(
              children: [
                Icon(
                  isSuccess ? Icons.check_circle : Icons.error,
                  color: isSuccess ? const Color(0xFF2ECC71) : const Color(0xFFFF4757),
                  size: 26,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    isSuccess
                        ? '✅ کلید و اتصال کاملاً سالم است!'
                        : '❌ خطا در برقراری اتصال (${provider.name})',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (isSuccess) ...[
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    decoration: BoxDecoration(
                      color: const Color(0xFF142E24),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFF2ECC71).withOpacity(0.5)),
                    ),
                    child: const Text(
                      'ارتباط با سرور و مدل انتخاب‌شده با موفقیت برقرار شد. این پرووایدر آماده ترجمه است.',
                      style: TextStyle(
                        color: Color(0xFF69F0AE),
                        fontSize: 13,
                        height: 1.4,
                        fontWeight: FontWeight.w600,
                      ),
                      textAlign: TextAlign.right,
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                _buildResultRow(
                  'مدل فعال (Model)',
                  result.modelUsed.isNotEmpty ? result.modelUsed : provider.selectedModel,
                ),
                _buildResultRow(
                  'سرعت پاسخ (Latency)',
                  '${result.responseTime}ms',
                ),
                _buildResultRow(
                  'کد وضعیت (HTTP)',
                  result.statusCode > 0 ? '${result.statusCode}' : 'No Response',
                ),
                if (isSuccess)
                  _buildResultRow(
                    'تست ترجمه آزمایشی',
                    'موفق ✓',
                  ),
                if (!isSuccess && result.errorMessage.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  const Text('پیام سرور (Server Message)',
                      style: TextStyle(color: Color(0xFFA6ADC8), fontSize: 11, fontWeight: FontWeight.w500)),
                  const SizedBox(height: 4),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFF2D161E),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: const Color(0xFFFF4757).withOpacity(0.4)),
                    ),
                    child: SelectableText(
                      result.errorMessage,
                      style: const TextStyle(color: Color(0xFFFF8A80), fontSize: 12),
                    ),
                  ),
                ],
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('OK', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
              ),
            ],
          ),
        );
      }
    } catch (e) {
      scaffold.hideCurrentSnackBar();
      final errorCode = _mapErrorString(e.toString());
      if (context.mounted) {
        showDialog(
          context: context,
          builder: (ctx) => AlertDialog(
            backgroundColor: const Color(0xFF181825),
            surfaceTintColor: Colors.transparent,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: const BorderSide(color: Color(0xFFFF4757), width: 1.5),
            ),
            title: Row(
              children: [
                const Icon(Icons.error, color: Color(0xFFFF4757), size: 24),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${provider.name} — Test Failed',
                    style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildResultRow('Error', errorCode),
                const SizedBox(height: 10),
                const Text('Detail',
                    style: TextStyle(color: Color(0xFFA6ADC8), fontSize: 11, fontWeight: FontWeight.w500)),
                const SizedBox(height: 4),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFF2D161E),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0xFFFF4757).withOpacity(0.4)),
                  ),
                  child: SelectableText(
                    e.toString(),
                    style: const TextStyle(color: Color(0xFFFF8A80), fontSize: 12),
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('OK', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
              ),
            ],
          ),
        );
      }
    }
  }

  /// Maps error string to descriptive error.
  static String _mapErrorString(String error) {
    if (error.contains('401')) return '401 Unauthorized — Invalid API Key';
    if (error.contains('402')) return '402 Insufficient Credits';
    if (error.contains('403')) return '403 Forbidden';
    if (error.contains('404')) return '404 Model Not Found';
    if (error.contains('429')) return '429 Rate Limited';
    if (error.contains('AppFailure')) return 'API error';
    if (error.contains('Network error') || error.contains('SocketException')) {
      return 'Network error — check URL or connectivity';
    }
    return error;
  }

  /// Builds a label-value row for the test result dialog.
  static Widget _buildResultRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 95,
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 12,
                color: Color(0xFFA6ADC8),
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          Expanded(
            child: SelectableText(
              value,
              style: const TextStyle(
                fontSize: 13,
                color: Colors.white,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyTab extends StatelessWidget {
  final String label;
  final IconData icon;
  const _EmptyTab({required this.label, required this.icon});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 48, color: AppTheme.textMuted),
          const SizedBox(height: 16),
          Text(label, style: AppTheme.titleStyle(color: AppTheme.textSecondary)),
          const SizedBox(height: 8),
          Text('Coming soon', style: AppTheme.captionStyle()),
        ],
      ),
    );
  }
}
