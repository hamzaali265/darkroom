import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/foundation.dart';

import 'physics.dart';
import 'roll.dart';

/// Where the one sheet currently being worked on is.
enum Stage {
  none,

  /// Cut negative, following the finger.
  negative,

  /// Let go outside the tray; sliding back into the strip.
  returning,

  /// Under the surface.
  developing,

  /// Fully developed, still in the tray.
  ready,

  /// Wet print, following the finger from tray to book.
  print,

  /// Falling onto the page.
  placing,
}

enum Bump { tick, soft, firm }

/// Sizes in design units. The world is 402 wide and scales to the device.
abstract final class Dim {
  static const width = 402.0;
  static const filmHeight = 180.0;
  static const pitch = 200.0;
  static const frameW = 186.0;
  static const frameH = 124.0;
  static const printW = 300.0;
  static const printH = 208.0;
  static const printInset = 12.0;
  static const pasted = 252.0;
  static const pageW = 340.0;
  static const pageH = 530.0;
  static const spineX = 34.0;
}

class Placed {
  Placed(this.exposure, this.center, this.rotation);
  final int exposure;

  /// Centre in page units, from the page's top-left.
  final Offset center;
  final double rotation;
}

class AlbumPage {
  final prints = <Placed>[];
  int version = 0;
}

/// A leaf of the scrapbook. [turn] runs 0 (lying right) to 1 (lying left).
class Leaf {
  Leaf({required this.stiff});
  final bool stiff;
  final turn = Spring(0, stiffness: 46, damping: 0.94);
  final bend = Spring(0, stiffness: 210, damping: 0.5);
  double twist = 0;
  double delay = 0;
  double pendingTarget = 0;

  bool get moving => turn.value > 0.001 && turn.value < 0.999;
}

class Ripple {
  Ripple(this.at, this.amp);
  final Offset at;
  final double amp;
  double age = 0;
}

class Drop {
  Drop(this.pos, this.vel, this.floor);
  Offset pos;
  Offset vel;
  final double floor;
}

enum _Grip { none, undecided, film, tray, sheet, page, bench }

/// Everything on the bench, and every rule about touching it.
///
/// Knows nothing about rendering, so the whole flow can run in a unit test.
class Darkroom extends ChangeNotifier {
  Darkroom({this.onBump}) {
    _loadBook();
  }

  final void Function(Bump)? onBump;

  double height = 874;
  double time = 0;
  bool reduceMotion = false;

  // Layout, in world units. The book lies below the film on the same bench.
  Rect get tray => Rect.fromCenter(
    center: Offset(Dim.width / 2, height * 0.295),
    width: 374,
    height: 292,
  );
  Rect get bath => tray.deflate(21);
  double get filmY => height * 0.665;
  double get bookTop => height - 56;
  double get cameraTravel => bookTop - (height - Dim.pageH) * 0.46;
  Rect get page => Rect.fromLTWH(Dim.spineX, bookTop + 6, Dim.pageW, Dim.pageH);

  final film = FilmRoll(frames: roll.length, pitch: Dim.pitch);
  final camera = Spring(0, stiffness: 34, damping: 0.96);
  double get cam => camera.value;
  bool get atBook => camera.target > 0.5;

  // The working sheet.
  Stage stage = Stage.none;
  int exposure = 0;
  final used = <int>{};
  final pos = Spring2(Offset.zero, stiffness: 520, damping: 0.82);
  final sheetWidth = Spring(Dim.printW, stiffness: 150, damping: 0.9);
  final rotation = Spring(0, stiffness: 120, damping: 0.55);
  final lift = Spring(0, stiffness: 160, damping: 0.9);

  /// Lagged velocity; what makes held paper trail behind the finger.
  final sway = Spring2(Offset.zero, stiffness: 120, damping: 0.42);
  Offset grab = Offset.zero;
  double develop = 0;
  double paper = 0;
  double agitation = 0;

  final slosh = Spring2(Offset.zero, stiffness: 42, damping: 0.16);
  final ripples = <Ripple>[];
  final drops = <Drop>[];
  double _dripClock = 0;

