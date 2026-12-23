import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import 'darkroom.dart';
import 'physics.dart';
import 'prints.dart';
import 'roll.dart';
import 'sheet_mesh.dart';

/// How the design-unit world sits on a particular screen.
class Fit {
  Fit(Size size)
    : scale = math.min(size.width / Dim.width, size.height / 740),
      screen = size;

  final double scale;
  final Size screen;
  double get height => screen.height / scale;
  double get left => (screen.width / scale - Dim.width) / 2;
  Offset toWorld(Offset p) => p / scale - Offset(left, 0);
}

class ScenePainter extends CustomPainter {
  ScenePainter(this.room, this.prints, {this.finger}) : super(repaint: room);

  final Darkroom room;
  final Prints prints;
  final ValueNotifier<Offset?>? finger;

  static String _said = 'Drag a frame up into the tray.';
  static String _saying = _said;
  static double _since = 0;

  @override
  void paint(Canvas canvas, Size size) {
    final fit = Fit(size);
    final pan = room.cam * room.cameraTravel;
    final view = Rect.fromLTWH(
      -fit.left,
      0,
      size.width / fit.scale,
      fit.height,
    );

    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.scale(fit.scale);
    canvas.translate(fit.left, 0);
    canvas.saveLayer(view, Paint()..colorFilter = _roomLight(room.light));

    canvas.save();
    canvas.translate(0, -pan);
    _bench(canvas, view);
    if (pan < room.tray.bottom + 60) {
      _tray(canvas);
    }
    _lamp(canvas, view.shift(Offset(0, pan)), pan);
    if (pan < room.filmY + 130) {
      _lightTable(canvas, view);
      _film(canvas);
      _faded(canvas, 1 - smoothstep(0.25, 0.7, room.cam), () => _hint(canvas));
    }
    _faded(canvas, smoothstep(0.35, 0.8, room.cam), () {
      paintLabel(
        canvas,
        Offset(Dim.width / 2, room.page.bottom + 54),
        318,
        room.bookHint,
        size: 21,
        lean: 0.009,
      );
    });
    _book(canvas, pan, fit.height);
    canvas.restore();

    _sheet(canvas);
    canvas.save();
    canvas.translate(0, -pan);
    _drops(canvas);
    canvas.restore();

    canvas.restore();

    final f = finger?.value;
    if (f != null) {
      canvas.drawCircle(f, 19, Paint()..color = const Color(0x4DFFFFFF));
      canvas.drawCircle(
        f,
        19,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..color = const Color(0x99FFFFFF),
      );
    }
    canvas.restore();
  }

  void _faded(Canvas c, double opacity, VoidCallback draw) {
    if (opacity <= 0.01) return;
    c.saveLayer(null, Paint()..color = Color.fromRGBO(0, 0, 0, opacity));
    draw();
    c.restore();
  }

  /// Under a safelight there is no hue to see, only how much red comes back.
  /// The offsets push shadows to pure red while highlights lean to orange.
  static ColorFilter _roomLight(double on) {
    const lr = 0.299, lg = 0.587, lb = 0.114;
    const safe = [
      1.05 * lr, 1.05 * lg, 1.05 * lb, 0.0, 10.0, //
      0.44 * lr, 0.44 * lg, 0.44 * lb, 0.0, -36.0, //
      0.24 * lr, 0.24 * lg, 0.24 * lb, 0.0, -23.0, //
      0.0, 0.0, 0.0, 1.0, 0.0,
    ];
    const day = [
      1.0, 0.0, 0.0, 0.0, 0.0, //
      0.0, 1.0, 0.0, 0.0, 0.0, //
      0.0, 0.0, 1.0, 0.0, 0.0, //
      0.0, 0.0, 0.0, 1.0, 0.0,
    ];
    return ColorFilter.matrix([
      for (var i = 0; i < 20; i++) lerp(safe[i], day[i], on),
    ]);
  }

  void _bench(Canvas c, Rect view) {
    final size = Size(view.width, room.height + room.cameraTravel + 40);
    final img = prints.bench(size);
    c.drawImageRect(
      img,
      Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
      Rect.fromLTWH(view.left, 0, size.width, size.height),
      Paint()..filterQuality = FilterQuality.low,
    );
  }

