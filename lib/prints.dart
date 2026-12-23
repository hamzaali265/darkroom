import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';

import 'darkroom.dart';
import 'physics.dart';
import 'roll.dart';

abstract final class Ink {
  static const enamel = Color(0xFFE7ECEA);
  static const cobalt = Color(0xFF23489C);
  static const tape = Color(0xFFDCCB9B);
  static const marker = Color(0xFF22242B);
  static const graphite = Color(0xFF2C2B36);
  static const cloth = Color(0xFF1E4D40);
  static const photoPaper = Color(0xFFF3F2EE);
  static const filmBase = Color(0xFFFA9E61);

  /// Sugar paper, as sold in mixed packs for scrapbooks.
  static const sugar = [
    Color(0xFFD69CA0),
    Color(0xFF8FB4AE),
    Color(0xFFDDBD74),
    Color(0xFFA6A0C6),
    Color(0xFF9FB37D),
    Color(0xFFDB9170),
    Color(0xFF8CA9C8),
  ];
}

/// Orange-masked colour negative: the same curve as in develop.frag.
const _negative = ColorFilter.matrix([
  -0.82, 0, 0, 0, 0.98 * 255, //
  0, -0.55, 0, 0, 0.62 * 255, //
  0, 0, -0.34, 0, 0.38 * 255, //
  0, 0, 0, 1, 0,
]);