  // The book.
  static const pageCount = 7;
  final pages = [for (var i = 0; i < pageCount; i++) AlbumPage()];

  /// Leaf 0 is the cover; leaf n carries page n-1 on its front.
  final leaves = [for (var i = 0; i < pageCount; i++) Leaf(stiff: i == 0)];
  int turned = 0;
  int _placingPage = 0;
  Placed? _placing;
  Placed? fresh;
  int freshPage = -1;
  double freshAge = 0;

  double refusal = 0;

  bool get rollFinished => used.length == roll.length && stage == Stage.none;
  int get openPage => turned - 1;

  /// 0 under the safelight, 1 with the room lights up.
  double get light => math.max(
    smoothstep(0.40, 0.60, develop) * (stage == Stage.none ? 0 : 1),
    smoothstep(0.12, 0.9, cam),
  );

  String get hint {
    if (refusal > 0) return 'One print at a time.';
    return switch (stage) {
      Stage.negative => 'Drop it in the tray.',
      Stage.developing => 'Rock the tray to speed it up.',
      Stage.ready => "It's done. Pull it out.",
      Stage.print || Stage.placing => 'Set it down on the page.',
      _ when rollFinished => "That's the roll. Tap for a new one.",
      _ => 'Drag a frame up into the tray.',
    };
  }

  String get bookHint => stage == Stage.print || stage == Stage.placing
      ? 'Set it down on the page.'
      : 'Swipe to turn. Pull down for the film.';

  void _loadBook() {
    for (final p in pages) {
      p.prints.clear();
      p.version++;
    }
    pages[0].prints
      ..add(Placed(roll.length, const Offset(162, 136), -0.035))
      ..add(Placed(roll.length + 1, const Offset(180, 382), 0.028));
  }

  void newRoll() {
    used.clear();
    fresh = null;
    freshPage = -1;
    _loadBook();
    film.release(-3800);
    onBump?.call(Bump.firm);
  }

  // ---------------------------------------------------------------- film

  static const _flat = 86.0;
  static const _bend = 128.0;

  /// The strip lies flat in the gate, then rolls away over a drum either side.
  /// Returns screen offset from centre and the angle it has rolled through.
  static (double, double) wrap(double d) {
    final a = d.abs();
    if (a <= _flat) return (d, 0);
    final angle = math.min((a - _flat) / _bend, math.pi / 2);
    return (d.sign * (_flat + _bend * math.sin(angle)), angle);
  }

  static double unwrap(double x) {
    final a = x.abs();
    if (a <= _flat) return x;
    final s = math.min((a - _flat) / _bend, 1.0);
    return x.sign * (_flat + _bend * math.asin(s));
  }

  int? frameAt(double x) {
    final along = film.offset + unwrap(x - Dim.width / 2);
    final i = (along / Dim.pitch).round();
    if (i < 0 || i >= roll.length) return null;
    return i;
  }

  Offset slotOf(int i) =>
      Offset(Dim.width / 2 + wrap(i * Dim.pitch - film.offset).$1, filmY);

  // ------------------------------------------------------------- pointers

  _Grip _grip = _Grip.none;
  int? _pointer;
  Offset _down = Offset.zero;
  Offset _last = Offset.zero;
  FingerSpeed _speed = FingerSpeed();
  int? _touchedFrame;
  int _leaf = -1;
  double _leafStart = 0;

  Offset _world(Offset screen) => screen + Offset(0, cam * cameraTravel);

  void pointerDown(int id, Offset p, Duration stamp) {
    if (_pointer != null) return;
    _pointer = id;
    _down = _last = p;
    _speed = FingerSpeed()..add(stamp, p);
    _grip = _Grip.bench;
    final w = _world(p);

    if (atBook) {
      _grip = _Grip.undecided;
      return;
    }
    if (stage == Stage.ready &&
        Rect.fromCenter(
          center: pos.value,
          width: Dim.printW,
          height: Dim.printH,
        ).contains(p)) {
      _grip = _Grip.sheet;
      _liftPrint(p);
    } else if (tray.contains(w)) {
      _grip = _Grip.tray;
      if (bath.contains(w)) _ripple(w, 0.5);
    } else if ((w.dy - filmY).abs() < Dim.filmHeight / 2 + 12) {
      _grip = _Grip.undecided;
      _touchedFrame = frameAt(p.dx);
      film.held = true;
      film.velocity = 0;
    }
  }

