// Draws the README's screenshots from the app itself, with made-up people and numbers. Run after a
// change to how a screen looks:
//   flutter test tool/screens.dart
// OUT=/some/folder writes them elsewhere, DARK=1 draws the night look, TALL=2400 shows more of the
// page, BN=1 draws it in Bangla, --name picks a few.
// ignore_for_file: invalid_use_of_visible_for_testing_member
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:daur/adaptive.dart';
import 'package:daur/badges.dart';
import 'package:daur/burn.dart';
import 'package:daur/cloud.dart';
import 'package:daur/coaching.dart';
import 'package:daur/collection.dart';
import 'package:daur/day_end.dart';
import 'package:daur/diet_chart.dart';
import 'package:daur/fasting.dart';
import 'package:daur/foods.dart';
import 'package:daur/journey.dart';
import 'package:daur/l10n.dart';
import 'package:daur/ma_page.dart';
import 'package:daur/meal_sheet.dart';
import 'package:daur/onboarding.dart';
import 'package:daur/opening.dart';
import 'package:daur/plan.dart';
import 'package:daur/progress.dart';
import 'package:daur/session.dart';
import 'package:daur/spending.dart';
import 'package:daur/store.dart';
import 'package:daur/streak.dart';
import 'package:daur/students.dart';
import 'package:daur/theme.dart';
import 'package:daur/today.dart';
import 'package:daur/together.dart';
import 'package:daur/water_walk.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:firebase_core/firebase_core.dart';
// ignore: depend_on_referenced_packages
import 'package:firebase_core_platform_interface/test.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart' hide StepState;
import 'package:shared_preferences/shared_preferences.dart';

final _out = Platform.environment['OUT'] ?? 'design';
final _look = Platform.environment['DARK'] == null ? Brightness.light : Brightness.dark;
final _size = Size(390, double.parse(Platform.environment['TALL'] ?? '844'));

/// A phone's saved data, in the language being drawn.
Future<Store> _load() async {
  final s = await Store.load();
  if (Platform.environment['BN'] != null) s.setLanguage('bn');
  return s;
}

final _now = DateTime.now();
DateTime _at(int h, [int m = 0]) => DateTime(_now.year, _now.month, _now.day, h, m);
String _day(int ago) => dayKey(DateTime(_now.year, _now.month, _now.day - ago));

/// Day 38 of someone doing well, not perfectly: a miss in week 3, a run of 14 since.
Future<Store> _someone({int lap = 38, double kg = 82, int goal = 0}) async {
  SharedPreferences.setMockInitialValues({});
  final s = await _load();
  s.role = 'me';
  s.finishOnboarding(start: DateTime(_now.year, _now.month, _now.day - lap + 1), kg: kg);
  s.setProfile(Profile(male: true, age: 31, heightCm: 172, goal: goal));
  s.gymDays = {for (var d = 1; d <= 7; d++) if ((d - _now.weekday).isEven) d};
  s.streakGoal = 21;
  s.freezes = 1;
  s.seenHints.addAll(Store.cardHints);
  final moods = [0.1, -0.2, 0.1, 0.2, -0.1, 0.0, -0.1];
  s.weights = [];
  for (var ago = lap - 1; ago > 0; ago--) {
    final d = _day(ago), i = lap - 1 - ago;
    final gone = ago == 15, missed = ago == 24;
    s.lapHistory[d] = s.keptHistory[d] = gone ? 0 : missed ? 2 : 4;
    s.kcalHistory[d] = gone ? 0 : 1430 + (i * 37) % 170;
    s.proteinHistory[d] = 104 + (i * 7) % 24;
    s.waterHistory[d] = i % 5 == 2 ? s.waterGoal - 3 : s.waterGoal;
    s.stepsHistory[d] = s.stepTargetOn(d) - 900 + (i * 613) % 2600;
    s.sleepHistory[d] = 395 + (i * 23) % 75;
    if (i % 2 == 0) s.weights.add(Weigh(d, double.parse((kg - i * .075 + moods[i % 7]).toStringAsFixed(1))));
  }
  // push, pull, legs, every other day, a little heavier each time
  var n = 0;
  for (var ago = (lap - 1) ~/ 2 * 2; ago >= 2; ago -= 2, n++) {
    final split = Store.splitDays[n % 3], d = _day(ago);
    s.routineLog[d] = split;
    var sets = 0;
    for (final ex in s.exercisesOn(split)) {
      final p = gymPlans[ex]!, up = n ~/ 3;
      final set = p.timed ? SetLog(p.reps + up * 5, 0) : SetLog(p.reps, p.kg + up * 2.5);
      (s.setLog[ex] ??= {})[d] = [for (var i = 0; i < p.sets; i++) set];
      s.strengthFirst.putIfAbsent(ex, () => (d, set));
      if (!p.timed) s.plans[ex] = ExPlan(p.sets, p.reps, set.kg + 2.5);
      sets += p.sets;
    }
    s.gymHistory[d] = sets;
  }
  s.found = {
    for (final (i, id) in const ['kola', 'apple', 'rui', 'peyara', 'tilapia', 'ilish', 'khejur', 'chingri', 'pepe', 'koi'].indexed)
      id: _day(34 - i * 3 - (i == 9 ? 3 : 0)),
  };
  s.seenHints.addAll([for (final m in medalsFor(s)) if (m.earned(s)) 'badge:${m.id}']);
  s.setSleep(440);
  s.pass('weigh');
  return s;
}

