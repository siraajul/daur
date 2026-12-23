import 'dart:io';

import 'package:daur/burn.dart';
import 'package:daur/coaching.dart';
import 'package:daur/collection.dart';
import 'package:daur/couple.dart';
import 'package:daur/day_end.dart';
import 'package:daur/diet_chart.dart';
import 'package:daur/family.dart';
import 'package:daur/fasting.dart';
import 'package:daur/food.dart';
import 'package:daur/food_db.dart';
import 'package:daur/foods.dart';
import 'package:daur/friends.dart';
import 'package:daur/gym.dart';
import 'package:daur/journey.dart';
import 'package:daur/l10n.dart';
import 'package:daur/l10n_bn.dart';
import 'package:daur/main.dart' show DaurApp;
import 'package:daur/onboarding.dart';
import 'package:daur/plan.dart';
import 'package:daur/progress.dart';
import 'package:daur/reminders_screen.dart';
import 'package:daur/session.dart';
import 'package:daur/settings.dart';
import 'package:daur/spending.dart';
import 'package:daur/store.dart';
import 'package:daur/streak.dart';
import 'package:daur/targets.dart';
import 'package:daur/today.dart';
import 'package:daur/together.dart';
import 'package:daur/water_walk.dart';
import 'package:daur/workout.dart';
import 'package:daur/workout_editor.dart';
import 'package:daur/your_data.dart';
import 'package:firebase_core/firebase_core.dart';
// ignore: depend_on_referenced_packages
import 'package:firebase_core_platform_interface/test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' hide StepState;
import 'package:shared_preferences/shared_preferences.dart';

import 'today_test.dart' show at, newStore, settle, show;

/// Every page a person can open on their own phone.
Map<String, Widget Function()> pages(Store s) => {
  'welcome': () => WelcomeScreen(store: s),
  'setup': () => OnboardingScreen(store: s),
  'today': () => TodayScreen(store: s, steps: null, onRefreshSteps: () async {}, now: () => at(16)),
  'plan': () => PlanScreen(store: s, onPickStart: () {}),
  'you': () => ProgressScreen(store: s, onSettings: () {}),
  'together': () => TogetherScreen(store: s),
  'settings': () => SettingsScreen(store: s, onAddWidget: (_) {}),
  'reminders': () => RemindersScreen(store: s),
  'targets': () => TargetsScreen(store: s),
  'your data': () => DataScreen(store: s),
  'food guide': () => FoodScreen(store: s),
  'food list': () => FoodDbScreen(store: s),
  'burn': () => BurnScreen(store: s, onWalk: () {}),
  'water': () => WaterScreen(store: s),
  'walk': () => WalkScreen(store: s, steps: null, onRefresh: () async {}),
  'sleep': () => SleepScreen(store: s),
  'streak': () => StreakScreen(store: s),
  'recap': () => RecapScreen(store: s),
  'day end': () => DayEndScreen(store: s),
  'collection': () => CollectionScreen(store: s),
  'fasting': () => FastingScreen(store: s),
  'spending': () => SpendingScreen(store: s),
  'gym': () => GymScreen(store: s),
  'session': () => SessionScreen(store: s),
  'exercise': () => ExerciseScreen(store: s, ex: s.dayExercises.first, index: 0),
  'rest': () => RestScreen(ex: s.dayExercises.first, nextSet: 2, sets: 3, next: '10 × 20'),
  'treadmill': () => TreadmillScreen(store: s),
  'friends': () => FriendsScreen(store: s),
  'family': () => FamilyScreen(store: s),
  'couple': () => CoupleScreen(store: s),
  'coaches': () => CoachesScreen(store: s),
  'people': () => PeopleScreen(store: s),
  'diet chart': () => DietChartEditor(owner: 'x', ownerName: '', initial: defaultMeals, kcalGoal: 1800, store: s),
  'workout chart': () => WorkoutEditor(owner: 'x', ownerName: '', initial: {for (final d in Store.splitDays) d: [for (final ex in s.exercisesOn(d)) (ex, s.plan(ex))]}),
};

