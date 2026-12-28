import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../features/manga_translation/domain/models/manga_models.dart';
import 'simple_translation_engine.dart';

/// Translation engine choice on the Document & Subtitle Translation screen.
enum DocsEngineMode {
  googleFree,
  aiApi;

  static DocsEngineMode fromString(String? raw) {
    return raw == 'aiApi' ? DocsEngineMode.aiApi : DocsEngineMode.googleFree;
  }
}

/// SharedPreferences-backed workspace state connecting Providers Finder, Docs, and Manga Studio.
class WorkspacePrefsState {
  // Docs tab inline config
  final DocsEngineMode docsEngine;
  final SimpleProviderType docsProvider;
  final String docsBaseUrl;
  final String docsApiKey;
  final String docsModelId;
  final String docsCustomPrompt;
  final String docsSourceLang;
  final String docsTargetLang;
  final String docsTranslatorName;
  final String docsChannelHandle;
  final bool docsIncludeTranslatorNote;
  final bool docsSkipDuplicateSourceToc;
  final Map<String, String> docsKeys;

  // Manga tab independent Vision, Language & Inpaint config
  final SimpleProviderType mangaProvider;
  final String mangaBaseUrl;
  final String mangaVisionApiKey;
  final String mangaVisionModelId;
  final ReadingDirection mangaReadingDirection;
  final String mangaSourceLanguage;
  final String mangaTargetLanguage;
  final String mangaCustomPrompt;
  final bool mangaEnableAiInpainting;
  final InpaintEngineType mangaInpaintEngine;
  final String mangaInpaintApiKey;
  final String mangaInpaintEndpoint;
  final String mangaInpaintModelId;

  // Finder tab per-provider saved credentials
  final SimpleProviderType finderSelectedProvider;
  final Map<String, String> finderKeys;
  final Map<String, String> finderUrls;

  const WorkspacePrefsState({
    this.docsEngine = DocsEngineMode.googleFree,
    this.docsProvider = SimpleProviderType.openrouter,
    this.docsBaseUrl = 'https://openrouter.ai/api/v1',
    this.docsApiKey = '',
    this.docsModelId = '',
    this.docsCustomPrompt = '',
    this.docsSourceLang = 'auto',
    this.docsTargetLang = 'fa',
    this.docsTranslatorName = '',
    this.docsChannelHandle = '',
    this.docsIncludeTranslatorNote = false,
    this.docsSkipDuplicateSourceToc = true,
    this.docsKeys = const {},
    this.mangaProvider = SimpleProviderType.openrouter,
    this.mangaBaseUrl = 'https://openrouter.ai/api/v1',
    this.mangaVisionApiKey = '',
    this.mangaVisionModelId = 'google/gemma-3-27b-it:free',
    this.mangaReadingDirection = ReadingDirection.mangaRtl,
    this.mangaSourceLanguage = 'Auto Detect',
    this.mangaTargetLanguage = 'Persian',
    this.mangaCustomPrompt = '',
    this.mangaEnableAiInpainting = false,
    this.mangaInpaintEngine = InpaintEngineType.geminiAuto,
    this.mangaInpaintApiKey = '',
    this.mangaInpaintEndpoint = '',
    this.mangaInpaintModelId = '',
    this.finderSelectedProvider = SimpleProviderType.openrouter,
    this.finderKeys = const {},
    this.finderUrls = const {},
  });

