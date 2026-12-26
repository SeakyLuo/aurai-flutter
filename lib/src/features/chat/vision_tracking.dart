import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';
import 'package:camera/camera.dart';
import 'package:image/image.dart' as image;

class CameraSample {
  CameraSample(this.raw, this.rotation, this.mirror, this.aspect);
  final double aspect;
  late final double _scale =
      aspect /
      (rotation % 180 == 0 ? raw.width / raw.height : raw.height / raw.width);
  final CameraImage raw;
  final int rotation;
  final bool mirror;

  // Convert model coordinates back into the camera buffer, including selfie mirroring.
  (int, int) pixel(double x, double y) {
    if (_scale < 1) {
      x = .5 + (x - .5) * _scale;
    } else {
      y = .5 + (y - .5) / _scale;
    }
    if (mirror) x = 1 - x;
    final (u, v) = switch (rotation) {
      90 => (y, 1 - x),
      180 => (1 - x, 1 - y),
      270 => (1 - y, x),
      _ => (x, y),
    };
    return ((u * raw.width).floor(), (v * raw.height).floor());
  }

  Uint8List luma() {
    final plane = raw.planes.first;
    final values = Uint8List(96 * 96);
    final bgra = raw.format.group == ImageFormatGroup.bgra8888;
    for (int i = 0; i < values.length; i++) {
      final (x, y) = pixel((i % 96 + .5) / 96, (i ~/ 96 + .5) / 96);
      values[i] = plane.bytes[y * plane.bytesPerRow + (bgra ? x * 4 + 1 : x)];
    }
    return values;
  }
}

typedef CameraPicture = ({
  CameraSample sample,
  Uint8List? overlay,
  int width,
  int height,
});

Uint8List cameraJpeg(CameraPicture picture) {
  final (:sample, :overlay, :width, :height) = picture;
  final raw = sample.raw;
  final planes = raw.planes;
  final output = image.Image(width: width, height: height);
  int chroma(Plane p, int x, int y) =>
      p.bytes[(y ~/ 2) * p.bytesPerRow + (x ~/ 2) * p.bytesPerPixel!] - 128;
  for (int row = 0; row < height; row++) {
    for (int col = 0; col < width; col++) {
      final (x, y) = sample.pixel((col + .5) / width, (row + .5) / height);
      final first = planes.first;
      final offset = y * first.bytesPerRow;
      if (raw.format.group == ImageFormatGroup.bgra8888) {
        final i = offset + x * 4;
        output.setPixelRgb(
          col,
          row,
          first.bytes[i + 2],
          first.bytes[i + 1],
          first.bytes[i],
        );
      } else {
        final light = 1.164 * (first.bytes[offset + x] - 16);
        final u = chroma(planes[1], x, y), v = chroma(planes[2], x, y);
        output.setPixelRgb(
          col,
          row,
          (light + 1.596 * v).clamp(0, 255),
          (light - .392 * u - .813 * v).clamp(0, 255),
          (light + 2.017 * u).clamp(0, 255),
        );
      }
    }
  }
  if (overlay != null) {
    // Flutter rawRgba is premultiplied. Composite after crop and selfie mirroring.
    var i = 0;
    for (final pixel in output) {
      final alpha = overlay[i + 3];
      if (alpha != 0) {
        final keep = (255 - alpha) / 255;
        pixel.setRgb(
          overlay[i] + pixel.r * keep,
          overlay[i + 1] + pixel.g * keep,
          overlay[i + 2] + pixel.b * keep,
        );
      }
      i += 4;
    }
  }
  return image.encodeJpg(output, quality: overlay == null ? 65 : 82);
}

class TrackedPatch {
  TrackedPatch(this.point, this.reference);
  Offset point;
  final Uint8List reference;
  // Match a small patch against the original frame to avoid cumulative drift.
  late final int ox = (point.dx * 95).round().clamp(5, 90);
  late final int oy = (point.dy * 95).round().clamp(5, 90);
  int _misses = 0;

  // Follow motion that happened while the model was processing its snapshot.
  bool locate(List<Uint8List> frames, Uint8List current) {
    for (final frame in frames) {
      if (!track(frame)) break;
    }
    _misses = 0;
    return _follow(current, radius: 16);
  }

  bool track(Uint8List current) {
    if (_follow(current, radius: 5 + _misses * 2)) {
      _misses = 0;
      return true;
    }
    return ++_misses <= 3;
  }

  bool _follow(Uint8List current, {required int radius}) {
    final x = (point.dx * 95).round(), y = (point.dy * 95).round();

    var best = 22 * 121;
    Offset? target;
    for (int j = math.max(5, y - radius); j <= math.min(90, y + radius); j++) {
      for (
        int i = math.max(5, x - radius);
        i <= math.min(90, x + radius);
        i++
      ) {
        int score = ((i - x).abs() + (j - y).abs()) * 28;
        // Compensate for exposure changes without accepting arbitrary scene cuts.
        var shift = 0;
        for (int dy = -4; dy <= 4; dy += 4) {
          for (int dx = -4; dx <= 4; dx += 4) {
            shift +=
                reference[(oy + dy) * 96 + ox + dx] -
                current[(j + dy) * 96 + i + dx];
          }
        }
        shift = (shift ~/ 9).clamp(-24, 24);
        for (int dy = -5; dy <= 5 && score < best; dy++) {
          final a = (oy + dy) * 96 + ox, b = (j + dy) * 96 + i;
          for (int dx = -5; dx <= 5; dx++) {
            score += (reference[a + dx] - current[b + dx] - shift).abs();
          }
        }
        if (score < best) {
          best = score;
          target = Offset(i / 95, j / 95);
        }
      }
    }
    if (target == null) return false;
    point = target;
    return true;
  }
}
