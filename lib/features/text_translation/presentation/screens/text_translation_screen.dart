import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/data/languages.dart';
import '../../../../core/widgets/language_picker.dart';
import '../../../translation/data/services/export_service.dart';
import '../../../translation/domain/entities/translation_job.dart';
import '../../../translation/domain/entities/ai_provider.dart';
import '../../../translation/presentation/providers/translation_job_provider.dart';
import '../../../translation/presentation/providers/ai_providers_provider.dart';
import '../../../settings/presentation/providers/settings_provider.dart';

/// Dedicated screen for plain text translation.
/// User types or pastes text, selects languages, and translates.
class TextTranslationScreen extends ConsumerStatefulWidget {
  const TextTranslationScreen({super.key});

  @override
  ConsumerState<TextTranslationScreen> createState() =>
      _TextTranslationScreenState();
}

class _TextTranslationScreenState extends ConsumerState<TextTranslationScreen> {
  late String _sourceLanguage;
  late String _targetLanguage;
  TranslationProfile _selectedProfile = TranslationProfile.balanced;
  String? _selectedProviderId;
  bool _initializedFromSettings = false;

  final _sourceTextController = TextEditingController();
  final _resultTextController = TextEditingController();

  @override
  void dispose() {
    _sourceTextController.dispose();
    _resultTextController.dispose();
    super.dispose();
  }

  void _initFromSettings() {
    if (_initializedFromSettings) return;
    _initializedFromSettings = true;
    final settings = ref.read(settingsProvider);
    _sourceLanguage = settings.sourceLanguage;
    _targetLanguage = settings.targetLanguage;
  }