/// What a page says: its text, and what a screen reader or a long press would add.
Set<String> said(WidgetTester tester) => {
  for (final w in tester.allWidgets)
    ...switch (w) {
      RichText(:final text) => [text.toPlainText(includePlaceholders: false, includeSemanticsLabels: false)],
      Semantics(:final properties) => [?properties.label, ?properties.value, ?properties.hint],
      Tooltip(:final message) => [?message],
      _ => const <String>[],
    },
};

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    setupFirebaseCoreMocks();
    await Firebase.initializeApp();
  });
  tearDown(() => lang = 'en');


  Iterable<String> slots(String x) => RegExp(r'\{\d\}').allMatches(x).map((m) => m[0]!);

  test('a translation never asks for a value its English doesn\'t have', () {
    for (final MapEntry(:key, :value) in words.entries) {
      expect(slots(key), containsAll(slots(value)), reason: key);
      if (key != 'a ') expect(value.trim(), isNotEmpty, reason: key); // Bangla has no article
    }
  });

  test('all the text in the code has its Bangla', () {
    // a literal, or a few in a row
    final call = RegExp(r"\btr\(\s*((?:'(?:[^'\\]|\\.)*'\s*)+)");
    final part = RegExp(r"'((?:[^'\\]|\\.)*)'");
    final missing = <String>[];
    var n = 0;
    for (final f in Directory('lib').listSync().whereType<File>()
        .where((f) => f.path.endsWith('.dart') && !f.path.endsWith('ma_page.dart'))) { // it has a tr of its own
      for (final m in call.allMatches(f.readAsStringSync())) {
        final raw = [for (final p in part.allMatches(m[1]!)) p[1]!].join();
        if (raw.replaceAll(r'\$', '').contains(r'$')) continue; // looked up as the app runs
        final key = raw.replaceAll(r"\'", "'").replaceAll(r'\n', '\n').replaceAll(r'\$', r'$');
        n++;
        if (!words.containsKey(key)) missing.add('${f.path}: $key');
      }
    }
    expect(n, greaterThan(1500)); // it did read them
    expect(missing, isEmpty);
  });

  test('every meal in the plan and every food has a Bangla name', () {
    lang = 'bn';
    final latin = RegExp('[A-Za-z]{2,}');
    for (final m in defaultMeals) {
      for (final x in [m.name, for (final o in m.options) ...[o.name, ...o.items]]) {
        expect(tr(x), isNot(contains(latin)), reason: x);
      }
    }
    for (final f in foods) {
      expect(tr(f.name), isNot(contains(latin)), reason: f.name);
      expect(portionText(f.portion), isNot(contains(latin)), reason: f.portion);
    }
  });

  test('the language is kept, and what is saved stays in English', () async {
    final s = await newStore();
    s.setLanguage('bn');
    s.logMeal(meals[0]);
    final sent = '${s.coachSummary()}';
    await s.saved;
    lang = 'en';
    final again = await Store.load();
    expect((again.appLanguage, lang), ('bn', 'bn'));
    expect(sent, isNot(contains(RegExp('[ঀ-৿]')))); // a trainer may read it in English
    expect(chartChanges(defaultMeals, [for (final m in defaultMeals.skip(1)) m]).join(), isNot(contains(RegExp('[ঀ-৿]'))));
    again.startFresh('someone');
    expect(again.appLanguage, 'bn');
  });

  test('saved food and sent changes read in the reader\'s language', () {
    expect(foodLine('Boiled egg (farm), 2 × Rui curry / jhol'), 'Boiled egg (farm), 2 × Rui curry / jhol');
    expect(changeLine('Lunch: new order'), 'Lunch: new order');
    lang = 'bn';
    expect(foodLine('Boiled egg (farm), 2 × Rui curry / jhol · 1½×'), 'সিদ্ধ ডিম, 2 × রুই মাছের তরকারি · 1½×');
    expect(foodLine('Nani\'s pitha, Boiled egg (farm)'), 'Nani\'s pitha, সিদ্ধ ডিম'); // their own words stay
    expect(changeLine('Lunch: new order'), isNot(contains(RegExp('[A-Za-z]'))));
    expect(changeLine('Push: Bench press added'), contains('Bench press'));
    expect(portionText('1 cup (~150 g)'), '1 কাপ (~150 গ্রাম)');
  });

  testWidgets('switching turns the page already open', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final s = await Store.load(); // nobody has set it up: the welcome page
    await tester.pumpWidget(DaurApp(store: s));
    await settle(tester);
    tester.state<NavigatorState>(find.byType(Navigator)).push(
      MaterialPageRoute<void>(builder: (_) => SettingsScreen(store: s, onAddWidget: (_) {})),
    );
    await settle(tester);
    expect(find.text('Language'), findsOneWidget);
    s.setLanguage('bn');
    await settle(tester);
    expect(find.text('Language'), findsNothing);
    expect(find.text(words['Language']!), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  // exercises keep the names on the machines; the rest are names
  final kept = RegExp('Daur?|Google|Health|JSON|AI|English|${gymPlans.keys.map(RegExp.escape).join('|')}|Chest press');

  for (final (size, scale) in [(const Size(411, 6000), 1.0), (const Size(320, 6000), 1.0), (const Size(360, 6000), 2.0)]) {
    testWidgets('in Bangla no page keeps English or runs off a ${size.width.round()} wide screen at $scale× text', (
      tester,
    ) async {
      final s = await newStore();
      s.setLanguage('bn');
      s.logMeal(meals[0]);
      s.addExtras([Eaten.of(foods.firstWhere((f) => f.matches('pizza')))]);
      final wrong = <String>[];
      for (final MapEntry(key: name, value: page) in pages(s).entries) {
        await show(tester, s, page, scale: scale);
        tester.view.physicalSize = size;
        await settle(tester);
        if (tester.takeException() case final e?) wrong.add('$name: ${'$e'.split('\n').first}');
        for (final x in said(tester)) {
          if (x.replaceAll(kept, '').contains(RegExp(r'[A-Za-z]{2,}|\b[gLhms]\b'))) wrong.add('$name: "$x"');
        }
        await tester.pumpWidget(const SizedBox()); // its timers stop here
      }
      expect(wrong, isEmpty);
    });
  }
}
