import 'text_render_engine.dart';
import 'canvas_render_engine.dart';
import 'pixel_render_engine.dart';

/// Selection strategy for manga rendering engines.
///
/// Uses [CanvasRenderEngine] (dart:ui shaping with NotoSansArabic font) as
/// the default for production app rendering, and [PixelRenderEngine] as a
/// fallback for headless/test environments where a GPU isn't running.
abstract final class MangaRenderEngineFactory {
  static TextRenderEngine? _overrideEngine;

  /// Override the engine (e.g. in unit tests to enforce PixelRenderEngine).
  static void setOverride(TextRenderEngine? engine) {
    _overrideEngine = engine;
  }

  /// Get the active engine for the current runtime.
  static TextRenderEngine get engine {
    if (_overrideEngine != null) return _overrideEngine!;
    return const CanvasRenderEngine();
  }
}