/// Four in five of the way through the day: two meals in, the snack is next.
Future<Store> _midDay() async {
  final s = await _someone();
  s.logMeal(meals[0]);
  s.logMeal(meals[1]);
  s.done = {'m1': '08:41', 'm2': '13:20'};
  s.setWater(8);
  s.setManualSteps(6420);
  return s;
}

Future<Store> _fullDay() async {
  final s = await _midDay();
  s.pass('gym');
  s.gymHistory[s.today] = 9;
  s.logMeal(meals[2]);
  s.logMeal(meals[3]);
  s.done = {'m1': '08:41', 'm2': '13:20', 'm3': '16:45', 'm4': '20:15'};
  s.setWater(s.waterGoal);
  s.setManualSteps(10240);
  s.setSleep(440);
  return s;
}

List<(IconData, IconData, String)> get _tabs => [
  (Icons.today_outlined, Icons.today_rounded, tr('Today')),
  (Icons.route_outlined, Icons.route_rounded, tr('Plan')),
  (Icons.group_outlined, Icons.group_rounded, tr('Together')),
  (Icons.person_outline_rounded, Icons.person_rounded, tr('You')),
];

/// The page as the app's shell shows it, with the tabs under it.
Widget _tab(int i, Widget page) => Scaffold(
  body: page,
  bottomNavigationBar: Tabs(index: i, onTap: (_) {}, onAdd: () {}, items: _tabs),
);

Widget _today(Store s, DateTime now) => _tab(
  0,
  TodayScreen(store: s, steps: null, onRefreshSteps: () async {}, now: () => now),
);

final _key = GlobalKey();

Future<void> _settle(WidgetTester t, [int n = 6]) async {
  for (var i = 0; i < n; i++) {
    await t.pump(const Duration(milliseconds: 600));
  }
}

Future<void> _show(WidgetTester t, Widget page, int settle) async {
  t.view.physicalSize = _size * 2;
  t.view.devicePixelRatio = 2;
  t.view.padding = const FakeViewPadding(top: 24 * 2);
  addTearDown(t.view.reset);
  await t.pumpWidget(
    RepaintBoundary(
      key: _key,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildTheme(_look),
        locale: Locale(lang),
        supportedLocales: const [Locale('en'), Locale('bn')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: page,
      ),
    ),
  );
  // pictures are read from disk, which the test clock doesn't wait for
  await t.runAsync(() async {
    for (final e in find.byType(Image).evaluate()) {
      await precacheImage((e.widget as Image).image, e);
    }
  });
  await _settle(t, settle);
}

