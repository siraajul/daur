import 'package:daur/dau.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  Widget app(Widget child, {bool still = false}) => MaterialApp(
    builder: (c, w) => MediaQuery(
      data: MediaQuery.of(c).copyWith(disableAnimations: still),
      child: w!,
    ),
    home: Center(child: child),
  );

  for (final mood in DauMood.values) {
    testWidgets('$mood moves through its three loops, then rests', (
      tester,
    ) async {
      await tester.pumpWidget(app(Dau(mood: mood, facesLeft: true)));
      for (var i = 0; i < 100; i++) {
        await tester.pump(const Duration(milliseconds: 50));
        expect(tester.takeException(), isNull);
      }
      expect(tester.hasRunningAnimations, isFalse);
    });
  }

  testWidgets('stands still when the phone asks for less motion', (
    tester,
  ) async {
    await tester.pumpWidget(app(const Dau(mood: DauMood.cheer), still: true));
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('is read out only when it has a label', (tester) async {
    await tester.pumpWidget(
      app(const Dau(mood: DauMood.waiting, label: 'Dau waits')),
    );
    expect(find.bySemanticsLabel('Dau waits'), findsOneWidget);
  });
}