void drawText(
  Canvas canvas,
  String text,
  Offset at, {
  required String family,
  required double size,
  required Color color,
  double spacing = 0,
  bool centered = true,
}) {
  final p = TextPainter(
    text: TextSpan(
      text: text,
      style: TextStyle(
        fontFamily: family,
        fontSize: size,
        color: color,
        letterSpacing: spacing,
        height: 1,
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  p.paint(canvas, centered ? at - Offset(p.width / 2, p.height / 2) : at);
  p.dispose();
}

/// Every flat thing in the room, drawn once and kept as a texture so that it
/// can be bent, curled and lit as a mesh.
class Prints {
  Prints._(this.photos, this.developer, this._benchProgram, this.density);

  final List<ui.Image> photos;
  final ui.FragmentShader developer;
  final ui.FragmentProgram _benchProgram;
  final double density;

  final _cache = <String, ui.Image>{};
  final _pages = <int, (int, bool, ui.Image)>{};

  static Future<Prints> load(double density) async {
    final programs = await Future.wait([
      ui.FragmentProgram.fromAsset('shaders/develop.frag'),
      ui.FragmentProgram.fromAsset('shaders/bench.frag'),
    ]);
    final photos = await Future.wait([
      for (final e in allExposures)
        rootBundle
            .load(e.asset)
            .then((d) => ui.instantiateImageCodec(d.buffer.asUint8List()))
            .then((c) => c.getNextFrame())
            .then((f) => f.image),
    ]);
    return Prints._(photos, programs[0].fragmentShader(), programs[1], density);
  }

  ui.Image _bake(Size size, void Function(Canvas) draw, [double? density]) {
    final d = density ?? this.density;
    final recorder = ui.PictureRecorder();
    draw(Canvas(recorder)..scale(d));
    final picture = recorder.endRecording();
    final image = picture.toImageSync(
      (size.width * d).ceil(),
      (size.height * d).ceil(),
    );
    picture.dispose();
    return image;
  }

  ui.Image _once(String key, ui.Image Function() make) =>
      _cache[key] ??= make();

  void _photo(Canvas c, int i, Rect to, {bool negative = false}) {
    final img = photos[i];
    c.drawImageRect(
      img,
      Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
      to,
      Paint()
        ..filterQuality = FilterQuality.medium
        ..colorFilter = negative ? _negative : null,
    );
  }

  ui.Image bench(Size size) => _once('bench${size.height}', () {
    final shader = _benchProgram.fragmentShader()
      ..setFloat(0, size.width)
      ..setFloat(1, size.height);
    return _bake(
      size,
      (c) => c.drawRect(Offset.zero & size, Paint()..shader = shader),
      math.min(density, 2),
    );
  });

  // ---------------------------------------------------------------- film

  static const tileW = Dim.pitch + 0.8;

  ui.Image filmTile(int i, {required bool cut}) =>
      _once('film$i$cut', () => _film(i, cut));

  ui.Image get leader => _once('leader', () => _film(-1, false));

  ui.Image _film(int i, bool cut) =>
      _bake(const Size(tileW, Dim.filmHeight), (c) {
        const h = Dim.filmHeight;
        c.saveLayer(null, Paint());
        c.drawRect(
          const Rect.fromLTWH(0, 0, tileW, h),
          Paint()..color = i < 0 ? const Color(0xFF5A2413) : Ink.filmBase,
        );
        final frame = Rect.fromLTWH(
          (Dim.pitch - Dim.frameW) / 2,
          (h - Dim.frameH) / 2,
          Dim.frameW,
          Dim.frameH,
        );
        final clear = Paint()..blendMode = BlendMode.clear;
        if (cut) {
          c.drawRect(frame.inflate(3), clear);
        } else if (i >= 0) {
          _photo(c, i, frame, negative: true);
        }
        for (var k = 0; k < 8; k++) {
          for (final y in const [11.5, h - 11.5 - 12.5]) {
            c.drawRRect(
              RRect.fromRectAndRadius(
                Rect.fromLTWH(k * 25 + 7.5, y, 10, 12.5),
                const Radius.circular(2.6),
              ),
              clear,
            );
          }
        }
        if (i >= 0) {
          void edge(String s, double x, double y) => drawText(
            c,
            s,
            Offset(x, y),
            family: 'FilmEdge',
            size: 9,
            color: const Color(0xFF5B1E0A),
            spacing: 0.6,
          );
          edge('${i + 1}', 100, 5.6);
          edge('DARKROOM 400', 37, 5.6);
          edge('${i + 1}A', 187, h - 5.2);
        }
        c.restore();
      });

  ui.Image negative(int i) => _once(
    'neg$i',
    () => _bake(const Size(Dim.printW, Dim.printH), (c) {
      const all = Rect.fromLTWH(0, 0, Dim.printW, Dim.printH);
      c.drawRect(all, Paint()..color = Ink.filmBase);
      _photo(c, i, all.deflate(Dim.printInset), negative: true);
    }),
  );

  ui.Image print(int i) => _once(
    'print$i',
    () => _bake(const Size(Dim.printW, Dim.printH), (c) {
      const all = Rect.fromLTWH(0, 0, Dim.printW, Dim.printH);
      c.drawRect(all, Paint()..color = Ink.photoPaper);
      _photo(c, i, all.deflate(Dim.printInset));
    }),
  );

  // ---------------------------------------------------------------- book

  static const cover = Size(Dim.pageW + 6, Dim.pageH + 12);

  ui.Image get coverFront => _once(
    'cover',
    () => _bake(cover, (c) {
      final all = Offset.zero & cover;
      c.drawRect(all, Paint()..color = Ink.cloth);
      final warp = Paint()
        ..color = const Color(0x16FFFFFF)
        ..strokeWidth = 0.6;
      final weft = Paint()
        ..color = const Color(0x24000000)
        ..strokeWidth = 0.6;
      for (var x = 0.0; x < cover.width; x += 2) {
        c.drawLine(Offset(x, 0), Offset(x, cover.height), warp);
      }
      for (var y = 0.0; y < cover.height; y += 2) {
        c.drawLine(Offset(0, y), Offset(cover.width, y), weft);
      }
      // The hinge crease and a worn leading edge.
      c.drawRect(
        const Rect.fromLTWH(20, 0, 7, 700),
        Paint()
          ..shader = ui.Gradient.linear(
            const Offset(20, 0),
            const Offset(27, 0),
            const [Color(0x55000000), Color(0x22FFFFFF)],
          ),
      );
      c.drawRect(
        all.deflate(0.8),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..color = const Color(0x30FFFFFF),
      );
      final label = Rect.fromCenter(
        center: Offset(cover.width / 2 + 8, 35),
        width: 164,
        height: 42,
      );
      c.drawRect(
        label.shift(const Offset(0, 1)),
        Paint()..color = const Color(0x40000000),
      );
      c.drawRect(label, Paint()..color = Ink.photoPaper);
      drawText(
        c,
        'Scrapbook',
        label.center + const Offset(0, 1),
        family: 'Pencil',
        size: 36,
        color: Ink.graphite,
      );
    }),
  );

  ui.Image get coverBack => _once(
    'coverBack',
    () => _bake(cover, (c) {
      c.drawRect(Offset.zero & cover, Paint()..color = Ink.cloth);
      _paper(
        c,
        const Rect.fromLTWH(6, 6, Dim.pageW, Dim.pageH),
        Ink.sugar[2],
        90,
        gutterRight: true,
      );
    }),
  );

  /// [i] is the page number; the back of the leaf that carries page [i].
  ui.Image leafBack(int i) => _once(
    'back$i',
    () => _bake(const Size(Dim.pageW, Dim.pageH), (c) {
      _paper(
        c,
        const Rect.fromLTWH(0, 0, Dim.pageW, Dim.pageH),
        Ink.sugar[i % Ink.sugar.length],
        50 + i,
        gutterRight: true,
      );
    }, 2),
  );

  void _paper(
    Canvas c,
    Rect r,
    Color color,
    int seed, {
    bool gutterRight = false,
  }) {
    c.save();
    c.clipRect(r);
    c.drawRect(r, Paint()..color = color);
    final rng = math.Random(seed);
    final fibre = Paint()
      ..strokeWidth = 0.55
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 900; i++) {
      final a = rng.nextDouble() * math.pi * 2;
      final p = Offset(
        r.left + rng.nextDouble() * r.width,
        r.top + rng.nextDouble() * r.height,
      );
      fibre.color = rng.nextBool()
          ? const Color(0x2EFFFFFF)
          : const Color(0x1F1A1420);
      c.drawLine(
        p,
        p + Offset(math.cos(a), math.sin(a)) * (1.5 + rng.nextDouble() * 5),
        fibre,
      );
    }
    final spine = gutterRight ? r.right : r.left;
    final away = gutterRight ? -1.0 : 1.0;
    c.drawRect(
      r,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(spine, 0),
          Offset(spine + 46 * away, 0),
          const [Color(0x6B120C14), Color(0x1E120C14), Color(0x00120C14)],
          const [0, 0.35, 1],
        ),
    );
    c.restore();
  }

  ui.Image page(int i, AlbumPage page, Placed? fresh) {
    final hit = _pages[i];
    final isFresh = fresh != null;
    if (hit != null && hit.$1 == page.version && hit.$2 == isFresh) {
      return hit.$3;
    }
    final image = _bake(const Size(Dim.pageW, Dim.pageH), (c) {
      _paper(
        c,
        const Rect.fromLTWH(0, 0, Dim.pageW, Dim.pageH),
        Ink.sugar[i % Ink.sugar.length],
        i,
      );
      for (final p in page.prints) {
        final settled = !identical(p, fresh);
        _pasted(c, p);
        if (settled) paintFixings(c, p, 1, 1);
      }
    });
    hit?.$3.dispose();
    _pages[i] = (page.version, isFresh, image);
    return image;
  }

  void _pasted(Canvas c, Placed p) {
    c.save();
    c.translate(p.center.dx, p.center.dy);
    c.rotate(p.rotation);
    final r = Rect.fromCenter(
      center: Offset.zero,
      width: Dim.pasted,
      height: Dim.pasted * Dim.printH / Dim.printW,
    );
    c.drawRect(
      r.shift(const Offset(1, 2)),
      Paint()
        ..color = const Color(0x66150F1A)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.4),
    );
    c.drawRect(r, Paint()..color = Ink.photoPaper);
    _photo(c, p.exposure, r.deflate(Dim.printInset * Dim.pasted / Dim.printW));
    c.restore();
  }

  /// Two strips of tape and a pencilled caption. [tape] and [written] animate
  /// them on just after a print lands.
  void paintFixings(Canvas c, Placed p, double tape, double written) {
    c.save();
    c.translate(p.center.dx, p.center.dy);
    c.rotate(p.rotation);
    const h = Dim.pasted * Dim.printH / Dim.printW;
    for (final side in const [-1.0, 1.0]) {
      final t = clamp01(tape * 2 - (side < 0 ? 0 : 0.8));
      if (t <= 0) continue;
      c.save();
      c.translate(side * (Dim.pasted / 2 - 7), -h / 2 + 7);
      c.rotate(side * math.pi / 4);
      c.scale(1 + (1 - t) * 0.5);
      final strip = Rect.fromCenter(center: Offset.zero, width: 50, height: 16);
      c.drawRect(
        strip.shift(const Offset(0, 1)),
        Paint()..color = Color.fromRGBO(20, 14, 24, 0.2 * t),
      );
      c.drawPath(
        _torn(strip),
        Paint()..color = Ink.tape.withValues(alpha: 0.86 * t),
      );
      c.restore();
    }
    if (written > 0) {
      c.save();
      c.clipRect(Rect.fromLTRB(-170, h / 2, -130 + 260 * written, h / 2 + 50));
      drawText(
        c,
        allExposures[p.exposure].caption,
        const Offset(0, h / 2 + 21),
        family: 'Pencil',
        size: 28,
        color: Ink.graphite,
      );
      c.restore();
    }
    c.restore();
  }
}

