import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:daur/theme.dart';
import 'package:daur/your_data.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  final cloud = jsonEncode({
    'lapHistory': {'2026-12-20': 4, '2026-12-22': 3},
    'weights': [
      {'d': '2026-12-20', 'v': 71.24},
    ],
  });
  final here = jsonEncode({
    'lapHistory': {'2026-10-18': 2},
  });

  for (final scale in [1.0, 2.0]) {
    testWidgets('two copies: each says what it holds, and either can be kept ($scale×)', (tester) async {
      tester.view.physicalSize = const Size(360, 640) * 2;
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      final key = GlobalKey();
      bool? picked;
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: buildTheme(Brightness.light),
            builder: (c, child) => MediaQuery(
              data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(scale)),
              child: child!,
            ),
            home: Builder(
              builder: (c) => TextButton(
                onPressed: () async => picked = await whichCopyPop(c, cloud, here),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.textContaining('2 days logged'), findsOneWidget);
      expect(find.textContaining('71.2 kg'), findsOneWidget);
      expect(find.textContaining('1 day logged'), findsOneWidget);
      if (Platform.environment['SHOT'] case final String dir) {
        await tester.runAsync(() async {
          final img = await (key.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage(pixelRatio: 2);
          final png = await img.toByteData(format: ui.ImageByteFormat.png);
          File('$dir/copies_$scale.png').writeAsBytesSync(png!.buffer.asUint8List());
        });
      }
      await tester.ensureVisible(find.text('Keep this app\'s copy'));
      await tester.tap(find.text('Keep this app\'s copy'));
      await tester.pumpAndSettle();
      expect(picked, isFalse);
    });
  }
}
