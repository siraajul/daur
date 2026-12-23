import 'dart:io';
import 'dart:ui' as ui;

import 'package:daur/coach.dart' show freezeSaved;
import 'package:daur/day_end.dart';
import 'package:daur/plan.dart';
import 'package:daur/reminders.dart';
import 'package:daur/store.dart';
import 'package:daur/theme.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _t = DateTime.now();
DateTime at(int h, [int m = 0]) => DateTime(_t.year, _t.month, _t.day, h, m);
String ago(int d) => dayKey(DateTime(_t.year, _t.month, _t.day - d));

Future<Store> newStore() async {
  SharedPreferences.setMockInitialValues({});
  final s = await Store.load();
  s.finishOnboarding(start: DateTime(_t.year, _t.month, _t.day - 30), kg: 80);
  s.gymDays = {for (var d = 1; d <= 7; d++) d};
  return s;
}

final _page = GlobalKey();

/// A page of [size] at [scale] text, and [open] tapped on it.
Future<void> _open(WidgetTester tester, Size size, double scale, void Function(BuildContext) open) async {
  tester.view.physicalSize = size * 2;
  tester.view.devicePixelRatio = 2;
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);
  await tester.pumpWidget(
    RepaintBoundary(
      key: _page,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildTheme(Brightness.light),
        home: Builder(builder: (c) => TextButton(onPressed: () => open(c), child: const Text('open'))),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 500));
  }
}

