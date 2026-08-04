import '../entities/document_element.dart';

/// Direction of an edge in the reading graph.
enum EdgeType {
  readBefore, // A is read before B
  speaker, // A is the speaker of B (balloon → character)
  contained, // A contains B (panel → balloon)
  dependsOn, // B's translation depends on A's context
}

/// Edge in the reading graph (spec §23).
class ReadingEdge {
  final int from;
  final int to;
  final EdgeType type;
  final double confidence;

  const ReadingEdge({
    required this.from,
    required this.to,
    required this.type,
    this.confidence = 1.0,
  });
}

/// Reading Graph — replaces the flat array of reading order.
///
/// Spec §5 (Volume I) & §23 (Volume II): reading order must be a graph,
/// not a coordinate-sorted array. Panels → balloons → text regions →
/// characters are linked by semantic edges.
class ReadingGraph {
  final Map<int, List<ReadingEdge>> _edges = {};

  void addEdge(ReadingEdge edge) {
    _edges.putIfAbsent(edge.from, () => []).add(edge);
  }

  List<ReadingEdge> edgesFrom(int id) => _edges[id] ?? const [];

  List<ReadingEdge> edgesTo(int id) {
    final result = <ReadingEdge>[];
    for (final edges in _edges.values) {
      for (final e in edges) {
        if (e.to == id) result.add(e);
      }
    }
    return result;
  }

  bool get isEmpty => _edges.isEmpty;

  /// All nodes participating in the graph (both edge endpoints).
  Set<int> get _allNodes {
    final nodes = <int>{};
    for (final entry in _edges.entries) {
      nodes.add(entry.key);
      for (final edge in entry.value) {
        nodes.add(edge.to);
      }
    }
    return nodes;
  }

  /// Kahn's topological sort over `readBefore` edges.
  /// Unconnected nodes follow in ascending order.
  List<int> get orderedIds {
    final nodes = _allNodes;
    if (nodes.isEmpty) return const [];

    final inDegree = <int, int>{for (final n in nodes) n: 0};
    final adjacency = <int, List<int>>{for (final n in nodes) n: []};

    for (final entry in _edges.entries) {
      for (final edge in entry.value) {
        if (edge.type != EdgeType.readBefore) continue;
        if (edge.from == edge.to) continue;
        adjacency[edge.from]!.add(edge.to);
        inDegree[edge.to] = inDegree[edge.to]! + 1;
      }
    }

    // Stable order: process smallest id first.
    final queue = <int>[
      for (final n in nodes)
        if (inDegree[n] == 0) n,
    ]..sort();

    final result = <int>[];
    final visited = <int>{};

    while (queue.isNotEmpty) {
      final node = queue.removeAt(0);
      if (!visited.add(node)) continue;
      result.add(node);

      for (final next in adjacency[node]!) {
        inDegree[next] = inDegree[next]! - 1;
        if (inDegree[next] == 0 && !visited.contains(next)) {
          queue.add(next);
          queue.sort();
        }
      }
    }

    // Any remaining nodes (cycles) appended in stable order.
    final remaining = nodes.difference(visited).toList()..sort();
    result.addAll(remaining);
    return result;
  }
}

/// Character Association Engine (spec §18).
///
/// Links speech balloons to their most likely speaker using:
/// - Tail direction / tip proximity
/// - Nearest face/body bbox
/// - Distance weighting
class CharacterAssociationEngine {
  /// Associate balloons with characters.
  /// [balloons]: balloon bboxes; [characters]: character bboxes.
  /// Returns a map balloonIndex → characterIndex, plus per-pair confidence.
  Map<int, ({int characterIndex, double confidence})> associate({
    required List<BoundingBox> balloons,
    required List<BoundingBox> characters,
    double maxDistanceFactor = 4.0,
  }) {
    final result = <int, ({int characterIndex, double confidence})>{};

    for (int bi = 0; bi < balloons.length; bi++) {
      final balloon = balloons[bi];
      final bcx = balloon.left + balloon.width / 2;
      final bcy = balloon.top + balloon.height / 2;

      double? bestScore;
      int? bestChar;
      for (int ci = 0; ci < characters.length; ci++) {
        final char = characters[ci];
        final ccx = char.left + char.width / 2;
        final ccy = char.top + char.height / 2;
        final dx = ccx - bcx;
        final dy = ccy - bcy;
        final dist = (dx * dx + dy * dy).sqrt();

        // Normalize by balloon size so big balloons tolerate longer tails.
        final normalized = dist / (balloon.width + balloon.height + 1);
        if (normalized > maxDistanceFactor) continue;

        final score = 1.0 - (normalized / maxDistanceFactor);
        if (bestScore == null || score > bestScore) {
          bestScore = score;
          bestChar = ci;
        }
      }

      if (bestChar != null && bestScore != null) {
        result[bi] = (characterIndex: bestChar, confidence: bestScore);
      }
    }

    return result;
  }
}

extension _Sqrt on double {
  double sqrt() => _sqrt(this);
}

double _sqrt(double v) {
  if (v <= 0) return 0;
  var x = v / 2;
  for (int i = 0; i < 32; i++) {
    x = (x + v / x) / 2;
  }
  return x;
}
