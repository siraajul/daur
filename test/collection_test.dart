import 'dart:convert';

import 'package:daur/badges.dart';
import 'package:daur/cloud.dart';
import 'package:daur/collection.dart';
import 'package:daur/day_end.dart';
import 'package:daur/finds.dart';
import 'package:daur/foods.dart';
import 'package:daur/main.dart' show Shell;
import 'package:daur/plan.dart';
import 'package:daur/progress.dart';
import 'package:daur/remember.dart';
import 'package:daur/store.dart';
import 'package:daur/streak.dart';
import 'package:daur/theme.dart';
import 'package:daur/today.dart';
import 'package:daur/ui.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:firebase_core/firebase_core.dart';
// ignore: depend_on_referenced_packages
import 'package:firebase_core_platform_interface/test.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' hide StepState;
import 'package:shared_preferences/shared_preferences.dart';

import 'today_test.dart' show at, newStore, settle, show;

String day(int ago) {
  final t = DateTime.now();
  return dayKey(DateTime(t.year, t.month, t.day - ago));
}

Eaten food(String part) => Eaten.of(foods.firstWhere((f) => f.name.contains(part)));
final fishLunch = meals[1].options.indexWhere((o) => o.items.any((x) => x.contains('rui, katla')));

/// Dau's collection, what he remembers, and the words around them.
void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    setupFirebaseCoreMocks();
    await Firebase.initializeApp();
  });

  test('what a line of food counts for', () {
    expect(findsIn('Rui curry'), ['rui']);
    expect(findsIn('hilsa fry'), ['ilish']);
    expect(findsIn('Choto mach er chorchori'), ['choto']);
    expect(findsIn('1 guava, 1 small banana'), ['kola', 'peyara']);
    expect(findsIn('পেয়ারা'), ['peyara']);
    expect(findsIn('\u09AA\u09C7\u09DF\u09BE\u09B0\u09BE'), ['peyara']); // য় typed as one letter
    expect(findsIn('চিংড়ি ভুনা'), ['chingri']);
    // named after the fruit, but not the fruit
    for (final x in ['Mango juice', 'Banana shake', 'Orange cake', 'Coca cola', 'update', 'koifish']) {
      expect(findsIn(x), isEmpty, reason: x);
    }
    expect(findsInFood('Ilish polao', rare: true, cat: 'protein'), isEmpty); // keep-rare never counts
    expect(findsInFood('Mango', rare: false, cat: 'sweet'), isEmpty);
  });

  test('every find has a food behind it, and its own words', () {
    for (final f in finds) {
      expect(foods.where((x) => x.name == f.food), hasLength(1), reason: f.id);
      expect(findsIn(f.food), [f.id], reason: f.food);
      expect(findsIn(f.bn), [f.id], reason: f.bn);
    }
    expect(finds.map((f) => f.id).toSet(), hasLength(finds.length));
  });

  test('a plan that only says "fish" asks which; a choice of foods says nothing', () {
    MealOption o(List<String> items) => MealOption('Lunch', items, 500, 40);
    expect(findsInPlan(meals[1].options[fishLunch]).ask, ['rui', 'katla', 'tilapia', 'koi', 'pabda']);
    expect(findsInPlan(o(['200 g fish', 'Salad'])).ask, isEmpty); // ask, with no guess to put first
    final named = findsInPlan(o(['200 g rui']));
    expect([...named.found, named.ask], ['rui', null]);
    final either = findsInPlan(o(['Chicken or fish', 'Optional: 1 banana']));
    expect([...either.found, either.ask], [null]);
  });

  test('found by eating, once; an undo takes it back, an earlier day keeps it', () async {
    final s = await newStore();
    s.addExtra(food('Peyara (guava)'));
    s.addExtra(food('Peyara (guava)'));
    expect(s.found, {'peyara': s.today});
    s.removeExtra(0);
    expect(s.found, {'peyara': s.today}); // the other one is still there
    s.removeExtra(0);
    expect(s.found, isEmpty);

    s.found['peyara'] = day(3);
    s.addExtra(food('Peyara (guava)'));
    expect(s.found['peyara'], day(3)); // the first time is the one remembered
    s.removeExtra(0);
    expect(s.found['peyara'], day(3));

    s.logMeal(meals[1], instead: [food('Pabda jhol')]);
    expect(s.found['pabda'], s.today);
    s.logMeal(meals[1], instead: [food('Koi curry')]); // it was koi
    expect(s.found.keys, containsAll(['koi']));
    expect(s.found.containsKey('pabda'), isFalse);
    await s.saved;
    expect((await Store.load()).found, s.found);
  });

  test('which fish: named, waved away, and quiet after three', () async {
    final s = await newStore();
    void eat() {
      s.unlogMeal(meals[1]);
      s.choose(meals[1], fishLunch);
      s.logMeal(meals[1]);
    }

    eat();
    expect(s.fishMeal?.id, 'm2');
    s.nameFish('katla');
    expect((s.fishMeal, s.found['katla']), (null, s.today));
    s.unlogMeal(meals[1]);
    expect(s.found, isEmpty);
    for (var i = 0; i < 3; i++) {
      eat();
      expect(s.fishMeal, isNotNull, reason: '$i');
      s.nameFish(null);
    }
    eat();
    expect(s.fishMeal, isNull);
  });

  test('someone who was here before the collection starts with what they ate', () async {
    final s = await newStore();
    s.addExtras([food('Ilish curry')]);
    await s.saved;
    final p = await SharedPreferences.getInstance();
    final j = jsonDecode(p.getString('daur')!) as Map<String, dynamic>
      ..remove('found')
      ..remove('mealFinds')
      ..['extras'] = <Object>[];
    await p.setString('daur', jsonEncode(j));
    expect((await Store.load()).found, {'ilish': ''});
  });

  test('Dau\'s line is true, and stays put while the day is logged', () async {
    final s = await newStore();
    expect(dauSays(s), contains('I\'m Dau'));
    s.startDay = day(9);
    for (var i = 1; i <= 6; i++) {
      s.lapHistory[day(i)] = 4;
      s.kcalHistory[day(i)] = 1500;
    }
    const line = 'Today makes 7 days in a row.';
    expect(dauSays(s), line);
    for (final m in meals) {
      s.logMeal(m);
      expect(dauSays(s), line);
    }
    s.setWater(s.waterGoal);
    s.addExtra(food('Peyara (guava)'));
    expect(dauSays(s), line);
  });

  test('nothing about a miss: after a bad week he is only glad to see you', () async {
    final s = await newStore();
    s.startDay = day(20);
    s.kcalHistory[day(12)] = 1500;
    s.gymDays = {};
    expect(dauSays(s), 'Good to see you. Start with whatever\'s next.');
  });

  test('the next medal is the closest one', () async {
    final s = await newStore();
    s.startDay = day(9);
    for (final f in findSet(fish: false).take(7)) {
      s.found[f.id] = day(1);
    }
    final (m, have, need) = nextMedal(s)!;
    expect((m.id, have, need), ('fruit-8', 7, 8));
  });

  test('the first card turns on only what it said, and the rest is offered later', () async {
    final s = await newStore();
    s.startDay = day(9);
    s.signedIn = true;
    s.seenHints.addAll(['pace', 'junk-rule', 'widget']);
    s.setReminders(true, only: {'meals', 'streak'});
    expect([for (final x in ['meals', 'streak', 'water', 'walk', 'checkins']) s.reminderOn(x)], [
      true, true, false, false, false, //
    ]);
    expect(s.coachCard(), 'more-reminders');
    s.setReminderType('water', false);
    s.setReminders(true, only: {'water'}); // a choice already made stays
    expect(s.reminderOn('water'), isFalse);

    final old = await newStore();
    old.startDay = day(9);
    old.setReminders(true); // from Settings, or an older version: everything
    expect(Store.moreReminders.every(old.reminderOn), isTrue);
  });

  Future<void> alone(WidgetTester t, Widget w) async {
    await t.pumpWidget(
      MaterialApp(theme: buildTheme(Brightness.light), home: Scaffold(body: SingleChildScrollView(child: w))),
    );
    await settle(t);
  }

  testWidgets('the day\'s end names only those who closed it', (t) async {
    Map<String, dynamic> row(String uid, String name, int legs, [String? d]) =>
        {'uid': uid, 'name': name, 'legs': legs, 'day': d ?? day(0)};
    Future<void> with_(List<Map<String, dynamic>> rows) => alone(t, ClosedToo(rows: rows, me: 'me', today: day(0)));
    await with_([row('me', 'Rafi', 4), row('a', 'Ma Begum', 4), row('b', 'Sami', 3), row('c', 'Joy', 4, day(1))]);
    expect(find.text('Ma closed today too'), findsOneWidget);
    await with_([row('a', 'Ma', 4), row('a', 'Ma', 4), row('b', 'Sami', 4)]); // Ma is on both boards
    expect(find.text('Ma and Sami closed today too'), findsOneWidget);
    await with_([row('me', 'Rafi', 4), row('b', 'Sami', 3)]);
    expect(find.textContaining('closed'), findsNothing);
  });

  testWidgets('when something can\'t load, Try again tries again', (t) async {
    for (final small in [true, false]) {
      var tries = 0;
      await alone(t, Trouble(what: 'the board', small: small, onRetry: () => tries++));
      expect(find.text('Couldn\'t get the board'), findsOneWidget);
      await t.tap(find.text('Try again'));
      expect(tries, 1);
    }
  });

  testWidgets('a fish lunch: asked on Today, answered with a tap', (t) async {
    final s = await newStore();
    s.choose(meals[1], fishLunch);
    s.logMeal(meals[1]);
    await show(
      t,
      s,
      () => TodayScreen(store: s, steps: null, onRefreshSteps: () async {}, now: () => at(13, 40)),
    );
    expect(find.text('Which fish was it?'), findsOneWidget);
    await t.tap(find.text('Katla'));
    await settle(t);
    expect(s.found['katla'], s.today);
    expect(find.text('Which fish was it?'), findsNothing);
  });

  testWidgets('the new-find banner opens the collection, and leaves by itself', (t) async {
    final s = await newStore();
    late BuildContext page;
    await t.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.light),
        home: Builder(
          builder: (c) {
            page = c;
            return const Scaffold();
          },
        ),
      ),
    );
    s.found['pabda'] = s.today;
    FindBanner.show(page, s, ['pabda']);
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    expect(find.textContaining('1 of 12 fish'), findsOneWidget);
    await t.pump(const Duration(seconds: 3));
    await t.pump(const Duration(seconds: 1));
    await t.pump();
    expect((find.text('Pabda').evaluate().length, FindBanner.showing), (0, false));

    FindBanner.show(page, s, ['pabda']);
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    await t.tap(find.text('Pabda'));
    await settle(t);
    expect(FindBanner.showing, isFalse);
    expect(find.text('Dau\'s collection'), findsOneWidget);
    await t.tap(find.text('Pabda'));
    await settle(t);
    expect(find.text('Found today'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('the very first find after opening the app is announced', (t) async {
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('home_widget'), (_) async => null);
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('home_widget/updates'), (_) async => null);
    final s = await newStore();
    Cloud.instance = Cloud.forTesting(MockFirebaseAuth(), FakeFirebaseFirestore(), s);
    s.markOpened();
    await t.pumpWidget(MaterialApp(theme: buildTheme(Brightness.light), home: Shell(store: s)));
    s.addExtra(food('Peyara (guava)')); // before anything else has changed
    await t.pump(const Duration(milliseconds: 1000));
    await t.pump(const Duration(milliseconds: 600));
    expect(FindBanner.showing, isTrue);
    expect(find.textContaining('1 of 13 fruits'), findsOneWidget);
    await t.pump(const Duration(seconds: 5));
    await t.pump(const Duration(seconds: 1));
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 5));
  });

  for (final (width, scale) in const [(320.0, 1.0), (320.0, 1.3), (360.0, 2.0), (411.0, 1.0)]) {
    testWidgets('the new parts fit a $width wide screen at $scale× text', (t) async {
      final s = await newStore();
      s.startDay = day(9);
      for (final f in finds.skip(4).take(16)) {
        s.found[f.id] = day(1);
      }
      s.choose(meals[1], fishLunch);
      s.logMeal(meals[1]);
      Future<void> fits(Widget Function() page) async {
        await show(t, s, page, scale: scale);
        t.view.physicalSize = Size(width, 2400);
        await settle(t);
        expect(t.takeException(), isNull);
      }

      await fits(() => TodayScreen(store: s, steps: null, onRefreshSteps: () async {}, now: () => at(16, 10)));
      expect(find.text('Which fish was it?'), findsOneWidget);
      await fits(() => CollectionScreen(store: s));
      await fits(() => StreakScreen(store: s));
      await fits(() => ProgressScreen(store: s));
      await fits(() => DayEndScreen(store: s));
      await fits(() => FindBannerPreview(store: s));
      await fits(() => ListView(children: [Trouble(what: 'the board', small: true, onRetry: () {})]));
    });
  }
}

/// The banner where the shell puts it, held still.
class FindBannerPreview extends StatelessWidget {
  const FindBannerPreview({super.key, required this.store});
  final Store store;
  @override
  Widget build(BuildContext context) => Stack(
    children: [
      FindBanner(store: store, ids: const ['rui', 'choto', 'kola'], onOpen: () {}, onGone: () {}),
    ],
  );
}