  /// One lamp over the tray. It falls off towards the edges of the room.
  void _lamp(Canvas c, Rect view, double pan) {
    final on = room.light;
    c.drawRect(
      view,
      Paint()
        ..blendMode = BlendMode.multiply
        ..shader = ui.Gradient.radial(
          Offset(Dim.width / 2, pan + room.height * lerp(0.36, 0.42, on)),
          room.height * 0.72,
          [
            const Color(0xFFFFFFFF),
            Color.lerp(const Color(0xFFD2D2D2), const Color(0xFFF2F2F2), on)!,
            Color.lerp(const Color(0xFF848484), const Color(0xFFB4B6BA), on)!,
          ],
          const [0, 0.5, 1],
        ),
    );
  }

  // ---------------------------------------------------------------- tray

  void _tray(Canvas c) {
    final t = room.tray;
    final slosh = room.slosh.value;
    c.save();
    c.translate(t.center.dx, t.center.dy);
    c.transform(
      (Matrix4.identity()
            ..setEntry(3, 2, 0.0007)
            ..rotateY(slosh.dx * 0.028)
            ..rotateX(-slosh.dy * 0.028)
            ..translateByDouble(slosh.dx * 1.6, slosh.dy * 1.6, 0, 1))
          .storage,
    );
    c.translate(-t.center.dx, -t.center.dy);

    final outer = RRect.fromRectAndRadius(t, const Radius.circular(24));
    c.drawRRect(
      outer.shift(const Offset(3, 13)),
      Paint()
        ..color = const Color(0xA6000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 13),
    );
    c.drawRRect(outer, Paint()..color = Ink.cobalt);
    c.drawRRect(
      outer.deflate(1),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..shader = ui.Gradient.linear(
          t.topLeft,
          t.bottomRight,
          const [Color(0x99FFFFFF), Color(0x00FFFFFF), Color(0x50000000)],
          const [0, 0.45, 1],
        ),
    );
    c.drawRRect(
      outer.deflate(5),
      Paint()
        ..shader = ui.Gradient.linear(t.topLeft, t.bottomRight, const [
          Color(0xFFF7FAF9),
          Color(0xFFC9D1D0),
        ]),
    );
    // Walls sloping down to the liquid.
    final bath = room.bath;
    final inner = RRect.fromRectAndRadius(bath, const Radius.circular(13));
    c.drawRRect(
      inner.inflate(5),
      Paint()
        ..shader = ui.Gradient.linear(bath.topLeft, bath.bottomRight, const [
          Color(0xFF8D9999),
          Color(0xFFEFF4F3),
        ])
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
    );
    // Enamel always chips at the corners first.
    final chip = Paint()..color = const Color(0xFF20262B);
    c.drawOval(
      Rect.fromCenter(
        center: t.bottomLeft + const Offset(9, -13),
        width: 6,
        height: 9,
      ),
      chip,
    );
    c.drawOval(
      Rect.fromCenter(
        center: t.topRight + const Offset(-52, 2.5),
        width: 11,
        height: 4,
      ),
      chip,
    );

    c.save();
    c.clipRRect(inner);
    c.translate(bath.left, bath.top);
    c.drawRect(Offset.zero & bath.size, Paint()..shader = _developer(bath));
    c.restore();
    c.drawRRect(
      inner,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = const Color(0x66FFFFFF),
    );
    c.restore();
  }

  ui.FragmentShader _developer(Rect bath) {
    final s = prints.developer;
    final submerged = switch (room.stage) {
      Stage.developing || Stage.ready => true,
      _ => false,
    };
    final drift = Offset(
      math.sin(room.time * 0.7) * 1.6 + room.slosh.value.dx * 5,
      math.cos(room.time * 0.55) * 1.4 + room.slosh.value.dy * 5,
    );
    final at = room.pos.value - bath.topLeft + drift;
    final w = room.sheetWidth.value;
    var i = 0;
    void put(double v) => s.setFloat(i++, v);
    put(bath.width);
    put(bath.height);
    put(room.time);
    put(room.develop);
    put(room.paper);
    put(submerged ? 1 : 0);
    put(at.dx);
    put(at.dy);
    put(w);
    put(w * Dim.printH / Dim.printW);
    put(room.rotation.value + math.sin(room.time * 0.5) * 0.004);
    put(room.slosh.value.dx);
    put(room.slosh.value.dy);
    for (var k = 0; k < 6; k++) {
      final r = k < room.ripples.length ? room.ripples[k] : null;
      put(r?.at.dx ?? 0);
      put(r?.at.dy ?? 0);
      put(r?.age ?? 0);
      put(r?.amp ?? 0);
    }
    s.setImageSampler(0, prints.photos[room.exposure]);
    return s;
  }

  // ---------------------------------------------------------------- film

