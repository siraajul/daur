import 'package:daur/burn.dart';
import 'package:daur/day.dart';
import 'package:daur/plan.dart';
import 'package:daur/reminders.dart';
import 'package:daur/store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:firebase_core/firebase_core.dart';
// ignore: depend_on_referenced_packages
import 'package:firebase_core_platform_interface/test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'today_test.dart' show at, newStore, pumpToday, settle, show;

/// Over the target by about [n] kcal, everything but burning and the walk behind them.
void eatOver(Store s, int n) {
  s.setSleep(420);
  s.logWeight(80);
  s.gymDays = {};
  for (final m in meals) {
    s.logMeal(m);
  }
  s.addExtras([Eaten('Biryani', s.kcalGoal - s.kcal + n, 20)]);
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    setupFirebaseCoreMocks();
    await Firebase.initializeApp();
  });

  test('over the target: a step to burn it off, before the walk', () async {
    final s = await newStore();
    eatOver(s, 60);
    expect(s.burnAsk, 0); // a few bites are inside the estimate's own error
    s.addExtras([const Eaten('Cola', 140, 0)]);
    expect(s.burnAsk, 200);
    expect(nowStep(dayPlan(s, at(22)), at(22))!.id, 'burn');
    // letting it go is for the day: the walk is next, and nothing asks again
    s.pass('burn');
    expect(nowStep(dayPlan(s, at(22)), at(22))!.id, 'walk');
    s.setReminders(true);
    expect(
      Reminders.plan(s, at(12), steps: 1000).any((x) => x.payload == 'burn'),
      isFalse,
    );
  });

  test('a meal whose time has come goes before burning', () async {
    final s = await newStore();
    s.gymDays = {};
    s.logMeal(meals[0]);
    s.logMeal(meals[1]);
    s.addExtras([Eaten('Feast', s.kcalGoal, 20)]);
    expect(nowStep(dayPlan(s, at(15)), at(15))!.id, 'burn');
    expect(nowStep(dayPlan(s, at(17)), at(17))!.id, meals[2].id);
  });

  test(
    'a feast asks for one evening\'s worth, and what you do counts',
    () async {
      final s = await newStore();
      eatOver(s, 900);
      expect(s.burnLeft, 900);
      expect(s.burnAsk, Store.burnMost);
      s.addMove(const Move('Badminton', 30, 180));
      expect(s.burnLeft, 720);
      expect(s.burnAsk, 120);
      s.addMove(const Move('Cycling', 25, 170));
      expect(s.burnAsk, 0);
      expect(
        dayPlan(s, at(22)).firstWhere((x) => x.id == 'burn').state,
        DayState.done,
      );
      final again = await Store.load(); // saved
      expect(again.moves.map((m) => m.name), ['Badminton', 'Cycling']);
      s.removeMove(0);
      expect(s.movedKcal, 170);
    },
  );

  test('gaining: going over is the point', () async {
    final s = await newStore();
    s.setProfile(
      const Profile(male: true, age: 29, heightCm: 173, activity: 1, goal: 2),
    );
    eatOver(s, 500);
    expect(s.burnAsk, 0);
    expect(dayPlan(s, at(22)).any((x) => x.id == 'burn'), isFalse);
  });

  for (final scale in [1.0, 1.4]) {
    testWidgets('pick a way, do it, and the day is back on plan ($scale)', (
      tester,
    ) async {
      final s = await pumpToday(tester, at(22), scale: scale);
      eatOver(s, 250);
      await settle(tester);
      expect(find.text('Burn off 250 kcal'), findsNWidgets(2)); // card, path
      final way = burnWays.firstWhere((w) => w.$2 == 'Cycling');
      final min = hoursMinutes(s.minutesFor(250, way.$4));
      // the pills scroll sideways: the shortest walk to the others is a drag
      await tester.dragUntilVisible(
        find.text('Cycling $min'),
        find.byWidgetPredicate(
          (w) => w is ListView && w.scrollDirection == Axis.horizontal,
        ),
        const Offset(-120, 0),
      );
      await settle(tester);
      await tester.tap(find.text('Cycling $min'));
      await settle(tester);
      await tester.tap(find.text('I did it'));
      await settle(tester);
      expect(find.textContaining('back on plan'), findsOneWidget);
      await tester.tap(find.text('Save'));
      // the card is thrown off: frame by frame, so a bad curve would show
      for (var i = 0; i < 120; i++) {
        await tester.pump(const Duration(milliseconds: 16));
        expect(tester.takeException(), isNull);
      }
      expect(s.moves.single.name, 'Cycling');
      expect(s.burnAsk, 0);
      expect(find.text('Burned it off'), findsOneWidget);
      expect(
        find.text('${s.movedKcal} moved off'),
        findsOneWidget,
      ); // Food card
      await tester.tap(find.text('Undo'));
      await settle(tester);
      expect(s.moves, isEmpty);
    });
  }

  testWidgets('the Burn page: a row logs, and a log can be taken back', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final s = await newStore();
    eatOver(s, 900);
    var walked = false;
    await show(
      tester,
      s,
      () => BurnScreen(store: s, onWalk: () => walked = true),
      scale: 1.3,
    );
    expect(find.text('Burn 300 today with'), findsOneWidget);
    await tester.tap(find.text('Brisk walk'));
    expect(walked, isTrue);
    await tester.tap(find.text('Badminton'));
    await settle(tester);
    await tester.tap(find.text('Save'));
    await settle(tester);
    expect(s.moves.single.name, 'Badminton');
    await tester.tap(find.byTooltip('Remove Badminton'));
    await settle(tester);
    expect(s.moves, isEmpty);
  });
}
