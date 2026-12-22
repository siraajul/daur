import 'dart:convert';

import 'package:daur/day.dart';
import 'package:daur/foods.dart';
import 'package:daur/meal_sheet.dart';
import 'package:daur/onboarding.dart';
import 'package:daur/plan.dart';
import 'package:daur/progress.dart';
import 'package:daur/session.dart';
import 'package:daur/store.dart';
import 'package:daur/streak.dart';
import 'package:daur/theme.dart';
import 'package:daur/today.dart';
import 'package:daur/visuals.dart';
import 'package:daur/workout.dart';
import 'package:firebase_core/firebase_core.dart';
// ignore: depend_on_referenced_packages
import 'package:firebase_core_platform_interface/test.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' hide StepState;
import 'package:shared_preferences/shared_preferences.dart';

import 'today_test.dart' show at, newStore, pumpToday, settle, show;

/// What trying the app out by hand turned up, kept from coming back.
void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    setupFirebaseCoreMocks();
    await Firebase.initializeApp();
  });

  test('numbers as people type them', () {
    expect(plainNumber('65,5', decimal: true), '65.5');
    expect(plainNumber('৬৫.৫', decimal: true), '65.5');
    expect(plainNumber('65.5.1', decimal: true), '65.51');
    expect(plainNumber('12,000'), '12000');
    expect(plainNumber('৮০০০ steps'), '8000');
  });

  test('flying west never shows day 0', () async {
    final s = await newStore();
    final t = DateTime.now();
    s.startDay = dayKey(DateTime(t.year, t.month, t.day + 1));
    expect(s.lap, 1);
  });

  test('a gym session under way comes before the next meal', () async {
    final s = await newStore();
    s.pass('sleep');
    s.pass('weigh');
    String? now() => nowStep(dayPlan(s, at(17)), at(17))?.id;
    expect(now(), isNot('gym')); // the snack is due, the gym is at 18:00
    s.logSet(s.dayExercises.first, 8, 20);
    expect(now(), 'gym');
    s.pass('gym'); // stopped early
    expect(now(), isNot('gym'));
  });

  test('food already eaten keeps its number when the plan changes', () async {
    final s = await newStore();
    s.logMeal(meals[0]);
    s.logMeal(meals[1]);
    final (kcal, protein) = (s.kcal, s.protein);
    final lunch = s.mealKcal(meals[1]), dinner = s.mealKcal(meals[3]);
    s.setFast('16:8'); // breakfast is now outside the window, but it was eaten
    expect((s.kcal, s.protein), (kcal, protein));
    expect(s.mealKcal(meals[1]), lunch);
    expect(s.mealKcal(meals[3]), dinner); // nothing skipped, nothing to add
    await s.saved;
    expect((await Store.load()).kcal, kcal);
    s.unlogMeal(meals[0]);
    expect(s.mealKcal(meals[3]), greaterThan(dinner)); // now it moves on
  });

  test('meals logged by an older version still count the same', () async {
    final s = await newStore();
    s.logMeal(meals[0]);
    await s.saved;
    final p = await SharedPreferences.getInstance();
    final j = jsonDecode(p.getString('daur')!) as Map<String, dynamic>
      ..remove('ate')
      ..['option'] =
          <String, int>{}; // as before the defaults changed: the first one
    await p.setString('daur', jsonEncode(j));
    final again = await Store.load();
    expect(again.kcal, again.optKcal(meals[0], meals[0].options.first));
    again.setFast('16:8');
    expect(again.kcal, isNot(0));
    expect(again.kcal, again.mealKcal(meals[0]));
  });

  testWidgets('a hurried triple tap on Ate this logs one meal', (tester) async {
    final s = await pumpToday(tester, at(14));
    final spot = tester.getCenter(find.text('Ate this'));
    for (var i = 0; i < 3; i++) {
      await tester.tapAt(spot);
      await tester.pump(const Duration(milliseconds: 120));
    }
    await settle(tester);
    expect(s.mealsDone, 1);
    expect(find.text('Ate this'), findsWidgets); // and the next card works
  });

  testWidgets('left open past midnight, Today turns to the new day', (
    tester,
  ) async {
    final s = await pumpToday(tester, at(14));
    s.logMeal(meals[0]);
    s.today = '2000-01-01'; // as if it had been opened the day before
    await tester.pump(const Duration(minutes: 1, seconds: 1));
    await settle(tester);
    expect(s.today, dayKey(DateTime.now()));
    expect(s.mealsDone, 0);
  });

  testWidgets('Back in setup goes a page back and keeps the weight', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final s = await Store.load();
    await show(tester, s, () => OnboardingScreen(store: s));
    await tester.tap(find.byTooltip('Increase')); // starts from a middling 70
    await settle(tester);
    await tester.tap(find.text('Next'));
    await settle(tester);
    expect(find.text('About you'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(find.text('Where you start'), findsOneWidget);
    expect(find.text('70.0 kg'), findsWidgets);
    expect(s.onboarded, isFalse);
  });

  testWidgets('an impossible weight is refused where it was typed', (
    tester,
  ) async {
    final s = await newStore();
    await show(
      tester,
      s,
      () => Builder(
        builder: (context) => TextButton(
          onPressed: () => ProgressScreen.logWeight(context, s),
          child: const Text('open'),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await settle(tester);
    await tester.enterText(find.byType(TextField), '655');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await settle(tester);
    expect(tester.testTextInput.isVisible, isTrue); // ready to type again
    expect(find.text('Between 20 and 300 kg'), findsOneWidget);
    expect(s.weighedToday, isFalse);
    await tester.enterText(find.byType(TextField), '65,5');
    await tester.tap(find.text('Save'));
    await settle(tester);
    expect(s.latestKg, 65.5);
    await tester.tap(find.text('Nice')); // the first weigh-in's medal
    await settle(tester);
  });

  testWidgets('food search shows matches above the keyboard', (tester) async {
    final s = await newStore();
    await show(
      tester,
      s,
      () => Builder(
        builder: (context) => TextButton(
          onPressed: () =>
              showMealSheet(context, s, meal: meals[1], n: 200, other: true),
          child: const Text('open'),
        ),
      ),
    );
    tester.view.physicalSize = const Size(360, 640);
    await settle(tester);
    await tester.tap(find.text('open'));
    await settle(tester);
    await tester.tap(find.byType(TextField));
    tester.view.viewInsets = const FakeViewPadding(bottom: 280);
    await settle(tester);
    await settle(tester);
    await tester.enterText(find.byType(TextField), 'pizza');
    await settle(tester);
    expect(find.text('Today after this'), findsNothing);
    final hit = foods.firstWhere((f) => f.matches('pizza')).name;
    expect(
      tester.getRect(find.text(hit).first).bottom,
      lessThan(640 - 280),
      reason: 'the first match can be read and tapped',
    );
    await tester.tap(find.text(hit).first);
    await settle(tester);
    expect(find.text('Log lunch').hitTestable(), findsOneWidget);
    await tester.tap(find.byTooltip('Clear search'));
    tester.view.viewInsets = FakeViewPadding.zero;
    await settle(tester);
    expect(find.text('Today after this'), findsOneWidget); // all back
    expect(tester.takeException(), isNull);
  });

  testWidgets('the gym\'s main button stays at the bottom', (tester) async {
    final s = await newStore();
    await show(tester, s, () => SessionScreen(store: s));
    if (find.text('Start session').evaluate().isNotEmpty) {
      await tester.tap(find.text('Start session'));
      await settle(tester);
    }
    final later = tester.getRect(find.text('Machine taken? Do it later'));
    final main = tester.getRect(find.byType(Cta).last);
    expect(later.bottom <= main.top, isTrue);
  });

  // a small phone, and large text
  for (final (size, scale) in [
    (const Size(320, 568), 1.0),
    (const Size(320, 568), 1.3),
    (const Size(360, 640), 2.0),
  ]) {
    testWidgets('nothing runs off a ${size.width.round()} wide screen at '
        '$scale× text', (tester) async {
      final s = await newStore();
      s.logMeal(meals[0]);
      s.addExtras([Eaten.of(foods.firstWhere((f) => f.matches('pizza')))]);
      for (final page in <Widget Function()>[
        () => StreakScreen(store: s),
        () => RecapScreen(store: s),
        () => ProgressScreen(store: s),
        () => RestScreen(
          ex: s.dayExercises.first,
          nextSet: 2,
          sets: 3,
          next: '8–10 × 20 kg',
        ),
        () => GoogleButton(onPressed: () {}),
      ]) {
        await show(tester, s, page, scale: scale);
        tester.view.physicalSize = size;
        await settle(tester);
        expect(tester.takeException(), isNull, reason: '${page()}');
      }
    });
  }

  testWidgets('every Figtree weight used is in the app', (tester) async {
    final files = (await AssetManifest.loadFromAssetBundle(rootBundle))
        .listAssets();
    for (final w in [
      'Regular',
      'Medium',
      'SemiBold',
      'Bold',
      'ExtraBold',
      'Black',
    ]) {
      expect(files, contains('assets/fonts/Figtree-$w.ttf'));
    }
    expect(buildTheme(Brightness.light).textTheme.bodyMedium, isNotNull);
  });
}