  void _lightTable(Canvas c, Rect view) {
    final y = room.filmY;
    final box = Rect.fromLTRB(
      view.left - 10,
      y - 108,
      view.right + 10,
      y + 108,
    );
    c.drawRect(
      box.shift(const Offset(0, 6)),
      Paint()
        ..color = const Color(0x8C000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 9),
    );
    c.drawRect(
      box,
      Paint()
        ..shader = ui.Gradient.linear(
          box.topCenter,
          box.bottomCenter,
          const [
            Color(0xFF59625F),
            Color(0xFF252B2B),
            Color(0xFF191D1E),
            Color(0xFF3C4443),
          ],
          const [0, 0.06, 0.94, 1],
        ),
    );
    final glass = Rect.fromLTRB(box.left, y - 97, box.right, y + 97);
    c.drawRect(
      glass,
      Paint()
        ..shader = ui.Gradient.radial(
          Offset(Dim.width / 2, y),
          240,
          const [Color(0xFFFFFFFF), Color(0xFFE9EEEB), Color(0xFF5B6563)],
          const [0, 0.42, 1],
          TileMode.clamp,
        ),
    );
  }

  void _film(Canvas c) {
    final roll0 = room.film;
    final whip = (roll0.velocity / 1400).clamp(-1.0, 1.0);
    const half = Dim.pitch / 2;
    const limit = 86 + 128 * 1.45;

    void tile(ui.Image image, double centre) {
      if (centre.abs() - half > limit) return;
      drawSheet(
        c,
        image,
        (u, v) {
          final (x, angle) = Darkroom.wrap(centre + (u - 0.5) * Prints.tileW);
          final cos = math.cos(angle);
          final near = 1 - 0.17 * (1 - cos);
          final flutter =
              whip * 2.6 * math.sin(x * 0.028 + room.time * 21) * (0.4 + near);
          return (
            x: Dim.width / 2 + x,
            y: room.filmY + (v - 0.5) * Dim.filmHeight * near + flutter,
            shade: 0.16 + 0.84 * cos,
          );
        },
        cols: 16,
        rows: 1,
      );
    }

    tile(prints.leader, -Dim.pitch - roll0.offset);
    for (var i = 0; i < roll.length; i++) {
      final cut = room.used.contains(i);
      tile(prints.filmTile(i, cut: cut), i * Dim.pitch - roll0.offset);
    }
    tile(prints.leader, roll.length * Dim.pitch - roll0.offset);
    _canister(c, -172 - roll0.offset);

    // The sheen of the lamp on acetate, fixed in the room while film passes.
    c.drawRect(
      Rect.fromLTRB(0, room.filmY - 90, Dim.width, room.filmY + 90),
      Paint()
        ..blendMode = BlendMode.plus
        ..shader = ui.Gradient.linear(
          Offset(60, room.filmY),
          Offset(342, room.filmY),
          const [
            Color(0x00FFFFFF),
            Color(0x1FFFFFFF),
            Color(0x00FFFFFF),
            Color(0x00FFFFFF),
            Color(0x1AFFFFFF),
            Color(0x00FFFFFF),
          ],
          const [0, 0.09, 0.2, 0.8, 0.9, 1],
        ),
    );
  }

