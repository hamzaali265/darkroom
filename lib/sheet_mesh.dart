import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import 'darkroom.dart';
import 'physics.dart';

/// Where a point on a sheet ends up, and how much light it catches.
typedef Vertex = ({double x, double y, double shade});

int _grey(double s) {
  final v = (clamp01(s) * 255).round();
  return 0xFF000000 | v << 16 | v << 8 | v;
}

final _identity = Matrix4.identity().storage;

Paint _textured(ui.Image image) => Paint()
  ..isAntiAlias = true
  ..shader = ui.ImageShader(
    image,
    TileMode.clamp,
    TileMode.clamp,
    _identity,
    filterQuality: FilterQuality.medium,
  );

/// Draws [image] over a grid whose vertices are moved by [place].
void drawSheet(
  Canvas canvas,
  ui.Image image,
  Vertex Function(double u, double v) place, {
  int cols = 14,
  int rows = 10,
}) {
  final n = (cols + 1) * (rows + 1);
  final xy = Float32List(n * 2);
  final uv = Float32List(n * 2);
  final color = Int32List(n);
  final index = Uint16List(cols * rows * 6);
  var k = 0;
  for (var r = 0; r <= rows; r++) {
    for (var c = 0; c <= cols; c++, k++) {
      final u = c / cols, v = r / rows;
      final p = place(u, v);
      xy[k * 2] = p.x;
      xy[k * 2 + 1] = p.y;
      uv[k * 2] = u * image.width;
      uv[k * 2 + 1] = v * image.height;
      color[k] = _grey(p.shade);
    }
  }
  var i = 0;
  for (var r = 0; r < rows; r++) {
    for (var c = 0; c < cols; c++) {
      final a = r * (cols + 1) + c, b = a + cols + 1;
      index
        ..[i++] = a
        ..[i++] = a + 1
        ..[i++] = b
        ..[i++] = a + 1
        ..[i++] = b + 1
        ..[i++] = b;
    }
  }
  final mesh = ui.Vertices.raw(
    ui.VertexMode.triangles,
    xy,
    textureCoordinates: uv,
    colors: color,
    indices: index,
  );
  canvas.drawVertices(mesh, BlendMode.modulate, _textured(image));
  mesh.dispose();
}

/// A leaf part-way through a turn.
///
/// The leaf is treated as a developable strip: each step out from the spine
/// adds a short segment at its own angle, so it bows without stretching. It is
/// then projected from a camera above the middle of the screen, which is what
/// makes the free edge swell as it comes up towards the viewer.
class LeafMesh {
  LeafMesh(this.leaf, this.page, this.eye) {
    final angle = math.pi * leaf.turn.value;
    final arc = math.sin(angle);
    for (var r = 0; r <= rows; r++) {
      final v = r / rows;
      var x = 0.0, z = 0.0;
      for (var c = 0; c <= cols; c++) {
        final u = c / cols;
        final a =
            (angle +
                    leaf.bend.value * (u - 0.45) * 1.7 +
                    leaf.twist * (v - 0.5) * arc * (0.35 + u))
                .clamp(0.0, math.pi);
        if (c > 0) {
          x += math.cos(a) * page.width / cols;
          z += math.sin(a) * page.width / cols;
        }
        final s = depth / (depth - z);
        final k = r * (cols + 1) + c;
        _x[k] = eye.dx + (page.left + x - eye.dx) * s;
        _y[k] = eye.dy + (page.top + v * page.height - eye.dy) * s;
        // Light from the upper left, above the page.
        final facing = math.cos(a) * 0.93 + math.sin(a) * 0.30;
        _shade[k] = 0.5 + 0.5 * facing.abs().clamp(0.0, 1.0);
        if (c == cols && r == rows ~/ 2) reach = page.left + x;
      }
    }
  }

  static const cols = 24, rows = 8;
  static const depth = 1500.0;

  final Leaf leaf;
  final Rect page;
  final Offset eye;

  /// Where the free edge hangs over the spread.
  double reach = 0;

  final _x = Float32List((cols + 1) * (rows + 1));
  final _y = Float32List((cols + 1) * (rows + 1));
  final _shade = Float32List((cols + 1) * (rows + 1));

  bool _frontAt(int c) {
    // Sign of the projected quad: positive while we still see its face.
    final a = (rows ~/ 2) * (cols + 1) + c, b = a + cols + 1;
    final ax = _x[a + 1] - _x[a], ay = _y[a + 1] - _y[a];
    final bx = _x[b] - _x[a], by = _y[b] - _y[a];
    return ax * by - ay * bx >= 0;
  }

  void paint(Canvas canvas, ui.Image front, ui.Image back) {
    // Spine to edge is back-to-front for a leaf that lifts by its edge, so
    // drawing runs of like-facing columns in order needs no depth buffer.
    var start = 0;
    while (start < cols) {
      final face = _frontAt(start);
      var end = start + 1;
      while (end < cols && _frontAt(end) == face) {
        end++;
      }
      _run(canvas, face ? front : back, start, end, face);
      start = end;
    }
  }

  void _run(Canvas canvas, ui.Image image, int from, int to, bool face) {
    final w = to - from + 1;
    final xy = Float32List(w * (rows + 1) * 2);
    final uv = Float32List(w * (rows + 1) * 2);
    final color = Int32List(w * (rows + 1));
    final index = Uint16List((w - 1) * rows * 6);
    var k = 0, i = 0;
    for (var r = 0; r <= rows; r++) {
      for (var c = from; c <= to; c++, k++) {
        final src = r * (cols + 1) + c;
        final u = c / cols;
        xy[k * 2] = _x[src];
        xy[k * 2 + 1] = _y[src];
        uv[k * 2] = (face ? u : 1 - u) * image.width;
        uv[k * 2 + 1] = r / rows * image.height;
        color[k] = _grey(_shade[src] * (face ? 1 : 0.93));
      }
    }
    for (var r = 0; r < rows; r++) {
      for (var c = 0; c < w - 1; c++) {
        final a = r * w + c, b = a + w;
        index
          ..[i++] = a
          ..[i++] = a + 1
          ..[i++] = b
          ..[i++] = a + 1
          ..[i++] = b + 1
          ..[i++] = b;
      }
    }
    final mesh = ui.Vertices.raw(
      ui.VertexMode.triangles,
      xy,
      textureCoordinates: uv,
      colors: color,
      indices: index,
    );
    canvas.drawVertices(mesh, BlendMode.modulate, _textured(image));
    mesh.dispose();
  }
}
