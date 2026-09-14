import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/services/translation_orchestrator.dart';
import '../../data/sources/provider_data_source.dart';

final providerDataSourceProvider = Provider<ProviderDataSource>((ref) {
  return ProviderDataSourceImpl();
});

final translationOrchestratorProvider = Provider<TranslationOrchestrator>((
  ref,
) {
  final dataSource = ref.watch(providerDataSourceProvider);
  return TranslationOrchestrator(dataSource, memoryService: null);
});
