import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'darkroom.dart';
import 'demo.dart';
import 'export.dart';
import 'prints.dart';
import 'scene_painter.dart';

/// `--dart-define=DEMO=true` plays the 20 second take, by sending the app the
/// same pointer events a hand would.
const demoTake = bool.fromEnvironment('DEMO');

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle.light);
  runApp(
    const Directionality(
      textDirection: TextDirection.ltr,
      child: DarkroomApp(),
    ),
  );
}

class DarkroomApp extends StatefulWidget {
  const DarkroomApp({super.key});

  @override
  State<DarkroomApp> createState() => _DarkroomAppState();
}

class _DarkroomAppState extends State<DarkroomApp>
    with SingleTickerProviderStateMixin {
  final _room = Darkroom(
    onBump: (b) => switch (b) {
      Bump.tick => HapticFeedback.selectionClick(),
      Bump.soft => HapticFeedback.lightImpact(),
      Bump.firm => HapticFeedback.mediumImpact(),
    },
  );
  late final Ticker _ticker = createTicker(_tick);
  Duration _last = Duration.zero;
  bool _loading = false;
  Prints? _prints;
  Fit? _fit;
  Demo? _demo;
  final _finger = ValueNotifier<Offset?>(null);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _room.reduceMotion = MediaQuery.disableAnimationsOf(context);
    if (!_loading) {
      _loading = true;
      _load();
    }
  }

  Future<void> _load() async {
    final ratio = MediaQuery.devicePixelRatioOf(context);
    final prints = await Prints.load(ratio);
    if (!mounted) return;
    if (kDebugMode && await exportRequested(prints)) return;
    setState(() => _prints = prints);
    _ticker.start();
  }

  void _tick(Duration now) {
    final dt = math.min((now - _last).inMicroseconds / 1e6, 1 / 15);
    _last = now;
    if (demoTake && _fit != null) {
      (_demo ??= Demo(_room, _fit!, _finger)).advance(dt);
    }
    _room.advance(dt);
  }

  @override
  void dispose() {
    _ticker.dispose();
    _room.dispose();
    _finger.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final prints = _prints;
    if (prints == null) return const ColoredBox(color: Color(0xFF1C0302));
    return LayoutBuilder(
      builder: (context, box) {
        final fit = _fit = Fit(box.biggest);
        _room.height = fit.height;
        return Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: (e) => _room.pointerDown(
            e.pointer,
            fit.toWorld(e.localPosition),
            e.timeStamp,
          ),
          onPointerMove: (e) => _room.pointerMove(
            e.pointer,
            fit.toWorld(e.localPosition),
            e.timeStamp,
          ),
          onPointerUp: (e) => _room.pointerUp(
            e.pointer,
            fit.toWorld(e.localPosition),
            e.timeStamp,
          ),
          onPointerCancel: (e) => _room.pointerUp(
            e.pointer,
            fit.toWorld(e.localPosition),
            e.timeStamp,
            cancelled: true,
          ),
          child: _Spoken(
            room: _room,
            child: RepaintBoundary(
              child: CustomPaint(
                size: Size.infinite,
                painter: ScenePainter(_room, prints, finger: _finger),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// The scene is one canvas, so screen readers get it described, along with
/// actions that stand in for each drag.
class _Spoken extends StatelessWidget {
  const _Spoken({required this.room, required this.child});

  final Darkroom room;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: room,
      child: child,
      builder: (context, child) => Semantics(
        container: true,
        liveRegion: true,
        label: room.atBook ? 'Scrapbook' : 'Darkroom bench',
        value: room.atBook
            ? 'Page ${room.openPage + 1} of ${Darkroom.pageCount - 1}'
            : 'Frame ${room.film.nearest + 1}. ${room.hint}',
        customSemanticsActions: room.atBook
            ? {
                const CustomSemanticsAction(label: 'Next page'): () =>
                    room.turnPage(1),
                const CustomSemanticsAction(label: 'Previous page'): () =>
                    room.turnPage(-1),
                const CustomSemanticsAction(label: 'Back to the film'):
                    room.closeBook,
              }
            : {
                const CustomSemanticsAction(label: 'Next frame'): () =>
                    room.nudgeTo(room.film.nearest + 1),
                const CustomSemanticsAction(label: 'Previous frame'): () =>
                    room.nudgeTo(room.film.nearest - 1),
                if (room.stage == Stage.none)
                  const CustomSemanticsAction(label: 'Develop this frame'):
                      room.developNearest,
                if (room.stage == Stage.ready)
                  const CustomSemanticsAction(label: 'Put print in scrapbook'):
                      room.pasteDeveloped,
                const CustomSemanticsAction(label: 'Open scrapbook'):
                    room.openBook,
              },
        child: child,
      ),
    );
  }
}
