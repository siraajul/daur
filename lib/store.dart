import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'l10n.dart';
import 'diet.dart';
import 'finds.dart';
import 'food_search.dart';
import 'foods.dart';
import 'plan.dart';
import 'ramadan.dart';

/// Local calendar day as yyyy-mm-dd. Local, not UTC: the old HTML app used
/// toISOString(), so in Dhaka (UTC+6) the day flipped at 06:00.
String dayKey(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// The race week runs Saturday to Friday (Bangladesh's week): the first day of [today]'s week.
String raceWeekStart(String today) {
  final d = DateTime.parse(today);
  return dayKey(d.subtract(Duration(days: (d.weekday + 1) % 7)));
}

/// Race points from [from] on (couple's race, friends' leaderboard), the way Apple's activity
/// contests count: each day up to 300, a point for each % of your own meals, water and steps
/// targets. [d] has a summary's 'waterGoal' and 'days' ([day, meals, steps, step target, water]).
int racePoints(Map d, String from) {
  final glasses = math.max(1, (d['waterGoal'] as num?)?.toInt() ?? 0);
  var p = 0;
  for (final x in (d['days'] as List? ?? const []).cast<List>()) {
    if ((x[0] as String).compareTo(from) < 0) continue;
    final meals = (x[1] as num).toInt(), steps = (x[2] as num).toInt(), target = (x[3] as num).toInt();
    final water = x.length > 4 ? (x[4] as num).toInt() : 0;
    p +=
        math.min<int>(100, meals * 25) +
        math.min<int>(100, water * 100 ~/ glasses) +
        math.min<int>(100, steps * 100 ~/ math.max(1, target));
  }
  return p;
}

DateTime _date(String key) {
  final p = key.split('-').map(int.parse).toList();
  return DateTime.utc(p[0], p[1], p[2]); // UTC so day maths ignores DST
}

class SetLog {
  final int reps; // seconds for timed holds
  final double kg;
  const SetLog(this.reps, this.kg);
  List<num> toJson() => [reps, kg];
  static SetLog from(List<dynamic> j) => SetLog((j[0] as num).toInt(), (j[1] as num).toDouble());
}

/// Something eaten that isn't a planned option: a food from the list or a custom one, times qty.
class Eaten {
  final String name;
  final int kcal, protein; // per portion
  final bool rare;
  final double qty;
  final String portion, cat; // serving text and category (custom foods); '' = unknown
  const Eaten(this.name, this.kcal, this.protein, {this.rare = false, this.qty = 1, this.portion = '', this.cat = ''});
  Eaten withQty(double q) => Eaten(name, kcal, protein, rare: rare, qty: q, portion: portion, cat: cat);
  int get totalKcal => (kcal * qty).round();
  int get totalProtein => (protein * qty).round();
  Map<String, Object> toJson() => {
    'n': name,
    'k': kcal,
    'p': protein,
    'r': rare,
    'q': qty,
    if (portion.isNotEmpty) 'po': portion,
    if (cat.isNotEmpty) 'c': cat,
  };
  static Eaten from(Map j) => Eaten(
    j['n'] as String,
    (j['k'] as num).toInt(),
    (j['p'] as num).toInt(),
    rare: j['r'] as bool? ?? false,
    qty: (j['q'] as num?)?.toDouble() ?? 1,
    portion: j['po'] as String? ?? '',
    cat: j['c'] as String? ?? '',
  );
  static Eaten of(Food f) => Eaten(f.name, f.kcal, f.protein, rare: f.rare, portion: f.portion, cat: f.cat);
}

class Cardio {
  final int seconds;
  final double km, kcal, speed, incline;
  const Cardio(this.seconds, this.km, this.kcal, this.speed, this.incline);
  Map<String, num> toJson() => {'s': seconds, 'km': km, 'kcal': kcal, 'v': speed, 'i': incline};
  static Cardio from(Map<String, dynamic> j) => Cardio(
    (j['s'] as num).toInt(),
    (j['km'] as num).toDouble(),
    (j['kcal'] as num).toDouble(),
    (j['v'] as num).toDouble(),
    (j['i'] as num).toDouble(),
  );
}

/// Moving that no counter sees (cycling, stairs, badminton, swimming), logged by hand.
class Move {
  final String name;
  final int minutes, kcal;
  const Move(this.name, this.minutes, this.kcal);
  Map<String, Object> toJson() => {'n': name, 'm': minutes, 'k': kcal};
  static Move from(Map j) => Move(j['n'] as String, (j['m'] as num).toInt(), (j['k'] as num).toInt());
}

/// Money spent on the diet and fitness, in taka.
class Expense {
  final String day, cat, note;
  final int taka;
  const Expense(this.day, this.taka, this.cat, [this.note = '']);
  Map<String, Object> toJson() => {'d': day, 't': taka, 'c': cat, if (note.isNotEmpty) 'n': note};
  static Expense from(Map j) =>
      Expense(j['d'] as String, (j['t'] as num).toInt(), j['c'] as String? ?? 'other', j['n'] as String? ?? '');
}

class Weigh {
  final String day;
  final double kg;
  const Weigh(this.day, this.kg);
}

/// All app state, saved as one JSON blob, backed up per Google account by cloud.dart.
class Store extends ChangeNotifier {
  Store._(this._p);
  final SharedPreferences _p;
  static const _key = 'daur';

  late String startDay, today;
  int savedAt = 0; // ms since epoch of the last change; the newer copy wins when syncing
  bool onboarded = false;
  // onboarding after onboarding: hints, check-ins and the end of the cut
  Set<String> seenHints = {}; // each contextual hint shows once
  String? hintDay, hintToday; // at most one coach card a day
  String? lastOpenDay; // for "welcome back" after 2+ days away
  bool remindersOn = false, healthAsked = false;
  Map<String, bool> reminderTypes = {}; // meals, water, weigh, walk, checkins (missing = on)
  String? pausedDay; // "pause for today"
  int cutRound = 1; // 2 after "another 12 weeks"
  String? maintenanceUntil; // 2 weeks at maintenance after the cut
  String? pushKind; // 'kcal' or 'steps': the answer to two flat weeks
  String? pushFrom, pushUntil; // first and last day of it
  Set<String> askedKg = {}; // exercises whose first weight the person gave, not the plan
  Set<int> gymDays = {DateTime.saturday, DateTime.monday, DateTime.wednesday}; // training weekdays
  int gymHour = 18; // when a training day's session sits in the day
  String? passedDay; // the day [passed] is about
  Set<String> passed = {}; // steps let go today: 'weigh', 'sleep', 'gym', 'walk'
  String? finishChoice; // 'again' | 'maintenance' | 'keep'
  double startKg = startWeightKg; // weight on day 1
  Map<String, String> done = {}; // meal id -> "HH:mm" eaten today
  Map<String, int> option = {}; // meal id -> chosen option (kept across days)
  int water = 0; // glasses today
  int? manualSteps; // used when no health store is available (web)
  Set<String> gymTicks = {};
  List<String> exercises = [...gymDefaults];
  List<Weigh> weights = [];
  Map<String, int> lapHistory = {}; // day -> meals eaten (0..4), drawn on Progress
  Map<String, int> keptHistory = {}; // day -> meals eaten or fasted by plan, not skipped (the races)
  Set<String> typedStepDays = {}; // days whose steps were typed in by hand, not read from Health
  Map<String, ExPlan> plans = {}; // exercise -> current plan (missing = default)
  Map<String, Map<String, List<SetLog>>> setLog = {}; // exercise -> day -> sets
  Map<String, List<String>> routine = {}; // 'Push' / 'Pull' / 'Legs' → that day's exercises
  Map<String, String> routineLog = {}; // date → the split day trained (for what comes next)
  String? routinePickDate, routinePick; // a day chosen by hand for today
  Map<String, (String, SetLog)> strengthFirst = {}; // exercise -> (day, best set) of the first session
  List<Cardio> cardio = []; // today's treadmill sessions
  List<Move> moves = []; // today's cycling, stairs, badminton, swimming
  double treadSpeed = 5.8, treadIncline = 6;
  /// What each planned meal eaten today counted for when it was logged. A new target or a fast
  /// started later changes the meals still to come, never food already eaten.
  Map<String, (int, int)> ate = {};
  Map<String, double> portion = {}; // meal id -> ½, 1, 1½, 2 of the planned option (today)
  Map<String, List<Eaten>> other = {}; // meal id -> what was eaten instead of the plan (today)
  Set<String> skipped = {}; // meals skipped today
  List<Eaten> extras = []; // eaten between meals today
  List<Eaten> customFoods = []; // foods typed in by hand, offered again next time
  List<String> recentFoods = []; // names, most recent first (max 12)
  // Dau's collection (finds.dart)
  Map<String, String> found = {}; // find -> the day it was first eaten ('' = before there was a collection)
  Map<String, List<String>> mealFinds = {}; // meal id -> what it counted for today
  String? fishAsk; // the meal logged today that only said "fish"
  int fishNo = 0; // times in a row "which fish?" was waved away: after three it stops asking
  Map<String, int> waterHistory = {}; // day -> glasses
  Map<String, int> stepsHistory = {}; // day -> steps typed in by hand (web / no health store)
  Map<String, int> junkHistory = {}; // day -> junk meals (meals or extras with a keep-rare food)
  Map<String, int> kcalHistory = {}, proteinHistory = {}; // day -> eaten
  Map<String, int> gymHistory = {}; // day -> sets, ticks and cardio logged (0 = no session)
  Map<String, int> sleepHistory = {}; // day -> minutes slept the night before
  Profile? profile; // body details for a personal plan; null = the original plan in plan.dart
  String? ownerUid; // the Google account this data belongs to (set on first sync)
  bool signedIn = false; // not saved: cloud.dart keeps it current
  String? fastPlan; // '14:10' | '16:8' | '18:6' (hours fasting : eating); null = not fasting
  int eatStart = 13; // the eating window opens at this hour
  DateTime? fastFrom; // the fast running now, started by hand; null = none
  List<(DateTime, DateTime)> fasts = []; // finished fasts (start, end), oldest first, last 60
  bool ramadan = false; // Ramadan mode: Dhaka sehri and iftar times, the fast counts itself
  String? ramadanFrom, ramadanTo; // the days Ramadan mode covered (to = null while it's on)
  List<String> ramadanMissed = []; // Ramadan days not fasted, still to make up, oldest first
  List<Meal>? ramadanChart; // the trainer's chart sent during Ramadan (null = ramadanMenu)
  String? ramadanPlace; // where sehri and iftar are worked out for (ramadanPlaces); null = not picked yet
  List<Expense> expenses = [];
  int? monthBudget; // taka
  int freezes = 0; // streak freezes in hand (max 2), one earned per 7 days in a row
  String? freezeEarnedOn; // the day the last one was earned (once per day)
  Set<String> frozenDays = {}; // missed days a freeze covered: the streak passes over them
  List<String> freezeNews = []; // the ones they haven't been told about yet, oldest first
  int? streakGoal; // the first goal, in days in a row. 0: "not now"; null: never asked
  String? familyId; // the family board this person is on (cloud.dart)
  String? friendsId; // the friends' board, with its leaderboard (friends.dart)
  // coaching (cloud.dart): helpers (a mother for the diet, a trainer) follow this plan
  Map<String, String> inviteCodes = {}; // role ('diet' | 'trainer') -> the code this person made
  List<Map<String, String>> helping = []; // people this person helps: {owner, name, role}
  bool helperOnly = false; // this phone only helps someone; it has no plan of its own
  Set<String> partnerHides = {}; // kept from a partner (couple.dart): 'weight', 'meals'
  String? stake, stakeAt; // the couple's weekly race: what the loser does, and when it was set (ISO)
  String? role; // how this person uses Daur: 'me' | 'trainer' | 'family'; null = not asked yet
  String notesSeen = ''; // ISO time of the newest note already shown on Today
  List<Meal>? chart; // the trainer's diet chart (null = the plan in plan.dart)
  String chartBy = ''; // who wrote it (shown with the chart)
  List<String> chartChanges = []; // what the last chart changed, in words ("Lunch: Beef + rice added")
  String chartAt = '', cookAt = ''; // ISO times of the last chart / cooking picks applied from the cloud
  String gymBy = '', gymAt = ''; // the trainer's workout: who wrote it, when it was applied
  List<String> gymChanges = []; // what the last workout changed, in words ("Push: Dips added")
  String appLanguage = 'en'; // 'en' or 'bn', for the whole app (Preview build 121 saved it under the same name)
  String eats = 'any'; // what they eat (diet.dart), saved under Preview build 121's name for it
  String helperLang = 'bn'; // a diet helper's page: 'bn' Bangla or 'en' English
  Map<String, String> chartSeen = {}; // owner -> the chart time this helper has already looked at
  int studentsNeed = 0, studentsTotal = 0; // a trainer's dashboard, for the Sunday digest
  String? aiDay; // the Pacific-time day aiUsed counts (Google's free quota resets then)
  Map<String, int> aiUsed = {}; // 'flash' / 'lite' → AI estimates made on this phone that day
  Map<String, List<Eaten>> aiMeals = {}; // normalised description → the estimate (reused, no AI)
  List<Eaten> aiFoods = []; // every food an estimate produced, searchable like the food list

  static Future<Store> load() async {
    final s = Store._(await SharedPreferences.getInstance());
    final raw = s._p.getString(_key);
    s._read(raw == null ? const {} : jsonDecode(raw) as Map<String, dynamic>);
    // nothing saved yet on a phone set to Bangla: start in Bangla
    if (raw == null && PlatformDispatcher.instance.locale.languageCode == 'bn') lang = s.appLanguage = 'bn';
    s.rollover();
    return s;
  }

  Map<String, Object?> _kept = {}; // saved by another version of Daur: not used here, but never dropped

  /// "No peanuts": typed in Preview build 121, still shown when picking a meal.
  String get foodNotes => _kept['allergyNotes'] as String? ?? '';

  void _read(Map<String, dynamic> j) {
    final now = dayKey(DateTime.now());
    startDay = j['startDay'] as String? ?? now;
    savedAt = (j['savedAt'] as num?)?.toInt() ?? 0;
    onboarded = j['onboarded'] as bool? ?? false;
    seenHints = Set<String>.from(j['seenHints'] ?? []);
    dayEnded = j['dayEnded'] as String?;
    hintDay = j['hintDay'] as String?;
    hintToday = j['hintToday'] as String?;
    lastOpenDay = j['lastOpenDay'] as String?;
    remindersOn = j['remindersOn'] as bool? ?? false;
    reminderTypes = Map<String, bool>.from(j['reminderTypes'] ?? {});
    pausedDay = j['pausedDay'] as String?;
    healthAsked = j['healthAsked'] as bool? ?? false;
    cutRound = j['cutRound'] as int? ?? 1;
    maintenanceUntil = j['maintenanceUntil'] as String?;
    pushKind = j['pushKind'] as String?;
    pushFrom = j['pushFrom'] as String?;
    pushUntil = j['pushUntil'] as String?;
    askedKg = Set<String>.from(j['askedKg'] ?? []);
    gymDays = j['gymDays'] == null
        ? {DateTime.saturday, DateTime.monday, DateTime.wednesday}
        : Set<int>.from(j['gymDays'] as List);
    gymHour = j['gymHour'] as int? ?? 18;
    passedDay = j['passedDay'] as String?;
    passed = Set<String>.from(j['passed'] ?? []);
    finishChoice = j['finishChoice'] as String?;
    startKg = (j['startKg'] as num?)?.toDouble() ?? startWeightKg;
    today = j['today'] as String? ?? now;
    done = Map<String, String>.from(j['done'] ?? {});
    option = Map<String, int>.from(j['option'] ?? {});
    water = j['water'] as int? ?? 0;
    manualSteps = j['manualSteps'] as int?;
    gymTicks = Set<String>.from(j['gymTicks'] ?? []);
    exercises = List<String>.from(j['exercises'] ?? gymDefaults);
    weights = [for (final w in (j['weights'] as List? ?? [])) Weigh(w['d'] as String, (w['v'] as num).toDouble())];
    lapHistory = Map<String, int>.from(j['lapHistory'] ?? {});
    keptHistory = Map<String, int>.from(j['keptHistory'] ?? {});
    typedStepDays = {...(j['typedStepDays'] as List? ?? const []).cast<String>()};
    plans = {
      for (final e in (j['plans'] as Map? ?? {}).entries)
        e.key as String: ExPlan(
          e.value[0] as int,
          e.value[1] as int,
          (e.value[2] as num).toDouble(),
          timed: e.value[3] as bool,
        ),
    };
    setLog = {
      for (final e in (j['setLog'] as Map? ?? {}).entries)
        e.key as String: {
          for (final d in (e.value as Map).entries)
            d.key as String: [for (final x in d.value as List) SetLog.from(x as List)],
        },
    };
    cardio = [for (final c in (j['cardio'] as List? ?? [])) Cardio.from(Map<String, dynamic>.from(c as Map))];
    moves = [for (final m in (j['moves'] as List? ?? [])) Move.from(m as Map)];
    routine = {
      for (final e in (j['routine'] as Map? ?? {}).entries) e.key as String: List<String>.from(e.value as List),
    };
    if (routine.isEmpty) _splitFromExercises(); // older data: sort the one list into push / pull / legs
    routineLog = Map<String, String>.from(j['routineLog'] ?? {});
    routinePickDate = j['routinePickDate'] as String?;
    routinePick = j['routinePick'] as String?;
    strengthFirst = {
      for (final e in (j['strengthFirst'] as Map? ?? {}).entries)
        e.key as String: ((e.value as Map)['d'] as String, SetLog.from((e.value as Map)['s'] as List)),
    };
    treadSpeed = (j['treadSpeed'] as num?)?.toDouble() ?? 5.8;
    treadIncline = (j['treadIncline'] as num?)?.toDouble() ?? 6;
    List<Eaten> eaten(Object? l) => [for (final x in (l as List? ?? [])) Eaten.from(x as Map)];
    portion = {for (final e in (j['portion'] as Map? ?? {}).entries) e.key as String: (e.value as num).toDouble()};
    ate = {
      for (final e in (j['ate'] as Map? ?? {}).entries)
        e.key as String: (((e.value as List)[0] as num).toInt(), (e.value[1] as num).toInt()),
    };
    other = {for (final e in (j['other'] as Map? ?? {}).entries) e.key as String: eaten(e.value)};
    skipped = Set<String>.from(j['skipped'] ?? []);
    extras = eaten(j['extras']);
    customFoods = eaten(j['customFoods']);
    recentFoods = List<String>.from(j['recentFoods'] ?? []);
    waterHistory = Map<String, int>.from(j['waterHistory'] ?? {});
    stepsHistory = Map<String, int>.from(j['stepsHistory'] ?? {});
    junkHistory = Map<String, int>.from(j['junkHistory'] ?? {});
    kcalHistory = Map<String, int>.from(j['kcalHistory'] ?? {});
    proteinHistory = Map<String, int>.from(j['proteinHistory'] ?? {});
    gymHistory = Map<String, int>.from(j['gymHistory'] ?? {});
    sleepHistory = Map<String, int>.from(j['sleepHistory'] ?? {});
    profile = j['profile'] == null ? null : Profile.from(j['profile'] as Map);
    ownerUid = j['ownerUid'] as String?;
    fastPlan = j['fastPlan'] as String?;
    eatStart = j['eatStart'] as int? ?? 13;
    fastFrom = DateTime.tryParse(j['fastFrom'] as String? ?? '');
    fasts = [
      for (final f in (j['fasts'] as List? ?? const []))
        (DateTime.parse((f as List)[0] as String), DateTime.parse(f[1] as String)),
    ];
    ramadan = j['ramadan'] as bool? ?? false;
    ramadanFrom = j['ramadanFrom'] as String?;
    ramadanTo = j['ramadanTo'] as String?;
    ramadanMissed = [for (final d in (j['ramadanMissed'] as List? ?? const [])) d as String];
    ramadanPlace = j['ramadanPlace'] as String?;
    useRamadanPlace(ramadanPlace ?? 'Dhaka');
    ramadanChart = j['ramadanChart'] == null ? null : [for (final m in j['ramadanChart'] as List) Meal.from(m as Map)];
    expenses = [for (final x in (j['expenses'] as List? ?? [])) Expense.from(x as Map)];
    monthBudget = j['monthBudget'] as int?;
    freezes = j['freezes'] as int? ?? 0;
    freezeEarnedOn = j['freezeEarnedOn'] as String?;
    frozenDays = Set<String>.from(j['frozenDays'] ?? []);
    freezeNews = List<String>.from(j['freezeNews'] ?? []);
    streakGoal = j['streakGoal'] as int?;
    familyId = j['familyId'] as String?;
    friendsId = j['friendsId'] as String?;
    inviteCodes = Map<String, String>.from(j['inviteCodes'] ?? {});
    helping = [for (final h in (j['helping'] as List? ?? const [])) Map<String, String>.from(h as Map)];
    helperOnly = j['helperOnly'] as bool? ?? false;
    partnerHides = {...(j['partnerHides'] as List? ?? const []).cast<String>()};
    stake = j['stake'] as String?;
    stakeAt = j['stakeAt'] as String?;
    role = j['role'] as String?;
    notesSeen = j['notesSeen'] as String? ?? '';
    chart = j['chart'] == null ? null : [for (final m in j['chart'] as List) Meal.from(m as Map)];
    chartBy = j['chartBy'] as String? ?? '';
    chartChanges = [for (final x in (j['chartChanges'] as List? ?? const [])) x as String];
    chartAt = j['chartAt'] as String? ?? '';
    cookAt = j['cookAt'] as String? ?? '';
    gymBy = j['gymBy'] as String? ?? '';
    gymAt = j['gymAt'] as String? ?? '';
    gymChanges = [for (final x in (j['gymChanges'] as List? ?? const [])) x as String];
    lang = appLanguage = j['appLanguage'] == 'bn' ? 'bn' : 'en';
    diet = eats = diets.contains(j['dietPreference']) ? j['dietPreference'] as String : 'any';
    helperLang = j['helperLang'] as String? ?? 'bn';
    chartSeen = Map<String, String>.from(j['chartSeen'] ?? {});
    studentsNeed = j['studentsNeed'] as int? ?? 0;
    studentsTotal = j['studentsTotal'] as int? ?? 0;
    _useMeals();
    aiDay = j['aiDay'] as String?;
    aiUsed = Map<String, int>.from(j['aiUsed'] ?? {});
    // re-filed under today's key rules, so estimates saved by an older version still match
    aiMeals = {for (final e in (j['aiMeals'] as Map? ?? {}).entries) canonicalKey(e.key as String): eaten(e.value)};
    aiFoods = eaten(j['aiFoods']);
    mealFinds = {
      for (final e in (j['mealFinds'] as Map? ?? {}).entries) e.key as String: List<String>.from(e.value as List),
    };
    fishAsk = j['fishAsk'] as String?;
    fishNo = j['fishNo'] as int? ?? 0;
    // the first time: start from the foods it still remembers
    found = j['found'] == null
        ? {for (final id in findsInNames(recentFoods)) id: ''}
        : Map<String, String>.from(j['found'] as Map);
    // meals logged before defaults changed keep the option they were logged with
    for (final m in meals) {
      if (done.containsKey(m.id)) option.putIfAbsent(m.id, () => 0);
    }
    // logged by a version that didn't keep it: what it counts for now
    for (final m in _eatenMeals) {
      if (!ateOther(m)) ate.putIfAbsent(m.id, () => _planned(m));
    }
    // paused in Preview build 121, and this version has no pause: carry on from the lap it stopped at
    if (j['programmePausedOn'] case final String paused) {
      startDay = dayKey(_date(startDay).add(Duration(days: _date(now).difference(_date(paused)).inDays)));
    }
    _kept = {};
    final known = {..._toJson().keys, 'chart', 'ramadanChart', 'programmePausedOn'};
    _kept = {
      for (final e in j.entries)
        if (!known.contains(e.key)) e.key: e.value,
    };
  }

  Map<String, Object?> _toJson() => {
    ..._kept,
    'startDay': startDay,
    'savedAt': savedAt,
    'onboarded': onboarded,
    'seenHints': seenHints.toList(),
    'dayEnded': dayEnded,
    'hintDay': hintDay,
    'hintToday': hintToday,
    'lastOpenDay': lastOpenDay,
    'remindersOn': remindersOn,
    'reminderTypes': reminderTypes,
    'pausedDay': pausedDay,
    'healthAsked': healthAsked,
    'cutRound': cutRound,
    'maintenanceUntil': maintenanceUntil,
    'pushKind': pushKind,
    'pushFrom': pushFrom,
    'pushUntil': pushUntil,
    'askedKg': askedKg.toList(),
    'gymDays': gymDays.toList(),
    'gymHour': gymHour,
    'passedDay': passedDay,
    'passed': passed.toList(),
    'finishChoice': finishChoice,
    'startKg': startKg,
    'today': today,
    'done': done,
    'option': option,
    'water': water,
    'manualSteps': manualSteps,
    'gymTicks': gymTicks.toList(),
    'exercises': exercises,
    'weights': [
      for (final w in weights) {'d': w.day, 'v': w.kg},
    ],
    'lapHistory': lapHistory,
    'keptHistory': keptHistory,
    'typedStepDays': typedStepDays.toList(),
    'plans': {
      for (final e in plans.entries) e.key: [e.value.sets, e.value.reps, e.value.kg, e.value.timed],
    },
    'setLog': {
      for (final e in setLog.entries)
        e.key: {
          for (final d in e.value.entries) d.key: [for (final x in d.value) x.toJson()],
        },
    },
    'cardio': [for (final c in cardio) c.toJson()],
    'moves': [for (final m in moves) m.toJson()],
    'routine': routine,
    'routineLog': routineLog,
    'routinePickDate': routinePickDate,
    'routinePick': routinePick,
    'strengthFirst': {
      for (final e in strengthFirst.entries) e.key: {'d': e.value.$1, 's': e.value.$2.toJson()},
    },
    'treadSpeed': treadSpeed,
    'treadIncline': treadIncline,
    'portion': portion,
    'ate': {
      for (final e in ate.entries) e.key: [e.value.$1, e.value.$2],
    },
    'skipped': skipped.toList(),
    'other': {
      for (final e in other.entries) e.key: [for (final x in e.value) x.toJson()],
    },
    'extras': [for (final x in extras) x.toJson()],
    'customFoods': [for (final x in customFoods) x.toJson()],
    'recentFoods': recentFoods,
    'found': found,
    'mealFinds': mealFinds,
    'fishAsk': fishAsk,
    'fishNo': fishNo,
    'waterHistory': waterHistory,
    'stepsHistory': stepsHistory,
    'junkHistory': junkHistory,
    'kcalHistory': kcalHistory,
    'proteinHistory': proteinHistory,
    'gymHistory': gymHistory,
    'sleepHistory': sleepHistory,
    'profile': profile?.toJson(),
    'ownerUid': ownerUid,
    'fastPlan': fastPlan,
    'eatStart': eatStart,
    'fastFrom': fastFrom?.toIso8601String(),
    'fasts': [
      for (final (a, b) in fasts) [a.toIso8601String(), b.toIso8601String()],
    ],
    'ramadan': ramadan,
    'ramadanFrom': ramadanFrom,
    'ramadanTo': ramadanTo,
    'ramadanMissed': ramadanMissed,
    'ramadanPlace': ramadanPlace,
    if (ramadanChart != null) 'ramadanChart': [for (final m in ramadanChart!) m.toJson()],
    'expenses': [for (final x in expenses) x.toJson()],
    'monthBudget': monthBudget,
    'freezes': freezes,
    'freezeEarnedOn': freezeEarnedOn,
    'frozenDays': frozenDays.toList(),
    'freezeNews': freezeNews,
    'streakGoal': streakGoal,
    'familyId': familyId,
    'friendsId': friendsId,
    'inviteCodes': inviteCodes,
    'helping': helping,
    'helperOnly': helperOnly,
    'partnerHides': partnerHides.toList(),
    'stake': stake,
    'stakeAt': stakeAt,
    'role': role,
    'notesSeen': notesSeen,
    if (chart != null) 'chart': [for (final m in chart!) m.toJson()],
    'chartBy': chartBy,
    'chartChanges': chartChanges,
    'chartAt': chartAt,
    'cookAt': cookAt,
    'gymBy': gymBy,
    'gymAt': gymAt,
    'gymChanges': gymChanges,
    'appLanguage': appLanguage,
    'dietPreference': eats,
    'helperLang': helperLang,
    'chartSeen': chartSeen,
    'studentsNeed': studentsNeed,
    'studentsTotal': studentsTotal,
    'aiDay': aiDay,
    'aiUsed': aiUsed,
    'aiMeals': {
      for (final e in aiMeals.entries) e.key: [for (final x in e.value) x.toJson()],
    },
    'aiFoods': [for (final x in aiFoods) x.toJson()],
  };

  Future<void> _write = Future.value();

  /// Completes when the last change is on disk (background widget taps await this before exiting).
  Future<void> get saved => _write;

  /// Re-read from disk: a widget button may have changed data while the app was in the background.
  Future<void> reload() async {
    await _p.reload();
    final raw = _p.getString(_key);
    if (raw != null) _read(jsonDecode(raw) as Map<String, dynamic>);
    rollover();
    notifyListeners();
  }

  void _save() {
    // today's line in every history, always in sync with today
    void put(Map<String, int> h, int v) => v == 0 ? h.remove(today) : h[today] = v;
    _noteFinds();
    put(junkHistory, rareToday);
    put(lapHistory, legsDone);
    put(keptHistory, mealsKept);
    put(kcalHistory, kcal);
    put(proteinHistory, protein);
    put(gymHistory, setsDoneToday + gymTicks.length + cardio.length);
    if (counts(today) && streak % 7 == 0 && freezeEarnedOn != today && freezes < 2) {
      freezes++;
      freezeEarnedOn = today;
    }
    savedAt = DateTime.now().millisecondsSinceEpoch;
    _write = _p.setString(_key, jsonEncode(_toJson()));
    notifyListeners();
  }

  /// Whole-state snapshot for undo: take one before a change, restore it to undo exactly.
  String snapshot() => jsonEncode(_toJson());

  /// Replace everything with a copy from the cloud, keeping its own savedAt (no echo back as "newer").
  void adoptCloud(String json) {
    _read(jsonDecode(json) as Map<String, dynamic>);
    rollover();
    _write = _p.setString(_key, jsonEncode(_toJson()));
    notifyListeners();
  }

  void restore(String snap) {
    _read(jsonDecode(snap) as Map<String, dynamic>);
    rollover(); // an Undo tapped after midnight
    _save();
  }

  /// New local day: clear today's ticks. Called on launch, whenever the app resumes, and every
  /// minute or two while it's open, so a phone left open overnight still resets.
  void rollover() {
    final now = dayKey(DateTime.now());
    if (now == today) return;
    today = now;
    done = {};
    water = 0;
    manualSteps = null;
    gymTicks = {};
    cardio = [];
    moves = [];
    portion = {};
    ate = {};
    other = {};
    skipped = {};
    extras = [];
    mealFinds = {};
    fishAsk = null;
    _useMeals(); // Ramadan's times move a minute a day
    _useFreezes();
    _save();
  }

  /// A day that keeps the streak: something eaten was logged, or all 4 meals are settled. A meal the
  /// fasting plan leaves out isn't enough on its own: nobody opened the app for it.
  bool counts(String d) => d == today
      ? kcal > 0 || legsDone == 4
      : (kcalHistory[d] ?? 0) > 0 || (lapHistory[d] ?? 0) >= 4;

  String? dayEnded; // the day whose last page (day_end.dart) has been shown

  void endDay() {
    dayEnded = today;
    _save();
  }

  /// New day: if the days just missed sit right after a streak and there are enough freezes to
  /// cover them all, they're frozen and the streak carries on. Otherwise the streak ends honestly.
  void _useFreezes() {
    if (freezes == 0) return;
    final t = _date(today);
    final gap = <String>[];
    for (var i = 1; i <= 7; i++) {
      final d = dayKey(t.subtract(Duration(days: i)));
      if (d.compareTo(startDay) < 0) return;
      if (counts(d) || frozenDays.contains(d)) {
        if (gap.isNotEmpty && gap.length <= freezes) {
          frozenDays.addAll(gap);
          freezeNews = gap.reversed.toList(); // the app says so when it's next open
          freezes -= gap.length;
        }
        return;
      }
      gap.add(d);
    }
  }

  /// The days a freeze just saved, once. Empty when the streak has ended since: no news then.
  List<String> takeFreezeNews() {
    final days = streak > 0 ? freezeNews : <String>[];
    if (freezeNews.isNotEmpty) {
      freezeNews = [];
      _save();
    }
    return days;
  }

  static const firstGoal = 7;

  void setStreakGoal(int days) {
    streakGoal = days;
    _save();
  }

  /// Under way: said yes, and not there yet.
  bool get goalOn => (streakGoal ?? 0) > 0 && bestStreak < streakGoal!;

  /// The day it's reached.
  bool get goalMet => (streakGoal ?? 0) > 0 && counts(today) && streak == streakGoal && bestStreak == streakGoal;

  /// People who set Daur up before there was a goal, or skipped past it, are asked once a day is done.
  bool get offerGoal => streakGoal == null && bestStreak < firstGoal;

  /// Move day 1 of the cut (e.g. if the plan started before the app). Past laps keep their history.
  void setStartDay(DateTime d) {
    startDay = dayKey(d);
    _save();
  }

  /// Day of the cut, 1-based ("Lap 23 of 84"). Never below 1: flying west can put today before day 1.
  int get lap => math.max(1, _date(today).difference(_date(startDay)).inDays + 1);

  MealOption chosen(Meal m) => m.options[(option[m.id] ?? _suggested(m)).clamp(0, m.options.length - 1)];

  /// Nothing picked: the usual option, or the first that fits what they eat in a trainer's chart.
  int _suggested(Meal m) {
    final usual = (defaultOption[m.id] ?? 0).clamp(0, m.options.length - 1);
    if (optionFits(m.options[usual])) return usual;
    final i = m.options.indexWhere(optionFits);
    return i < 0 ? usual : i;
  }

  int get mealsDone => meals.where((m) => done.containsKey(m.id)).length;

  /// Legs of today's lap run: meals logged or deliberately skipped. Honest logging is the habit.
  /// Meals that count in a race: eaten, or gone without because the fasting plan says so. A meal
  /// skipped by hand moves the runner on Today but earns nothing against friends.
  int get mealsKept => meals.where((m) => done.containsKey(m.id) || (fasted(m) && !skipped.contains(m.id))).length;

  /// [mealsKept] on [d]; days from before it was kept fall back to the lap.
  int keptOn(String d) => d == today ? mealsKept : keptHistory[d] ?? lapHistory[d] ?? 0;

  int get legsDone => meals.where((m) => done.containsKey(m.id) || skipped.contains(m.id) || fasted(m)).length;

  // ---- targets: the original plan, or computed from [profile] ----

  /// Weight the targets follow: the 7-day trend once there is one, else day 1.
  double get planKg => trendKg ?? startKg;
  int get baseKcal => profile?.kcal(planKg) ?? kcalTarget;
  (int, int) get proteinRange => profile?.protein(planKg) ?? (130, 150);
  String get proteinText => '${proteinRange.$1}–${proteinRange.$2}';
  int get waterGoal => profile?.glasses(startKg) ?? waterGlasses;
  List<(String, String, int)> get targets => profile?.targets(startKg) ?? milestones;

  /// Planned portions scale with the calorie target (the menu is written for 1,800).
  double get planScale => (baseKcal - kcalCutToday) / kcalTarget;

  /// Portion scale for one meal: the target's scale, and when fasting, the meals inside the
  /// window grow to carry the day (a skipped breakfast's calories and protein move to lunch on).
  double mealScale(Meal m) => planScale * (fasted(m) ? 1 : fastBoost);
  int optKcal(Meal m, MealOption o) => (o.kcal * mealScale(m)).round();
  int optProtein(Meal m, MealOption o) => (o.protein * mealScale(m)).round();

  // ---- intermittent fasting ----

  int get fastHours => fastPlan == null ? 0 : int.parse(fastPlan!.split(':').first);
  int get eatEnd => eatStart + 24 - fastHours; // exclusive hour; ≤ 24

  /// Outside today's eating window (by the hour the meal's window opens).
  bool fasted(Meal m) {
    if (fastPlan == null || ramadan) return false;
    final h = int.parse(m.window.substring(0, 2));
    return h < eatStart || h >= eatEnd;
  }

  /// How much bigger the in-window meals get so the planned day stays the same size.
  double get fastBoost {
    if (fastPlan == null) return 1;
    // a breakfast eaten before the fast was turned on isn't there to move
    final all = meals.where((m) => !fasted(m) || !done.containsKey(m.id)).fold(0, (a, m) => a + chosen(m).kcal);
    final inside = meals.where((m) => !fasted(m)).fold(0, (a, m) => a + chosen(m).kcal);
    return inside == 0 ? 1 : all / inside;
  }

  /// The usual window for a plan: it closes at 21:00, after dinner.
  static int defaultStart(String plan) => 21 - (24 - int.parse(plan.split(':').first));

  void setFast(String? plan, {int? start}) {
    fastPlan = plan;
    if (plan != null) eatStart = (start ?? defaultStart(plan)).clamp(5, 24 - (24 - int.parse(plan.split(':').first)));
    _save();
  }

  /// The fast's goal in hours: today's Ramadan fast, the plan's, or 16 if the plan was turned off mid-fast.
  int get fastGoal {
    if (ramadan) {
      final (:sehri, :iftar) = ramadanTimes(DateTime.now());
      return iftar.difference(sehri).inHours;
    }
    return fastPlan == null ? 16 : fastHours;
  }

  void startFast([DateTime? at]) {
    fastFrom = at ?? DateTime.now();
    _save();
  }

  /// Ends the running fast and keeps it (if it lasted at least 30 minutes). Returns its length.
  Duration? endFast([DateTime? at]) {
    final from = fastFrom;
    if (from == null) return null;
    final to = at ?? DateTime.now();
    if (to.difference(from).inMinutes >= 30) {
      fasts = [...fasts, (from, to)];
      if (fasts.length > 60) fasts = fasts.sublist(fasts.length - 60);
    }
    fastFrom = null;
    _save();
    return to.difference(from);
  }

  /// The longest fast that ended on [day], in minutes (0 = none). A Ramadan day counts by itself.
  int fastMinOn(String day) {
    final byHand = fasts
        .where((f) => dayKey(f.$2) == day)
        .fold(0, (a, f) => f.$2.difference(f.$1).inMinutes > a ? f.$2.difference(f.$1).inMinutes : a);
    if (!_ramadanKept(day, DateTime.now())) return byHand;
    final (:sehri, :iftar) = ramadanTimes(_date(day));
    return math.max(byHand, iftar.difference(sehri).inMinutes);
  }

  // ---- Ramadan ----

  /// Today's four meals: Ramadan's with today's times while it's on, else the chart or the plan.
  void _useMeals() {
    final usual = chart ?? dietMenu(defaultMeals);
    if (!ramadan) return useChart(usual);
    final own = ramadanMenu(usual);
    useChart(withRamadanTimes(ramadanChart ?? [...dietMenu(own.sublist(0, 2)), ...own.sublist(2)], DateTime.now()));
  }

  /// A day of the suggested meals, at this person's portions.
  int get usualProtein => meals.fold(0, (a, m) => a + optProtein(m, m.options[_suggested(m)]));

  /// What they eat changed: the app's menu follows from here on. A pick carries over by its dish,
  /// and a meal already eaten that the new menu doesn't have stays in the day as what it was.
  void setDiet(String to) {
    if (to == eats || !diets.contains(to)) return;
    final before = meals, picked = {for (final m in before) if (option.containsKey(m.id)) m.id: chosen(m).name};
    diet = eats = to;
    _useMeals();
    for (final (i, m) in meals.indexed) {
      final name = picked[m.id];
      if (name == null) continue;
      final now = m.options.indexWhere((o) => o.name == name);
      if (done.containsKey(m.id) && !ateOther(m) && now < 0) {
        final (kcal, protein) = ate[m.id] ?? _planned(before[i]);
        other[m.id] = [Eaten(name, kcal, protein)];
        ate.remove(m.id);
        portion.remove(m.id);
      }
      now >= 0 && (done.containsKey(m.id) || optionFits(m.options[now])) ? option[m.id] = now : option.remove(m.id);
    }
    _save();
  }

  /// A Ramadan fast kept on [day]: inside the Ramadan days, not missed, and iftar has come.
  bool _ramadanKept(String day, DateTime now) {
    final from = ramadanFrom;
    if (from == null || day.compareTo(from) < 0) return false;
    if (ramadanTo != null && day.compareTo(ramadanTo!) > 0) return false;
    if (ramadanMissed.contains(day) || day.compareTo(dayKey(now)) > 0) return false;
    return day != dayKey(now) || !now.isBefore(ramadanTimes(now).iftar);
  }

  /// Fasts kept this Ramadan so far.
  int get ramadanKept {
    final from = ramadanFrom;
    if (from == null) return 0;
    final now = DateTime.now();
    var n = 0;
    for (var d = _date(from); dayKey(d).compareTo(ramadanTo ?? today) <= 0; d = d.add(const Duration(days: 1))) {
      if (_ramadanKept(dayKey(d), now)) n++;
    }
    return n;
  }

  bool get fastingToday => ramadan && !ramadanMissed.contains(today);

  /// Ramadan on: the fast follows sehri and iftar, so a 16:8 plan steps aside. Turned off and on
  /// again within two days, it's the same Ramadan and the count carries on.
  void setRamadan(bool on) {
    if (on == ramadan) return;
    ramadan = on;
    final now = DateTime.now();
    if (on) {
      fastPlan = null;
      final to = ramadanTo;
      if (to != null && _date(today).difference(_date(to)).inDays <= 2) {
        ramadanTo = null;
      } else if (ramadanFrom == null || to != null) {
        ramadanFrom = today;
        ramadanTo = null;
      }
    } else {
      // today counts if iftar has come
      ramadanTo = now.isBefore(ramadanTimes(now).iftar) ? dayKey(now.subtract(const Duration(days: 1))) : today;
      if (ramadanTo!.compareTo(ramadanFrom ?? today) < 0) ramadanFrom = ramadanTo = null;
    }
    _useMeals();
    _save();
  }

  void setRamadanPlace(String name) {
    ramadanPlace = name;
    useRamadanPlace(name);
    _useMeals();
    _save();
  }

  /// Not fasting today (illness, travel, period): it goes on the list to make up. Tap again to undo.
  void missFastToday(bool missed) {
    ramadanMissed.remove(today);
    if (missed) ramadanMissed = [...ramadanMissed, today]..sort();
    _save();
  }

  /// One missed fast made up: the oldest comes off the list.
  void madeUpFast() {
    if (ramadanMissed.isEmpty) return;
    ramadanMissed = ramadanMissed.sublist(1);
    _save();
  }

  /// Days in a row with a fast that reached the goal; today counts once it's done, else from yesterday.
  int get fastStreak {
    var d = DateTime.now();
    if (fastMinOn(dayKey(d)) < fastGoal * 60) d = d.subtract(const Duration(days: 1));
    var n = 0;
    while (fastMinOn(dayKey(d)) >= fastGoal * 60) {
      n++;
      d = d.subtract(const Duration(days: 1));
    }
    return n;
  }

  // ---- calorie balance: eaten against burned ----

  /// What the body burns in a day before exercise: maintenance for this weight and the day job
  /// (the plan's target is this minus the deficit). Without a profile, the plan's 1,800 + 500.
  int get bodyBurn => (profile?.tdee(bodyKg) ?? (baseKcal + 500)).round();

  /// Today's steps: from the health store when there is one, typed in otherwise.
  int get stepsToday => stepsHistory[today] ?? manualSteps ?? 0;

  /// Exercise burned today, above resting (the day job's walking is already in [bodyBurn]):
  /// steps beyond 3,000 at ≈0.5 kcal per kg per km, treadmill as measured, gym sets at ≈3 min each
  /// of strength work (5 MET), and whatever was logged by hand.
  ({int walk, int treadmill, int gym, int other}) get moved => (
    walk: ((stepsToday - 3000).clamp(0, 100000) / 1350 * .5 * bodyKg).round(),
    treadmill: cardio.fold(0.0, (a, c) => a + c.kcal).round(),
    gym: (setsDoneToday * 3 / 60 * (5 - 1) * bodyKg).round(),
    other: moves.fold(0, (a, m) => a + m.kcal),
  );
  int get movedKcal => moved.walk + moved.treadmill + moved.gym + moved.other;

  /// 0 lose, 1 keep, 2 gain (the original plan, without a profile, is a loss plan).
  int get goal => profile?.goal ?? 0;
  bool get gaining => goal == 2;

  /// Still to burn today to stay on plan: eaten over the target, less what's already been moved.
  /// Not for a gain: going over is the point.
  int get burnLeft => gaining ? 0 : (kcal - kcalGoal - movedKcal).clamp(0, 1 << 30);

  /// Over by enough to say something about: a few bites more are inside the estimate's own error.
  bool get overToday => !gaining && kcal - kcalGoal >= 100;

  /// The most a day asks to burn off. A feast isn't walked off in one evening.
  static const burnMost = 300;

  /// What today still asks to burn: [burnLeft], but never more than [burnMost] in a day.
  int get burnAsk {
    final ask = overToday ? math.min(burnLeft, burnMost - movedKcal) : 0;
    return ask < 20 ? 0 : ask; // the last few kcal are nothing to go out for
  }

  /// Above-resting kcal that [minutes] of an activity of [met] burn at this body weight.
  int kcalFor(int minutes, double met) => ((met - 1) * bodyKg * minutes / 60).round();

  void addMove(Move m) {
    moves.add(m);
    _save();
  }

  void removeMove(int i) {
    moves.removeAt(i);
    _save();
  }

  /// Gain: still to eat today to reach the target, plus whatever exercise burned on top.
  int get eatLeft => gaining ? (kcalGoal + movedKcal - kcal).clamp(0, 1 << 30) : 0;

  /// Minutes of an activity of [met] that burn [kcal] above resting, at this body weight.
  int minutesFor(int kcal, double met) => (kcal / ((met - 1) * bodyKg / 60)).ceil();

  // ---- spending ----

  /// Expenses in a month ('yyyy-mm'), newest first.
  List<Expense> expensesIn(String month) =>
      expenses.where((e) => e.day.startsWith(month)).toList()..sort((a, b) => b.day.compareTo(a.day));
  int spentIn(String month) => expensesIn(month).fold(0, (a, e) => a + e.taka);
  Map<String, int> byCategory(String month) {
    final out = <String, int>{};
    for (final e in expensesIn(month)) {
      out[e.cat] = (out[e.cat] ?? 0) + e.taka;
    }
    return out;
  }

  void addExpense(Expense e) {
    expenses.add(e);
    _save();
  }

  void removeExpense(Expense e) {
    expenses.remove(e);
    _save();
  }

  void setBudget(int? taka) {
    monthBudget = taka == null || taka <= 0 ? null : taka;
    _save();
  }

  void setProfile(Profile? p) {
    profile = p;
    _save();
  }

  double portionOf(Meal m) => portion[m.id] ?? 1;
  bool ateOther(Meal m) => other[m.id]?.isNotEmpty ?? false;
  bool mealRare(Meal m) => other[m.id]?.any((e) => e.rare) ?? false;

  /// What this meal counts for: the swapped-in foods, or the planned option × portion.
  int mealKcal(Meal m) =>
      ateOther(m) ? other[m.id]!.fold(0, (a, e) => a + e.totalKcal) : ate[m.id]?.$1 ?? _planned(m).$1;
  int mealProtein(Meal m) => ateOther(m)
      ? other[m.id]!.fold(0, (a, e) => a + e.totalProtein)
      : ate[m.id]?.$2 ?? _planned(m).$2;

  /// The planned option × portion, at today's scale: kcal and protein.
  (int, int) _planned(Meal m) => (
    (optKcal(m, chosen(m)) * portionOf(m)).round(),
    (optProtein(m, chosen(m)) * portionOf(m)).round(),
  );

  String mealLabel(Meal m) {
    if (skipped.contains(m.id)) return 'Skipped';
    if (ateOther(m)) return other[m.id]!.map((e) => e.qty == 1 ? e.name : '${_q(e.qty)} × ${e.name}').join(', ');
    final p = portionOf(m);
    return p == 1 ? chosen(m).name : '${chosen(m).name} · ${_q(p)}×';
  }

  static String _q(double q) => q == .5
      ? '½'
      : q == 1.5
      ? '1½'
      : q == q.roundToDouble()
      ? '${q.toInt()}'
      : '$q';

  Iterable<Meal> get _eatenMeals => meals.where((m) => done.containsKey(m.id));
  int get kcal => _eatenMeals.fold(0, (a, m) => a + mealKcal(m)) + extras.fold(0, (a, e) => a + e.totalKcal);
  int get protein => _eatenMeals.fold(0, (a, m) => a + mealProtein(m)) + extras.fold(0, (a, e) => a + e.totalProtein);

  /// Days in a row that count ([counts]), ending today once something is logged.
  int get streak {
    final t = _date(today);
    var n = counts(today) ? 1 : 0;
    for (var i = 1; i < 400; i++) {
      final d = dayKey(DateTime(t.year, t.month, t.day - i));
      if (counts(d)) {
        n++;
      } else if (!frozenDays.contains(d)) {
        break; // a freeze keeps it alive, without adding a day
      }
    }
    return n;
  }

  /// Longest run of days that count, ever (history plus today).
  int get bestStreak {
    final full = {
      ...{...lapHistory.keys, ...kcalHistory.keys, today}.where(counts),
      ...frozenDays,
    };
    var best = 0;
    for (final d in full) {
      final p = _date(d).subtract(const Duration(days: 1));
      if (full.contains(dayKey(p))) continue; // not the start of a run
      var n = 0;
      while (full.contains(dayKey(_date(d).add(Duration(days: n))))) {
        n++;
      }
      if (n > best) best = n;
    }
    return best;
  }

  int get rareToday => meals.where(mealRare).length + extras.where((e) => e.rare).length;

  // ---- junk-food rule: month 1 keep to a minimum (0), then at most 1 controlled meal a week ----

  /// Week of the cut, 1-based (days 1–7 are week 1).
  int get cutWeek => (lap - 1) ~/ 7 + 1;
  int get junkAllowance => lap <= 30 ? 0 : 1;

  /// Days of the current cut week so far, oldest first.
  List<String> get weekDaysSoFar => lastDays(lap - (cutWeek - 1) * 7);
  int get junkThisWeek => weekDaysSoFar.fold(0, (a, d) => a + (d == today ? rareToday : junkHistory[d] ?? 0));

  /// First day of the next cut week.
  DateTime get weekResets {
    final t = _date(today);
    return DateTime(t.year, t.month, t.day + 7 - (lap - 1) % 7);
  }

  Meal? get nextMeal =>
      meals.where((m) => !done.containsKey(m.id) && !skipped.contains(m.id) && !fasted(m)).firstOrNull;

  void choose(Meal m, int i) {
    option[m.id] = i;
    if (ate.containsKey(m.id)) {
      ate[m.id] = _planned(m);
      _findIn(m, null);
    }
    _save();
  }

  void toggleMeal(Meal m) => done.containsKey(m.id) ? unlogMeal(m) : logMeal(m);

  /// Log a meal: the planned option at [portionX], or [instead] (foods eaten instead of the plan).
  void logMeal(Meal m, {double portionX = 1, List<Eaten>? instead}) {
    final t = DateTime.now();
    done[m.id] = '${t.hour}:${t.minute.toString().padLeft(2, '0')}';
    skipped.remove(m.id);
    portionX == 1 ? portion.remove(m.id) : portion[m.id] = portionX;
    instead == null || instead.isEmpty ? other.remove(m.id) : other[m.id] = instead;
    option.putIfAbsent(m.id, () => m.options.indexOf(chosen(m))); // keeps the option it was logged as
    ateOther(m) ? ate.remove(m.id) : ate[m.id] = _planned(m);
    _noteRecent(instead ?? const []);
    _findIn(m, instead);
    _save();
  }

  void unlogMeal(Meal m) {
    done.remove(m.id);
    skipped.remove(m.id);
    other.remove(m.id);
    portion.remove(m.id);
    ate.remove(m.id);
    mealFinds.remove(m.id);
    if (fishAsk == m.id) fishAsk = null;
    _save();
  }

  void skipMeal(Meal m) {
    unlogMeal(m);
    skipped.add(m.id);
    _save();
  }

  // ---- Dau's collection ----

  static List<String> _findsOf(Eaten e) => findsInFood(e.name, rare: e.rare, cat: e.cat);

  /// What [m] just logged counts for. A plan that only says "fish" leaves a question on Today, until
  /// all the fish are found or it has been waved away three times.
  void _findIn(Meal m, List<Eaten>? instead) {
    if (fishAsk == m.id) fishAsk = null;
    if (instead != null && instead.isNotEmpty) {
      mealFinds[m.id] = {for (final e in instead) ..._findsOf(e)}.toList();
      return;
    }
    final p = findsInPlan(chosen(m));
    mealFinds[m.id] = p.found;
    if (p.ask != null && fishNo < 3 && foundIn(fish: true) < findSet(fish: true).length) fishAsk = m.id;
  }

  /// The collection follows today's log, so an undo takes back what it found. Earlier days are kept.
  void _noteFinds() {
    final now = {
      for (final m in _eatenMeals) ...?mealFinds[m.id],
      for (final e in extras) ..._findsOf(e),
    };
    found.removeWhere((id, day) => day == today && !now.contains(id));
    for (final id in now) {
      found.putIfAbsent(id, () => today);
    }
  }

  int foundIn({required bool fish}) => findSet(fish: fish).where((f) => found.containsKey(f.id)).length;

  /// The meal waiting to hear which fish it was.
  Meal? get fishMeal => meals.where((m) => m.id == fishAsk && done.containsKey(m.id)).firstOrNull;

  /// The answer to "which fish?"; null waves it away.
  void nameFish(String? id) {
    final m = fishAsk;
    if (m == null) return;
    fishAsk = null;
    fishNo = id == null ? fishNo + 1 : 0;
    if (id != null) mealFinds[m] = {...?mealFinds[m], id}.toList();
    _save();
  }

  void _noteRecent(List<Eaten> items) {
    for (final e in items) {
      recentFoods
        ..remove(e.name)
        ..insert(0, e.name);
    }
    if (recentFoods.length > 12) recentFoods = recentFoods.sublist(0, 12);
  }

  void addExtras(List<Eaten> items) {
    extras.addAll(items);
    _noteRecent(items);
    _save();
  }

  void addExtra(Eaten e) {
    extras.add(e);
    _save();
  }

  void removeExtra(int i) {
    extras.removeAt(i);
    _save();
  }

  void rememberCustom(Eaten e) => saveCustomFood(e);

  /// Add or edit one of your own foods (database screen and meal sheet). [replacing] = old name when renamed.
  void saveCustomFood(Eaten e, {String? replacing}) {
    final i = customFoods.indexWhere((c) => c.name == (replacing ?? e.name));
    customFoods.removeWhere((c) => c.name == e.name || c.name == replacing);
    customFoods.insert(i < 0 ? 0 : i.clamp(0, customFoods.length), e.withQty(1));
    _save();
  }

  void removeCustomFood(String name) {
    customFoods.removeWhere((c) => c.name == name);
    aiFoods.removeWhere((c) => c.name == name);
    recentFoods.remove(name);
    _save();
  }

  void setWater(int glasses) {
    water = glasses.clamp(0, waterGoal);
    waterHistory[today] = water;
    _save();
  }

  void setManualSteps(int? v) {
    manualSteps = v;
    v == null ? stepsHistory.remove(today) : stepsHistory[today] = v;
    v == null ? typedStepDays.remove(today) : typedStepDays.add(today);
    _save();
  }

  /// The last [n] local days as keys, oldest first, ending today.
  List<String> lastDays(int n) {
    final t = _date(today);
    return [for (var i = n - 1; i >= 0; i--) dayKey(t.subtract(Duration(days: i)))];
  }

  /// Step target on a given day of the cut (7k → 8k → 10k build-up, and any two-week push).
  int stepTargetOn(String day) =>
      stepTargetForDay(_date(day).difference(_date(startDay)).inDays + 1) + (_pushedOn('steps', day) ? pushSteps : 0);

  // ---- the day as steps (day.dart) ----

  bool isPassed(String step) => passedDay == today && passed.contains(step);

  /// Let a step go for today (or [on] = false: bring it back). Tomorrow it's there again.
  void pass(String step, {bool on = true}) {
    if (passedDay != today) passed = {};
    passedDay = today;
    on ? passed.add(step) : passed.remove(step);
    _save();
  }

  bool get gymDayToday => gymDays.contains(_date(today).weekday);

  /// Tomorrow's session ("Pull"), or null on a rest day.
  String? get gymTomorrow => !gymDays.contains(_date(today).weekday % 7 + 1)
      ? null
      : gymToday
      ? splitDays[(splitDays.indexOf(gymDay) + 1) % splitDays.length]
      : gymDay;

  void setGymDay(int weekday, bool on) {
    on ? gymDays.add(weekday) : gymDays.remove(weekday);
    _save();
  }

  void setGymHour(int h) {
    gymHour = h;
    _save();
  }

  /// How full a week of the plan was, 0..1: meals logged out of the 28.
  double weekFull(int week) {
    final from = _date(startDay);
    var n = 0;
    for (var i = 0; i < 7; i++) {
      final d = dayKey(DateTime(from.year, from.month, from.day + (week - 1) * 7 + i));
      n += d == today ? legsDone : lapHistory[d] ?? 0;
    }
    return n / 28;
  }

  void toggleGym(String ex) {
    if (!gymTicks.remove(ex)) {
      gymTicks.add(ex);
    } else {
      final before = _planBefore.remove(ex); // un-ending an exercise also takes back its deload
      if (before != null) plans[ex] = before;
    }
    _save();
  }

  // ---- push / pull / legs ----

  static const splitDays = ['Push', 'Pull', 'Legs'];

  /// Core work rides along on leg day; everything else goes where its body area says.
  static String dayFor(String ex) => switch (areaOf(ex)) {
    'Pull' => 'Pull',
    'Legs' || 'Core' => 'Legs',
    _ => 'Push',
  };

  void _splitFromExercises() {
    routine = {for (final d in splitDays) d: []};
    for (final ex in exercises) {
      routine[dayFor(ex)]!.add(ex);
    }
  }

  /// Today's split day: picked by hand, else what was trained today, else the one after the last
  /// trained day (Push → Pull → Legs → Push).
  String get gymDay {
    if (routinePickDate == today && routinePick != null) return routinePick!;
    final trained = routineLog[today];
    if (trained != null) return trained;
    final past = routineLog.keys.where((d) => d.compareTo(today) < 0).toList()..sort();
    if (past.isEmpty) return splitDays.first;
    return splitDays[(splitDays.indexOf(routineLog[past.last]!) + 1) % splitDays.length];
  }

  List<String> exercisesOn(String day) => [
    for (final e in routine[day] ?? const <String>[])
      if (exercises.contains(e)) e,
  ];
  List<String> get dayExercises => exercisesOn(gymDay);
  String splitDayOf(String ex) => splitDays.firstWhere((d) => routine[d]?.contains(ex) ?? false, orElse: () => gymDay);

  void pickGymDay(String day) {
    routinePickDate = today;
    routinePick = day;
    _save();
  }

  void moveExercise(String ex, String day) {
    for (final l in routine.values) {
      l.remove(ex);
    }
    (routine[day] ??= []).add(ex);
    _save();
  }

  void addExercise(String name, {String? day}) {
    final n = name.trim();
    if (n.isEmpty || exercises.contains(n)) return;
    exercises.add(n);
    (routine[day ?? gymDay] ??= []).add(n);
    _save();
  }

  void removeExercise(String ex) {
    exercises.remove(ex);
    gymTicks.remove(ex);
    for (final l in routine.values) {
      l.remove(ex);
    }
    _save();
  }

  /// Clears today's ticks and logged sets (history of earlier days stays).
  void clearGymTicks() {
    gymTicks = {};
    for (final days in setLog.values) {
      days.remove(today);
    }
    _save();
  }

  ExPlan plan(String ex) => plans[ex] ?? gymPlans[ex] ?? planForNew(ex);
  List<SetLog> setsToday(String ex) => setLog[ex]?[today] ?? const [];

  /// First time on a weighted exercise and nobody has set a weight: ask, don't guess.
  bool needsWeight(String ex) =>
      !plans.containsKey(ex) && plan(ex).kg > 0 && (setLog[ex]?.values.every((x) => x.isEmpty) ?? true);

  void setStartWeight(String ex, double kg) {
    plans[ex] = plan(ex).copyWith(kg: kg);
    askedKg.add(ex);
    _save();
  }

  /// Done = ticked by hand, or every planned set logged.
  bool exerciseDone(String ex) => gymTicks.contains(ex) || setsToday(ex).length >= plan(ex).sets;
  int get setsDoneToday => exercises.fold(0, (a, e) => a + setsToday(e).length.clamp(0, plan(e).sets));
  int get setsPlannedToday => exercises.fold(0, (a, e) => a + plan(e).sets);
  int setsDoneOn(List<String> exs) => exs.fold(0, (a, e) => a + setsToday(e).length.clamp(0, plan(e).sets));
  int setsPlannedOn(List<String> exs) => exs.fold(0, (a, e) => a + plan(e).sets);

  /// The most recent earlier day this exercise was logged: (day, sets).
  (String, List<SetLog>)? lastSession(String ex) {
    final days = (setLog[ex]?.keys ?? const <String>[]).where((d) => d != today).toList()..sort();
    return days.isEmpty ? null : (days.last, setLog[ex]![days.last]!);
  }

  final _planBefore = <String, ExPlan>{}; // so undoing the last set also undoes its step up

  /// Logs a set. When the last planned set is in, sets the next session's plan and says how.
  String? logSet(String ex, int reps, double kg) {
    final days = setLog.putIfAbsent(ex, () => {});
    var p = plan(ex);
    routineLog[today] = splitDayOf(ex); // what was trained today sets what comes next
    final sets = days[today] = [...days[today] ?? const <SetLog>[], SetLog(reps, kg)];
    // keep the last 10 sessions per exercise
    // first session ever, kept for good: "since you started" survives the history trim below
    if (strengthFirst[ex] == null || strengthFirst[ex]!.$1 == today) {
      strengthFirst[ex] = (today, _best(sets, p.timed));
    }
    // keep the last 60 sessions per exercise (about 6 months at 2–3 a week)
    if (days.length > 60) days.remove((days.keys.toList()..sort()).first);
    String? msg;
    // a first session finds the weight: if the guess was off, the plan follows what was lifted
    if (sets.length == p.sets && askedKg.contains(ex) && lastSession(ex) == null) {
      _planBefore[ex] = p;
      plans[ex] = p = p.copyWith(kg: sets.map((x) => x.kg).reduce(math.min));
    }
    final next = sets.length == p.sets ? progress(p, sets) : null;
    if (sets.length == p.sets && next == null) msg = _deloadIfShortTwice(ex, p, sets);
    if (next != null) {
      _planBefore.putIfAbsent(ex, () => p);
      plans[ex] = next;
      final kgS = next.kg == next.kg.roundToDouble() ? '${next.kg.toInt()}' : '${next.kg}';
      msg = p.timed
          ? tr('All sets hit. Next time: {0} s', [next.reps])
          : next.kg == 0
          ? tr('All sets hit. Next time: {0} reps', [next.reps])
          : tr('All sets hit. Next time: {0} kg', [kgS]);
    }
    _save();
    return msg;
  }

  /// Progressive overload: every set at plan reps and weight → a step up (+2.5 kg, +1 kg under
  /// 20 kg, +1 rep bodyweight, +5 s holds). Missed reps or lighter → the same plan. Never lowers.
  static ExPlan? progress(ExPlan p, List<SetLog> sets) {
    if (sets.length < p.sets || sets.any((x) => x.reps < p.reps)) return null;
    if (p.timed) return p.copyWith(reps: p.reps + 5);
    final kg = sets.map((x) => x.kg).reduce(math.min);
    if (kg < p.kg) return null;
    if (kg == 0) return p.copyWith(reps: p.reps + 1);
    return p.copyWith(kg: kg + (kg >= 20 ? 2.5 : 1));
  }

  /// Strength gone after 1–2 sets: stop the exercise here. It counts as done today, the plan
  /// holds, and a second short session in a row eases the weight (see [deload]).
  String? endExercise(String ex) {
    final p = plan(ex);
    gymTicks.add(ex);
    final msg = _deloadIfShortTwice(ex, p, setsToday(ex));
    _save();
    return msg;
  }

  /// Short = fewer sets than planned, or reps missed, at the planned weight or more.
  static bool isShort(ExPlan p, List<SetLog> sets) =>
      sets.isNotEmpty && (sets.length < p.sets || sets.any((x) => x.reps < p.reps)) && sets.every((x) => x.kg >= p.kg);

  /// Two short sessions in a row: 10% lighter (nearest 2.5 kg), or 5 s shorter holds, so all the
  /// sets come back. Bodyweight stays: there's nothing to take off.
  static ExPlan? deload(ExPlan p) => p.timed
      ? (p.reps > 15 ? p.copyWith(reps: p.reps - 5) : null)
      : p.kg <= 0
      ? null
      : p.copyWith(kg: math.max(2.5, (p.kg * .9 / 2.5).round() * 2.5));

  String? _deloadIfShortTwice(String ex, ExPlan p, List<SetLog> sets) {
    final last = lastSession(ex);
    if (!isShort(p, sets) || last == null || !isShort(p, last.$2)) return null;
    final eased = deload(p);
    if (eased == null || (eased.kg == p.kg && eased.reps == p.reps)) return null;
    _planBefore[ex] = p;
    plans[ex] = eased;
    final kgS = eased.kg == eased.kg.roundToDouble() ? '${eased.kg.toInt()}' : '${eased.kg}';
    return p.timed ? tr('Two short sessions · next time {0} s', [eased.reps]) : tr('Two short sessions · next time {0} kg', [kgS]);
  }

  /// The best set of a session: longest hold, most reps at bodyweight, else the heaviest weight
  /// (more reps breaks a tie).
  static SetLog _best(List<SetLog> sets, bool timed) => sets.reduce((a, b) {
    if (timed || (a.kg == 0 && b.kg == 0)) return b.reps > a.reps ? b : a;
    if (b.kg != a.kg) return b.kg > a.kg ? b : a;
    return b.reps > a.reps ? b : a;
  });

  /// How each exercise has grown since its first session, biggest gain first. Only exercises
  /// logged on at least two days. unit: 'kg' (heaviest set), 'reps' (bodyweight), 's' (hold).
  List<({String ex, String unit, double start, double now, double best, List<double> series})> get strength {
    final out = <({String ex, String unit, double start, double now, double best, List<double> series})>[];
    for (final ex in {...setLog.keys, ...strengthFirst.keys}) {
      final timed = plan(ex).timed;
      final days = (setLog[ex] ?? const {}).entries.where((e) => e.value.isNotEmpty).toList()
        ..sort((a, b) => a.key.compareTo(b.key));
      final sessions = [
        if (strengthFirst[ex] != null && (days.isEmpty || strengthFirst[ex]!.$1.compareTo(days.first.key) < 0))
          strengthFirst[ex]!.$2,
        for (final d in days) _best(d.value, timed),
      ];
      if (sessions.length < 2) continue;
      final bodyweight = sessions.every((x) => x.kg == 0);
      final unit = timed ? 's' : (bodyweight ? 'reps' : 'kg');
      double v(SetLog x) => unit == 'kg' ? x.kg : x.reps.toDouble();
      final series = sessions.map(v).toList();
      out.add((
        ex: ex,
        unit: unit,
        start: series.first,
        now: series.last,
        best: series.reduce((a, b) => a > b ? a : b),
        series: series,
      ));
    }
    double gain(({String ex, String unit, double start, double now, double best, List<double> series}) x) =>
        x.start == 0 ? 0 : (x.now - x.start) / x.start;
    return out..sort((a, b) => gain(b).compareTo(gain(a)));
  }

  /// Which body area an exercise trains, from its name (legs before push: "leg press").
  static String areaOf(String ex) {
    final n = ex.toLowerCase();
    const areas = [
      ('Core', ['plank', 'core', 'crunch', 'sit-up', 'situp', 'ab ', 'abs', 'hold', 'hang', 'bridge', 'twist']),
      ('Legs', ['leg', 'squat', 'lunge', 'deadlift', 'calf', 'hip', 'glute', 'step-up']),
      ('Pull', ['pull', 'row', 'lat', 'curl', 'bicep', 'chin', 'shrug', 'face']),
    ];
    for (final (area, words) in areas) {
      if (words.any(n.contains)) return area;
    }
    return 'Push'; // chest, shoulder press, triceps, push-ups, dips, flys
  }

  /// Average gain since the first session, per body area and overall (0.25 = +25%).
  ({double? overall, Map<String, double> areas}) get strengthSummary {
    final rows = strength.where((r) => r.start > 0).toList();
    if (rows.isEmpty) return (overall: null, areas: const {});
    double avg(Iterable<double> xs) => xs.reduce((a, b) => a + b) / xs.length;
    double gain(({String ex, String unit, double start, double now, double best, List<double> series}) r) =>
        (r.now - r.start) / r.start;
    final areas = <String, double>{};
    for (final a in const ['Push', 'Pull', 'Legs', 'Core']) {
      final xs = rows.where((r) => areaOf(r.ex) == a).map(gain);
      if (xs.isNotEmpty) areas[a] = avg(xs);
    }
    return (overall: avg(rows.map(gain)), areas: areas);
  }

  void undoSet(String ex) {
    final sets = setLog[ex]?[today];
    if (sets == null || sets.isEmpty) return;
    setLog[ex]![today] = sets.sublist(0, sets.length - 1);
    final before = _planBefore.remove(ex);
    if (before != null) plans[ex] = before;
    // back to before the first set ever: a mistyped weight can be given again
    if (askedKg.contains(ex) && setLog[ex]!.values.every((x) => x.isEmpty)) {
      askedKg.remove(ex);
      plans.remove(ex);
      strengthFirst.remove(ex);
    }
    _save();
  }

  void setTreadmill({double? speed, double? incline}) {
    treadSpeed = speed ?? treadSpeed;
    treadIncline = incline ?? treadIncline;
    _save();
  }

  void addCardio(Cardio c) {
    cardio.add(c);
    _save();
  }

  /// Body weight for calorie estimates: latest weigh-in, else the start weight.
  double get bodyKg => latestKg ?? startKg;

  void finishOnboarding({required DateTime start, required double kg, double? todayKg}) {
    startDay = dayKey(start);
    startKg = kg;
    onboarded = true;
    lastOpenDay = today;
    if (todayKg != null) {
      weights.removeWhere((w) => w.day == today);
      weights.add(Weigh(today, todayKg));
    }
    _save();
  }

  // ---- hints: one coach card a day, each shown once ----

  static const cardHints = ['reminders', 'backup', 'widget', 'pace', 'junk-rule', 'more-reminders'];

  /// Which card hint is eligible today (order = priority), ignoring the once-a-day limit.
  String? get _eligibleHint {
    for (final h in cardHints) {
      if (seenHints.contains(h)) continue;
      final ok = switch (h) {
        'reminders' => lap >= 2 && mealsDone >= 1 && !remindersOn,
        'backup' => lap >= 2 && !signedIn,
        'widget' => lapHistory.values.any((v) => v == 4),
        'pace' => lap >= 28 && lap <= 30 && weights.length >= 2,
        'junk-rule' => lap >= 31 && lap <= 37,
        // a few days on from turning on meals and the streak alone
        'more-reminders' => lap >= 5 && remindersOn && moreReminders.every((x) => !reminderOn(x)),
        _ => false,
      };
      if (ok) return h;
    }
    return null;
  }

  /// The coach card for today, or null. Claims the day's slot the first time it's asked.
  String? coachCard() {
    if (!onboarded) return null;
    if (hintDay == today) return hintToday != null && !seenHints.contains(hintToday) ? hintToday : null;
    final h = _eligibleHint;
    if (h == null) return null;
    hintDay = today;
    hintToday = h;
    Future.microtask(_save); // asked for while Today is being built: save once that's over
    return h;
  }

  /// Event hints (first junk meal, steps check) jump the queue: they're about what just happened.
  void showHintNow(String h) {
    if (seenHints.contains(h)) return;
    hintDay = today;
    hintToday = h;
    _save();
  }

  void dismissHint(String h) {
    seenHints.add(h);
    _save();
  }

  /// Days since the app was last opened (for "welcome back"); records today as opened.
  int markOpened() {
    final last = lastOpenDay;
    lastOpenDay = today;
    _save();
    return last == null ? 0 : _date(today).difference(_date(last)).inDays;
  }

  /// [only] turns on just those kinds: what the person was asked about, and nothing else. A choice
  /// already made in Settings stays.
  void setReminders(bool on, {Set<String>? only}) {
    remindersOn = on;
    if (on) seenHints.add('reminders');
    if (on && only != null && reminderTypes.isEmpty) {
      reminderTypes = {
        for (final x in const ['meals', 'water', 'weigh', 'walk', 'streak', 'checkins']) x: only.contains(x),
      };
    }
    _save();
  }

  /// What the first question leaves out, offered later in one go.
  static const moreReminders = ['water', 'walk', 'checkins'];

  bool reminderOn(String type) => remindersOn && (reminderTypes[type] ?? true);

  void setReminderType(String type, bool on) {
    reminderTypes[type] = on;
    _save();
  }

  bool get pausedToday => pausedDay == today;

  void setPausedToday(bool on) {
    pausedDay = on ? today : null;
    _save();
  }

  /// Weighed in today already?
  bool get weighedToday => weights.any((w) => w.day == today);

  /// The cut day ([lap]) a given offset from today falls on.
  int lapIn(int days) => lap + days;

  void setHealthAsked() {
    healthAsked = true;
    _save();
  }

  // ---- after lap 84 ----

  bool get inMaintenance => maintenanceUntil != null && today.compareTo(maintenanceUntil!) <= 0;

  /// The day's kcal goal: the cut's 1,800, or ~2,300 during a planned 2-week maintenance break.
  int get kcalGoal => inMaintenance ? baseKcal + 500 : baseKcal - kcalCutToday;

  // ---- two flat weeks: eat a little less or walk a little more, for two weeks ----

  static const pushSteps = 2000;

  /// Up to 150 kcal off a day, never below the floor the targets keep to (0 = already there).
  int get kcalCut => (baseKcal - (profile?.kcalFloor ?? 1500)).clamp(0, 150);

  bool _pushedOn(String kind, String day) =>
      pushKind == kind &&
      pushFrom != null &&
      pushUntil != null &&
      day.compareTo(pushFrom!) >= 0 &&
      day.compareTo(pushUntil!) <= 0;

  int get kcalCutToday => goal == 0 && !inMaintenance && _pushedOn('kcal', today) ? kcalCut : 0;

  /// The push that is on, or starts tomorrow.
  String? get push =>
      pushKind != null && pushUntil != null && !inMaintenance && goal == 0 && today.compareTo(pushUntil!) <= 0
      ? pushKind
      : null;

  /// Two weeks of it. Steps start today; calories start tomorrow once a planned meal is logged,
  /// because a smaller plan would shrink what was already eaten.
  void startPush(String kind) {
    final t = _date(today);
    final wait = kind == 'kcal' && done.isNotEmpty ? 1 : 0;
    pushKind = kind;
    pushFrom = dayKey(DateTime(t.year, t.month, t.day + wait));
    pushUntil = dayKey(DateTime(t.year, t.month, t.day + wait + 13));
    seenHints.add('stall-$cutWeek');
    _save();
  }

  void stopPush() {
    pushKind = pushFrom = pushUntil = null;
    _save();
  }

  bool get needsFinishChoice => onboarded && lap >= laps && finishChoice == null;

  void chooseFinish(String choice) {
    finishChoice = choice;
    pushKind = pushFrom = pushUntil = null;
    if (choice == 'again') {
      cutRound++;
      startDay = today;
      startKg = latestKg ?? startKg;
      finishChoice = null; // a new 84 laps; ask again at the end
    } else if (choice == 'maintenance') {
      final t = _date(today);
      maintenanceUntil = dayKey(DateTime(t.year, t.month, t.day + 13));
    }
    _save();
  }

  void restoreGym() {
    exercises = [...gymDefaults];
    _splitFromExercises();
    gymTicks.removeWhere((e) => !exercises.contains(e));
    _save();
  }

  /// One weigh-in per day; logging again the same day replaces it.
  void logWeight(double kg) {
    weights.removeWhere((w) => w.day == today);
    weights.add(Weigh(today, kg));
    _save();
  }

  void removeWeight(Weigh w) {
    weights.remove(w);
    _save();
  }

  double? get latestKg => weights.isEmpty ? null : weights.last.kg;

  /// Average of weigh-ins from the last 7 calendar days (not the last 7 entries).
  double? avgKg(int fromDaysAgo, int toDaysAgo) {
    final t = _date(today);
    final xs = weights
        .where((w) {
          final d = t.difference(_date(w.day)).inDays;
          return d >= fromDaysAgo && d < toDaysAgo;
        })
        .map((w) => w.kg)
        .toList();
    return xs.isEmpty ? null : xs.reduce((a, b) => a + b) / xs.length;
  }

  /// The 7-day average once it holds 3+ weigh-ins; one morning swings 1–2 kg with water and salt.
  double? get trendKg {
    final t = _date(today);
    final n = weights.where((w) => t.difference(_date(w.day)).inDays < 7).length;
    return n >= 3 ? avgKg(0, 7) : null;
  }

  /// kg off the 7-day average over the last two weeks, or null without both weeks weighed.
  double? get twoWeekDrop {
    final a = avgKg(0, 7), b = avgKg(14, 21);
    return a == null || b == null ? null : b - a;
  }

  /// Under 0.4 kg a week for two weeks, after the first three (water weight) and not in a break.
  bool get stalled => goal == 0 && lap >= 21 && !inMaintenance && (twoWeekDrop ?? 1) < .8;

  /// Average kcal and protein over the last 7 finished days that have food logged.
  ({int kcal, int protein, int days}) get weekFood {
    final ds = lastDays(8).take(7).where((d) => (kcalHistory[d] ?? 0) > 0).toList();
    if (ds.isEmpty) return (kcal: 0, protein: 0, days: 0);
    int avg(Map<String, int> h) => ds.fold(0, (a, d) => a + (h[d] ?? 0)) ~/ ds.length;
    return (kcal: avg(kcalHistory), protein: avg(proteinHistory), days: ds.length);
  }

  /// Gym sessions in the current cut week (rule: 3–5).
  int get gymThisWeek => weekDaysSoFar.where((d) => (gymHistory[d] ?? 0) > 0).length;
  bool get gymToday => (gymHistory[today] ?? 0) > 0;

  /// Steps seen today (from Health), kept per day for perfect days and the recap.
  void noteSteps(int v) {
    if ((stepsHistory[today] ?? -1) == v && !typedStepDays.contains(today)) return;
    stepsHistory[today] = v;
    typedStepDays.remove(today); // read from Health: real steps
    _save();
  }

  /// A perfect day: every meal, the water and the step target.
  bool perfect(String d) {
    final isToday = d == today;
    return (isToday ? legsDone : lapHistory[d] ?? 0) >= 4 &&
        (isToday ? water : waterHistory[d] ?? 0) >= waterGoal &&
        (stepsHistory[d] ?? 0) >= stepTargetOn(d);
  }

  int get perfectDays => {...lapHistory.keys, today}.where(perfect).length;

  /// The last 7 days ending today, for the weekly recap.
  ({int full, int perfect, int gym, int water, int steps, int spent, double? kgChange}) get week {
    final ds = lastDays(7);
    final kgA = avgKg(0, 7), kgB = avgKg(7, 14);
    final stepDays = ds.where((d) => stepsHistory[d] != null).toList();
    return (
      full: ds.where((d) => (d == today ? legsDone : lapHistory[d] ?? 0) >= 4).length,
      perfect: ds.where(perfect).length,
      gym: ds.where((d) => (gymHistory[d] ?? 0) > 0).length,
      water: ds.where((d) => (d == today ? water : waterHistory[d] ?? 0) >= waterGoal).length,
      steps: stepDays.isEmpty ? 0 : stepDays.fold(0, (a, d) => a + stepsHistory[d]!) ~/ stepDays.length,
      spent: expenses.where((e) => ds.contains(e.day)).fold(0, (a, e) => a + e.taka),
      kgChange: kgA == null || kgB == null ? null : kgA - kgB,
    );
  }

  /// AI estimates counted on this phone for a quota day ('flash' / 'lite').
  Map<String, int> aiUsedOn(String day) => aiDay == day ? aiUsed : const {};

  /// One more estimate on [key]'s model, or [to] when Google says the day's quota is gone.
  void noteAi(String day, String key, {int? to}) {
    if (aiDay != day) {
      aiDay = day;
      aiUsed = {};
    }
    aiUsed[key] = to ?? (aiUsed[key] ?? 0) + 1;
    _save();
  }

  /// "2 Parathas, and dim bhaji!" and "2 parathas dim bhaji" are the same meal.
  /// Also "milk tea" = "dudh cha", "vat" = "bhat" (food_search.dart).
  static String aiKey(String text) => canonicalKey(text);

  bool hasEstimate(String text) => aiMeals.containsKey(aiKey(text));

  /// A saved estimate for this description, or null.
  List<Eaten>? savedEstimate(String text) {
    final k = aiKey(text);
    final hit = aiMeals.remove(k);
    if (hit != null) aiMeals[k] = hit; // most recent last, so the oldest goes first when full
    return hit;
  }

  /// Keep an estimate (last 100 descriptions) and its foods (last 200, one per name).
  void saveEstimate(String text, List<Eaten> items) {
    final k = aiKey(text);
    if (k.isEmpty || items.isEmpty) return;
    aiMeals
      ..remove(k)
      ..[k] = [for (final e in items) e.withQty(e.qty)];
    while (aiMeals.length > 100) {
      aiMeals.remove(aiMeals.keys.first);
    }
    for (final e in items) {
      aiFoods
        ..removeWhere((f) => f.name.toLowerCase() == e.name.toLowerCase())
        ..insert(0, e.withQty(1));
    }
    if (aiFoods.length > 200) aiFoods = aiFoods.sublist(0, 200);
    _save();
  }

  void setFamily(String? id) {
    familyId = id;
    _save();
  }

  void setFriends(String? id) {
    friendsId = id;
    _save();
  }

  /// The board of [kind] ('family' or 'friends') this person is on.
  String? boardId(String kind) => kind == 'friends' ? friendsId : familyId;

  void setBoard(String kind, String? id) => kind == 'friends' ? setFriends(id) : setFamily(id);

  // ---- coaching ----

  void setInvite(String role, String? code) {
    code == null ? inviteCodes.remove(role) : inviteCodes[role] = code;
    _save();
  }

  void addHelping(String owner, String name, String role) {
    helping = [
      ...helping.where((h) => h['owner'] != owner),
      {'owner': owner, 'name': name, 'role': role},
    ];
    _save();
  }

  void removeHelping(String owner) {
    helping = helping.where((h) => h['owner'] != owner).toList();
    _save();
  }

  /// A phone that only helps someone skips onboarding and opens on the people it helps; turning
  /// it off starts their own plan's onboarding.
  void setHelperOnly(bool v) {
    helperOnly = v;
    onboarded = v;
    _save();
  }

  /// How this person uses Daur (asked once, after the account): just them, a trainer, or family.
  void setRole(String r) {
    role = r;
    _save();
  }

  /// A Students / Family tab next to Today, Gym and Progress: trainers and family helpers, and
  /// anyone who has started helping someone.
  bool get helps => role == 'trainer' || role == 'family' || helping.isNotEmpty;

  /// A new diet chart (from the trainer, or back to the plan with null). Meals already logged keep
  /// what was eaten; the choice of option carries over where the chart still has it.
  void setChart(List<Meal>? c, {String by = '', List<String> changes = const [], String at = ''}) {
    if (c != null && c.length != 4) return; // four meals, or nothing
    // in Ramadan the trainer edits Sehri and Iftar: that chart is for Ramadan only
    ramadan ? ramadanChart = c : chart = c;
    chartBy = c == null ? '' : by;
    chartChanges = changes;
    if (at.isNotEmpty) chartAt = at;
    _useMeals();
    _save();
  }

  /// What a helper picked to cook today ({meal id: option}); meals already eaten keep theirs.
  /// Returns what changed, in words, for the "Ma is cooking…" message.
  List<String> applyCook(Map<String, int> picks, {required String at}) {
    cookAt = at;
    final said = <String>[];
    for (final m in meals) {
      final i = picks[m.id];
      if (i == null || i < 0 || i >= m.options.length || done.containsKey(m.id)) continue;
      if (option[m.id] != i) said.add('${tr(m.name)}: ${tr(m.options[i].name)}');
      option[m.id] = i;
    }
    _save();
    return said;
  }

  /// The workout as split days of [name, sets, reps, kg, timed]: what the trainer reads and sends.
  Map<String, List<List<Object>>> get workout => {
    for (final d in splitDays)
      d: [
        for (final e in exercisesOn(d)) [e, plan(e).sets, plan(e).reps, plan(e).kg, plan(e).timed],
      ],
  };

  /// A workout from the trainer: these exercises, on these days, at these plans. Logged sets and
  /// history stay; the plans step up from here as before. An empty workout is ignored.
  void setWorkout(Map w, {String by = '', List<String> changes = const [], String at = ''}) {
    final days = {for (final d in splitDays) d: <String>[]};
    final next = <String, ExPlan>{};
    for (final d in splitDays) {
      for (final x in w[d] as List? ?? const []) {
        final n = (x[0] as String).trim();
        if (n.isEmpty || next.containsKey(n)) continue;
        days[d]!.add(n);
        next[n] = ExPlan(
          (x[1] as num).toInt().clamp(1, 10),
          (x[2] as num).toInt().clamp(1, 600),
          (x[3] as num).toDouble().clamp(0, 500),
          timed: x[4] == true,
        );
      }
    }
    if (next.isEmpty) return;
    exercises = [for (final l in days.values) ...l];
    routine = days;
    plans.addAll(next);
    askedKg.removeAll(next.keys);
    gymTicks.removeWhere((e) => !exercises.contains(e));
    gymBy = by;
    gymChanges = changes;
    if (at.isNotEmpty) gymAt = at;
    _save();
  }

  /// After an Undo restored an older state: the chart, picks or workout at [at] stay seen.
  void markPlanSeen(String kind, String at) {
    switch (kind) {
      case 'diet':
        chartAt = at;
      case 'gym':
        gymAt = at;
      default:
        cookAt = at;
    }
    _save();
  }

  void setHelperLang(String lang) {
    helperLang = lang;
    _save();
  }

  void setLanguage(String to) {
    lang = appLanguage = to;
    _save();
  }

  /// How many students need the trainer (from the dashboard), for the Sunday digest.
  void noteStudents(int need, int total) {
    if (need == studentsNeed && total == studentsTotal) return;
    studentsNeed = need;
    studentsTotal = total;
    _save();
  }

  void seeChart(String owner, String at) {
    chartSeen[owner] = at;
    _save();
  }

  void seeNotes(String newest) {
    if (newest.compareTo(notesSeen) <= 0) return;
    notesSeen = newest;
    _save();
  }

  /// What a helper sees (cloud.dart publishes it): today's meals, kcal and protein, water, steps,
  /// sleep, weight, streak, gym and strength. No spending, no account details.
  Map<String, Object?> coachSummary() => {
    'v': 1,
    'day': today,
    'lap': lap,
    'streak': streak,
    'best': bestStreak,
    'meals': [
      for (final m in meals)
        {
          'name': m.name,
          'window': m.window,
          'status': done.containsKey(m.id)
              ? 'done'
              : skipped.contains(m.id)
              ? 'skipped'
              : fasted(m)
              ? 'fasting'
              : m == nextMeal
              ? 'next'
              : 'todo',
          'food': done.containsKey(m.id) ? mealLabel(m) : chosen(m).name,
          'option': m.options.indexOf(chosen(m)),
          'items': chosen(m).items,
          'kcal': mealKcal(m),
          'time': done[m.id],
        },
    ],
    'chart': [for (final m in meals) m.toJson()],
    'chartBy': chartBy,
    'chartChanges': chartChanges,
    'chartAt': chartAt,
    'extras': [
      for (final e in extras) {'name': e.name, 'kcal': e.totalKcal},
    ],
    'kcal': kcal,
    'kcalGoal': kcalGoal,
    'protein': protein,
    'proteinRange': [proteinRange.$1, proteinRange.$2],
    'goal': goal,
    'diet': eats,
    'burnLeft': burnLeft,
    'eatLeft': eatLeft,
    'water': water,
    'waterGoal': waterGoal,
    'steps': stepsToday,
    'stepTarget': stepTargetOn(today),
    'sleepMin': sleepMin,
    'startKg': startKg,
    'nowKg': trendKg ?? latestKg,
    'weights': [
      for (final w in weights.length > 60 ? weights.sublist(weights.length - 60) : weights) [w.day, w.kg],
    ],
    'gymThisWeek': gymThisWeek,
    'weekExtra': weekExtra,
    // the last 7 days, for a trainer's dashboard: weight change (7-day averages) and full days logged
    'kgWeek': week.kgChange,
    'fullDays': week.full,
    'days': recentDays,
    'stake': stake,
    'stakeAt': stakeAt,
    'sessions': [
      for (final d in (routineLog.keys.toList()..sort()).reversed.take(8)) [d, routineLog[d], gymHistory[d] ?? 0],
    ],
    'strength': [
      for (final x in strength) {'ex': x.ex, 'unit': x.unit, 'start': x.start, 'now': x.now},
    ],
    'workout': workout,
    'gymBy': gymBy,
  };

  /// The last 7 days, oldest first, for a partner's week and the race: [day, meals done, steps,
  /// step target, water glasses].
  List<List<Object>> get recentDays => [
    for (final d in lastDays(7))
      [
        d,
        keptOn(d),
        d == today ? stepsToday : stepsHistory[d] ?? 0,
        stepTargetOn(d),
        d == today ? water : waterHistory[d] ?? 0,
      ],
  ];

  /// This race week's points (friends' leaderboard).
  int get weekPoints => racePoints({'waterGoal': waterGoal, 'days': recentDays}, raceWeekStart(today));

  /// This race week's days so far (Saturday on), for the friends' leaderboard categories.
  List<String> get raceDays => [
    for (final d in lastDays(7))
      if (d.compareTo(raceWeekStart(today)) >= 0) d,
  ];

  /// Steps walked this race week.
  int get weekSteps => raceDays.fold(0, (a, d) => a + (d == today ? stepsToday : stepsHistory[d] ?? 0));

  /// Weight lifted this race week: kg × reps over every logged set (holds count for nothing).
  int get weekLifted {
    final days = raceDays.toSet();
    var kg = 0.0;
    for (final byDay in setLog.values) {
      for (final MapEntry(key: d, value: sets) in byDay.entries) {
        if (!days.contains(d)) continue;
        for (final x in sets) {
          kg += x.kg * x.reps;
        }
      }
    }
    return kg.round();
  }

  /// Full days this race week: all four meals kept (eaten, or fasted by plan).
  int get weekFullDays => raceDays.where((d) => keptOn(d) >= 4).length;

  /// Any of this race week's steps typed in by hand (the leaderboard marks it).
  bool get weekStepsTyped => raceDays.any(typedStepDays.contains);

  /// kcal eaten over the day's target, added up over this race week (couple, friends, family).
  int get weekExtra =>
      raceDays.fold(0, (a, d) => a + math.max(0, (d == today ? kcal : kcalHistory[d] ?? 0) - kcalGoal));

  /// Glasses of water this race week.
  int get weekWater => raceDays.fold(0, (a, d) => a + (d == today ? water : waterHistory[d] ?? 0));

  /// What a partner sees (published separately, so what's kept back never leaves the phone): the
  /// helpers' summary without the weight or what was eaten, when those are switched off.
  Map<String, Object?> partnerSummary() {
    final d = coachSummary();
    if (partnerHides.contains('weight')) {
      for (final k in const ['startKg', 'nowKg', 'weights', 'kgWeek']) {
        d.remove(k);
      }
    }
    if (partnerHides.contains('meals')) {
      d['meals'] = [
        for (final m in d['meals'] as List)
          {
            for (final k in const ['name', 'window', 'status', 'kcal', 'time']) k: (m as Map)[k],
          },
      ];
      d['extras'] = [
        for (final e in d['extras'] as List) {'name': 'Extra', 'kcal': (e as Map)['kcal']},
      ];
      for (final k in const ['chart', 'chartBy', 'chartChanges', 'chartAt', 'diet']) {
        d.remove(k);
      }
    }
    return d..['hidden'] = partnerHides.toList();
  }

  void setPartnerHide(String what, bool hide) {
    hide ? partnerHides.add(what) : partnerHides.remove(what);
    _save();
  }

  void setStake(String? text) {
    stake = text;
    stakeAt = DateTime.now().toIso8601String();
    _save();
  }

  int? get sleepMin => sleepHistory[today];
  void setSleep(int? minutes) {
    if (minutes == sleepHistory[today]) return;
    minutes == null || minutes <= 0 ? sleepHistory.remove(today) : sleepHistory[today] = minutes;
    _save();
  }

  /// This phone's data now belongs to [uid] (first sign-in claims it).
  void claim(String uid) {
    ownerUid = uid;
    _save();
  }

  /// Erase everything on this phone (the caller signs out first, so the cloud copy stays).
  void eraseAll() {
    _read({'appLanguage': appLanguage});
    _save();
  }

  /// The cloud copy was deleted: the next sign-in claims this phone's data afresh.
  void releaseOwner() {
    ownerUid = null;
    _save();
  }

  /// A different person signed in and has nothing in the cloud: start them fresh, so one
  /// account's laps never land in another's. The previous owner's copy is already in the cloud.
  void startFresh(String uid) {
    _read({'appLanguage': appLanguage});
    ownerUid = uid;
    _save();
  }
}
