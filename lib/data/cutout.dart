import 'package:flutter/foundation.dart';
import 'package:google_mlkit_subject_segmentation/google_mlkit_subject_segmentation.dart';
import 'package:image/image.dart' as img;

/// A piece of furniture cut out of its photo.
class Cutout {
  const Cutout(this.png, this.ratio, this.color);
  final Uint8List png;

  /// Height over width.
  final double ratio;

  /// Its average colour as '#rrggbb'.
  final String color;
}

/// Turns the photo upright and to a size that is quick to handle.
Uint8List? upright(Uint8List bytes) {
  final raw = img.decodeImage(bytes);
  if (raw == null) return null;
  final up = img.bakeOrientation(raw), big = up.width > up.height ? up.width : up.height;
  return img.encodeJpg(big > 1280 ? img.copyResize(up, width: up.width * 1280 ~/ big, interpolation: img.Interpolation.average) : up, quality: 90);
}

/// Lifts the main object off its background. Uses the phone's own subject
/// finder, and a simple background remover where that is not available.
Future<Cutout?> cutOut(Uint8List photo, String path) async {
  final finder = SubjectSegmenter(options: SubjectSegmenterOptions(
      enableForegroundBitmap: true, enableForegroundConfidenceMask: false,
      enableMultipleSubjects: SubjectResultOptions(enableConfidenceMask: false, enableSubjectBitmap: false)));
  try {
    final found = await finder.processImage(InputImage.fromFilePath(path)).timeout(const Duration(seconds: 20));
    if (found.foregroundBitmap case final b?) {
      final c = await compute(trimPiece, b);
      if (c != null) return c;
    }
  } catch (e) {
    debugPrint('Subject finder not available: $e');
  } finally {
    finder.close().ignore();
  }
  return compute(plainBackground, photo);
}

/// Crops a see-through picture to what is in it.
Cutout? trimPiece(Uint8List png) {
  final d = img.decodeImage(png);
  if (d == null) return null;
  return _finish(d.numChannels == 4 && d.format == img.Format.uint8 ? d : d.convert(numChannels: 4, format: img.Format.uint8));
}

Cutout? _finish(img.Image p) {
  var x0 = p.width, y0 = p.height, x1 = -1, y1 = -1, r = 0.0, g = 0.0, b = 0.0, n = 0;
  for (final c in p) {
    if (c.a < 128) continue;
    if (c.x < x0) x0 = c.x;
    if (c.x > x1) x1 = c.x;
    if (c.y < y0) y0 = c.y;
    if (c.y > y1) y1 = c.y;
    r += c.r;
    g += c.g;
    b += c.b;
    n++;
  }
  if (x1 - x0 < 24 || y1 - y0 < 24 || n < p.width * p.height * .015) return null;
  final crop = img.copyCrop(p, x: x0, y: y0, width: x1 - x0 + 1, height: y1 - y0 + 1);
  final big = crop.width > crop.height ? crop.width : crop.height;
  final small = big > 720 ? img.copyResize(crop, width: (crop.width * 720 / big).round(), interpolation: img.Interpolation.linear) : crop;
  String two(double v) => (v / n).round().toRadixString(16).padLeft(2, '0');
  return Cutout(img.encodePng(small), crop.height / crop.width, '#${two(r)}${two(g)}${two(b)}');
}

/// Clears whatever runs in from the edges and looks like the edges.
Cutout? plainBackground(Uint8List jpg) {
  final d = img.decodeImage(jpg);
  if (d == null) return null;
  final p = img.copyResize(d, width: d.width > d.height ? 640 : 640 * d.width ~/ d.height).convert(numChannels: 4);
  final w = p.width, h = p.height, gone = Uint8List(w * h), queue = <int>[];
  final px = [for (final c in p) (c.r.toInt() << 16) | (c.g.toInt() << 8) | c.b.toInt()];
  int off(int a, int b) => ((a >> 16) - (b >> 16)).abs() + ((a >> 8 & 255) - (b >> 8 & 255)).abs() + ((a & 255) - (b & 255)).abs();
  void add(int i) {
    if (gone[i] == 0) {
      gone[i] = 1;
      queue.add(i);
    }
  }

  for (var x = 0; x < w; x++) {
    add(x);
    add((h - 1) * w + x);
  }
  for (var y = 0; y < h; y++) {
    add(y * w);
    add(y * w + w - 1);
  }
  for (var q = 0; q < queue.length; q++) {
    final i = queue[q], x = i % w;
    for (final o in [if (x > 0) i - 1, if (x < w - 1) i + 1, if (i >= w) i - w, if (i < w * (h - 1)) i + w]) {
      if (off(px[i], px[o]) < 21) add(o);
    }
  }
  for (final c in p) {
    if (gone[c.y * w + c.x] == 1) c.a = 0;
  }
  return _finish(p);
}

/// A square cut from a photo, for a tile. The numbers are shares of the picture.
Uint8List? cropTile((Uint8List, double, double, double) job) {
  final (bytes, left, top, side) = job;
  final d = img.decodeImage(bytes);
  if (d == null) return null;
  final s = (side * d.width).round().clamp(8, d.width < d.height ? d.width : d.height);
  final c = img.copyCrop(d, x: (left * d.width).round().clamp(0, d.width - s), y: (top * d.height).round().clamp(0, d.height - s), width: s, height: s);
  return img.encodeJpg(img.copyResize(c, width: 512, height: 512, interpolation: img.Interpolation.average), quality: 88);
}

/// The average colour around a point of a photo, given as shares of its size.
String? colourAt((Uint8List, double, double) job) {
  final (bytes, x, y) = job;
  final d = img.decodeImage(bytes);
  if (d == null) return null;
  final cx = (x * d.width).round(), cy = (y * d.height).round(), reach = d.width ~/ 60 + 1;
  var r = 0.0, g = 0.0, b = 0.0, n = 0;
  for (var i = cx - reach; i <= cx + reach; i++) {
    for (var j = cy - reach; j <= cy + reach; j++) {
      if (i < 0 || j < 0 || i >= d.width || j >= d.height) continue;
      final c = d.getPixel(i, j);
      r += c.r;
      g += c.g;
      b += c.b;
      n++;
    }
  }
  if (n == 0) return null;
  String two(double v) => (v / n).round().toRadixString(16).padLeft(2, '0');
  return '#${two(r)}${two(g)}${two(b)}';
}
