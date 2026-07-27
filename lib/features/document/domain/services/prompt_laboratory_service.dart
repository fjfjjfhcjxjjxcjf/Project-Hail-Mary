import 'package:uuid/uuid.dart';
import 'package:logger/logger.dart';

const _uuid = Uuid();

/// A prompt template.
class PromptTemplate {
  final String id;
  final String name;
  final String description;
  final String systemPrompt;
  final String userPromptTemplate;
  final String category; // 'novel', 'manga', 'comic', 'subtitle', 'literary', 'formal', 'casual'
  final bool isBuiltin;
  final Map<String, String> variables;

  const PromptTemplate({
    required this.id,
    required this.name,
    this.description = '',
    required this.systemPrompt,
    required this.userPromptTemplate,
    this.category = 'general',
    this.isBuiltin = false,
    this.variables = const {},
  });
}

/// Prompt Laboratory Service.
/// Allows users to create, edit, and manage custom prompt templates.
class PromptLaboratoryService {
  final Logger _logger = Logger(printer: PrettyPrinter(methodCount: 0));
  final Map<String, PromptTemplate> _templates = {};

  /// Initialize with built-in templates.
  void initializeBuiltins() {
    _templates['novel'] = PromptTemplate(
      id: 'novel',
      name: 'Novel Translation',
      description: 'Literary novel translation with preserved style',
      systemPrompt: 'You are a professional literary translator. Translate the following novel text preserving the author\'s style, tone, and literary devices. Maintain character voice consistency.',
      userPromptTemplate: 'Translate this passage from a novel:\n\n{{text}}',
      category: 'novel',
      isBuiltin: true,
    );

    _templates['manga'] = PromptTemplate(
      id: 'manga',
      name: 'Manga Translation',
      description: 'Manga/comic translation with natural dialogue',
      systemPrompt: 'You are a manga translator. Translate dialogue naturally for the target audience. Keep speech concise. Preserve sound effects when possible.',
      userPromptTemplate: 'Translate this manga dialogue:\n\n{{text}}',
      category: 'manga',
      isBuiltin: true,
    );

    _templates['subtitle'] = PromptTemplate(
      id: 'subtitle',
      name: 'Subtitle Translation',
      description: 'Movie/anime subtitle translation',
      systemPrompt: 'You are a subtitle translator. Translate concisely for screen display. Keep sentences short. Preserve meaning in limited space.',
      userPromptTemplate: 'Translate these subtitles:\n\n{{text}}',
      category: 'subtitle',
      isBuiltin: true,
    );

    _templates['formal'] = PromptTemplate(
      id: 'formal',
      name: 'Formal Translation',
      description: 'Formal/professional document translation',
      systemPrompt: 'You are a professional document translator. Use formal register. Maintain professional tone. Preserve technical terminology.',
      userPromptTemplate: 'Translate this formal text:\n\n{{text}}',
      category: 'formal',
      isBuiltin: true,
    );
  }

  /// Add a custom template.
  void addTemplate(PromptTemplate template) {
    _templates[template.id] = template;
    _logger.i('Added template: ${template.name}');
  }

  /// Get a template by ID.
  PromptTemplate? getTemplate(String id) => _templates[id];

  /// Get all templates.
  List<PromptTemplate> get templates => _templates.values.toList();

  /// Get templates by category.
  List<PromptTemplate> getTemplatesByCategory(String category) {
    return _templates.values.where((t) => t.category == category).toList();
  }

  /// Render a template with variables.
  String renderTemplate(PromptTemplate template, Map<String, String> vars) {
    String rendered = template.userPromptTemplate;

    for (final entry in vars.entries) {
      rendered = rendered.replaceAll('{{${entry.key}}}', entry.value);
    }

    return rendered;
  }

  /// Delete a template (only custom ones).
  bool deleteTemplate(String id) {
    final template = _templates[id];
    if (template != null && !template.isBuiltin) {
      _templates.remove(id);
      return true;
    }
    return false;
  }
}
