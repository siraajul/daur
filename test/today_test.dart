import 'package:daur/add_sheet.dart';
import 'package:daur/day.dart';
import 'package:daur/journey.dart';
import 'package:daur/onboarding.dart';
import 'package:daur/plan.dart';
import 'package:daur/session.dart';
import 'package:daur/store.dart';
import 'package:daur/theme.dart';
import 'package:daur/today.dart';
import 'package:firebase_core/firebase_core.dart';
// ignore: depend_on_referenced_packages
import 'package:firebase_core_platform_interface/test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' hide StepState;
import 'package:shared_preferences/shared_preferences.dart';

DateTime at(int h, [int m = 0]) {
  final t = DateTime.now();
  return DateTime(t.year, t.month, t.day, h, m);
}

Future<Store> newStore() async {
  SharedPreferences.setMockInitialValues({});
  final s = await Store.load();
  s.finishOnboarding(start: DateTime.now(), kg: 80);
  s.gymDays = {
    for (var d = 1; d <= 7; d++) d,
  }; // the same path whatever day the tests run
  return s;
}

Future<void> show(
  WidgetTester tester,
  Store store,
  Widget Function() page, {
  double scale = 1,
}) async {
  tester.view.physicalSize = const Size(411, 2400);
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);
  await tester.pumpWidget(
    MaterialApp(
      theme: buildTheme(Brightness.light),
      home: ListenableBuilder(
        listenable: store,
        builder: (_, _) => Scaffold(body: page()),
      ),
    ),
  );
  await settle(tester);
}

/// Long enough for the slide-ins and springs; pumpAndSettle never ends beside a living animation.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 600));
  }
}