  WorkspacePrefsState copyWith({
    DocsEngineMode? docsEngine,
    SimpleProviderType? docsProvider,
    String? docsBaseUrl,
    String? docsApiKey,
    String? docsModelId,
    String? docsCustomPrompt,
    String? docsSourceLang,
    String? docsTargetLang,
    String? docsTranslatorName,
    String? docsChannelHandle,
    bool? docsIncludeTranslatorNote,
    bool? docsSkipDuplicateSourceToc,
    Map<String, String>? docsKeys,
    SimpleProviderType? mangaProvider,
    String? mangaBaseUrl,
    String? mangaVisionApiKey,
    String? mangaVisionModelId,
    ReadingDirection? mangaReadingDirection,
    String? mangaSourceLanguage,
    String? mangaTargetLanguage,
    String? mangaCustomPrompt,
    bool? mangaEnableAiInpainting,
    InpaintEngineType? mangaInpaintEngine,
    String? mangaInpaintApiKey,
    String? mangaInpaintEndpoint,
    String? mangaInpaintModelId,
    SimpleProviderType? finderSelectedProvider,
    Map<String, String>? finderKeys,
    Map<String, String>? finderUrls,
  }) {
    return WorkspacePrefsState(
      docsEngine: docsEngine ?? this.docsEngine,
      docsProvider: docsProvider ?? this.docsProvider,
      docsBaseUrl: docsBaseUrl ?? this.docsBaseUrl,
      docsApiKey: docsApiKey ?? this.docsApiKey,
      docsModelId: docsModelId ?? this.docsModelId,
      docsCustomPrompt: docsCustomPrompt ?? this.docsCustomPrompt,
      docsSourceLang: docsSourceLang ?? this.docsSourceLang,
      docsTargetLang: docsTargetLang ?? this.docsTargetLang,
      docsTranslatorName: docsTranslatorName ?? this.docsTranslatorName,
      docsChannelHandle: docsChannelHandle ?? this.docsChannelHandle,
      docsIncludeTranslatorNote:
          docsIncludeTranslatorNote ?? this.docsIncludeTranslatorNote,
      docsSkipDuplicateSourceToc:
          docsSkipDuplicateSourceToc ?? this.docsSkipDuplicateSourceToc,
      docsKeys: docsKeys ?? this.docsKeys,
      mangaProvider: mangaProvider ?? this.mangaProvider,
      mangaBaseUrl: mangaBaseUrl ?? this.mangaBaseUrl,
      mangaVisionApiKey: mangaVisionApiKey ?? this.mangaVisionApiKey,
      mangaVisionModelId: mangaVisionModelId ?? this.mangaVisionModelId,
      mangaReadingDirection:
          mangaReadingDirection ?? this.mangaReadingDirection,
      mangaSourceLanguage: mangaSourceLanguage ?? this.mangaSourceLanguage,
      mangaTargetLanguage: mangaTargetLanguage ?? this.mangaTargetLanguage,
      mangaCustomPrompt: mangaCustomPrompt ?? this.mangaCustomPrompt,
      mangaEnableAiInpainting:
          mangaEnableAiInpainting ?? this.mangaEnableAiInpainting,
      mangaInpaintEngine: mangaInpaintEngine ?? this.mangaInpaintEngine,
      mangaInpaintApiKey: mangaInpaintApiKey ?? this.mangaInpaintApiKey,
      mangaInpaintEndpoint: mangaInpaintEndpoint ?? this.mangaInpaintEndpoint,
      mangaInpaintModelId: mangaInpaintModelId ?? this.mangaInpaintModelId,
      finderSelectedProvider:
          finderSelectedProvider ?? this.finderSelectedProvider,
      finderKeys: finderKeys ?? this.finderKeys,
      finderUrls: finderUrls ?? this.finderUrls,
    );
  }

  String docsKeyFor(SimpleProviderType p) => docsKeys[p.name] ?? '';
  String finderKeyFor(SimpleProviderType p) => finderKeys[p.name] ?? '';
  String finderUrlFor(SimpleProviderType p) {
    final saved = finderUrls[p.name] ?? '';
    return saved.isNotEmpty ? saved : p.defaultBaseUrl;
  }
}

class WorkspacePrefsNotifier extends StateNotifier<WorkspacePrefsState> {
  static const _kDocsEngine = 'v2_docs_engine';
  static const _kDocsProvider = 'v2_docs_provider';
  static const _kDocsBaseUrl = 'v2_docs_base_url';
  static const _kDocsApiKey = 'v2_docs_api_key';
  static const _kDocsModelId = 'v2_docs_model_id';
  static const _kDocsCustomPrompt = 'v2_docs_custom_prompt';
  static const _kDocsSourceLang = 'v2_docs_source_lang';
  static const _kDocsTargetLang = 'v2_docs_target_lang';
  static const _kDocsTranslatorName = 'v2_docs_translator_name';
  static const _kDocsChannelHandle = 'v2_docs_channel_handle';
  static const _kDocsIncludeTranslatorNote = 'v2_docs_include_translator_note';
  static const _kDocsSkipDuplicateSourceToc = 'v2_docs_skip_duplicate_toc';

