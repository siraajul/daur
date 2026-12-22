import 'package:daur/opening.dart';
import 'package:daur/splash.dart';
import 'package:daur/store.dart';
import 'package:daur/theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late Store s;
  late int taps;

  Future<GlobalKey<DayOpeningState>> open(
    WidgetTester tester, {
    int hour = 7,
    double scale = 1,
    bool still = false,
    Size size = const Size(360, 640),
  }) async {
    SharedPreferences.setMockInitialValues({});
    s = await Store.load();
    s.finishOnboarding(start: DateTime.now(), kg: 80);
    s.gymDays = {1, 2, 3, 4, 5, 6, 7};
    taps = 0;
    SplashIntro.done.value = false;
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final key = GlobalKey<DayOpeningState>(), n = DateTime.now();
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.light),
        builder: (c, child) => MediaQuery(
          data: MediaQuery.of(c).copyWith(
            textScaler: TextScaler.linear(scale),
            disableAnimations: still,
          ),
          child: child!,
        ),
        home: DayOpening(
          key: key,
          store: s,
          now: () => DateTime(n.year, n.month, n.day, hour),
          child: Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => taps++,
                child: const Text('the day'),
              ),
            ),
          ),
        ),
      ),
    );
    return key;
  }

  Future<void> run(WidgetTester tester, int ms) async {
    for (var i = 0; i < ms ~/ 20; i++) {
      await tester.pump(const Duration(milliseconds: 20));
    }
  }

  testWidgets(
    'greets once the splash clears, then the day comes up by itself',
    (tester) async {
      await open(tester);
      await run(tester, 3000);
      expect(find.text('Good morning,'), findsOneWidget); // still waiting
      // on a page of its own: without one, Flutter underlines text in yellow
      final style = DefaultTextStyle.of(
        tester.element(find.text('Good morning,')),
      ).style;
      expect(style.decoration, isNot(TextDecoration.underline));
      expect(find.textContaining('8 things to do today'), findsOneWidget);
      expect(find.textContaining("First: Last night's sleep"), findsOneWidget);
      SplashIntro.done.value = true;
      await run(tester, 1300);
      expect(find.text('Good morning,'), findsOneWidget);
      await run(tester, 1300);
      expect(find.text('Good morning,'), findsNothing);
      await tester.tap(find.text('the day'));
      expect(taps, 1);
    },
  );

  testWidgets('a tap or a drag brings the day up at once', (tester) async {
    await open(tester);
    await tester.tapAt(const Offset(100, 100));
    await run(tester, 900);
    expect(find.text('Good morning,'), findsNothing);
    expect(taps, 0); // the tap only opened it

    await open(tester);
    await tester.fling(
      find.byKey(const ValueKey('touch')),
      const Offset(0, -200),
      900,
    );
    await run(tester, 900);
    expect(find.text('Good morning,'), findsNothing);
  });

  testWidgets('counts what is left; evening, large text, small phone', (
    tester,
  ) async {
    await open(tester, hour: 19, scale: 2, size: const Size(320, 568));
    // sleep and the scale are no longer asked about: four meals, gym, walk
    expect(find.textContaining('6 things to do today'), findsOneWidget);
    expect(find.text('Good evening,'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('no greeting with animations off; greets again when told', (
    tester,
  ) async {
    final off = await open(tester, still: true);
    expect(find.text('Good morning,'), findsNothing);
    off.currentState!.greet();
    await tester.pump();
    expect(find.text('Good morning,'), findsNothing);

    await tester.pumpWidget(const SizedBox());
    final key = await open(tester);
    key.currentState!.skip(); // opened from a notification
    await tester.pump();
    expect(find.text('Good morning,'), findsNothing);
    SplashIntro.done.value = true;
    key.currentState!.greet();
    await tester.pump();
    expect(find.text('Good morning,'), findsOneWidget);
    await run(tester, 2600);
    expect(find.text('Good morning,'), findsNothing);
  });
}
