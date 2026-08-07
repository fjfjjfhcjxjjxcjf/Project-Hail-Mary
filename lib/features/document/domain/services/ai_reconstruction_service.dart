import '../../../../document_import/domain/models/manga_architecture.dart';
import '../../../../document_import/domain/services/opencv_inpainter.dart';

class AIReconstructionEngine {
  final OpenCVInpainter _inpainter = OpenCVInpainter();
  
  Future<void> reconstruct(String path, List<MangaRegion> regions) async {
    for (final region in regions) {
      await _inpainter.cleanRegion(
        imagePath: path,
        x: region.x,
        y: region.y,
        width: region.width,
        height: region.height,
      );
    }
  }
}
