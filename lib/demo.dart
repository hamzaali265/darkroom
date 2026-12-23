import 'package:flutter/animation.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';

import 'darkroom.dart';
import 'scene_painter.dart';

/// One stroke of a finger: down at the first point, through the rest, up.
class Stroke {
  const Stroke(
    this.start,
    this.length,
    this.path, [
    this.curve = Curves.easeInOut,
  ]);
  final double start;
  final double length;
  final List<Offset> path;
  final Curve curve;
}

class Demo {
  Demo(this.room, this.fit, this.finger, {this.direct = false});

  final Darkroom room;
  final Fit fit;
  final ValueNotifier<Offset?> finger;

  /// Skip the pointer binding, for off-screen export.
  final bool direct;

  double _t = 0;
  int _next = 0;
  Stroke? _live;
  late final List<Stroke> _take = _script();

  static const _leadIn = 0.0;

  List<Stroke> _script() {
    final film = room.filmY;
    final tray = room.tray.center;
    final mid = Dim.width / 2;
    return [
      // Throw the roll, and let it run down on its own.
      Stroke(0.5, 0.26, [
        Offset(330, film + 18),
        Offset(80, film + 8),
      ], Curves.easeIn),
      Stroke(2.3, 0.30, [
        Offset(310, film + 12),
        Offset(176, film + 4),
      ], Curves.easeIn),
      // Lift a frame into the tray.
      Stroke(4.3, 0.95, [
        Offset(mid + 14, film + 8),
        Offset(mid + 34, film - 130),
        tray + const Offset(10, 12),
      ]),
      // Rock it.
      Stroke(6.1, 1.9, [
        tray + const Offset(-60, 60),
        tray + const Offset(90, 40),
        tray + const Offset(-95, 55),
        tray + const Offset(85, 45),
        tray + const Offset(-40, 60),
      ]),
      // Pull the finished print out and carry it down to the book.
      Stroke(10.75, 2.5, [
        tray + const Offset(96, 62),
        tray + const Offset(92, 20),
        tray + const Offset(70, 150),
        const Offset(278, 470),
        const Offset(272, 596),
      ]),
      // Back a page, and forward again.
      const Stroke(15.3, 0.65, [Offset(90, 520), Offset(330, 470)]),
      const Stroke(16.75, 0.75, [
        Offset(352, 600),
        Offset(150, 560),
        Offset(40, 540),
      ]),
      // Home.
      const Stroke(18.3, 0.32, [Offset(210, 330), Offset(214, 520)]),
    ];
  }

  Offset _along(Stroke s, double t) {
    final u = s.curve.transform(t.clamp(0, 1)) * (s.path.length - 1);
    final i = u.floor().clamp(0, s.path.length - 2);
    final f = u - i;
    Offset at(int k) => s.path[k.clamp(0, s.path.length - 1)];
    // Catmull-Rom, so the hand doesn't turn corners.
    final p0 = at(i - 1), p1 = at(i), p2 = at(i + 1), p3 = at(i + 2);
    return (p1 * 2 +
            (p2 - p0) * f +
            (p0 * 2 - p1 * 5 + p2 * 4 - p3) * (f * f) +
            (p1 * 3 - p0 - p2 * 3 + p3) * (f * f * f)) *
        0.5;
  }

  void _send(PointerEvent e) {
    if (!direct) return GestureBinding.instance.handlePointerEvent(e);
    final p = fit.toWorld(e.position);
    switch (e) {
      case PointerDownEvent():
        room.pointerDown(e.pointer, p, e.timeStamp);
      case PointerMoveEvent():
        room.pointerMove(e.pointer, p, e.timeStamp);
      case _:
        room.pointerUp(e.pointer, p, e.timeStamp);
    }
  }

  void advance(double dt) {
    _t += dt;
    final t = _t - _leadIn;
    final stamp = Duration(microseconds: (_t * 1e6).round());
    Offset screen(Offset p) => (p + Offset(fit.left, 0)) * fit.scale;

    final live = _live;
    if (live != null) {
      final p = _along(live, (t - live.start) / live.length);
      finger.value = p;
      if (t < live.start + live.length) {
        _send(
          PointerMoveEvent(
            pointer: 900 + _next,
            timeStamp: stamp,
            position: screen(p),
          ),
        );
      } else {
        _send(
          PointerUpEvent(
            pointer: 900 + _next,
            timeStamp: stamp,
            position: screen(p),
          ),
        );
        finger.value = null;
        _live = null;
        _next++;
      }
    } else if (_next < _take.length && t >= _take[_next].start) {
      final s = _live = _take[_next];
      finger.value = s.path.first;
      _send(
        PointerDownEvent(
          pointer: 900 + _next,
          timeStamp: stamp,
          position: screen(s.path.first),
        ),
      );
    }
  }
}