  static const _kMangaProvider = 'v2_manga_provider';
  static const _kMangaBaseUrl = 'v2_manga_base_url';
  static const _kMangaVisionKey = 'v2_manga_vision_api_key';
  static const _kMangaVisionModel = 'v2_manga_vision_model_id';
  static const _kMangaDirection = 'v2_manga_reading_direction';
  static const _kMangaSourceLang = 'v2_manga_source_lang';
  static const _kMangaTargetLang = 'v2_manga_target_lang';
  static const _kMangaCustomPrompt = 'v2_manga_custom_prompt';
  static const _kMangaEnableInpaint = 'v2_manga_enable_ai_inpaint';
  static const _kMangaInpaintEngine = 'v2_manga_inpaint_engine';
  static const _kMangaInpaintKey = 'v2_manga_inpaint_api_key';
  static const _kMangaInpaintEndpoint = 'v2_manga_inpaint_endpoint';
  static const _kMangaInpaintModel = 'v2_manga_inpaint_model_id';

  static const _kDocsKeyPrefix = 'v2_docs_key_';
  static const _kFinderLastProvider = 'v2_finder_last_provider';
  static const _kFinderKeyPrefix = 'v2_finder_key_';
  static const _kFinderUrlPrefix = 'v2_finder_url_';

  SharedPreferences? _prefs;

  WorkspacePrefsNotifier([SharedPreferences? initialPrefs])
      : _prefs = initialPrefs,
        super(const WorkspacePrefsState()) {
    if (_prefs != null) {
      _loadFromPrefs(_prefs!);
    } else {
      _initAsync();
    }
  }

  Future<void> _initAsync() async {
    final prefs = await SharedPreferences.getInstance();
    _prefs = prefs;
    _loadFromPrefs(prefs);
  }

  Future<SharedPreferences> _ensurePrefs() async {
    return _prefs ??= await SharedPreferences.getInstance();
  }

