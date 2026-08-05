import 'package:image/image.dart' as img;
import '../../document_import/domain/services/edge_aware_inpainter.dart';
import '../../document_import/domain/services/character_protector.dart';

/// AI Reconstruction Engine (Vol VI).
class AIReconstructionEngine {
  static Future<img.Image> inpaintWithAi({
    required img.Image image,
    required List<ProtectionMask> protectionMasks,
    List<({int left, int top, int right, int bottom})> textRegions = const [],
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
        _Rect(region.left, region.top, region.right, region.bottom),
      );
    }
    return working;
  }
}

class _Rect {
  final int left, top, right, bottom;
  const _Rect(this.left, this.top, this.right, this.bottom);
}
