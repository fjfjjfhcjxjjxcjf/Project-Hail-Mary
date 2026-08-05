import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:holkimanyus/features/document/domain/services/ai_cleaning_engine.dart';

void main() {
  test('AiCleaningEngine cleanAndRestore passes trivial check', () async {
    final image = img.Image(width: 100, height: 100);
    final result = await AiCleaningEngine.cleanAndRestore(image, image);
    expect(result, isNotNull);
  });
}