  void _loadFromPrefs(SharedPreferences p) {
    final docsProv = SimpleProviderType.fromName(p.getString(_kDocsProvider));
    final mangaProv = SimpleProviderType.fromName(p.getString(_kMangaProvider));
    final finderProv =
        SimpleProviderType.fromName(p.getString(_kFinderLastProvider));

    final docsKeyMap = <String, String>{};
    final keys = <String, String>{};
    final urls = <String, String>{};
    for (final prov in SimpleProviderType.values) {
      final dk = p.getString('$_kDocsKeyPrefix${prov.name}');
      if (dk != null && dk.isNotEmpty) docsKeyMap[prov.name] = dk;
      final k = p.getString('$_kFinderKeyPrefix${prov.name}');
      if (k != null && k.isNotEmpty) keys[prov.name] = k;
      final u = p.getString('$_kFinderUrlPrefix${prov.name}');
      if (u != null && u.isNotEmpty) urls[prov.name] = u;
    }
    final activeDocsKey =
        p.getString(_kDocsApiKey) ?? docsKeyMap[docsProv.name] ?? '';
    if (activeDocsKey.isNotEmpty && !docsKeyMap.containsKey(docsProv.name)) {
      docsKeyMap[docsProv.name] = activeDocsKey;
    }

    final dirName = p.getString(_kMangaDirection);
    final dir = dirName == ReadingDirection.comicLtr.name
        ? ReadingDirection.comicLtr
        : ReadingDirection.mangaRtl;

    final inpName = p.getString(_kMangaInpaintEngine);
    final inpEngine = InpaintEngineType.values.firstWhere(
      (e) => e.name == inpName,
      orElse: () => InpaintEngineType.geminiAuto,
    );

    final savedMangaModel = (p.getString(_kMangaVisionModel) ?? '').trim();
    final resolvedMangaModel = savedMangaModel.isNotEmpty
        ? savedMangaModel
        : mangaProv.defaultVisionModelId;
    final cleanedMangaKey =
        SimpleAiClient.sanitizeApiKey(p.getString(_kMangaVisionKey) ?? '');

    final rawMangaSrc = (p.getString(_kMangaSourceLang) ?? '').trim();
    final resolvedMangaSrc = MangaLanguages.sourceOptions.contains(rawMangaSrc)
        ? rawMangaSrc
        : 'Auto Detect';
    final rawMangaTgt = (p.getString(_kMangaTargetLang) ?? '').trim();
    final resolvedMangaTgt = MangaLanguages.targetOptions.contains(rawMangaTgt)
        ? rawMangaTgt
        : 'Persian';

    state = WorkspacePrefsState(
      docsEngine: DocsEngineMode.fromString(p.getString(_kDocsEngine)),
      docsProvider: docsProv,
      docsBaseUrl: p.getString(_kDocsBaseUrl) ?? docsProv.defaultBaseUrl,
      docsApiKey: activeDocsKey,
      docsModelId: p.getString(_kDocsModelId) ?? '',
      docsCustomPrompt: p.getString(_kDocsCustomPrompt) ?? '',
      docsSourceLang: p.getString(_kDocsSourceLang) ?? 'auto',
      docsTargetLang: p.getString(_kDocsTargetLang) ?? 'fa',
      docsTranslatorName: p.getString(_kDocsTranslatorName) ?? '',
      docsChannelHandle: p.getString(_kDocsChannelHandle) ?? '',
      docsIncludeTranslatorNote:
          (() { final _v = p.get(_kDocsIncludeTranslatorNote); if (_v is bool) return _v; if (_v is String) return _v.toLowerCase() == 'true'; return null; })() ?? false,
      docsSkipDuplicateSourceToc:
          (() { final _v = p.get(_kDocsSkipDuplicateSourceToc); if (_v is bool) return _v; if (_v is String) return _v.toLowerCase() == 'true'; return null; })() ?? true,
      docsKeys: docsKeyMap,
      mangaProvider: mangaProv,
      mangaBaseUrl: (p.getString(_kMangaBaseUrl) ?? mangaProv.defaultBaseUrl).trim(),
      mangaVisionApiKey: cleanedMangaKey,
      mangaVisionModelId: resolvedMangaModel,
      mangaReadingDirection: dir,
      mangaSourceLanguage: resolvedMangaSrc,
      mangaTargetLanguage: resolvedMangaTgt,
      mangaCustomPrompt: p.getString(_kMangaCustomPrompt) ?? '',
      mangaEnableAiInpainting: (() { final _v = p.get(_kMangaEnableInpaint); if (_v is bool) return _v; if (_v is String) return _v.toLowerCase() == 'true'; return null; })() ?? false,
      mangaInpaintEngine: inpEngine,
      mangaInpaintApiKey: p.getString(_kMangaInpaintKey) ?? '',
      mangaInpaintEndpoint: p.getString(_kMangaInpaintEndpoint) ?? '',
      mangaInpaintModelId: p.getString(_kMangaInpaintModel) ?? '',
      finderSelectedProvider: finderProv,
      finderKeys: keys,
      finderUrls: urls,
    );
  }

  Future<void> setDocsEngine(DocsEngineMode mode) async {
    state = state.copyWith(docsEngine: mode);
    final p = await _ensurePrefs();
    await p.setString(_kDocsEngine, mode.name);
  }

  Future<void> setDocsProvider(
    SimpleProviderType provider, {
    bool resetBaseUrl = true,
  }) async {
    final nextUrl = resetBaseUrl ? provider.defaultBaseUrl : state.docsBaseUrl;
    final savedDocsKey = state.docsKeyFor(provider);
    final finderKey = state.finderKeyFor(provider);
    final nextKey = savedDocsKey.isNotEmpty ? savedDocsKey : finderKey;
    state = state.copyWith(
      docsProvider: provider,
      docsBaseUrl: nextUrl,
      docsApiKey: nextKey,
    );
    final p = await _ensurePrefs();
    await p.setString(_kDocsProvider, provider.name);
    await p.setString(_kDocsBaseUrl, nextUrl);
    await p.setString(_kDocsApiKey, nextKey);
  }

  Future<void> setDocsBaseUrl(String url) async {
    state = state.copyWith(docsBaseUrl: url);
    final p = await _ensurePrefs();
    await p.setString(_kDocsBaseUrl, url);
  }

