import 'package:darkroom/darkroom.dart';
import 'package:darkroom/physics.dart';
import 'package:darkroom/roll.dart';
import 'package:flutter_test/flutter_test.dart';

/// Moves a finger through the room the way the app does, at 60 Hz.
class Hand {
  Hand(this.room);
  final Darkroom room;
  int _id = 0;
  double _t = 0;

  void wait(double seconds) {
    for (var i = 0; i < seconds * 60; i++) {
      _t += 1 / 60;
      room.advance(1 / 60);
    }
  }

  Duration get _stamp => Duration(microseconds: (_t * 1e6).round());

  void drag(Offset from, Offset to, {double seconds = 0.4, bool lift = true}) {
    _id++;
    room.pointerDown(_id, from, _stamp);
    final n = (seconds * 60).round();
    for (var i = 1; i <= n; i++) {
      wait(1 / 60);
      room.pointerMove(_id, Offset.lerp(from, to, i / n)!, _stamp);
    }
    if (lift) room.pointerUp(_id, to, _stamp);
  }

  void developCentreFrame() {
    drag(Offset(201, room.filmY), room.tray.center);
    wait(12);
  }

  void pastePrint(Offset at) {
    drag(room.tray.center, at, seconds: 1.4);
    wait(5);
  }
}

void main() {
  late Darkroom room;
  late Hand hand;
  setUp(() {
    room = Darkroom();
    hand = Hand(room);
  });

  group('film', () {
    test('coasts after release, then stops square on a frame', () {
      hand.drag(
        Offset(330, room.filmY),
        Offset(130, room.filmY),
        seconds: 0.15,
      );
      final released = room.film.offset;
      hand.wait(0.3);
      expect(room.film.offset, greaterThan(released + 100));
      hand.wait(8);
      expect(room.film.offset % Dim.pitch, closeTo(0, 0.5));
      expect(room.film.velocity.abs(), lessThan(0.5));
    });

    test('springs back from both ends', () {
      final film = FilmRoll(frames: 4, pitch: 100)..release(-5000);
      for (var i = 0; i < 2000; i++) {
        film.step(1 / 240);
      }
      expect(film.offset, closeTo(0, 0.5));
      film.release(5000);
      for (var i = 0; i < 4000; i++) {
        film.step(1 / 240);
      }
      expect(film.offset, closeTo(300, 0.5));
    });

    test('tapping a neighbour brings it to the centre', () {
      final next = room.slotOf(1);
      hand.drag(next, next, seconds: 0.05);
      hand.wait(4);
      expect(room.film.nearest, 1);
      expect(room.film.offset, closeTo(Dim.pitch, 0.5));
    });

    test('unwrap undoes wrap across the visible strip', () {
      for (var d = -250.0; d <= 250; d += 10) {
        expect(Darkroom.unwrap(Darkroom.wrap(d).$1), closeTo(d, 1e-6));
      }
    });
  });

  group('tray', () {
    test('a dropped negative develops fully', () {
      hand.drag(Offset(201, room.filmY), room.tray.center);
      expect(room.stage, Stage.developing);
      expect(room.light, 0);
      hand.wait(12);
      expect(room.stage, Stage.ready);
      expect(room.develop, 1);
      expect(room.light, 1);
    });

    test('a negative let go elsewhere slides back into the strip', () {
      hand.drag(Offset(201, room.filmY), Offset(201, room.tray.bottom + 60));
      expect(room.stage, Stage.returning);
      expect(room.used, {0});
      hand.wait(3);
      expect(room.stage, Stage.none);
      expect(room.used, isEmpty);
    });

    test('rocking the tray develops faster', () {
      final still = Darkroom();
      for (final r in [room, still]) {
        Hand(r).drag(Offset(201, r.filmY), r.tray.center);
      }
      final a = room.tray.center - const Offset(80, 0);
      final b = room.tray.center + const Offset(80, 0);
      for (var i = 0; i < 3; i++) {
        hand.drag(a, b, seconds: 0.5);
        hand.drag(b, a, seconds: 0.5);
      }
      Hand(still).wait(3);
      expect(room.develop, greaterThan(still.develop * 1.3));
    });

    test('takes one print at a time', () {
      hand.drag(Offset(201, room.filmY), room.tray.center);
      hand.drag(room.slotOf(1) - const Offset(20, 0), room.tray.center);
      expect(room.used, {0});
      expect(room.refusal, greaterThan(0));
    });
  });

  group('scrapbook', () {
    test('one drag carries a print from the tray onto a page', () {
      hand.developCentreFrame();
      hand.pastePrint(const Offset(205, 540));
      expect(room.stage, Stage.none);
      expect(room.atBook, isTrue);
      expect(room.pages[1].prints.single.exposure, 0);
      expect(room.openPage, 1);
    });

    test('a print put back in the tray stays ready', () {
      hand.developCentreFrame();
      final c = room.tray.center;
      hand.drag(c, c + const Offset(20, 10));
      hand.wait(1);
      expect(room.stage, Stage.ready);
      expect(room.atBook, isFalse);
    });

    test('pages turn both ways but never past the ends', () {
      room.openBook();
      hand.wait(5);
      hand.drag(const Offset(350, 400), const Offset(50, 400));
      hand.wait(3);
      final start = room.openPage;
      expect(start, 1);
      hand.drag(const Offset(90, 400), const Offset(350, 400));
      hand.wait(3);
      expect(room.openPage, start - 1);
      for (var i = 0; i < 3; i++) {
        hand.drag(const Offset(90, 400), const Offset(350, 400));
        hand.wait(3);
      }
      expect(room.openPage, 0);
      for (var i = 0; i < 12; i++) {
        hand.drag(const Offset(350, 400), const Offset(50, 400));
        hand.wait(3);
      }
      expect(room.turned, lessThanOrEqualTo(room.leaves.length));
      expect(room.leaves.every((l) => !l.moving), isTrue);
    });

    test('a half-hearted turn falls back', () {
      room.openBook();
      hand.wait(5);
      final page = room.openPage;
      hand.drag(const Offset(350, 400), const Offset(300, 400), seconds: 1);
      hand.wait(3);
      expect(room.openPage, page);
    });

    test('has room for the whole roll without covering anything', () {
      for (var i = 0; i < roll.length; i++) {
        room.film.offset = i * Dim.pitch;
        room.film.velocity = 0;
        hand.developCentreFrame();
        hand.pastePrint(const Offset(205, 540));
        room.closeBook();
        hand.wait(5);
      }
      expect(room.rollFinished, isTrue);
      for (final page in room.pages) {
        expect(page.prints.length, lessThanOrEqualTo(2));
        if (page.prints.length == 2) {
          final gap = page.prints[0].center - page.prints[1].center;
          expect(gap.dy.abs(), greaterThan(200));
        }
      }
      room.newRoll();
      expect(room.used, isEmpty);
    });
  });
}