  void _canister(Canvas c, double along) {
    if (along < -86 - 128 * 1.7) return;
    final x = Dim.width / 2 + Darkroom.wrap(along).$1 - 14;
    final y = room.filmY;
    final body = Rect.fromCenter(center: Offset(x, y), width: 98, height: 190);
    c.drawRRect(
      RRect.fromRectAndRadius(
        body.shift(const Offset(8, 5)),
        const Radius.circular(9),
      ),
      Paint()
        ..color = const Color(0x99000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
    );
    const metal = [
      Color(0xFF30363A),
      Color(0xFFDDE3E3),
      Color(0xFF89928F),
      Color(0xFF23282B),
    ];
    Paint round(Rect r, List<Color> colors) => Paint()
      ..shader = ui.Gradient.linear(r.centerLeft, r.centerRight, colors, const [
        0,
        0.3,
        0.62,
        1,
      ]);

    // The spool turns as film is drawn off it.
    final knob = Rect.fromLTWH(x - 17, body.top - 15, 34, 18);
    c.drawRect(knob, round(knob, metal));
    for (var i = 0; i < 6; i++) {
      final a = (i / 6 * math.pi + room.film.offset / 34) % math.pi;
      c.drawRect(
        Rect.fromLTWH(x - math.cos(a) * 16 - 0.8, knob.top, 1.6, 15),
        Paint()..color = const Color(0x80000000),
      );
    }
    final wrap = Rect.fromLTRB(
      body.left + 3,
      body.top + 9,
      body.right - 3,
      body.bottom - 9,
    );
    c.drawRect(
      wrap,
      round(wrap, const [
        Color(0xFF10264F),
        Color(0xFF3E68C4),
        Color(0xFF23489C),
        Color(0xFF0B1A38),
      ]),
    );
    final band = Rect.fromLTRB(wrap.left, y + 12, wrap.right, y + 60);
    c.drawRect(
      band,
      round(band, const [
        Color(0xFF7C7F78),
        Color(0xFFF6F7F2),
        Color(0xFFDADDD6),
        Color(0xFF50534F),
      ]),
    );
    drawText(
      c,
      '400',
      Offset(x, y + 37),
      family: 'FilmEdge',
      size: 40,
      color: Ink.marker,
    );
    drawText(
      c,
      'Darkroom',
      Offset(x, y - 34),
      family: 'FilmEdge',
      size: 25,
      color: Ink.enamel,
    );
    for (final top in [body.top, body.bottom - 11]) {
      final cap = Rect.fromLTWH(body.left, top, body.width, 11);
      c.drawRRect(
        RRect.fromRectAndRadius(cap, const Radius.circular(3)),
        round(cap, metal),
      );
    }
  }

  void _hint(Canvas c) {
    if (room.hint != _saying) {
      _said = _saying;
      _saying = room.hint;
      _since = room.time;
    }
    final t = (room.time - _since) / 0.16;
    final top = room.filmY + 108;
    paintLabel(
      c,
      Offset(Dim.width / 2, (top + room.bookTop) / 2 - 2),
      292,
      t < 1 ? _said : _saying,
      opacity: t < 1 ? 1 - t : clamp01(t - 1),
    );
  }

  // --------------------------------------------------------------- sheet

  void _sheet(Canvas c) {
    final image = switch (room.stage) {
      Stage.negative || Stage.returning => prints.negative(room.exposure),
      Stage.print || Stage.placing => prints.print(room.exposure),
      _ => null,
    };
    if (image == null) return;

    final lift = room.lift.value;
    final scale = 1 + lift * 0.05;
    final w = room.sheetWidth.value * scale;
    final h = w * Dim.printH / Dim.printW;
    final at = room.pos.value;
    final sway = room.sway.value;
    final cos = math.cos(room.rotation.value);
    final sin = math.sin(room.rotation.value);
    final hold = room.grab * (w / Dim.printW);

    c.save();
    c.translate(at.dx + 4 + lift * 7, at.dy + 3 + lift * 26);
    c.rotate(room.rotation.value);
    c.drawRect(
      Rect.fromCenter(center: Offset.zero, width: w - 6, height: h - 6),
      Paint()
        ..color = Color.fromRGBO(8, 6, 12, 0.5 - 0.12 * clamp01(lift))
        ..maskFilter = MaskFilter.blur(
          BlurStyle.normal,
          2.5 + 11 * clamp01(lift),
        ),
    );
    c.restore();

    drawSheet(c, image, (u, v) {
      final l = Offset((u - 0.5) * w, (v - 0.5) * h);
      final arm = l - hold;
      final far = arm.distanceSquared / 40000;
      // Paper is stiff near the fingers and trails further out.
      final trail = sway * (-24 * far * clamp01(lift));
      final droop = 5 * far * clamp01(lift);
      final x = l.dx + trail.dx, y = l.dy + trail.dy + droop;
      final slope = (arm.dx * sway.dx + arm.dy * sway.dy) / 200;
      return (
        x: at.dx + x * cos - y * sin,
        y: at.dy + x * sin + y * cos,
        shade: 1 - clamp01(0.03 * far + slope.abs() * 0.34) * clamp01(lift),
      );
    });
  }

  void _drops(Canvas c) {
    for (final d in room.drops) {
      final long = (d.vel.distance / 420).clamp(0.0, 1.6);
      c.save();
      c.translate(d.pos.dx, d.pos.dy);
      c.rotate(d.vel.direction);
      c.drawOval(
        Rect.fromCenter(center: Offset.zero, width: 5 + 6 * long, height: 4.4),
        Paint()..color = const Color(0xB8DCE6E4),
      );
      c.drawCircle(
        const Offset(1, -0.8),
        0.9,
        Paint()..color = const Color(0xFFFFFFFF),
      );
      c.restore();
    }
  }

  // ---------------------------------------------------------------- book

  ui.Image _front(int leaf) => leaf == 0
      ? prints.coverFront
      : prints.page(
          leaf - 1,
          room.pages[leaf - 1],
          room.freshPage == leaf - 1 ? room.fresh : null,
        );

  ui.Image _back(int leaf) =>
      leaf == 0 ? prints.coverBack : prints.leafBack(leaf - 1);

  Rect _rectOf(int leaf) => leaf == 0
      ? Rect.fromLTWH(
          room.page.left,
          room.page.top - 6,
          Prints.cover.width,
          Prints.cover.height,
        )
      : room.page;

  void _whole(Canvas c, ui.Image img, Rect to) => c.drawImageRect(
    img,
    Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
    to,
    Paint()..filterQuality = FilterQuality.medium,
  );

  void _book(Canvas c, double pan, double height) {
    final page = room.page;
    final leaves = room.leaves;
    final board = _rectOf(0);
    final open = leaves[0].turn.value;

    c.drawRect(
      board.shift(const Offset(4, 9)),
      Paint()
        ..color = const Color(0x99000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 11),
    );
    if (open > 0.5) {
      c.drawRect(
        Rect.fromLTRB(
          page.left - 380,
          board.top + 8,
          page.left,
          board.bottom + 9,
        ),
        Paint()
          ..color = Color.fromRGBO(0, 0, 0, 0.55 * (open - 0.5) * 2)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 9),
      );
    }
    c.drawRect(board, Paint()..color = const Color(0xFF163A30));

    // Closed leaves show as a stack of coloured edges.
    final under = leaves.indexWhere((l) => l.turn.value <= 0.001);
    final stackFrom = under < 0 ? leaves.length : math.max(under, 1);
    for (var i = leaves.length - 1; i > stackFrom; i--) {
      final d = (i - stackFrom) * 0.75;
      c.drawRect(
        page.shift(Offset(d, d)),
        Paint()
          ..color = Color.lerp(
            Ink.sugar[(i - 1) % 7],
            const Color(0xFF000000),
            0.16,
          )!,
      );
    }
    if (under < 0) {
      c.drawRect(page, Paint()..color = const Color(0xFFCDB06C));
    } else {
      _whole(c, _front(under), _rectOf(under));
      if (under > 0 && under == room.turned) _fixings(c, under);
    }

    final left = leaves.lastIndexWhere((l) => l.turn.value >= 0.999);
    if (left >= 0) {
      final b = _rectOf(0);
      _whole(
        c,
        _back(0),
        Rect.fromLTWH(b.left - b.width, b.top, b.width, b.height),
      );
      if (left > 0) {
        _whole(c, _back(left), page.shift(Offset(-page.width, 0)));
      }
    }

    final eye = Offset(Dim.width / 2, pan + height * 0.5);
    final moving = [
      for (var i = 0; i < leaves.length; i++)
        if (leaves[i].turn.value > 0.001 && leaves[i].turn.value < 0.999) i,
    ];
    final right = moving
        .where((i) => leaves[i].turn.value < 0.5)
        .toList()
        .reversed;
    final lefts = moving.where((i) => leaves[i].turn.value >= 0.5);
    for (final i in [...right, ...lefts]) {
      final mesh = LeafMesh(leaves[i], _rectOf(i), eye);
      _castShadow(c, mesh, leaves[i].turn.value);
      mesh.paint(c, _front(i), _back(i));
    }
  }

