import 'dart:math' as math;
import 'dart:ui';

double clamp01(double v) => v < 0 ? 0 : (v > 1 ? 1 : v);
double lerp(double a, double b, double t) => a + (b - a) * t;

double smoothstep(double a, double b, double v) {
  final t = clamp01((v - a) / (b - a));
  return t * t * (3 - 2 * t);
}

/// A damped spring. [damping] is a ratio: 1 is critical, below 1 overshoots.
class Spring {
  Spring(this.value, {this.stiffness = 180, this.damping = 1}) : target = value;

  double value;
  double target;
  double velocity = 0;
  double stiffness;
  double damping;

  void step(double dt) {
    final c = 2 * damping * math.sqrt(stiffness);
    velocity += ((target - value) * stiffness - velocity * c) * dt;
    value += velocity * dt;
  }

  void jump(double v) {
    value = target = v;
    velocity = 0;
  }
}

class Spring2 {
  Spring2(Offset v, {double stiffness = 180, double damping = 1})
    : x = Spring(v.dx, stiffness: stiffness, damping: damping),
      y = Spring(v.dy, stiffness: stiffness, damping: damping);

  final Spring x, y;

  Offset get value => Offset(x.value, y.value);
  Offset get velocity => Offset(x.velocity, y.velocity);
  Offset get target => Offset(x.target, y.target);
  set target(Offset v) {
    x.target = v.dx;
    y.target = v.dy;
  }

  void tune(double stiffness, double damping) {
    x.stiffness = y.stiffness = stiffness;
    x.damping = y.damping = damping;
  }

  void jump(Offset v) {
    x.jump(v.dx);
    y.jump(v.dy);
  }

  void step(double dt) {
    x.step(dt);
    y.step(dt);
  }
}

/// A strip of film sliding through a gate.
///
/// Thrown film loses speed two ways: drag proportional to velocity, and a
/// small constant rub from the gate that brings it to an actual stop. Once it
/// is slow, a weak detent draws the nearest frame to centre. The ends are
/// sprung, since the film is fixed to its spool.
class FilmRoll {
  FilmRoll({required this.frames, required this.pitch});

  final int frames;
  final double pitch;

  double offset = 0;
  double velocity = 0;
  bool held = false;

  static const _drag = 1.5;
  static const _rub = 130.0;
  static const _detentBelow = 240.0;

  double get maxOffset => (frames - 1) * pitch;
  int get nearest => (offset / pitch).round().clamp(0, frames - 1);

  void dragBy(double dx) {
    final past = offset < 0 ? -offset : math.max(0.0, offset - maxOffset);
    offset -= dx / (1 + past / 45);
  }

  void release(double v) {
    held = false;
    velocity = v.clamp(-5200.0, 5200.0);
  }

  void step(double dt) {
    if (held) return;
    if (offset < 0 || offset > maxOffset) {
      final edge = offset < 0 ? 0.0 : maxOffset;
      velocity += ((edge - offset) * 170 - velocity * 24) * dt;
    } else if (velocity.abs() > _detentBelow) {
      velocity -= velocity * _drag * dt;
      velocity -= velocity.sign * _rub * dt;
    } else {
      velocity += ((nearest * pitch - offset) * 62 - velocity * 13) * dt;
    }
    offset += velocity * dt;
  }
}

/// Speed of a finger over its last moments, from event timestamps alone.
///
/// Flutter's own tracker also consults the wall clock, which would make a
/// throw depend on how fast frames happen to be rendering.
class FingerSpeed {
  final _samples = <(double, Offset)>[];
  static const _window = 0.08;

  void add(Duration stamp, Offset p) {
    final t = stamp.inMicroseconds / 1e6;
    _samples
      ..add((t, p))
      ..removeWhere((s) => t - s.$1 > _window);
  }

  /// Units per second at [now]. A finger that paused before lifting has none.
  Offset at(Duration now) {
    final t = now.inMicroseconds / 1e6;
    final live = _samples.where((s) => t - s.$1 <= _window).toList();
    if (live.length < 2) return Offset.zero;
    final span = live.last.$1 - live.first.$1;
    if (span < 0.004) return Offset.zero;
    return (live.last.$2 - live.first.$2) / span;
  }
}
