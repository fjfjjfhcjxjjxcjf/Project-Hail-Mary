import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/data/languages.dart';
import '../../../settings/presentation/providers/settings_provider.dart';
import '../../domain/entities/translation_job.dart';
import '../../domain/entities/ai_provider.dart';
import '../providers/translation_job_provider.dart';
import '../providers/ai_providers_provider.dart';
import '../providers/prompt_templates_provider.dart';
import '../providers/translation_orchestrator_provider.dart';

class TranslationScreen extends ConsumerStatefulWidget {
  const TranslationScreen({super.key});

  @override
  ConsumerState<TranslationScreen> createState() => _TranslationScreenState();
}

class _TranslationScreenState extends ConsumerState<TranslationScreen> {
  final _sourceTextController = TextEditingController();
  final _targetTextController = TextEditingController();
  String _sourceLanguage = 'en';
  String _targetLanguage = 'es';
  bool _isTranslating = false;

  @override
  void initState() {
    super.initState();
    _initFromSettings();
  }

  @override
  void dispose() {
    _sourceTextController.dispose();
    _targetTextController.dispose();
    super.dispose();
  }

  void _initFromSettings() {
    final settings = ref.read(settingsProvider);
    setState(() {
      _sourceLanguage = settings.sourceLanguage;
      _targetLanguage = settings.targetLanguage;
    });
  }

  Future<void> _translate() async {
    if (_sourceTextController.text.isEmpty) return;

    final providers = ref.read(translationJobProvider);
    final activeProviders = List<AiProvider>.from((providers as Iterable<AiProvider>? ?? [])..toList());

    if (activeProviders.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No providers available. Please add a provider first.')),
      );
      return;
    }

    setState(() => _isTranslating = true);

    try {
      // TODO: Integrate with TranslationOrchestrator
      await Future.delayed(const Duration(seconds: 1));
      
      if (mounted) {
        setState(() {
          _targetTextController.text = 'Translated text would appear here';
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Translation completed')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isTranslating = false);
      }
    }
  }

  Future<void> _persistLanguages() async {
    final settings = ref.read(settingsProvider.notifier);
    await settings.updateSourceLanguage(_sourceLanguage);
    await settings.updateTargetLanguage(_targetLanguage);
  }

  @override
  Widget build(BuildContext context) {
    _initFromSettings();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Translate'),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 16),
            
            // Source Language
            const Text('Source Language', style: TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              value: _sourceLanguage,
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
              ),
              items: Languages.common.map((lang) {
                return DropdownMenuItem(
                  value: lang.code,
                  child: Text(lang.name),
                );
              }).toList(),
              onChanged: (value) {
                if (value != null) {
                  setState(() => _sourceLanguage = value);
                  _persistLanguages();
                }
              },
            ),
            
            const SizedBox(height: 16),
            
            // Target Language
            const Text('Target Language', style: TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              value: _targetLanguage,
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
              ),
              items: Languages.common.map((lang) {
                return DropdownMenuItem(
                  value: lang.code,
                  child: Text(lang.name),
                );
              }).toList(),
              onChanged: (value) {
                if (value != null) {
                  setState(() => _targetLanguage = value);
                  _persistLanguages();
                }
              },
            ),
            
            const SizedBox(height: 16),
            
            // Text Input
            const Text('Source Text', style: TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            TextField(
              controller: _sourceTextController,
              maxLines: 5,
              decoration: const InputDecoration(
                hintText: 'Enter text to translate...',
                border: OutlineInputBorder(),
              ),
            ),
            
            const SizedBox(height: 16),
            
            // Translate Button
            ElevatedButton(
              onPressed: _isTranslating ? null : _translate,
              child: _isTranslating
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Translate'),
            ),
            
            const SizedBox(height: 16),
            
            // Output
            const Text('Translation', style: TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            TextField(
              controller: _targetTextController,
              maxLines: 5,
              readOnly: true,
              decoration: const InputDecoration(
                hintText: 'Translation will appear here...',
                border: OutlineInputBorder(),
              ),
            ),
            
            const SizedBox(height: 16),
            
            // Action Buttons
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: _targetTextController.text));
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Copied to clipboard')),
                        );
                      }
                    },
                    child: const Text('Copy'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton(
                    onPressed: () {
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Share not implemented')),
                        );
                      }
                    },
                    child: const Text('Share'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