Future<void> _save(WidgetTester t, String name) => t.runAsync(() async {
  final img = await (_key.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage(pixelRatio: 2);
  final png = (await img.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
  File('$_out/screen-$name.png')
    ..createSync(recursive: true)
    ..writeAsBytesSync(png);
});

/// One picture: the page, anything to tap first, then saved under [name].
void _shot(String name, Future<Widget> Function() page, {Future<void> Function(WidgetTester t)? then, int settle = 6}) =>
    testWidgets(name, (t) async {
      debugDisableShadows = false; // tests draw them as hard grey edges
      await _show(t, (await t.runAsync(page))!, settle);
      if (then != null) {
        await then(t);
        await _settle(t);
      }
      await _save(t, name);
      await t.pumpWidget(const SizedBox()); // its timers stop here
      debugDisableShadows = true;
    });

Future<void> _tap(WidgetTester t, Finder f) async {
  await t.tap(f.first);
  await _settle(t);
}

/// Opens a sheet over [under].
Widget _over(Widget under, void Function(BuildContext) open) => Builder(
  builder: (context) {
    WidgetsBinding.instance.addPostFrameCallback((_) => open(context));
    return under;
  },
);

/// Signed in, with people around: their summaries are what the real app would have published.
Future<({FakeFirebaseFirestore db, Cloud cloud})> _signIn(Store s, {String name = 'Rafi'}) async {
  final db = FakeFirebaseFirestore();
  final cloud = Cloud.forTesting(
    MockFirebaseAuth(signedIn: true, mockUser: MockUser(uid: 'me', email: 'me@example.com', displayName: name)),
    db,
    s,
  );
  Cloud.instance = cloud;
  s.signedIn = true;
  return (db: db, cloud: cloud);
}

Future<void> _publish(FakeFirebaseFirestore db, String uid, String name, Map<String, Object?> data, {DateTime? at}) =>
    db.doc('coaching/$uid').set({'name': name, 'data': jsonEncode(data), 'updatedAt': at ?? DateTime.now()});

Future<Store> _trainer() async {
  final students = [
    ('nadia', 'Nadia', await _midDay(), <String, Object?>{'kgWeek': -.6}, 1),
    ('tanvir', 'Tanvir', await _someone(lap: 19, kg: 74, goal: 2), <String, Object?>{'kgWeek': .3}, 2),
    ('imran', 'Imran', await _someone(lap: 26, kg: 91), <String, Object?>{'kgWeek': .4, 'fullDays': 2}, 80),
  ];
  final data = [for (final x in students) (x.$1, x.$2, {...x.$3.coachSummary(), ...x.$4}, x.$5)];
  final s = await _someone();
  s.role = 'trainer';
  final (:db, cloud: _) = await _signIn(s, name: 'Coach');
  for (final (uid, name, d, hours) in data) {
    await _publish(db, uid, name, d, at: DateTime.now().subtract(Duration(hours: hours)));
    s.addHelping(uid, name, 'trainer');
  }
  return s;
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    GoogleFonts.config.allowRuntimeFetching = false;
    await loadFonts();
    // icons and the Bangla face, which a test otherwise draws as boxes
    final fonts = jsonDecode(await rootBundle.loadString('FontManifest.json')) as List;
    for (final f in fonts.cast<Map>()) {
      final l = FontLoader(f['family'] as String);
      for (final x in f['fonts'] as List) {
        l.addFont(rootBundle.load(x['asset'] as String));
      }
      await l.load();
    }
    // a phone fills in what Figtree doesn't have (Bangla, ৳, ≈) from its own fonts; here it's the Mac's
    final own = FontLoader('Figtree');
    final file = File('/System/Library/Fonts/KohinoorBangla.ttc');
    if (file.existsSync()) own.addFont(Future.value(file.readAsBytesSync().buffer.asByteData()));
    await own.load();
    setupFirebaseCoreMocks();
    await Firebase.initializeApp();
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    lang = 'en';
    Cloud.instance = Cloud.forTesting(MockFirebaseAuth(), FakeFirebaseFirestore(), await _load());
    DayOpening.showing.value = false;
  });

  // ---- first run ----
  Future<Widget> welcome() async => WelcomeScreen(store: await _load());
  Future<Widget> setup() async => OnboardingScreen(store: await _load());
  Future<void> weigh(WidgetTester t) async {
    await _tap(t, find.text(tr('Enter your weight')));
    await t.enterText(find.byType(TextField), '82');
    await _tap(t, find.text(tr('Save')));
  }

  Future<void> next(WidgetTester t, int n) async {
    await weigh(t);
    for (var i = 0; i < n; i++) {
      await _tap(t, find.text(tr('Next')));
    }
  }

  _shot('01-welcome', welcome, settle: 10); // its day card has stopped
  _shot('02-role', welcome, then: (t) => _tap(t, find.textContaining(tr('Not now · this phone only'))));
  _shot('03-start', setup, then: weigh);
  _shot('04-about', setup, then: (t) => next(t, 1));
  _shot('05-training-days', setup, then: (t) => next(t, 2));
  _shot('06-first-goal', setup, then: (t) => next(t, 4));

  // ---- every day ----
  _shot('07-hello', () async {
    final s = await _midDay();
    return DayOpening(store: s, steps: null, now: () => _at(16, 10), child: _today(s, _at(16, 10)));
  });
  _shot('08-today', () async => _today(await _midDay(), _at(16, 10)));
  _shot('09-meal', () async {
    final s = await _midDay();
    return _over(_today(s, _at(20, 10)), (c) => showMealSheet(c, s, meal: meals[3], n: 400));
  });
  _shot('10-search', () async {
    final s = await _midDay();
    return _over(_today(s, _at(20, 10)), (c) => showMealSheet(c, s, meal: meals[3], n: 400, other: true));
  }, then: (t) => t.enterText(find.byType(TextField).first, 'vat'));
  _shot('11-burn', () async {
    final s = await _midDay();
    s.addExtra(Eaten.of(foods.firstWhere((f) => f.name.contains('Kacchi'))));
    return BurnScreen(store: s, onWalk: () {});
  });
  _shot('12-water', () async => WaterScreen(store: await _midDay()));
  _shot('13-walk', () async => WalkScreen(store: await _midDay(), steps: null, onRefresh: () async {}));
  _shot('14-sleep', () async => SleepScreen(store: await _midDay()));
  _shot('15-day-done', () async => _today(await _fullDay(), _at(21, 30)));
  _shot('16-day-end', () async => DayEndScreen(store: await _fullDay()));

  // ---- the collection ----
  _shot('17-collection', () async => CollectionScreen(store: await _midDay()));
  _shot('18-which-fish', () async {
    final s = await _midDay();
    s.unlogMeal(meals[1]);
    s.choose(meals[1], meals[1].options.indexWhere((o) => o.name.contains('Fish')));
    s.logMeal(meals[1]);
    return _today(s, _at(13, 40));
  });
  _shot('19-new-find', () async {
    final s = await _midDay();
    s.found['pabda'] = s.today;
    return _over(_today(s, _at(16, 10)), (c) => FindBanner.show(c, s, ['pabda']));
  }, settle: 4);

  // ---- training and progress ----
  _shot('20-plan', () async => _tab(1, PlanScreen(store: await _midDay(), onPickStart: () {})));
  _shot('21-session', () async => SessionScreen(store: await _midDay()));
  _shot('22-you', () async => _tab(3, ProgressScreen(store: await _midDay(), onSettings: () {})));
  _shot('23-streak', () async => StreakScreen(store: await _midDay()));
  _shot('24-fasting', () async => FastingScreen(store: (await _midDay())..setFast('16:8')..startFast(DateTime.now().subtract(const Duration(hours: 13, minutes: 20)))));
  _shot('25-spending', () async {
    final s = await _midDay()..setBudget(12000);
    for (final (i, (cat, taka, note)) in const [
      ('gym', 2500, 'Monthly fee'), ('food', 1840, 'Fish and vegetables'), ('out', 420, 'Lunch'), //
      ('food', 960, 'Eggs, oats'), ('supp', 1900, 'Whey'), ('food', 730, 'Fruit'),
    ].indexed) {
      s.addExpense(Expense(_day(i.clamp(0, _now.day - 1)), taka, cat, note));
    }
    return SpendingScreen(store: s);
  });

  // ---- the people who help ----
  _shot('26-together', () async {
    final her = (await _fullDay()).partnerSummary();
    final s = await _midDay();
    final (:db, cloud: _) = await _signIn(s);
    await db.doc('coaching/mitu').set({'name': 'Mitu', 'data': '{}'});
    await db.doc('coaching/mitu/share/partner').set({'name': 'Mitu', 'data': jsonEncode(her), 'updatedAt': DateTime.now()});
    s.addHelping('mitu', 'Mitu', 'partner');
    s.friendsId = 'FRIENDS2';
    s.familyId = 'FAMILY22';
    final week = raceWeekStart(s.today);
    for (final (uid, name, points, legs) in [
      ('me', 'Rafi', s.weekPoints, 2), ('sami', 'Sami', s.weekPoints + 40, 3), ('joy', 'Joy', s.weekPoints - 60, 2), //
    ]) {
      await db.doc('families/FRIENDS2/board/$uid').set({
        'uid': uid, 'name': name, 'points': points, 'legs': legs, 'day': s.today, 'week': week, 'streak': 9, //
      });
    }
    for (final (uid, name, legs) in const [('me', 'Rafi', 2), ('ma', 'Ma', 4), ('nila', 'Nila', 3)]) {
      await db.doc('families/FAMILY22/board/$uid').set({
        'uid': uid, 'name': name, 'points': 0, 'legs': legs, 'day': s.today, 'week': week, 'streak': 6, 'perfect': false, //
      });
    }
    return _tab(2, TogetherScreen(store: s));
  });
  _shot('27-students', () async => StudentsScreen(store: await _trainer()));
  _shot('28-student', () async => HelperView(owner: 'nadia', name: 'Nadia', role: 'trainer', store: await _trainer()));
  _shot(
    '29-diet-chart',
    () async => DietChartEditor(
      owner: 'nadia',
      ownerName: 'Nadia',
      initial: defaultMeals,
      kcalGoal: 1850,
      store: await _trainer(),
    ),
  );
  _shot('30-ma-page', () async {
    final d = (await _midDay()).coachSummary();
    final s = await _someone();
    s.role = 'family';
    final (:db, cloud: _) = await _signIn(s, name: 'Ma');
    await _publish(db, 'rafi', 'Rafi', d);
    s.addHelping('rafi', 'Rafi', 'diet');
    return MaPage(owner: 'rafi', name: 'Rafi', store: s);
  });

  // ---- outside the app ----
  _shot('31-widgets', () async => const _Widgets());

  // ---- in Bangla ----
  _shot('32-bangla', () async => _today((await _midDay())..setLanguage('bn'), _at(16, 10)));
}

/// The home-screen widgets, from the pictures the app offers them with.
class _Widgets extends StatelessWidget {
  const _Widgets();

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    // water and walk come with a frame of their own: zoomed past it
    Widget one(String name, {double zoom = 1}) => DecoratedBox(
      decoration: BoxDecoration(color: t.card, borderRadius: BorderRadius.circular(Daur.rCard), boxShadow: t.lift),
      child: Padding(
        padding: const EdgeInsets.all(6),
        child: ClipRect(
          child: Transform.scale(
            scale: zoom,
            child: Image.asset(
              'assets/widgets/$name${t.isDark ? '-dark' : ''}.png',
              width: double.infinity,
              fit: BoxFit.fitWidth,
              filterQuality: FilterQuality.high,
            ),
          ),
        ),
      ),
    );
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
          child: Column(
            children: [
              one('DaurMealWidget'),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(child: one('DaurWaterWidget', zoom: 1.12)),
                  const SizedBox(width: 12),
                  Expanded(child: one('DaurWalkWidget', zoom: 1.12)),
                ],
              ),
              const SizedBox(height: 12),
              one('DaurLargeWidget'),
            ],
          ),
        ),
      ),
    );
  }
}