  void pointerMove(int id, Offset p, Duration stamp) {
    if (id != _pointer) return;
    _speed.add(stamp, p);
    final delta = p - _last;
    final total = p - _down;
    _last = p;

    if (_grip == _Grip.undecided && total.distance > 9) {
      if (atBook) {
        _grip = total.dx.abs() > total.dy.abs() ? _Grip.page : _Grip.bench;
        if (_grip == _Grip.page) _grabLeaf(total.dx);
      } else {
        final up = total.dy < 0 && total.dy.abs() > total.dx.abs();
        _grip = up ? _Grip.bench : _Grip.film;
        if (up) {
          film.release(0);
          final f = _touchedFrame;
          if (f != null && !used.contains(f)) {
            if (stage == Stage.none) {
              _cutNegative(f, p);
              _grip = _Grip.sheet;
            } else {
              refusal = 1.6;
              onBump?.call(Bump.firm);
            }
          }
        }
      }
    }

    switch (_grip) {
      case _Grip.film:
        film.dragBy(delta.dx);
      case _Grip.sheet:
        pos.target = p - grab * _scale;
        _considerBook(p);
      case _Grip.tray:
        slosh.x.velocity += delta.dx * 0.055;
        slosh.y.velocity += delta.dy * 0.055;
        agitation = math.min(1, agitation + delta.distance / 240);
        final w = _world(p);
        if (bath.contains(w) && delta.distance > 5) _ripple(w, 0.32);
      case _Grip.page:
        _dragLeaf(p);
      case _:
        break;
    }
  }

  void pointerUp(int id, Offset p, Duration stamp, {bool cancelled = false}) {
    if (id != _pointer) return;
    _pointer = null;
    final v = cancelled ? Offset.zero : _speed.at(stamp);
    final total = p - _down;
    final grip = _grip;
    _grip = _Grip.none;

    switch (grip) {
      case _Grip.film:
        film.release(-v.dx);
      case _Grip.undecided:
        if (atBook) {
          // A tap on the strip of film still visible above goes back to it.
          if (!cancelled && p.dy < bookTop - cameraTravel - 60) closeBook();
        } else {
          film.release(0);
          final f = _touchedFrame;
          if (f != null && !cancelled) film.offset += 0.001;
          if (f != null && f != film.nearest && !cancelled) nudgeTo(f);
        }
      case _Grip.sheet:
        _release(p);
      case _Grip.page:
        _releaseLeaf(v.dx);
      case _Grip.bench:
        final bar = _world(_down).dy;
        if (cancelled) break;
        if (atBook) {
          if (stage == Stage.none && (total.dy > 60 || v.dy > 500)) closeBook();
        } else if (bar > bookTop - 26 || total.dy < -60 && bar > filmY + 90) {
          openBook();
        } else if (rollFinished && bar > filmY + 90) {
          newRoll();
        }
      case _:
        break;
    }
  }

  void nudgeTo(int frame) {
    final gap = frame.clamp(0, roll.length - 1) * Dim.pitch - film.offset;
    // Enough speed to reach the detent of the frame that was tapped.
    film.release(gap.sign * (240 + gap.abs() * 1.75));
  }

  // ---------------------------------------------------------------- sheet

  double get _scale => sheetWidth.target / Dim.printW;

  void _cutNegative(int f, Offset finger) {
    exposure = f;
    used.add(f);
    stage = Stage.negative;
    develop = 0;
    paper = 0;
    final slot = slotOf(f);
    pos
      ..tune(520, 0.82)
      ..jump(slot);
    const cut = Dim.frameW * Dim.printW / (Dim.printW - Dim.printInset * 2);
    sheetWidth
      ..jump(cut)
      ..target = 236;
    grab = (finger - slot) / (cut / Dim.printW) * 0.6;
    rotation.jump(0);
    rotation.velocity = 1.4;
    lift
      ..jump(0)
      ..target = 1;
    pos.target = finger - grab * _scale;
    onBump?.call(Bump.firm);
  }