Future<Store> pumpToday(
  WidgetTester tester,
  DateTime now, {
  double scale = 1,
}) async {
  final store = await newStore();
  await show(
    tester,
    store,
    () => TodayScreen(
      store: store,
      steps: null,
      onRefreshSteps: () async {},
      now: () => now,
    ),
    scale: scale,
  );
  return store;
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    setupFirebaseCoreMocks();
    await Firebase.initializeApp(); // Today shows helpers' notes: signed out here
  });

  test('the day is one path, and one step at a time comes up', () async {
    final s = await newStore();
    String? now(int h, [int m = 0]) =>
        nowStep(dayPlan(s, at(h, m)), at(h, m))?.id;
    expect(
      [for (final x in dayPlan(s, at(9))) x.id],
      ['sleep', 'weigh', 'm1', 'm2', 'm3', 'gym', 'm4', 'walk'],
    );
    expect(now(8, 30), 'sleep'); // the morning goes in order
    s.setSleep(420);
    expect(now(8, 30), 'weigh');
    s.pass('weigh'); // let go: gone for today
    expect(now(8, 30), 'm1');
    s.logMeal(meals[0]);
    expect(now(10), 'm2'); // nothing due: what comes next
    s.unlogMeal(meals[0]);
    expect(now(13, 30), 'm2'); // lunch time: lunch first
    s.logMeal(meals[1]);
    expect(now(13, 45), 'm1'); // then the breakfast nobody logged
    s.skipMeal(meals[0]);
    expect(now(18, 10), 'gym');
    s.logSet(s.dayExercises.first, 10, 40);
    expect(now(18, 30), 'gym'); // begun, not finished
    s.pass('gym'); // stopping early still counts as trained
    expect(
      dayPlan(s, at(19)).firstWhere((x) => x.id == 'gym').state,
      DayState.done,
    );
    s.logMeal(meals[2]);
    expect(now(21, 30), 'm4'); // the walk waits behind dinner
    s.logMeal(meals[3]);
    expect(now(21, 30), 'walk');
    s.setManualSteps(9000);
    expect(now(21, 30), isNull); // the day is closed

    s.setGymDay(DateTime.now().weekday, false);
    s.clearGymTicks();
    s.gymHistory.clear();
    expect(dayPlan(s, at(9)).any((x) => x.id == 'gym'), isFalse); // a rest day
  });

  test(
    'skipped steps, training days and hour are kept, and only for their day',
    () async {
      final s = await newStore();
      s.pass('walk');
      s.setGymHour(7);
      s.gymDays = {1, 5};
      s.setGymDay(5, false);
      await Future<void>.delayed(Duration.zero);
      final again = await Store.load();
      expect((again.isPassed('walk'), again.gymHour), (true, 7));
      expect(again.gymDays, {1});
      again.today = '2000-01-01';
      expect(again.isPassed('walk'), isFalse);
    },
  );

  for (final scale in [1.0, 1.6]) {
    testWidgets('setup asks the training days, then starts day 1 ($scale)', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      final s = await Store.load();
      await show(tester, s, () => OnboardingScreen(store: s), scale: scale);
      expect(find.text('Where you start'), findsOneWidget);
      expect(find.text('Next'), findsNothing); // no weight, no way on
      expect(find.text('Skip'), findsNothing);
      await tester.tap(find.text('Enter your weight'));
      await settle(tester);
      await tester.enterText(find.byType(TextField), '65,5');
      await tester.tap(find.text('Save'));
      await settle(tester);
      expect(find.text('65.5 kg'), findsWidgets);
      await tester.tap(find.text('Next'));
      await settle(tester);
      expect(find.text('About you'), findsOneWidget);
      await tester.tap(find.text('Next'));
      await settle(tester);
      expect(find.text('When do you train?'), findsOneWidget);
      await tester.tap(find.text('Sat'));
      await tester.tap(find.text('Sun'));
      await tester.tap(find.text('Morning'));
      await settle(tester);
      expect(s.gymDays, {DateTime.sunday, DateTime.monday, DateTime.wednesday});
      expect(s.gymHour, 7);
      await tester.tap(find.text('Next'));
      await settle(tester);
      expect(find.text('Steps from your phone'), findsOneWidget);
      await tester.tap(find.text('Next'));
      await settle(tester);
      expect(find.text('7 days in a row'), findsOneWidget);
      expect(find.text('Start day 1'), findsOneWidget);
      // one says yes, the other starts without
      await tester.tap(
        find.text(scale == 1 ? 'I\'m in' : 'Start without a goal'),
      );
      await settle(tester);
      expect(s.streakGoal, scale == 1 ? 7 : 0);
      expect([s.goalOn, s.offerGoal], [scale == 1, false]);
      expect(s.onboarded, isTrue);
      expect(s.startKg, 65.5);
      expect(s.weighedToday, isTrue); // not asked for the same number twice
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('the morning runs itself: sleep, scale, breakfast, then lunch', (
    tester,
  ) async {
    final store = await pumpToday(tester, at(8, 30));
    await tester.tap(find.text('7 h'));
    await settle(tester);
    expect(store.sleepMin, 420);
    await tester.tap(find.text('Enter weight'));
    await settle(tester);
    await tester.enterText(
      find.byType(TextField),
      '8',
    ); // impossible: refused out loud
    await tester.tap(find.text('Save'));
    await settle(tester);
    expect(store.weighedToday, isFalse);
    expect(find.text('Between 20 and 300 kg'), findsOneWidget); // still open
    await tester.enterText(find.byType(TextField), '79.4');
    await tester.tap(find.text('Save'));
    await settle(tester);
    expect(store.latestKg, 79.4);
    await tester.tap(find.text('Nice')); // the first weigh-in's medal
    await settle(tester);
    await tester.tap(
      find.text('Eggs + roti'),
    ); // another plate, right on the card
    await settle(tester);
    await tester.tap(find.text('Ate this'));
    await settle(tester);
    expect(store.chosen(meals[0]).name, 'Eggs + roti');
    expect(store.done.keys, ['m1']);
    expect(find.text('Next · 13:00'), findsWidgets);
  });

  testWidgets('sleep by the slider; the thrown card leaves nothing behind', (
    tester,
  ) async {
    final s = await pumpToday(tester, at(7));
    await tester.tap(find.text('Other'));
    await settle(tester);
    expect(find.text('Well rested'), findsOneWidget);
    // slowly, frame by frame: every mood on the way has to draw
    final finger = await tester.startGesture(
      tester.getCenter(find.byType(Slider)) - const Offset(20, 0),
    );
    for (var i = 0; i < 40; i++) {
      await finger.moveBy(const Offset(-4, 0));
      await tester.pump(const Duration(milliseconds: 24));
      expect(tester.takeException(), isNull);
    }
    await finger.up();
    await settle(tester);
    expect(find.text('Short night'), findsOneWidget);
    await tester.tap(find.text('Save'));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Done'), findsOneWidget); // the stamp, on its way out
    await settle(tester);
    expect(s.sleepMin, lessThan(6 * 60));
    expect(find.text('Done'), findsNothing);
    expect(find.text('Enter weight'), findsOneWidget);
  });

  testWidgets(
    'two meals logged from the path both stay: Undo never sits on a +',
    (tester) async {
      final store = await pumpToday(tester, at(14));
      await tester.tap(find.byTooltip('Log breakfast'));
      await settle(tester);
      final undo = tester.getRect(find.text('Undo'));
      final plus = tester.getRect(find.byTooltip('Log lunch'));
      expect(undo.right < plus.left, isTrue);
      await tester.tap(find.byTooltip('Log lunch'));
      await settle(tester);
      expect(store.legsDone, 2);
    },
  );

  testWidgets('a skipped step can be taken back from the path', (tester) async {
    final store = await pumpToday(tester, at(8, 30));
    await tester.tap(find.text('Skip'));
    await settle(tester);
    expect(store.isPassed('sleep'), isTrue);
    expect(find.text('Weigh in'), findsWidgets);
    ScaffoldMessenger.of(tester.element(find.byType(TodayScreen)))
        .removeCurrentSnackBar();
    await settle(tester);
    await tester.tap(find.text('Undo'));
    await settle(tester);
    expect(store.isPassed('sleep'), isFalse);
  });

  testWidgets(
    'two weeks flat: a button sets the new target, Undo takes it back',
    (tester) async {
      final store = await pumpToday(tester, at(14));
      final t = DateTime.now();
      String ago(int d) => dayKey(DateTime(t.year, t.month, t.day - d));
      store.startDay = ago(40);
      for (final d in [16, 17, 18, 1, 2, 3]) {
        store.weights.add(Weigh(ago(d), 80));
      }
      store.dismissHint('x'); // tells the page
      await settle(tester);
      await tester.tap(find.text('+2,000 steps'));
      await settle(tester);
      expect(store.stepTargetOn(store.today), 12000);
      expect(find.text('Two weeks flat'), findsNothing);
      expect(find.textContaining('of 12,000 steps'), findsOneWidget);
      await tester.tap(find.text('Undo'));
      await settle(tester);
      expect(store.stepTargetOn(store.today), 10000);
      expect(find.text('Two weeks flat'), findsOneWidget);
    },
  );

  testWidgets('a gym session leads from the first weight to the summary', (
    tester,
  ) async {
    final store = await newStore();
    store.exercises = ['Shoulder press', 'Chest press / bench press'];
    store.routine = {
      'Push': [...store.exercises],
      'Pull': [],
      'Legs': [],
    };
    await show(tester, store, () => SessionScreen(store: store));
    // the machine is taken: the other one first
    expect(find.text('Shoulder press'), findsOneWidget);
    await tester.tap(find.text('Machine taken? Do it later'));
    await settle(tester);
    const ex = 'Chest press / bench press';
    expect(find.text(ex), findsOneWidget);

    // the first time asks for a weight, and logs nothing without one
    await tester.tap(find.text('Set your weight'));
    await settle(tester);
    await tester.enterText(find.byType(TextField), '0');
    await tester.tap(find.text('Save'));
    await settle(tester);
    expect(find.text('Between 1 and 500 kg'), findsOneWidget); // still open
    expect(store.needsWeight(ex), isTrue);
    await tester.enterText(find.byType(TextField), '22.5');
    await tester.tap(find.text('Save'));
    await settle(tester);
    for (var set = 1; set <= 3; set++) {
      await tester.tap(find.text('Done, log set $set'));
      await settle(tester);
      expect(find.text('Rest'), findsOneWidget);
      await tester.tap(find.text('Start now'));
      await settle(tester);
    }
    expect(store.setsToday(ex).map((x) => x.kg), [22.5, 22.5, 22.5]);

    // over to the one left for later; stopping early closes the session
    expect(find.text('Shoulder press'), findsOneWidget);
    await tester.tap(find.text('Set your weight'));
    await settle(tester);
    await tester.enterText(find.byType(TextField), '10');
    await tester.tap(find.text('Save'));
    await settle(tester);
    await tester.tap(find.text('Done, log set 1'));
    await settle(tester);
    await tester.tap(find.text('Start now'));
    await settle(tester);
    await tester.tap(find.text('Stop at 1 set'));
    await settle(tester);
    expect(find.text('Push day done'), findsOneWidget);
    expect(find.text('All sets hit. Next time: 25 kg'), findsOneWidget);
    expect(
      dayPlan(store, at(20)).firstWhere((x) => x.id == 'gym').state,
      DayState.done,
    );
  });

  testWidgets('the + logs from anywhere, over the page it was opened on', (
    tester,
  ) async {
    final store = await newStore();
    await show(
      tester,
      store,
      () => Builder(
        builder: (context) => Center(
          child: TextButton(
            onPressed: () => showAddSheet(
              context,
              store,
              steps: null,
              onRefreshSteps: () async {},
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await settle(tester);
    await tester.tap(find.text('Glass of water'));
    await settle(tester);
    expect(store.water, 1);
    await tester.tap(find.text('Undo'));
    await settle(tester);
    expect(store.water, 0);
    await tester.tap(find.text('open'));
    await settle(tester);
    await tester.tap(find.text('Lunch'));
    await settle(tester);
    expect(find.text('Pick what you ate'), findsOneWidget);
  });

  testWidgets(
    'Plan: the road starts at today, and training days move the gym',
    (tester) async {
      final store = await newStore();
      final t = DateTime.now();
      store.startDay = dayKey(DateTime(t.year, t.month, t.day - 19)); // day 20
      await show(
        tester,
        store,
        () => PlanScreen(store: store, onPickStart: () {}),
      );
      expect(
        find.text('In 9 days'),
        findsOneWidget,
      ); // 10,000 steps from day 29
      expect(find.text('Start'), findsNothing); // long behind
      final had = store.gymDays.length;
      await tester.tap(find.text('Fri'));
      await settle(tester);
      expect(store.gymDays.length, had - 1);
      await tester.tap(find.text('Morning'));
      await settle(tester);
      expect(store.gymHour, 7);
    },
  );

  testWidgets('large text fits on Today, Plan and the session', (tester) async {
    final store = await pumpToday(tester, at(14), scale: 1.6);
    await show(
      tester,
      store,
      () => PlanScreen(store: store, onPickStart: () {}),
      scale: 1.6,
    );
    await show(tester, store, () => SessionScreen(store: store), scale: 1.6);
    expect(tester.takeException(), isNull);
  });
}
