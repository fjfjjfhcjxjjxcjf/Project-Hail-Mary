import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/providers/nav_shell_provider.dart';
import '../../../../core/services/simple_translation_engine.dart';
import '../../../../core/services/workspace_prefs_provider.dart';
import '../../../settings/presentation/screens/settings_screen.dart';

enum _ModelModalityFilter { all, vision, text }

/// Screen 1 (Providers Tab): Live Free Models Finder for ALL providers.
/// Fetches real-time models directly from each provider's live API endpoint.
/// Never falls back to stale hardcoded pay-as-you-go lists.
class LiveModelsFinderScreen extends ConsumerStatefulWidget {
  const LiveModelsFinderScreen({super.key});

  @override
  ConsumerState<LiveModelsFinderScreen> createState() =>
      _LiveModelsFinderScreenState();
}

class _LiveModelsFinderScreenState
    extends ConsumerState<LiveModelsFinderScreen>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  final _aiClient = SimpleAiClient();
  final _keyController = TextEditingController();
  final _urlController = TextEditingController();
  final _searchController = TextEditingController();

  late SimpleProviderType _selectedProvider;
  bool _syncedInitial = false;
  bool _obscureKey = true;
  bool _loading = false;
  String? _errorMessage;
  String _searchQuery = '';
  _ModelModalityFilter _modalityFilter = _ModelModalityFilter.all;
  List<LiveDiscoveredModel> _models = <LiveDiscoveredModel>[];
  CancelToken? _cancelToken;

  @override
  void dispose() {
    _cancelToken?.cancel('Screen disposed');
    _keyController.dispose();
    _urlController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _syncFromPrefs(WorkspacePrefsState prefs) {
    if (_syncedInitial) return;
    _syncedInitial = true;
    _selectedProvider = prefs.finderSelectedProvider;
    _keyController.text = prefs.finderKeyFor(_selectedProvider);
    _urlController.text = prefs.finderUrlFor(_selectedProvider);
  }

  void _onProviderChanged(SimpleProviderType next) {
    final prefs = ref.read(workspacePrefsProvider);
    setState(() {
      _selectedProvider = next;
      _keyController.text = prefs.finderKeyFor(next);
      _urlController.text = prefs.finderUrlFor(next);
      _models = <LiveDiscoveredModel>[];
      _errorMessage = null;
      _searchQuery = '';
      _searchController.clear();
    });
    ref.read(workspacePrefsProvider.notifier).setFinderConfig(
          provider: next,
        );
  }

  Future<void> _fetchLiveModels() async {
    _cancelToken?.cancel('Restarted');
    final token = CancelToken();
    _cancelToken = token;

    final apiKey = _keyController.text.trim();
    final baseUrl = _urlController.text.trim();

    await ref.read(workspacePrefsProvider.notifier).setFinderConfig(
          provider: _selectedProvider,
          apiKey: apiKey,
          baseUrl: baseUrl,
        );

    setState(() {
      _loading = true;
      _errorMessage = null;
      _models = <LiveDiscoveredModel>[];
    });

    try {
      final fetched = await _aiClient.fetchLiveModels(
        provider: _selectedProvider,
        baseUrl: baseUrl,
        apiKey: apiKey,
        cancelToken: token,
      );
      if (!mounted) return;
      setState(() {
        _models = fetched;
        _loading = false;
      });
    } on DioException catch (e) {
      if (e.type == DioExceptionType.cancel) {
        if (mounted) {
          setState(() {
            _loading = false;
            _errorMessage = ref.read(appStringsProvider).liveModelsRequestCancelled;
          });
        }
        return;
      }
      if (mounted) {
        setState(() {
          _loading = false;
          _errorMessage = SimpleAiClient.extractHttpError(
            e.response?.statusCode,
            e.response?.data,
            e.message,
          );
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _errorMessage = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _useInDocs(LiveDiscoveredModel model) async {
    await ref.read(workspacePrefsProvider.notifier).applyModelToDocs(model);
    if (!mounted) return;
    ref.read(navigationIndexProvider.notifier).setState(0);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(ref.read(appStringsProvider).liveModelsSentToDocs(model.id)),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _useInManga(LiveDiscoveredModel model) async {
    await ref.read(workspacePrefsProvider.notifier).applyModelToManga(model);
    if (!mounted) return;
    ref.read(navigationIndexProvider.notifier).setState(1);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(ref.read(appStringsProvider).liveModelsSentToManga(model.id)),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final prefs = ref.watch(workspacePrefsProvider);
    _syncFromPrefs(prefs);

    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final s = ref.watch(appStringsProvider);

    final filteredModels = _models.where((m) {
      if (_modalityFilter == _ModelModalityFilter.vision && !m.isVision) {
        return false;
      }
      if (_modalityFilter == _ModelModalityFilter.text && m.isVision) {
        return false;
      }
      if (_searchQuery.isNotEmpty) {
        final q = _searchQuery.toLowerCase();
        return m.id.toLowerCase().contains(q) ||
            m.name.toLowerCase().contains(q);
      }
      return true;
    }).toList();

    final visionCount = _models.where((m) => m.isVision).length;
    final textCount = _models.length - visionCount;

    return Scaffold(
      appBar: AppBar(
        title: Text(s.providersScreenTitle),
        actions: [
          IconButton(
            icon: const Icon(Icons.settings_outlined),
            tooltip: s.settingsTooltip,
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const SettingsScreen()),
              );
            },
          ),
        ],
      ),
      body: Column(
        children: [
          // Top controls card
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    DropdownButtonFormField<SimpleProviderType>(
                      value: _selectedProvider,
                      isExpanded: true,
                      decoration: InputDecoration(
                        labelText: s.providerLabel,
                        isDense: true,
                      ),
                      items: SimpleProviderType.values
                          .map(
                            (p) => DropdownMenuItem(
                              value: p,
                              child: Text(
                                p.displayName,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          )
                          .toList(),
                      onChanged: _loading
                          ? null
                          : (v) {
                              if (v != null) _onProviderChanged(v);
                            },
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _selectedProvider.finderDescription,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _keyController,
                      obscureText: _obscureKey,
                      enabled: !_loading,
                      decoration: InputDecoration(
                        labelText: 'API Key',
                        hintText: _selectedProvider.keyHint,
                        isDense: true,
                        prefixIcon: const Icon(Icons.key_outlined, size: 18),
                        suffixIcon: IconButton(
                          icon: Icon(
                            _obscureKey
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                            size: 18,
                          ),
                          onPressed: () =>
                              setState(() => _obscureKey = !_obscureKey),
                        ),
                      ),
                      onChanged: (v) {
                        ref.read(workspacePrefsProvider.notifier).setFinderConfig(
                              provider: _selectedProvider,
                              apiKey: v.trim(),
                            );
                      },
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _urlController,
                      enabled: !_loading,
                      decoration: InputDecoration(
                        labelText: 'Base URL',
                        hintText: _selectedProvider.defaultBaseUrl.isEmpty
                            ? 'https://your-endpoint.example/v1'
                            : _selectedProvider.defaultBaseUrl,
                        isDense: true,
                        prefixIcon: const Icon(Icons.link_outlined, size: 18),
                      ),
                      onChanged: (v) {
                        ref.read(workspacePrefsProvider.notifier).setFinderConfig(
                              provider: _selectedProvider,
                              baseUrl: v.trim(),
                            );
                      },
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton.icon(
                            onPressed: _loading ? null : _fetchLiveModels,
                            icon: _loading
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Icon(Icons.search_rounded),
                            label: Text(
                              _loading
                                  ? s.fetchingModelsBtn
                                  : s.findFreeModelsBtn,
                            ),
                          ),
                        ),
                        if (_loading) ...[
                          const SizedBox(width: 8),
                          OutlinedButton(
                            onPressed: () =>
                                _cancelToken?.cancel('Cancelled by user'),
                            child: Text(s.cancelBtn),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),

          // Filter & Search bar (when models exist)
          if (_models.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
              child: Column(
                children: [
                  TextField(
                    controller: _searchController,
                    decoration: InputDecoration(
                      hintText:
                          ref.read(appStringsProvider).liveModelsSearchHint(_models.length),
                      isDense: true,
                      prefixIcon: const Icon(Icons.search, size: 18),
                      suffixIcon: _searchQuery.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.clear, size: 18),
                              onPressed: () {
                                _searchController.clear();
                                setState(() => _searchQuery = '');
                              },
                            )
                          : null,
                    ),
                    onChanged: (v) => setState(() => _searchQuery = v.trim()),
                  ),
                  const SizedBox(height: 8),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        ChoiceChip(
                          label: Text(ref.read(appStringsProvider).liveModelsFilterAll(_models.length)),
                          selected:
                              _modalityFilter == _ModelModalityFilter.all,
                          onSelected: (_) => setState(
                            () => _modalityFilter = _ModelModalityFilter.all,
                          ),
                        ),
                        const SizedBox(width: 8),
                        ChoiceChip(
                          label: Text(ref.read(appStringsProvider).liveModelsFilterVision(visionCount)),
                          selected:
                              _modalityFilter == _ModelModalityFilter.vision,
                          onSelected: (_) => setState(
                            () =>
                                _modalityFilter = _ModelModalityFilter.vision,
                          ),
                        ),
                        const SizedBox(width: 8),
                        ChoiceChip(
                          label: Text(ref.read(appStringsProvider).liveModelsFilterText(textCount)),
                          selected:
                              _modalityFilter == _ModelModalityFilter.text,
                          onSelected: (_) => setState(
                            () => _modalityFilter = _ModelModalityFilter.text,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

          // Live Results / Exact Error / Empty Prompt
          Expanded(
            child: _errorMessage != null
                ? _buildErrorView(_errorMessage!)
                : _models.isEmpty
                    ? _buildEmptyView()
                    : filteredModels.isEmpty
                        ? const Center(
                            child: Text(ref.read(appStringsProvider).liveModelsNoMatch),
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.fromLTRB(14, 6, 14, 18),
                            itemCount: filteredModels.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(height: 8),
                            itemBuilder: (_, idx) =>
                                _buildModelCard(filteredModels[idx], s),
                          ),
          ),
        ],
      ),
    );
  }

  Widget _buildModelCard(LiveDiscoveredModel model, AppStrings s) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final s = ref.watch(appStringsProvider);
    final isDark = theme.brightness == Brightness.dark;
    final badgeBg = model.isVision
        ? colors.primary.withOpacity(0.16)
        : Colors.teal.withOpacity(0.16);
    final badgeFg = model.isVision
        ? colors.primary
        : (isDark ? Colors.tealAccent.shade200 : Colors.teal.shade800);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        model.name.isNotEmpty ? model.name : model.id,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      SelectableText(
                        model.id,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                          fontFamily: 'monospace',
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                IconButton(
                  icon: const Icon(Icons.copy_rounded, size: 17),
                  tooltip: ref.read(appStringsProvider).liveModelsCopyTooltip,
                  visualDensity: VisualDensity.compact,
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: model.id));
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(ref.read(appStringsProvider).liveModelsCopied(model.id)),
                        duration: const Duration(seconds: 1),
                      ),
                    );
                  },
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: badgeBg,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    model.modalityLabel,
                    style: TextStyle(
                      color: badgeFg,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                if (model.contextLabel.isNotEmpty)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: colors.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      'Context: ${model.contextLabel}',
                      style: theme.textTheme.labelSmall,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _useInDocs(model),
                    icon: const Icon(Icons.description_outlined, size: 16),
                    label: Text(
                      s.useInDocsBtn,
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton.tonalIcon(
                    onPressed: () => _useInManga(model),
                    icon: const Icon(Icons.auto_stories_outlined, size: 16),
                    label: Text(
                      s.useInMangaBtn,
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildErrorView(String err) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Card(
          color: Colors.red.withOpacity(0.10),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: Colors.red.withOpacity(0.45)),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.error_outline_rounded,
                  color: Colors.redAccent,
                  size: 36,
                ),
                const SizedBox(height: 10),
                const Text(
                  ref.read(appStringsProvider).liveModelsFetchError,
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                ),
                const SizedBox(height: 8),
                SelectableText(
                  err,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.redAccent, fontSize: 12.5),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyView() {
    final colors = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.travel_explore_rounded,
              size: 52,
              color: colors.primary.withOpacity(0.65),
            ),
            const SizedBox(height: 12),
            Text(
              ref.read(appStringsProvider).liveModelsEmptyTitle,
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 6),
            Text(
              ref.read(appStringsProvider).liveModelsEmptyDesc,
              style: TextStyle(color: colors.onSurfaceVariant, fontSize: 12),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
