import 'package:flutter_test/flutter_test.dart';
import 'package:holkimanyus/features/document_import/domain/services/manga_region_classifier.dart';
import 'package:holkimanyus/features/document_import/domain/services/smart_text_fitter.dart';
import 'package:holkimanyus/features/document_import/domain/services/reading_graph.dart';

void main() {
  const classifier = MangaRegionClassifier();

  group('MangaRegionClassifier', () {
    test('SFX detection: all-caps short tokens', () {
      final kind = classifier.classify(const RegionFeatures(
        width: 80, height: 40, area: 3200, aspectRatio: 2.0, solidity: 1.0,
        text: 'BOOM', confidence: 0.9,
      ));
      expect(kind, MangaRegionKind.sfx);
    });

    test('SFX detection: katakana', () {
      final kind = classifier.classify(const RegionFeatures(
        width: 60, height: 60, area: 3600, aspectRatio: 1.0, solidity: 1.0,
        text: 'ドドド', confidence: 0.9,
      ));
      expect(kind, MangaRegionKind.sfx);
    });

    test('Dialogue: normal sentence is speech balloon', () {
      final kind = classifier.classify(const RegionFeatures(
        width: 200, height: 60, area: 12000, aspectRatio: 3.3, solidity: 1.0,
        text: 'I will defeat you all!', confidence: 0.95,
      ));
      expect(kind, MangaRegionKind.speechBalloon);
    });

    test('Long wide text is narration box', () {
      final kind = classifier.classify(const RegionFeatures(
        width: 400, height: 40, area: 16000, aspectRatio: 10.0, solidity: 1.0,
        text: 'Meanwhile, in the distant kingdom of Eldoria, the ancient prophecy began to unfold.',
        confidence: 0.9,
      ));
      expect(kind, MangaRegionKind.narrationBox);
    });

    test('Short name tag', () {
      final kind = classifier.classify(const RegionFeatures(
        width: 50, height: 30, area: 1500, aspectRatio: 1.67, solidity: 1.0,
        text: 'Mike', confidence: 0.8,
      ));
      expect(kind, MangaRegionKind.name);
    });
  });

  group('SmartTextFitter', () {
    test('fits text and wraps into multiple lines', () {
      final fit = SmartTextFitter.fit(
        text: 'This is a very long dialogue line that should wrap',
        maxWidth: 150,
        maxHeight: 100,
      );
      expect(fit.lines.length, greaterThan(1));
      expect(fit.fits, isTrue);
      expect(fit.fontSize, greaterThan(0));
    });

    test('reduces font size to fit', () {
      final fit = SmartTextFitter.fit(
        text: 'AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA',
        maxWidth: 100,
        maxHeight: 50,
      );
      expect(fit.fontSize, lessThan(24.0));
    });

    test('CJK text wraps per character', () {
      final lines = SmartTextFitter.wrapText(
        '日本語のテキストです',
        maxWidth: 60,
        fontSize: 14,
      );
      expect(lines.length, greaterThan(1));
    });

    test('empty text fits trivially', () {
      final fit = SmartTextFitter.fit(text: '', maxWidth: 100, maxHeight: 100);
      expect(fit.fits, isTrue);
    });
  });

  group('ReadingGraph', () {
    test('orders nodes by readBefore edges', () {
      final g = ReadingGraph();
      g.addEdge(const ReadingEdge(from: 1, to: 2, type: EdgeType.readBefore));
      g.addEdge(const ReadingEdge(from: 2, to: 3, type: EdgeType.readBefore));
      g.addEdge(const ReadingEdge(from: 10, to: 1, type: EdgeType.readBefore));
      final ids = g.orderedIds;
      expect(ids.indexOf(10), lessThan(ids.indexOf(1)));
      expect(ids.indexOf(1), lessThan(ids.indexOf(2)));
      expect(ids.indexOf(2), lessThan(ids.indexOf(3)));
    });

    test('speaker edges do not affect order', () {
      final g = ReadingGraph();
      g.addEdge(const ReadingEdge(from: 0, to: 5, type: EdgeType.speaker));
      final ids = g.orderedIds;
      expect(ids, containsAll([0, 5]));
    });
  });
}