/// With SHOT set to a folder, what's on screen as a picture.
Future<void> _shot(WidgetTester tester, String name) async {
  final dir = Platform.environment['SHOT'];
  if (dir == null) return;
  await tester.runAsync(() async {
    final img = await (_page.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage(pixelRatio: 2);
    final png = await img.toByteData(format: ui.ImageByteFormat.png);
    File('$dir/$name.png').writeAsBytesSync(png!.buffer.asUint8List());
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('one logged meal keeps the streak', () {
    test('today counts from the first meal, and stops counting if it is taken back', () async {
      final s = await newStore();
      for (var d = 1; d <= 5; d++) {
        s.kcalHistory[ago(d)] = 450; // one meal a day
        s.lapHistory[ago(d)] = 1;
      }
      expect(s.streak, 5);
      s.logMeal(meals.first);
      expect([s.streak, s.bestStreak], [6, 6]);
      s.unlogMeal(meals.first);
      expect(s.streak, 5);
    });

    test('a skip, or a meal the fasting plan leaves out, is not enough', () async {
      final s = await newStore();
      s.lapHistory[ago(1)] = 1; // only the fasted breakfast: nothing logged
      s.setFast('16:8');
      expect(s.legsDone, 1);
      expect(s.streak, 0);
      s.skipMeal(meals[1]);
      expect(s.streak, 0);
      s.logMeal(meals[3]);
      expect(s.streak, 1);
    });

    test('the 7th day earns a freeze at its first meal, once', () async {
      final s = await newStore();
      for (var d = 1; d <= 6; d++) {
        s.kcalHistory[ago(d)] = 450;
      }
      s.logMeal(meals[0]);
      s.logMeal(meals[1]);
      expect([s.streak, s.freezes], [7, 1]);
    });

    test('the 21:30 reminder: one meal keeps it; after that no threat', () async {
      final s = await newStore();
      s.kcalHistory[ago(1)] = 450;
      s.setReminders(true);
      ({String title, String body}) tonight() {
        final x = Reminders.plan(s, at(12)).firstWhere((x) => x.channel == 'streak' && x.when.day == _t.day);
        return (title: x.title, body: x.body);
      }

      expect(tonight(), (title: 'Your 1-day streak ends at midnight', body: 'One logged meal keeps it.'));
      s.freezes = 1; // a freeze would cover it
      expect(tonight().title, 'Keep your 1-day streak');
      s.logMeal(meals.first);
      expect(tonight().title, 'Close today');
      expect(tonight().body, startsWith('Your streak is safe.'));
    });
  });

  group('a freeze that saves the streak', () {
    /// [kept] days logged before [missed] nobody opened, then the day turns.
    Future<Store> missed(int missed, {required int freezes, int kept = 5}) async {
      final s = await newStore();
      for (var d = missed + 1; d <= missed + kept; d++) {
        s.kcalHistory[ago(d)] = 450;
      }
      s.freezes = freezes;
      s.today = ago(1);
      s.rollover();
      return s;
    }

    test('is news once, even if the day turned with the app closed', () async {
      final s = await missed(1, freezes: 1);
      expect([s.streak, s.freezes], [5, 0]);
      await s.saved;
      final again = await Store.load(); // the widget's own refresh turned the day
      expect(again.takeFreezeNews(), [ago(1)]);
      expect(again.takeFreezeNews(), isEmpty);
      await again.saved;
      expect((await Store.load()).freezeNews, isEmpty);
    });

    test('two days take two, oldest first; too few freezes are no news', () async {
      expect((await missed(2, freezes: 2)).takeFreezeNews(), [ago(2), ago(1)]);
      final short = await missed(2, freezes: 1);
      expect([short.streak, short.freezes], [0, 1]);
      expect(short.takeFreezeNews(), isEmpty);
    });

    test('says nothing once the streak has ended anyway', () async {
      final s = await missed(1, freezes: 1);
      s.kcalHistory.clear();
      s.frozenDays.clear();
      expect(s.takeFreezeNews(), isEmpty);
      expect(s.freezeNews, isEmpty);
    });

    for (final (size, scale) in [(const Size(411, 891), 1.0), (const Size(320, 568), 2.0)]) {
      testWidgets('the message fits ${size.width.round()} wide at $scale×', (tester) async {
        final s = (await tester.runAsync(() => missed(2, freezes: 2)))!;
        await _open(tester, size, scale, (c) => freezeSaved(c, s, s.takeFreezeNews()));
        expect(tester.takeException(), isNull);
        expect(find.text('Your 5-day streak is safe'), findsOneWidget);
        expect(find.textContaining('2 freezes covered '), findsOneWidget);
        expect(find.text('No freezes left · 2 more days earn one'), findsOneWidget);
        await _shot(tester, 'freeze_${size.width.round()}');
        await tester.ensureVisible(find.text('Keep it going'));
        await tester.tap(find.text('Keep it going'));
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        expect(find.text('Keep it going'), findsNothing);
      });
    }
  });

  group('the first goal', () {
    test('runs to seven days in a row, survives a break, and is met once', () async {
      final s = await newStore();
      expect([s.offerGoal, s.goalOn], [true, false]); // set up before goals existed
      s.setStreakGoal(Store.firstGoal);
      expect([s.offerGoal, s.goalOn, s.goalMet], [false, true, false]);
      await s.saved;
      expect((await Store.load()).goalOn, isTrue);
      s.kcalHistory[ago(9)] = 450; // a broken run changes nothing
      expect(s.goalOn, isTrue);
      for (var d = 1; d <= 6; d++) {
        s.kcalHistory[ago(d)] = 450;
      }
      expect(s.goalOn, isTrue);
      s.logMeal(meals.first);
      expect([s.goalOn, s.goalMet], [false, true]);
      s.kcalHistory[ago(7)] = 450; // day 8
      expect([s.goalOn, s.goalMet, s.offerGoal], [false, false, false]);
    });

    test('no goal once said no, or once seven days are behind them', () async {
      final s = await newStore();
      s.setStreakGoal(0);
      expect([s.offerGoal, s.goalOn, s.goalMet], [false, false, false]);
      s.streakGoal = null;
      for (var d = 1; d <= 7; d++) {
        s.kcalHistory[ago(d)] = 450;
      }
      expect(s.offerGoal, isFalse);
    });

    for (final (size, scale) in [(const Size(411, 891), 1.0), (const Size(320, 568), 2.0)]) {
      testWidgets('is offered on the day\'s last page, then counted there (${size.width.round()}, $scale×)', (
        tester,
      ) async {
        final s = (await tester.runAsync(newStore))!;
        s.kcalHistory[ago(1)] = 450;
        s.logMeal(meals.first);
        await _open(tester, size, scale, (c) => showDayEnd(c, s));
        expect(tester.takeException(), isNull);
        await tester.ensureVisible(find.text('I\'m in'));
        await tester.pump(const Duration(seconds: 1));
        await tester.tap(find.text('I\'m in'));
        for (var i = 0; i < 4; i++) {
          await tester.pump(const Duration(milliseconds: 500));
        }
        expect(tester.takeException(), isNull);
        expect(s.streakGoal, 7);
        expect(find.text('I\'m in'), findsNothing);
        expect(find.text('2 of 7 days to your first goal'), findsOneWidget);
        await _shot(tester, 'goal_${size.width.round()}');
      });
    }
  });

  group('the end of the day', () {
    test('comes once, in the evening with every meal settled, or when nothing is left', () async {
      final s = await newStore();
      for (final m in meals.take(3)) {
        s.logMeal(m);
      }
      expect(dayEnds(s, at(21)), isFalse); // dinner is open
      s.logMeal(meals[3]);
      expect(dayEnds(s, at(15)), isFalse); // the gym and the walk are ahead
      expect(dayEnds(s, at(21)), isTrue);
      s.pass('gym');
      expect(dayEnds(s, at(15), steps: 30000), isTrue); // all done, early
      s.endDay();
      expect(dayEnds(s, at(21)), isFalse);
      expect((await Store.load()).dayEnded, s.today); // not again after a restart
    });

    test('never on a day with nothing logged', () async {
      final s = await newStore();
      expect(dayEnds(s, at(23)), isFalse);
    });

    test('tomorrow\'s session follows today\'s, and a rest day has none', () async {
      final s = await newStore();
      expect(s.gymTomorrow, s.gymDay); // not trained today: still up
      s.gymDays = {};
      expect(s.gymTomorrow, isNull);
      s.gymDays = {_t.weekday % 7 + 1};
      expect(s.gymTomorrow, isNotNull);
    });
  });

  for (final (size, scale) in [
    (const Size(411, 891), 1.0),
    (const Size(320, 568), 1.0),
    (const Size(360, 640), 2.0),
  ]) {
    testWidgets('the page fits ${size.width.round()} wide at $scale× and closes', (tester) async {
      final s = (await tester.runAsync(newStore))!;
      for (var d = 1; d <= 5; d++) {
        if (d != 3) s.kcalHistory[ago(d)] = 1500;
      }
      s.frozenDays = {ago(3)};
      s.logMeal(meals.first);
      s.kcalHistory[ago(6)] = 1500;
      await _open(tester, size, scale, (c) => showDayEnd(c, s));
      expect(tester.takeException(), isNull);
      expect(find.text('Tomorrow makes 7'), findsOneWidget);
      expect(find.textContaining('earns a freeze'), findsOneWidget);
      await _shot(tester, 'dayend_${size.width.round()}');
      await tester.tap(find.text('See you tomorrow'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(DayEndScreen), findsNothing);
      expect(s.dayEnded, s.today);
    });
  }
}