  void _liftPrint(Offset finger) {
    stage = Stage.print;
    grab = finger - pos.value;
    pos.tune(420, 0.8);
    sheetWidth.target = Dim.printW;
    lift.target = 1;
    _dripClock = 0;
    _ripple(pos.value, 1);
    onBump?.call(Bump.soft);
  }

  void _considerBook(Offset p) {
    if (stage != Stage.print || atBook) return;
    if (!tray.inflate(6).contains(p) || (p - _down).distance > 120) {
      openBook();
      sheetWidth.target = 276;
    }
  }

  void _release(Offset p) {
    if (stage == Stage.negative) {
      if (tray.inflate(24).contains(pos.value) || tray.contains(p)) {
        _submerge();
      } else {
        stage = Stage.returning;
        lift.target = 0;
        sheetWidth.target =
            Dim.frameW * Dim.printW / (Dim.printW - Dim.printInset * 2);
        rotation.target = 0;
        pos.tune(190, 0.9);
      }
    } else if (stage == Stage.print) {
      if (atBook) {
        _place(pos.value + pos.velocity * 0.05);
      } else {
        stage = Stage.ready;
        lift.target = 0;
        pos.target = tray.center;
        _ripple(pos.value, 0.8);
      }
    }
  }

  void _submerge() {
    stage = Stage.developing;
    final hit = pos.value;
    _ripple(hit, 1.6);
    _ripple(hit + const Offset(70, -30), 0.7);
    slosh.x.velocity += pos.velocity.dx * 0.004 + 2.2;
    slosh.y.velocity += pos.velocity.dy * 0.004 - 2.4;
    final rng = math.Random(exposure);
    for (var i = 0; i < 14; i++) {
      final a = -math.pi * (0.12 + 0.76 * rng.nextDouble());
      final s = 150 + rng.nextDouble() * 230;
      drops.add(
        Drop(
          hit + Offset((rng.nextDouble() - 0.5) * 190, 10),
          Offset(math.cos(a), math.sin(a)) * s,
          hit.dy + 20 + rng.nextDouble() * 80,
        ),
      );
    }
    pos
      ..tune(30, 0.75)
      ..target = tray.center;
    sheetWidth.target = Dim.printW;
    lift.target = 0;
    rotation.target = exposure.isEven ? 0.022 : -0.026;
    onBump?.call(Bump.firm);
  }

  void _place(Offset screen) {
    stage = Stage.placing;
    turned = _placingPage + 1;
    final target = pages[_placingPage];
    final origin = page.topLeft - Offset(0, cameraTravel);
    final local = screen - origin;

    // The finger chooses; the page only stops prints covering one another.
    const slots = [Offset(168, 138), Offset(172, 384)];
    final open = [
      for (final s in slots)
        if (!target.prints.any((q) => (q.center.dy - s.dy).abs() < 110)) s,
    ];
    open.sort((a, b) => (a - local).distance.compareTo((b - local).distance));
    final slot = open.first;
    final at = Offset(
      slot.dx + (local.dx - slot.dx).clamp(-18.0, 14.0),
      slot.dy + (local.dy - slot.dy).clamp(-16.0, 16.0),
    );
    final lean = (rotation.value * 0.6).clamp(-0.05, 0.05);
    _placing = Placed(
      exposure,
      at,
      lean.abs() < 0.015 ? (exposure.isEven ? 0.022 : -0.026) : lean,
    );
    pos
      ..tune(150, 0.95)
      ..target = origin + at;
    rotation.target = _placing!.rotation;
    sheetWidth.target = Dim.pasted;
    lift.target = 0;
  }

  void _finishPlacing() {
    final p = _placing!;
    pages[_placingPage].prints.add(p);
    pages[_placingPage].version++;
    fresh = p;
    freshPage = _placingPage;
    freshAge = 0;
    _placing = null;
    stage = Stage.none;
    develop = 0;
    onBump?.call(Bump.firm);
  }