  void _castShadow(Canvas c, LeafMesh mesh, double turn) {
    final p = room.page;
    final onRight = mesh.reach >= p.left;
    final side = onRight
        ? Rect.fromLTRB(p.left, p.top, p.right, p.bottom)
        : Rect.fromLTRB(p.left - p.width, p.top, p.left, p.bottom);
    final dir = onRight ? 1.0 : -1.0;
    final far = (mesh.reach - p.left).abs() + 54;
    final deep = 0.5 * math.sin(math.pi * turn);
    c.drawRect(
      side,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(p.left, 0),
          Offset(p.left + dir * far, 0),
          [
            Color.fromRGBO(14, 8, 18, deep),
            Color.fromRGBO(14, 8, 18, deep * 0.75),
            const Color(0x000E0812),
          ],
          const [0, 0.72, 1],
        ),
    );
  }

  void _fixings(Canvas c, int leaf) {
    final f = room.fresh;
    if (f == null || room.freshPage != leaf - 1) return;
    c.save();
    c.translate(room.page.left, room.page.top);
    prints.paintFixings(
      c,
      f,
      clamp01((room.freshAge - 0.12) / 0.42),
      smoothstep(0.55, 1.65, room.freshAge),
    );
    c.restore();
  }

  @override
  bool shouldRepaint(ScenePainter old) =>
      old.room != room || old.prints != prints;
}
