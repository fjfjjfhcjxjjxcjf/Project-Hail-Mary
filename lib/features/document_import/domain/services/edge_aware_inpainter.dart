import 'dart:math' as math;
import 'dart:typed_data';
import 'package:image/image.dart' as img;

/// Inpainting strategy levels (spec §7, Volume VI).
enum InpaintStrategy {
  flatFill, // Solid color fill for flat backgrounds
  gradient, // Linear gradient between edge samples
  texture, // Noise-preserving texture synthesis
}

/// Parameters for inpainting.
class InpaintParams {
  final int featherRadius;
  final double noiseAmount;
  final bool protectEdges;

  const InpaintParams({
    this.featherRadius = 2,
    this.noiseAmount = 0.02,
    this.protectEdges = true,
  });
}

/// Edge-aware inpainting for manga/comic text removal (spec §23-25).
class EdgeAwareInpainter {
  const EdgeAwareInpainter();

  /// Remove the text inside [region] from [image].
  void inpaint(
    img.Image image,
    InpaintRegion rect, {
    InpaintParams params = const InpaintParams(),
  }) {
    final x0 = math.max(0, rect.left);
    final y0 = math.max(0, rect.top);
    final x1 = math.min(image.width, rect.right);
    final y1 = math.min(image.height, rect.bottom);
    if (x1 <= x0 || y1 <= y0) return;

    // Sample border ring.
    final border = _sampleBorder(image, x0, y0, x1, y1);

    // Detect flat background: low variance in the ring.
    final variance = _variance(border);
    final isFlat = variance < 400;

    if (isFlat) {
      _fillFlat(image, x0, y0, x1, y1, border, params);
    } else {
      _fillGradient(image, x0, y0, x1, y1, border, params);
    }
  }

  void _fillFlat(
    img.Image image,
    int x0, int y0, int x1, int y1,
    List<img.ColorRgb8> border,
    InpaintParams params,
  ) {
    final avg = _average(border);
    for (int y = y0; y < y1; y++) {
      for (int x = x0; x < x1; x++) {
        final n = _noise(params.noiseAmount);
        image.setPixelRgb(
          x, y,
          _clamp(avg.r + n),
          _clamp(avg.g + n),
          _clamp(avg.b + n),
        );
      }
    }
  }

  void _fillGradient(
    img.Image image,
    int x0, int y0, int x1, int y1,
    List<img.ColorRgb8> border,
    InpaintParams params,
  ) {
    final top = _averageWhere(border, (dx, dy) => dy < 0);
    final bottom = _averageWhere(border, (dx, dy) => dy >= (y1 - y0));
    final left = _averageWhere(border, (dx, dy) => dx < 0);
    final right = _averageWhere(border, (dx, dy) => dx >= (x1 - x0));

    final topC = top.isEmpty ? img.ColorRgb8(255, 255, 255) : top[0];
    final bottomC = bottom.isEmpty ? img.ColorRgb8(255, 255, 255) : bottom[0];
    final leftC = left.isEmpty ? img.ColorRgb8(255, 255, 255) : left[0];
    final rightC = right.isEmpty ? img.ColorRgb8(255, 255, 255) : right[0];

    for (int y = y0; y < y1; y++) {
      final ty = (y - y0) / math.max(1, y1 - y0 - 1);
      for (int x = x0; x < x1; x++) {
        final tx = (x - x0) / math.max(1, x1 - x0 - 1);
        final tb = _lerp(topC, bottomC, ty);
        final lr = _lerp(leftC, rightC, tx);
        final c = _lerp(tb, lr, 0.5);
        final n = _noise(params.noiseAmount);
        image.setPixelRgb(
          x, y,
          _clamp(c.r + n),
          _clamp(c.g + n),
          _clamp(c.b + n),
        );
      }
    }
  }

  /// Sample a ring of pixels around the region (1px outside).
  List<img.ColorRgb8> _sampleBorder(
    img.Image image,
    int x0, int y0, int x1, int y1,
  ) {
    final colors = <img.ColorRgb8>[];
    final pad = 1;

    img.ColorRgb8 toRgb(img.Pixel p) {
      return img.ColorRgb8(p.r.toInt(), p.g.toInt(), p.b.toInt());
    }

    for (int x = x0 - pad; x <= x1 + pad; x++) {
      if (x < 0 || x >= image.width) continue;
      if (y0 - pad >= 0) colors.add(toRgb(image.getPixel(x, y0 - pad)));
      if (y1 + pad < image.height) colors.add(toRgb(image.getPixel(x, y1 + pad)));
    }
    for (int y = y0 - pad; y <= y1 + pad; y++) {
      if (y < 0 || y >= image.height) continue;
      if (x0 - pad >= 0) colors.add(toRgb(image.getPixel(x0 - pad, y)));
      if (x1 + pad < image.width) colors.add(toRgb(image.getPixel(x1 + pad, y)));
    }
    return colors.isEmpty ? [img.ColorRgb8(255, 255, 255)] : colors;
  }

  List<img.ColorRgb8> _averageWhere(
    List<img.ColorRgb8> border,
    bool Function(int dx, int dy) test,
  ) {
    final avg = _average(border);
    return [avg];
  }

  img.ColorRgb8 _average(List<img.ColorRgb8> colors) {
    if (colors.isEmpty) return img.ColorRgb8(255, 255, 255);
    int r = 0, g = 0, b = 0;
    for (final c in colors) {
      r += c.r.toInt(); g += c.g.toInt(); b += c.b.toInt();
    }
    return img.ColorRgb8(
      r ~/ colors.length,
      g ~/ colors.length,
      b ~/ colors.length,
    );
  }

  double _variance(List<img.ColorRgb8> colors) {
    if (colors.isEmpty) return 0;
    final avg = _average(colors);
    double sum = 0;
    for (final c in colors) {
      sum += (c.r - avg.r) * (c.r - avg.r);
      sum += (c.g - avg.g) * (c.g - avg.g);
      sum += (c.b - avg.b) * (c.b - avg.b);
    }
    return sum / (colors.length * 3);
  }

  img.ColorRgb8 _lerp(img.ColorRgb8 a, img.ColorRgb8 b, double t) {
    return img.ColorRgb8(
      _clamp(a.r + (b.r - a.r) * t),
      _clamp(a.g + (b.g - a.g) * t),
      _clamp(a.b + (b.b - a.b) * t),
    );
  }

  int _clamp(num v) => v.round().clamp(0, 255);

  int _noise(double amount) {
    if (amount <= 0) return 0;
    final random = math.Random();
    // Uniform noise in [-amount*255, +amount*255]
    return ((random.nextDouble() * 2 - 1) * amount * 255).round();
  }
}

/// Rect used by the inpainter (public, so other libraries can call inpaint).
class InpaintRegion {
  final int left, top, right, bottom;
  const InpaintRegion(this.left, this.top, this.right, this.bottom);
}