  void _ripple(Offset world, double amp) {
    if (ripples.length >= 6) ripples.removeAt(0);
    ripples.add(Ripple(world - bath.topLeft, amp));
  }

  // ----------------------------------------------------------------- book

  void openBook() {
    camera.target = 1;
    var free = pages.indexWhere((p) => p.prints.length < 2);
    if (free < 0) free = pageCount - 1;
    final browsing = stage != Stage.print;
    _placingPage = free;
    _turnTo(browsing ? math.max(1, free) : free + 1, delay: 0.26);
    onBump?.call(Bump.soft);
  }

  void closeBook() {
    if (stage == Stage.print || stage == Stage.placing) return;
    camera.target = 0;
    _turnTo(0);
    onBump?.call(Bump.soft);
  }

  /// Sends every leaf between here and [count] over, one after another.
  void _turnTo(int count, {double delay = 0}) {
    final to = count.clamp(0, leaves.length);
    var wait = delay;
    freshAge = 99;
    final forward = to > turned;
    final order = forward
        ? [for (var i = turned; i < to; i++) i]
        : [for (var i = turned - 1; i >= to; i--) i];
    for (final i in order) {
      leaves[i]
        ..pendingTarget = forward ? 1 : 0
        ..twist = forward ? 0.18 : -0.12
        ..delay = wait;
      wait += 0.17;
    }
    turned = to;
  }

  void turnPage(int direction) {
    final to = (turned + direction).clamp(1, leaves.length);
    if (to != turned) {
      _turnTo(to);
      onBump?.call(Bump.soft);
    }
  }

  void _grabLeaf(double dx) {
    _leaf = -1;
    if (stage != Stage.none) return;
    freshAge = 99;
    if (dx < 0 && turned < leaves.length) {
      _leaf = turned;
    } else if (dx > 0 && turned > 1) {
      _leaf = turned - 1;
    }
    if (_leaf < 0) return;
    final l = leaves[_leaf]..delay = 0;
    _leafStart = l.pendingTarget;
    final v = (_down.dy - (page.top - cameraTravel)) / Dim.pageH;
    // Whichever corner is held comes away first.
    l.twist = (v - 0.5).clamp(-0.5, 0.5) * 0.9;
  }

  void _dragLeaf(Offset p) {
    if (_leaf < 0) return;
    final l = leaves[_leaf];
    if (_leafStart == 0) {
      // Keep the paper under the finger: x = cos(angle) along the leaf.
      final reach = math.max(120.0, _down.dx - Dim.spineX);
      final c = ((p.dx - Dim.spineX) / reach).clamp(-1.0, 1.0);
      l.turn.target = math.acos(c) / math.pi;
    } else {
      final t = clamp01((p.dx - _down.dx) / (Dim.pageW * 0.8));
      l.turn.target = 1 - math.acos(1 - 2 * t) / math.pi;
    }
    l.turn.stiffness = 420;
  }

  void _releaseLeaf(double vx) {
    if (_leaf < 0) return;
    final l = leaves[_leaf];
    final over = vx.abs() > 260 ? vx < 0 : l.turn.value > 0.42;
    l.turn.stiffness = 46;
    l.pendingTarget = l.turn.target = over ? 1 : 0;
    turned = over ? _leaf + 1 : _leaf;
    _leaf = -1;
    onBump?.call(Bump.soft);
  }

  // ----------------------------------------------------------- simulation

  void advance(double seconds) {
    var left = math.min(seconds, 1 / 15);
    while (left > 1e-6) {
      final dt = math.min(left, 1 / 240);
      _step(dt);
      left -= dt;
    }
    notifyListeners();
  }