  Future<void> setDocsApiKey(String key) async {
    final nextMap = Map<String, String>.from(state.docsKeys);
    nextMap[state.docsProvider.name] = key;
    state = state.copyWith(docsApiKey: key, docsKeys: nextMap);
    final p = await _ensurePrefs();
    await p.setString(_kDocsApiKey, key);
    await p.setString('$_kDocsKeyPrefix${state.docsProvider.name}', key);
  }

  Future<void> setDocsModelId(String modelId) async {
    state = state.copyWith(docsModelId: modelId);
    final p = await _ensurePrefs();
    await p.setString(_kDocsModelId, modelId);
  }

  Future<void> setDocsCustomPrompt(String prompt) async {
    state = state.copyWith(docsCustomPrompt: prompt);
    final p = await _ensurePrefs();
    await p.setString(_kDocsCustomPrompt, prompt);
  }

  Future<void> setDocsLanguages(String source, String target) async {
    state = state.copyWith(docsSourceLang: source, docsTargetLang: target);
    final p = await _ensurePrefs();
    await p.setString(_kDocsSourceLang, source);
    await p.setString(_kDocsTargetLang, target);
  }

  Future<void> setDocsBookCredits({
    String? translatorName,
    String? channelHandle,
    bool? includeTranslatorNote,
    bool? skipDuplicateSourceToc,
  }) async {
    state = state.copyWith(
      docsTranslatorName: translatorName?.trim(),
      docsChannelHandle: channelHandle?.trim(),
      docsIncludeTranslatorNote: includeTranslatorNote,
      docsSkipDuplicateSourceToc: skipDuplicateSourceToc,
    );
    final p = await _ensurePrefs();
    if (translatorName != null) {
      await p.setString(_kDocsTranslatorName, state.docsTranslatorName);
    }
    if (channelHandle != null) {
      await p.setString(_kDocsChannelHandle, state.docsChannelHandle);
    }
    if (includeTranslatorNote != null) {
      await p.setBool(
        _kDocsIncludeTranslatorNote,
        state.docsIncludeTranslatorNote,
      );
    }
    if (skipDuplicateSourceToc != null) {
      await p.setBool(
        _kDocsSkipDuplicateSourceToc,
        state.docsSkipDuplicateSourceToc,
      );
    }
  }

  Future<void> saveMangaSettings({
    SimpleProviderType? provider,
    String? baseUrl,
    String? visionApiKey,
    String? visionModelId,
    ReadingDirection? readingDirection,
    String? sourceLanguage,
    String? targetLanguage,
    String? customPrompt,
    bool? enableAiInpainting,
    InpaintEngineType? inpaintEngine,
    String? inpaintApiKey,
    String? inpaintEndpoint,
    String? inpaintModelId,
  }) async {
    final cleanKey = visionApiKey != null
        ? SimpleAiClient.sanitizeApiKey(visionApiKey)
        : null;
    final cleanModel = visionModelId?.trim();

    state = state.copyWith(
      mangaProvider: provider,
      mangaBaseUrl: baseUrl?.trim(),
      mangaVisionApiKey: cleanKey,
      mangaVisionModelId: cleanModel,
      mangaReadingDirection: readingDirection,
      mangaSourceLanguage: sourceLanguage,
      mangaTargetLanguage: targetLanguage,
      mangaCustomPrompt: customPrompt?.trim(),
      mangaEnableAiInpainting: enableAiInpainting,
      mangaInpaintEngine: inpaintEngine,
      mangaInpaintApiKey:
          inpaintApiKey != null ? SimpleAiClient.sanitizeApiKey(inpaintApiKey) : null,
      mangaInpaintEndpoint: inpaintEndpoint?.trim(),
      mangaInpaintModelId: inpaintModelId?.trim(),
    );
    final p = await _ensurePrefs();
    await p.setString(_kMangaProvider, state.mangaProvider.name);
    await p.setString(_kMangaBaseUrl, state.mangaBaseUrl);
    await p.setString(_kMangaVisionKey, state.mangaVisionApiKey);
    await p.setString(_kMangaVisionModel, state.mangaVisionModelId);
    await p.setString(_kMangaDirection, state.mangaReadingDirection.name);
    await p.setString(_kMangaSourceLang, state.mangaSourceLanguage);
    await p.setString(_kMangaTargetLang, state.mangaTargetLanguage);
    await p.setString(_kMangaCustomPrompt, state.mangaCustomPrompt);
    await p.setBool(_kMangaEnableInpaint, state.mangaEnableAiInpainting);
    await p.setString(_kMangaInpaintEngine, state.mangaInpaintEngine.name);
    await p.setString(_kMangaInpaintKey, state.mangaInpaintApiKey);
    await p.setString(_kMangaInpaintEndpoint, state.mangaInpaintEndpoint);
    await p.setString(_kMangaInpaintModel, state.mangaInpaintModelId);
  }

