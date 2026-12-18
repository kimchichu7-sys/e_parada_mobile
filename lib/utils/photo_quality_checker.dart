import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

class PhotoQualityResult {
  const PhotoQualityResult({
    required this.width,
    required this.height,
    required this.averageBrightness,
    required this.overexposedRatio,
    required this.sharpnessScore,
    required this.warnings,
  });

  final int width;
  final int height;
  final double averageBrightness;
  final double overexposedRatio;
  final double sharpnessScore;
  final List<String> warnings;

  bool get isGood => warnings.isEmpty;

  String get summary {
    if (isGood) {
      return 'Good quality ($width×$height) — ready for OCR';
    }
    return '${warnings.join(' • ')} — retake recommended';
  }
}

class PhotoQualityChecker {
  static const int minWidth = 320;
  static const int minHeight = 200;
  static const double minBrightness = 42.0;
  static const double maxBrightness = 235.0;
  static const double maxOverexposedRatio = 0.45;
  static const double minSharpness = 5.0;

  static Future<PhotoQualityResult?> analyzeBytes(Uint8List bytes) async {
    ui.Codec? codec;
    ui.Image? image;
    try {
      codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      image = frame.image;
      final byteData = await image.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      );
      if (byteData == null) return null;
      return analyzeRgba(
        rgba: byteData.buffer.asUint8List(),
        width: image.width,
        height: image.height,
      );
    } catch (_) {
      return null;
    } finally {
      image?.dispose();
      codec?.dispose();
    }
  }

  static PhotoQualityResult analyzeRgba({
    required Uint8List rgba,
    required int width,
    required int height,
  }) {
    final warnings = <String>[];
    if (width < minWidth || height < minHeight) {
      warnings.add('Low resolution ($width×$height)');
    }

    if (width <= 0 || height <= 0 || rgba.length < width * height * 4) {
      return PhotoQualityResult(
        width: width,
        height: height,
        averageBrightness: 0,
        overexposedRatio: 0,
        sharpnessScore: 0,
        warnings: warnings.isEmpty ? const ['Unable to inspect image'] : warnings,
      );
    }

    final step = math.max(1, math.min(width, height) ~/ 120);
    final cols = math.max(1, width ~/ step);
    final rows = math.max(1, height ~/ step);
    final lumaGrid = Float64List(cols * rows);

    double lumaSum = 0;
    int overexposedCount = 0;
    int sampleCount = 0;

    for (var gy = 0; gy < rows; gy++) {
      final y = math.min(height - 1, gy * step);
      for (var gx = 0; gx < cols; gx++) {
        final x = math.min(width - 1, gx * step);
        final offset = (y * width + x) * 4;
        final r = rgba[offset];
        final g = rgba[offset + 1];
        final b = rgba[offset + 2];
        final luma = 0.299 * r + 0.587 * g + 0.114 * b;
        lumaGrid[gy * cols + gx] = luma;
        lumaSum += luma;
        if (luma >= 245.0) {
          overexposedCount++;
        }
        sampleCount++;
      }
    }

    final avgBrightness = sampleCount > 0 ? lumaSum / sampleCount : 0.0;
    final overexposedRatio =
        sampleCount > 0 ? overexposedCount / sampleCount : 0.0;

    double edgeSum = 0;
    int edgeCount = 0;
    if (cols >= 3 && rows >= 3) {
      for (var gy = 1; gy < rows - 1; gy++) {
        for (var gx = 1; gx < cols - 1; gx++) {
          final center = lumaGrid[gy * cols + gx];
          final laplacian = (4 * center -
                  lumaGrid[gy * cols + (gx - 1)] -
                  lumaGrid[gy * cols + (gx + 1)] -
                  lumaGrid[(gy - 1) * cols + gx] -
                  lumaGrid[(gy + 1) * cols + gx])
              .abs();
          edgeSum += laplacian;
          edgeCount++;
        }
      }
    }
    final sharpnessScore = edgeCount > 0 ? edgeSum / edgeCount : 0.0;

    if (avgBrightness < minBrightness) {
      warnings.add('Photo is too dark');
    } else if (avgBrightness > maxBrightness ||
        overexposedRatio > maxOverexposedRatio) {
      warnings.add('Excessive glare / overexposed');
    }

    if (edgeCount > 0 && sharpnessScore < minSharpness) {
      warnings.add('Photo looks blurry or low-contrast');
    }

    return PhotoQualityResult(
      width: width,
      height: height,
      averageBrightness: avgBrightness,
      overexposedRatio: overexposedRatio,
      sharpnessScore: sharpnessScore,
      warnings: warnings,
    );
  }
}