  @override
  Widget build(BuildContext context) {
    _initFromSettings();
    final colorScheme = Theme.of(context).colorScheme;
    final job = ref.watch(translationJobProvider);
    final activeProviders = ref.watch(activeProvidersProvider);

    final isTranslating = job?.status == TranslationStatus.inProgress;
    final translatedText = job?.status == TranslationStatus.completed
        ? ref.read(translationJobProvider.notifier).getTranslatedText()
        : job?.status == TranslationStatus.inProgress
        ? job!.chunks
              .where((c) => c.isComplete)
              .map((c) => c.translatedText)
              .join('\n\n')
        : '';

    return Scaffold(
      appBar: AppBar(
        title: const Text('Text Translation'),
        actions: [
          if (job != null && job.status == TranslationStatus.completed)
            IconButton(
              icon: const Icon(Icons.download),
              tooltip: 'Export',
              onPressed: () => _showExportDialog(job),
            ),
        ],
      ),
      body: Column(
        children: [
          // Language selector
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              children: [
                Expanded(
                  child: _LanguageChip(
                    language:
                        Languages.findByCode(_sourceLanguage)?.name ??
                        _sourceLanguage,
                    onTap: () => _pickLanguage(isSource: true),
                    icon: Icons.language,
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.swap_horiz),
                  onPressed: () {
                    setState(() {
                      final temp = _sourceLanguage;
                      _sourceLanguage = _targetLanguage;
                      _targetLanguage = temp;
                    });
                  },
                ),
                Expanded(
                  child: _LanguageChip(
                    language:
                        Languages.findByCode(_targetLanguage)?.name ??
                        _targetLanguage,
                    onTap: () => _pickLanguage(isSource: false),
                    icon: Icons.translate,
                  ),
                ),
              ],
            ),
          ),

          // Profile chips
          SizedBox(
            height: 40,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              children: TranslationProfile.values.map((p) {
                final selected = p == _selectedProfile;
                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: ChoiceChip(
                    label: Text(p.displayName, style: TextStyle(fontSize: 12)),
                    selected: selected,
                    onSelected: (_) => setState(() => _selectedProfile = p),
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 8),

          // Source text input
          Expanded(
            flex: 1,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: TextField(
                controller: _sourceTextController,
                maxLines: null,
                expands: true,
                textAlignVertical: TextAlignVertical.top,
                decoration: InputDecoration(
                  hintText: 'Type or paste text to translate...',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  contentPadding: const EdgeInsets.all(16),
                ),
              ),
            ),
          ),

          // Translate button
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: isTranslating
                    ? () => ref.read(translationJobProvider.notifier).cancel()
                    : _startTranslation,
                icon: Icon(isTranslating ? Icons.stop : Icons.translate),
                label: Text(isTranslating ? 'Cancel' : 'Translate'),
              ),
            ),
          ),

          // Result
          Expanded(
            flex: 1,
            child: Container(
              margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: colorScheme.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(12),
              ),
              child: translatedText.isNotEmpty
                  ? SelectableText(translatedText)
                  : Center(
                      child: Text(
                        'Translation will appear here',
                        style: TextStyle(color: colorScheme.onSurfaceVariant),
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }

  void _pickLanguage({required bool isSource}) async {
    final code = await showLanguagePicker(
      context,
      currentCode: isSource ? _sourceLanguage : _targetLanguage,
    );
    if (code != null) {
      setState(() {
        if (isSource) {
          _sourceLanguage = code;
        } else {
          _targetLanguage = code;
        }
      });
    }
  }

  Future<void> _startTranslation() async {
    final text = _sourceTextController.text.trim();
    if (text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter text to translate')),
      );
      return;
    }

    final activeProviders = ref.read(activeProvidersProvider);
    final provider = activeProviders.firstWhere(
      (p) => p.id == _selectedProviderId,
      orElse: () => activeProviders.first,
    );

    ref
        .read(translationJobProvider.notifier)
        .start(
          text: text,
          sourceLanguage: _sourceLanguage,
          targetLanguage: _targetLanguage,
          profile: _selectedProfile,
          providerId: provider.id,
          documentName: 'Text Translation',
        );
  }

  void _showExportDialog(TranslationJob job) {
    String selectedFormat = 'txt';
    String selectedDirection = 'ltr';

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Export Translation'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Format:',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: ['txt', 'pdf', 'docx', 'epub', 'json', 'html', 'md']
                    .map(
                      (f) => ChoiceChip(
                        label: Text(f.toUpperCase()),
                        selected: selectedFormat == f,
                        onSelected: (_) =>
                            setDialogState(() => selectedFormat = f),
                      ),
                    )
                    .toList(),
              ),
              const SizedBox(height: 16),
              const Text(
                'Direction:',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  ChoiceChip(
                    label: const Text('LTR'),
                    selected: selectedDirection == 'ltr',
                    onSelected: (_) =>
                        setDialogState(() => selectedDirection = 'ltr'),
                  ),
                  ChoiceChip(
                    label: const Text('RTL'),
                    selected: selectedDirection == 'rtl',
                    onSelected: (_) =>
                        setDialogState(() => selectedDirection = 'rtl'),
                  ),
                ],
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            OutlinedButton.icon(
              onPressed: () async {
                Navigator.pop(ctx);
                try {
                  final path = await ExportService.exportFile(
                    job: job,
                    format: selectedFormat,
                    direction: selectedDirection,
                  );
                  if (mounted)
                    ScaffoldMessenger.of(context)
                        .showSnackBar(SnackBar(content: Text('Saved: $path')));
                } catch (e) {
                  if (mounted)
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Export failed: $e')),
                    );
                }
              },
              icon: const Icon(Icons.save_alt),
              label: const Text('Save'),
            ),
            FilledButton.icon(
              onPressed: () async {
                Navigator.pop(ctx);
                try {
                  await ExportService.exportAndShare(
                    job: job,
                    format: selectedFormat,
                    direction: selectedDirection,
                  );
                } catch (e) {
                  if (mounted)
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Export failed: $e')),
                    );
                }
              },
              icon: const Icon(Icons.share),
              label: const Text('Share'),
            ),
          ],
        ),
      ),
    );
  }
}

class _LanguageChip extends StatelessWidget {
  final String language;
  final VoidCallback onTap;
  final IconData icon;

  const _LanguageChip({
    required this.language,
    required this.onTap,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Theme.of(context).colorScheme.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 16),
              const SizedBox(width: 6),
              Text(language, style: const TextStyle(fontSize: 13)),
            ],
          ),
        ),
      ),
    );
  }
}
