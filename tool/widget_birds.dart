// Draws the birds the home-screen widgets show, from the app's own (lib/dau.dart). Run after changing it:
//   flutter test tool/widget_birds.dart
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:daur/dau.dart';
import 'package:daur/theme.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _android = 'android/app/src/main/res/drawable-nodpi';
const _ios = 'ios/DaurWidget/Assets.xcassets';

void main() {
  void write(String path, List<int> bytes) => File(path)
    ..createSync(recursive: true)
    ..writeAsBytesSync(bytes);
  void json(String path, Object o) => write(path, utf8.encode('${const JsonEncoder.withIndent('  ').convert(o)}\n'));
  const info = {'author': 'xcode', 'version': 1};

  for (final mood in [DauMood.cheer, DauMood.waiting, DauMood.tired]) {
    testWidgets(mood.name, (tester) async {
      final set = '$_ios/dau_${mood.name}.imageset';
      for (final b in Brightness.values) {
        final name = 'dau_${mood.name}${b == Brightness.dark ? '_night' : ''}.png';
        final key = GlobalKey();
        await tester.pumpWidget(
          MaterialApp(
            key: ValueKey(b),
            theme: buildTheme(b),
            builder: (c, w) => MediaQuery(
              data: MediaQuery.of(c).copyWith(disableAnimations: mood != DauMood.tired),
              child: w!,
            ),
            home: Center(child: RepaintBoundary(key: key, child: Dau(mood: mood, size: 80))),
          ),
        );
        // asleep: caught with the eye shut. Half open, it reads as cross in a still picture
        if (mood == DauMood.tired) await tester.pump(const Duration(milliseconds: 920));
        await tester.runAsync(() async {
          final img = await (key.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage(pixelRatio: 3);
          final png = (await img.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
          write('$_android/$name', png);
          write('$set/$name', png);
        });
      }
      json('$set/Contents.json', {
        'images': [
          {'filename': 'dau_${mood.name}.png', 'idiom': 'universal', 'scale': '3x'},
          {
            'appearances': [
              {'appearance': 'luminosity', 'value': 'dark'},
            ],
            'filename': 'dau_${mood.name}_night.png',
            'idiom': 'universal',
            'scale': '3x',
          },
        ],
        'info': info,
      });
      json('$_ios/Contents.json', {'info': info});
    });
  }
}
