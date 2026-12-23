import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import 'darkroom.dart';
import 'demo.dart';
import 'prints.dart';
import 'scene_painter.dart';

/// Looks for the settings tool/record.sh leaves in the app's temp folder.
Future<bool> exportRequested(Prints prints) async {
  final file = File('${Directory.systemTemp.path}/take.json');
  if (!file.existsSync()) return false;
  final settings = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
  file.deleteSync();
  await exportTake(
    prints,
    const Size(402, 874),
    settings.cast<String, String>(),
  );
  return true;
}

/// Renders the demo take off-screen at a fixed time step and streams raw
/// frames to a local socket, so the video is smooth whatever machine made it.
/// See tool/record.sh.
Future<void> exportTake(
  Prints prints,
  Size size,
  Map<String, String> env,
) async {
  final fps = int.parse(env['fps'] ?? '60');
  final ratio = double.parse(env['scale'] ?? '3');
  final from = double.parse(env['from'] ?? '0');
  final to = double.parse(env['to'] ?? '20');
  final out = await Socket.connect(
    InternetAddress(env['socket']!, type: InternetAddressType.unix),
    0,
  );

  final fit = Fit(size);
  final room = Darkroom()..height = fit.height;
  final finger = ValueNotifier<Offset?>(null);
  final demo = Demo(room, fit, finger, direct: true);
  final painter = ScenePainter(room, prints, finger: finger);
  final w = (size.width * ratio).floor() & ~1;
  final h = (size.height * ratio).floor() & ~1;

  final skip = 60 ~/ fps;
  for (var i = 0; i < to * 60; i++) {
    demo.advance(1 / 60);
    room.advance(1 / 60);
    if (i % skip != 0 || i < from * 60) continue;
    final recorder = ui.PictureRecorder();
    painter.paint(Canvas(recorder)..scale(ratio), size);
    final picture = recorder.endRecording();
    final image = await picture.toImage(w, h);
    final data = await image.toByteData();
    out.add(data!.buffer.asUint8List());
    await out.flush();
    image.dispose();
    picture.dispose();
  }
  await out.close();
  out.destroy();
}