  void _step(double dt) {
    time += dt;
    refusal = math.max(0, refusal - dt);

    final notch = (film.offset / 50).floor();
    film.step(dt);
    if ((film.offset / 50).floor() != notch &&
        film.velocity.abs() > 60 &&
        film.velocity.abs() < 2600) {
      onBump?.call(Bump.tick);
    }

    camera.stiffness = reduceMotion ? 220 : 34;
    camera.step(dt);

    if (stage == Stage.returning) pos.target = slotOf(exposure);
    pos.step(dt);
    sway
      ..target = pos.velocity / 1000
      ..step(dt);
    if (stage == Stage.negative || stage == Stage.print) {
      rotation.target = (pos.velocity.dx / 2600).clamp(-0.2, 0.2);
    }
    rotation.step(dt);
    sheetWidth.step(dt);
    lift.step(dt);

    slosh
      ..target = Offset.zero
      ..step(dt);
    agitation = math.max(0, agitation - dt * 0.7);
    for (final r in ripples) {
      r.age += dt;
    }
    ripples.removeWhere((r) => r.age > 3);

    switch (stage) {
      case Stage.developing:
        paper = math.min(1, paper + dt / 0.9);
        if (paper > 0.7) {
          develop = math.min(1, develop + dt / 7.0 * (1 + agitation * 1.5));
        }
        if (develop >= 1) {
          stage = Stage.ready;
          onBump?.call(Bump.soft);
        }
      case Stage.returning:
        if ((pos.value - pos.target).distance < 1.5) {
          used.remove(exposure);
          stage = Stage.none;
          onBump?.call(Bump.tick);
        }
      case Stage.print:
        _dripClock += dt;
        final n = (_dripClock * 7).floor();
        if (_dripClock < 1.6 && n != ((_dripClock - dt) * 7).floor()) {
          final w = _world(pos.value);
          final x = math.sin(n * 12.9) * 0.45 * Dim.printW;
          drops.add(
            Drop(w + Offset(x, Dim.printH * 0.48), pos.velocity * 0.2, 9999),
          );
        }
      case Stage.placing:
        final waiting = leaves
            .take(turned)
            .any((l) => l.turn.value < 0.985 || l.delay > 0);
        if (!waiting &&
            cam > 0.985 &&
            (pos.value - pos.target).distance < 1.2 &&
            lift.value < 0.03) {
          _finishPlacing();
        }
      case _:
        break;
    }

    for (final d in drops) {
      d.vel += Offset(0, 1150 * dt);
      d.pos += d.vel * dt;
    }
    drops.removeWhere((d) {
      final over = bath.contains(d.pos);
      if (d.floor < 9999) {
        if (d.vel.dy < 0 || d.pos.dy < d.floor) return false;
        if (over) _ripple(d.pos, 0.22);
        return true;
      }
      if (over && d.pos.dy > bath.bottom - 40) {
        _ripple(d.pos, 0.3);
        return true;
      }
      return d.pos.dy > height + cameraTravel;
    });

    for (final l in leaves) {
      if (l.delay > 0) {
        l.delay -= dt;
      } else if (_leaf < 0 || !identical(l, leaves[_leaf])) {
        l.turn.target = l.pendingTarget;
      }
      l.turn.step(dt);
      if (l.turn.value < 0 || l.turn.value > 1) {
        l.turn.value = clamp01(l.turn.value);
        l.turn.velocity *= -0.05;
      }
      final arc = math.sin(math.pi * l.turn.value);
      final held = _leaf >= 0 && identical(l, leaves[_leaf]);
      // Pulled paper leads at the edge. Thrown paper drags its edge behind.
      l.bend.target = l.stiff
          ? 0
          : held
          ? (_leafStart == 0 ? 0.75 : -0.75) * arc
          : (-l.turn.velocity * 0.62).clamp(-1.35, 1.35) * arc;
      l.bend.step(dt);
    }

    if (fresh != null) {
      freshAge += dt;
      if (freshAge > 2.2) {
        final p = freshPage;
        fresh = null;
        freshPage = -1;
        pages[p].version++;
      }
    }
  }

  // ------------------------------------------------- without the gestures

  /// Screen-reader equivalents of the drags.
  void developNearest() {
    final f = film.nearest;
    if (stage != Stage.none || used.contains(f)) return;
    _cutNegative(f, slotOf(f));
    pos.target = tray.center;
    _submerge();
  }

  void pasteDeveloped() {
    if (stage != Stage.ready) return;
    _liftPrint(pos.value);
    openBook();
    _place(page.center - Offset(0, cameraTravel));
  }
}
