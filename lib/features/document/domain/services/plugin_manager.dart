import 'package:logger/logger.dart';

/// Base interface for all plugins.
abstract class DocLingoPlugin {
  String get id;
  String get name;
  String get version;
  String get description;
  PluginType get type;

  /// Initialize the plugin.
  Future<void> initialize(Map<String, dynamic> config);

  /// Cleanup when plugin is unloaded.
  Future<void> dispose();
}

/// Plugin types supported by DocLingo.
enum PluginType {
  ocr,
  aiProvider,
  translator,
  exporter,
  importer,
  postProcessor,
  qa,
}

/// Plugin Manager - manages all registered plugins.
class PluginManager {
  final Logger _logger = Logger(printer: PrettyPrinter(methodCount: 0));
  final Map<String, DocLingoPlugin> _plugins = {};

  /// Register a plugin.
  void register(DocLingoPlugin plugin) {
    _plugins[plugin.id] = plugin;
    _logger.i('Registered plugin: ${plugin.name} (${plugin.type.name})');
  }

  /// Unregister a plugin.
  void unregister(String pluginId) {
    final plugin = _plugins.remove(pluginId);
    if (plugin != null) {
      plugin.dispose();
      _logger.i('Unregistered plugin: ${plugin.name}');
    }
  }

  /// Get a plugin by ID.
  DocLingoPlugin? getPlugin(String id) => _plugins[id];

  /// Get all plugins of a specific type.
  List<DocLingoPlugin> getPluginsByType(PluginType type) {
    return _plugins.values.where((p) => p.type == type).toList();
  }

  /// Get all registered plugins.
  List<DocLingoPlugin> get allPlugins => _plugins.values.toList();

  /// Initialize all plugins.
  Future<void> initializeAll(Map<String, dynamic> config) async {
    for (final plugin in _plugins.values) {
      try {
        await plugin.initialize(config);
        _logger.i('Initialized plugin: ${plugin.name}');
      } catch (e) {
        _logger.e('Failed to initialize plugin ${plugin.name}: $e');
      }
    }
  }

  /// Dispose all plugins.
  Future<void> disposeAll() async {
    for (final plugin in _plugins.values) {
      try {
        await plugin.dispose();
      } catch (e) {
        _logger.e('Failed to dispose plugin ${plugin.name}: $e');
      }
    }
    _plugins.clear();
  }

  /// Get plugin statistics.
  Map<String, dynamic> getStats() {
    final byType = <String, int>{};
    for (final plugin in _plugins.values) {
      byType[plugin.type.name] = (byType[plugin.type.name] ?? 0) + 1;
    }

    return {
      'totalPlugins': _plugins.length,
      'byType': byType,
    };
  }
}
