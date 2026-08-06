import 'package:image/image.dart' as img;
import '../../../document_import/domain/services/edge_aware_inpainter.dart';
import '../../../document_import/domain/services/character_protector.dart';

/// AI Reconstruction Engine (Vol VI).
class AIReconstructionEngine {
  static Future<img.Image> inpaintWithAi({
    required img.Image image,
    required List<ProtectionMask> protectionMasks,
    List<InpaintRegion> textRegions = const [],
  }) async {
    final working = img.Image.from(image);
    const inpainter = EdgeAwareInpainter();

    for (final region in textRegions) {
      final protected = protectionMasks.any(
        (m) => m.isProtected(region.left, region.top),
      );
      if (protected) continue;

      inpainter.inpaint(
        working,
        InpaintRegion(region.left, region.top, region.right, region.bottom),
      );
    }
    return working;
  }
}