Path _torn(Rect r) {
  final path = Path()..moveTo(r.left, r.top);
  path.lineTo(r.right, r.top);
  const n = 5;
  for (var i = 1; i <= n; i++) {
    path.lineTo(r.right + (i.isOdd ? -1.8 : 0.6), r.top + r.height * i / n);
  }
  path.lineTo(r.left, r.bottom);
  for (var i = n - 1; i >= 0; i--) {
    path.lineTo(r.left + (i.isOdd ? 1.6 : -0.6), r.top + r.height * i / n);
  }
  return path..close();
}

/// Marker on masking tape: the only voice the interface has.
void paintLabel(
  Canvas c,
  Offset center,
  double width,
  String text, {
  double opacity = 1,
  double size = 23,
  double lean = -0.012,
}) {
  final h = size * 1.55;
  c.save();
  c.translate(center.dx, center.dy);
  c.rotate(lean);
  final r = Rect.fromCenter(center: Offset.zero, width: width, height: h);
  c.drawRect(
    r.shift(const Offset(0, 1.5)),
    Paint()
      ..color = const Color(0x59000000)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.5),
  );
  c.drawPath(_torn(r), Paint()..color = Ink.tape);
  final crease = Paint()
    ..color = const Color(0x14000000)
    ..strokeWidth = 0.7;
  for (var x = r.left + 9; x < r.right - 4; x += 7.3) {
    c.drawLine(Offset(x, r.top), Offset(x + 1.2, r.bottom), crease);
  }
  drawText(
    c,
    text,
    const Offset(0, 1),
    family: 'Marker',
    size: size,
    color: Ink.marker.withValues(alpha: opacity),
    spacing: 0.3,
  );
  c.restore();
}
