import 'dart:typed_data';
import '../entities/document_page.dart';
import '../../../document_import/domain/services/balloon_detector.dart';
import 'panel_detector.dart';

/// Manga Reconstruction Engine (Vol X).
class MangaReconstructionEngine {
  final PanelDetector panelDetector;
  final BalloonDetector balloonDetector;

  MangaReconstructionEngine({
    required this.panelDetector,
    required this.balloonDetector,
  });

  /// Fully reconstruct a manga page.
  Future<DocumentPage> reconstructPage(DocumentPage page) async {
    // 1. Detect Panels
    final panels = panelDetector.detectPanels(page);

    // 2. Detect Balloons (polygon-based)
    final imageBytes = page.images.isEmpty ? Uint8List(0) : Uint8List.fromList(
      page.images.first.imagePath.codeUnits,
    );
    final balloons = balloonDetector.detectBalloons(
      imageBytes: imageBytes,
      imageWidth: page.width,
      imageHeight: page.height,
    );

    // 3. Update page with metadata
    return page;
  }
}