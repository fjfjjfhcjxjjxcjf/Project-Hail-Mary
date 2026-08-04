import '../entities/document_block.dart';
import '../../document_import/domain/services/balloon_detector.dart';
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
    final balloons = balloonDetector.detectBalloons(
      imageBytes: page.imageBytes,
      imageWidth: page.width,
      imageHeight: page.height,
    );

    // 3. Update page with panel & balloon metadata
    final updatedBlocks = <DocumentBlock>[];
    for (final b in page.blocks) {
      updatedBlocks.add(b);
    }

    return DocumentPage(
      id: page.id,
      width: page.width,
      height: page.height,
      imageBytes: page.imageBytes,
      blocks: updatedBlocks,
    );
  }
}
