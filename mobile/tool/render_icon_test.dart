// Renders the launcher icon PNGs (mihrab arch + play mark on ink teal).
// Run from mobile/:  flutter test tool/render_icon_test.dart
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

const ink = Color(0xFF0F2A2B), brass = Color(0xFFC8A35A), paper = Color(0xFFF1EBDD);

Future<void> render(int size, String path, {bool round = false}) async {
  final rec = ui.PictureRecorder();
  final c = Canvas(rec);
  final s = size / 1024;
  final bg = Paint()..color = ink;
  if (round) {
    c.drawCircle(Offset(size / 2, size / 2), size / 2, bg);
  } else {
    c.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(0, 0, size.toDouble(), size.toDouble()), Radius.circular(size * .22)), bg);
  }
  c.scale(s);
  // the artwork is drawn on a 1024 canvas, scaled down to keep a margin
  c.translate(512 * .18, 512 * .18);
  c.scale(.82);
  final arch = Path()
    ..moveTo(322, 770)
    ..lineTo(322, 480)
    ..cubicTo(322, 370, 420, 300, 512, 238)
    ..cubicTo(604, 300, 702, 370, 702, 480)
    ..lineTo(702, 770)
    ..close();
  c.drawPath(arch, Paint()
    ..color = brass
    ..style = PaintingStyle.stroke
    ..strokeWidth = 46
    ..strokeJoin = StrokeJoin.round);
  final play = Path()
    ..moveTo(462, 452)
    ..lineTo(462, 650)
    ..lineTo(622, 551)
    ..close();
  c.drawPath(play, Paint()..color = paper);
  c.drawPath(play, Paint()
    ..color = paper
    ..style = PaintingStyle.stroke
    ..strokeWidth = 18
    ..strokeJoin = StrokeJoin.round);
  final img = await rec.endRecording().toImage(size, size);
  final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
  File(path)
    ..createSync(recursive: true)
    ..writeAsBytesSync(bytes!.buffer.asUint8List());
}

void main() {
  test('render launcher icons', () async {
    const sizes = {'mdpi': 48, 'hdpi': 72, 'xhdpi': 96, 'xxhdpi': 144, 'xxxhdpi': 192};
    for (final e in sizes.entries) {
      await render(e.value, 'android/app/src/main/res/mipmap-${e.key}/ic_launcher.png');
    }
    await render(512, 'assets/icon-512.png');
  });
}
