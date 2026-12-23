import 'dart:convert';

import 'package:daur/collection.dart';
import 'package:daur/badges.dart';
import 'package:daur/diet.dart';
import 'package:daur/finds.dart';
import 'package:daur/food.dart';
import 'package:daur/food_db.dart';
import 'package:daur/foods.dart';
import 'package:daur/journey.dart';
import 'package:daur/l10n.dart';
import 'package:daur/meal_sheet.dart';
import 'package:daur/plan.dart';
import 'package:daur/store.dart';
import 'package:firebase_core/firebase_core.dart';
// ignore: depend_on_referenced_packages
import 'package:firebase_core_platform_interface/test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' hide StepState;
import 'package:shared_preferences/shared_preferences.dart';

import 'today_test.dart' show newStore, settle, show;

/// The food list's meat and fish, picked out by hand.
const _meat = [
  'Bhaat-murgi (hotel plate)', 'Bhaat-gorur mangsho (hotel plate)', 'Set menu (rice + chicken + sabji + dal)', //
  'Set menu (polao + roast + salad)', 'Kacchi biryani (mutton)', 'Beef tehari', 'Chicken biryani', 'Morog polao', //
  'Khichuri with beef', 'Beef chap (Old Dhaka)', 'Samosa (Dhaka, keema/onion)', 'Chicken roll', 'Shawarma (chicken)', //
  'Momo (chicken, steamed)', 'Haleem', 'Nehari', 'Paya', 'Chicken fry (street)', 'Chicken curry (home)', //
  'Chicken jhol (light, home)', 'Chicken curry (hotel)', 'Chicken bhuna (hotel)', 'Chicken roast (biye-style)', //
  'Chicken rezala', 'Deshi murgi curry', 'Chicken breast (boiled/grilled)', 'Chicken tikka / boti kebab', //
  'Chicken grill (quarter)', 'Beef curry (home)', 'Beef jhol / stew (lean, less oil)', 'Beef kala bhuna', //
  'Beef kosha / bhuna (hotel)', 'Beef shik kabab', 'Mutton / khasi curry', 'Chicken burger (fried patty)', //
  'Beef burger (cheese, restaurant)', 'Pizza slice', 'Fried chicken piece (KFC-style)', 'Chicken wings (hot wings)', //
  'Chicken nuggets', 'Chicken sandwich (café/bakery)', 'Pasta (white-sauce chicken)', 'Thai soup', //
  'Fried rice (Chinese restaurant)', 'Chicken chowmein (restaurant)', 'Chicken chilli / masala (Chinese)', //
];
const _fish = [
  'Bhaat-mach (hotel plate)', 'Rui curry / jhol', 'Rui fry (mach bhaja)', 'Katla curry', 'Pangas curry', //
  'Tilapia curry / fry', 'Ilish curry / jhol', 'Ilish bhaja (fried)', 'Shorshe ilish / ilish bhapa', //
  'Koi curry / bhuna', 'Pabda jhol', 'Shing mach jhol', 'Magur mach curry', 'Chingri malai curry', //
  'Chingri bhuna (small prawn)', 'Shutki bhuna / curry', 'Shutki bhorta', 'Choto mach chorchori (small fish)', //
];

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    setupFirebaseCoreMocks();
    await Firebase.initializeApp();
  });
  tearDown(() {
    diet = 'any';
    lang = 'en';
    useChart(null);
  });

  test('every food in the list is on the right side', () {
    String all(Food f) => '${f.name}. ${f.portion}';
    expect([for (final f in foods) if (hasMeat(all(f))) f.name], unorderedEquals(_meat));
    expect([for (final f in foods) if (hasFish(all(f))) f.name], unorderedEquals(_fish));
  });

  test('foods as people type them, in English and Bangla', () {
    for (final x in [
      'Boiled egg', 'Duck egg', 'মুরগির ডিম', 'হাঁসের ডিম ভুনা', 'গরুর দুধ', 'Veg burger', 'Egg biryani', 'মাংস ছাড়া খিচুড়ি', //
      'Roasted peanuts', 'Alur chop', 'সবজি খিচুড়ি', 'রসমালাই', 'সিঙ্গারা', 'Paneer roll', 'Rice without chicken', 'Payesh', //
    ]) {
      expect(fits(x, 'vegetarian'), isTrue, reason: x);
    }
    for (final x in ['Chicken burger', 'গরুর মাংস', 'মুরগির ঝোল', 'Biryani', 'কাচ্চি', 'Chicken vegetable', 'Morog polao']) {
      expect(fits(x, 'pescatarian'), isFalse, reason: x);
    }
    for (final x in ['Hilsa', 'ইলিশের ঝোল', 'মাছ ভাজা', 'Prawn curry', 'চিংড়ির মালাইকারি', 'Choto mach']) {
      expect((fits(x, 'pescatarian'), fits(x, 'vegetarian')), (true, false), reason: x);
    }
  });

  test('every meal has something to eat, all of it fitting, in Bangla too', () async {
    for (final d in ['vegetarian', 'pescatarian']) {
      for (final ramadan in [false, true]) {
        final s = await newStore();
        s.setRamadan(ramadan);
        s.setDiet(d);
        expect(meals.length, 4);
        for (final m in meals) {
          expect(m.options.length, greaterThan(1), reason: '$d ${m.name}');
          for (final o in m.options) {
            expect(optionFits(o), isTrue, reason: '$d ${o.name}');
            lang = 'bn';
            for (final x in [o.name, ...o.items]) {
              expect(tr(x), isNot(contains(RegExp('[A-Za-z]{2,}'))), reason: x);
            }
            lang = 'en';
          }
        }
      }
    }
    final s = await newStore();
    expect(identical(meals, defaultMeals), isTrue); // nothing changes for everyone else
    s.setDiet('vegetarian');
    final kcal = meals.fold(0, (a, m) => a + s.chosen(m).kcal);
    expect(kcal, inInclusiveRange(1600, 1850)); // the plan is written for 1,800
    expect(s.usualProtein, greaterThan(80));
  });

  test('switching keeps what was eaten, and is remembered', () async {
    final s = await newStore();
    s.logMeal(meals[0]);
    s.logMeal(meals[1]); // chicken
    final (kcal, protein, breakfast) = (s.kcal, s.protein, s.mealLabel(meals[0]));
    s.setDiet('vegetarian');
    expect((s.kcal, s.protein), (kcal, protein));
    expect(s.mealLabel(meals[0]), breakfast);
    expect(s.mealLabel(meals[1]), 'Chicken');
    expect(s.chosen(meals[3]).name, 'Chhana + vegetables');
    await s.saved;
    diet = 'any';
    final again = await Store.load();
    expect((again.eats, diet, again.kcal), ('vegetarian', 'vegetarian', kcal));
    expect(again.mealLabel(meals[1]), 'Chicken');
    again.unlogMeal(meals[1]);
    expect(again.chosen(meals[1]).name, 'Soya curry + dal');
  });

  test('a pick carries over by its dish, not its place', () async {
    final s = await newStore();
    s.choose(meals[3], meals[3].options.indexWhere((o) => o.name == 'Eggs'));
    s.setDiet('vegetarian');
    expect(s.chosen(meals[3]).name, 'Eggs');
    s.setDiet('any');
    expect(s.chosen(meals[3]).name, 'Eggs');
  });

  test('Preview build 121\'s choice comes back', () async {
    SharedPreferences.setMockInitialValues({'daur': jsonEncode({'dietPreference': 'pescatarian', 'onboarded': true})});
    expect((await Store.load()).eats, 'pescatarian');
    expect([for (final o in meals[1].options) o.name], isNot(contains('Chicken')));
  });

  test('a trainer\'s chart is kept, and what fits in it is suggested', () async {
    final s = await newStore();
    s.setChart([
      for (final m in defaultMeals)
        m.id == 'm2'
            ? m.withOptions(const [
                MealOption('Beef', ['150 g beef'], 600, 40),
                MealOption('Dal and rice', ['Thick dal'], 500, 20),
              ])
            : m,
    ], by: 'Coach');
    s.setDiet('vegetarian');
    expect(meals[1].options.length, 2);
    expect(s.chosen(meals[1]).name, 'Dal and rice');
    expect((clash(meals[1].options[0]), clash(meals[1].options[1])), ('Has meat', null));
    s.choose(meals[1], 0); // still theirs to pick
    expect(s.chosen(meals[1]).name, 'Beef');
    expect(s.coachSummary()['diet'], 'vegetarian');
    s.setPartnerHide('meals', true);
    expect(s.partnerSummary().containsKey('diet'), isFalse);
  });

  test('no fish left to collect for a vegetarian, but those found stay', () async {
    final s = await newStore();
    s.setDiet('vegetarian');
    expect(findsFor(s.found).any((f) => f.fish), isFalse);
    expect(medalsFor(s).any((m) => m.id == 'fish-12'), isFalse);
    s.found['rui'] = s.today;
    expect([for (final f in findsFor(s.found)) if (f.fish) f.id], ['rui']);
  });

  testWidgets('picked in Plan, it changes the menu and the food lists', (tester) async {
    final s = await newStore();
    await show(tester, s, () => PlanScreen(store: s, onPickStart: () {}));
    await tester.tap(find.text('What you eat'));
    await settle(tester);
    await tester.tap(find.text('Vegetarian'));
    await settle(tester);
    expect(s.eats, 'vegetarian');
    expect(find.text('Vegetarian'), findsOneWidget);

    await show(tester, s, () => Builder(
      builder: (c) => TextButton(onPressed: () => showMealSheet(c, s, meal: meals[1], n: 200, other: true), child: const Text('open')),
    ));
    await tester.tap(find.text('open'));
    await settle(tester);
    expect(find.textContaining('are hidden'), findsOneWidget);
    expect(find.text('Haleem'), findsNothing);
    await tester.enterText(find.byType(TextField).first, 'haleem');
    await settle(tester);
    expect(find.text('Haleem'), findsOneWidget); // eaten is eaten
    await tester.pumpWidget(const SizedBox());
  });

  for (final l in ['en', 'bn']) {
    testWidgets('the pages it changes fit a small screen and large text ($l)', (tester) async {
      final s = await newStore();
      s.setLanguage(l);
      s.setDiet('vegetarian');
      for (final (size, scale) in [(const Size(320, 6000), 1.0), (const Size(360, 6000), 2.0)]) {
        for (final page in <Widget Function()>[
          () => FoodScreen(store: s),
          () => FoodDbScreen(store: s),
          () => CollectionScreen(store: s),
          () => PlanScreen(store: s, onPickStart: () {}),
          () => Builder(builder: (c) => TextButton(onPressed: () => pickDiet(c, s), child: const Text('…'))),
        ]) {
          await show(tester, s, page, scale: scale);
          tester.view.physicalSize = size;
          await settle(tester);
          if (find.text('…').evaluate().isNotEmpty) {
            await tester.tap(find.text('…'));
            await settle(tester);
          }
          expect(tester.takeException(), isNull, reason: '${page()} $scale');
          await tester.pumpWidget(const SizedBox());
        }
      }
    });
  }
}