  Future<void> setFinderConfig({
    required SimpleProviderType provider,
    String? apiKey,
    String? baseUrl,
  }) async {
    final nextKeys = Map<String, String>.from(state.finderKeys);
    final nextUrls = Map<String, String>.from(state.finderUrls);
    if (apiKey != null) nextKeys[provider.name] = apiKey;
    if (baseUrl != null) nextUrls[provider.name] = baseUrl;

    state = state.copyWith(
      finderSelectedProvider: provider,
      finderKeys: nextKeys,
      finderUrls: nextUrls,
    );
    final p = await _ensurePrefs();
    await p.setString(_kFinderLastProvider, provider.name);
    if (apiKey != null) {
      await p.setString('$_kFinderKeyPrefix${provider.name}', apiKey);
    }
    if (baseUrl != null) {
      await p.setString('$_kFinderUrlPrefix${provider.name}', baseUrl);
    }
  }

  /// Instant button: "استفاده در اسناد"
  Future<void> applyModelToDocs(LiveDiscoveredModel model) async {
    final resolvedUrl = model.baseUrl.trim().isNotEmpty
        ? model.baseUrl.trim()
        : model.provider.defaultBaseUrl;
    final resolvedKey = model.apiKey.trim().isNotEmpty
        ? model.apiKey.trim()
        : (state.docsKeyFor(model.provider).isNotEmpty
            ? state.docsKeyFor(model.provider)
            : (state.docsProvider == model.provider ? state.docsApiKey : ''));

    final nextMap = Map<String, String>.from(state.docsKeys);
    if (resolvedKey.isNotEmpty) {
      nextMap[model.provider.name] = resolvedKey;
    }

    state = state.copyWith(
      docsEngine: DocsEngineMode.aiApi,
      docsProvider: model.provider,
      docsBaseUrl: resolvedUrl,
      docsApiKey: resolvedKey,
      docsModelId: model.id,
      docsKeys: nextMap,
    );
    final p = await _ensurePrefs();
    await p.setString(_kDocsEngine, DocsEngineMode.aiApi.name);
    await p.setString(_kDocsProvider, model.provider.name);
    await p.setString(_kDocsBaseUrl, resolvedUrl);
    await p.setString(_kDocsApiKey, resolvedKey);
    await p.setString(_kDocsModelId, model.id);
    if (resolvedKey.isNotEmpty) {
      await p.setString('$_kDocsKeyPrefix${model.provider.name}', resolvedKey);
    }
  }

  /// Instant button: "استفاده در مانگا"
  Future<void> applyModelToManga(LiveDiscoveredModel model) async {
    final resolvedUrl = model.baseUrl.trim().isNotEmpty
        ? model.baseUrl.trim()
        : model.provider.defaultBaseUrl;
    final resolvedKey = model.apiKey.trim().isNotEmpty
        ? model.apiKey.trim()
        : (state.mangaProvider == model.provider ? state.mangaVisionApiKey : '');

    await saveMangaSettings(
      provider: model.provider,
      baseUrl: resolvedUrl,
      visionApiKey: resolvedKey,
      visionModelId: model.id,
    );
  }
}

final sharedPreferencesProvider = Provider<SharedPreferences?>((ref) => null);

final workspacePrefsProvider =
    StateNotifierProvider<WorkspacePrefsNotifier, WorkspacePrefsState>((ref) {
  final prefs = ref.watch(sharedPreferencesProvider);
  return WorkspacePrefsNotifier(prefs);
});
