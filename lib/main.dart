import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:home_widget/home_widget.dart';

import 'l10n.dart';
import 'adaptive.dart';
import 'add_sheet.dart';
import 'badges.dart' show checkBadges;
import 'burn.dart';
import 'build_channel.dart';
import 'cloud.dart';
import 'day_end.dart';
import 'coaching.dart';
import 'firebase_options.dart';
import 'fasting.dart' show FastingScreen;
import 'journey.dart';
import 'live.dart';
import 'onboarding.dart';
import 'opening.dart';
import 'plan.dart';
import 'progress.dart';
import 'collection.dart' show FindBanner;
import 'coach.dart' show freezeSaved, welcomeBack;
import 'meal_ai.dart';
import 'settings.dart';
import 'meal_sheet.dart' show showMealSheet;
import 'reminders.dart';
import 'steps.dart';
import 'splash.dart';
import 'store.dart';
import 'streak.dart' show RecapScreen;
import 'theme.dart';
import 'together.dart';
import 'today.dart';
import 'ui.dart';
import 'water_walk.dart';
import 'widget_sync.dart';
import 'your_data.dart' show CopyWatch;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching =
      false; // every weight used is in assets/fonts
  await loadFonts();
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks([
      'Figtree',
    ], await rootBundle.loadString('assets/fonts/OFL.txt'));
  });
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setSystemUIOverlayStyle(
    _bars(PlatformDispatcher.instance.platformBrightness),
  );
  // Firebase talks to native code, so it starts after ensureInitialized and before runApp.
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  await MealAi.activateAppCheck(); // guards the AI meal estimate (Firebase AI Logic)
  final store = await Store.load();
  runApp(DaurApp(store: store));
  WidgetSync.attach(store); // home-screen widget follows every change
  scheduleBackgroundRefresh(); // steps + widgets every ~30 min, app closed (Android)
  Reminders.bind(store);
  Reminders.attach(store); // local reminders reschedule on every change
  Live.watchFast(
    store,
  ); // the running fast, live on the lock screen and status bar
  Cloud.instance.attach(
    store,
  ); // Google sign-in + Firestore backup, when signed in
}

/// Status-bar and nav-bar icons that read on the page: dark by day, light at night (set at start
/// and on every frame below, because iOS otherwise picks its own).
SystemUiOverlayStyle _bars(Brightness b) {
  final icons = b == Brightness.dark ? Brightness.light : Brightness.dark;
  return SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: icons,
    statusBarBrightness: b, // iOS
    systemNavigationBarColor: Colors.transparent,
    systemNavigationBarIconBrightness: icons,
  );
}

class DaurApp extends StatefulWidget {
  const DaurApp({super.key, required this.store});
  final Store store;
  @override
  State<DaurApp> createState() => _DaurAppState();
}

class _DaurAppState extends State<DaurApp> {
  late String _lang = lang;

  @override
  void initState() {
    super.initState();
    widget.store.addListener(_language);
  }

  @override
  void dispose() {
    widget.store.removeListener(_language);
    super.dispose();
  }

  /// A new language redraws everything on screen, the pages underneath too: tr() is read as each
  /// widget builds, and nothing else would tell the const ones.
  void _language() {
    if (_lang == lang) return;
    setState(() => _lang = lang);
    void redraw(Element e) {
      e.markNeedsBuild();
      e.visitChildren(redraw);
    }

    (context as Element).visitChildren(redraw);
  }

  Store get store => widget.store;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: appDisplayName,
    locale: Locale(_lang),
    supportedLocales: const [Locale('en'), Locale('bn')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    debugShowCheckedModeBanner: false,
    theme: buildTheme(Brightness.light),
    darkTheme: buildTheme(Brightness.dark),
    builder: (context, child) => AnnotatedRegion(
      value: _bars(Theme.of(context).brightness),
      child: SplashIntro(child: child!),
    ),
    home: ListenableBuilder(
      listenable: store,
      builder: (_, _) => store.helperOnly
          ? CopyWatch(store: store, child: HelperHome(store: store))
          : store.onboarded
          ? CopyWatch(store: store, child: Shell(store: store))
          : store.role == null
          ? WelcomeScreen(store: store) // account, then how Daur will be used
          : OnboardingScreen(store: store),
    ),
  );
}

/// Today · Plan · + · Together · You. The + logs anything from any tab; there is no menu.
class Shell extends StatefulWidget {
  const Shell({super.key, required this.store});
  final Store store;
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> with WidgetsBindingObserver {
  int _tab = 0;
  late int _meals = widget.store.legsDone; // to notice the lap closing
  StreamSubscription<Uri?>? _links;
  int? _steps;
  final _opening = GlobalKey<DayOpeningState>();
  DateTime? _leftAt;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    Cloud.instance.planEvents.addListener(_planEvent);
    _refreshSteps();
    _startStepsTimer();
    // iOS widget buttons open the app with daur://water or daur://meal (Android runs them in the background)
    HomeWidget.initiallyLaunchedFromHomeWidget().then(_widgetLink);
    _links = HomeWidget.widgetClicked.listen(_widgetLink);
    // notification taps that need a screen (Something else, Log weight, Water…)
    Reminders.route.addListener(_notificationRoute);
    widget.store.addListener(_watchLap);
    _found = widget.store.found.keys.toSet();
    widget.store.addListener(_watchFinds);
    Reminders.handleLaunch();
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkWelcomeBack());
  }

  /// A freeze saved the streak → say so. Otherwise, 2+ days away → a calm "welcome back, today is
  /// lap N" with a weigh-in. One or the other, never both.
  void _checkWelcomeBack() {
    final days = widget.store.markOpened();
    if (!mounted) return;
    // over an open page or sheet (a tapped notification) the news waits for the next visit
    if (widget.store.freezeNews.isNotEmpty &&
        (ModalRoute.of(context)?.isCurrent ?? false)) {
      final saved = widget.store.takeFreezeNews();
      if (saved.isNotEmpty) {
        _opening.currentState?.skip();
        freezeSaved(context, widget.store, saved);
        return;
      }
    }
    if (days >= 2 && widget.store.onboarded) {
      _opening.currentState?.skip(); // one hello is enough
      welcomeBack(context, widget.store, days);
    }
  }

  /// The 4th meal closes the lap: once the track's light-up has played, mint any medals earned
  /// (7 or 21 full laps in a row, the whole cut).
  late bool _perfect = widget.store.perfect(widget.store.today);
  late int _streak = widget.store.streak; // the day's first meal can mint one too
  void _watchLap() {
    final now = widget.store.legsDone;
    final perfect = widget.store.perfect(widget.store.today);
    // a day turning perfect (often the last glass or the steps) can mint a medal too
    if (perfect && !_perfect) {
      Future.delayed(const Duration(milliseconds: 600), () {
        if (mounted) checkBadges(context, widget.store);
      });
    }
    _perfect = perfect;
    final streak = widget.store.streak;
    if ((now == 4 && _meals < 4) || streak > _streak) {
      Future.delayed(const Duration(milliseconds: 2400), () {
        if (mounted) checkBadges(context, widget.store);
      });
    }
    _meals = now;
    _streak = streak;
    _endSoon();
  }

  /// Something new for the collection: Dau says so once the card or sheet it was logged on has gone.
  late Set<String> _found; // set at launch: read any later, the first find would already be in it
  Timer? _finding;
  void _watchFinds() {
    final s = widget.store, now = s.found.keys.toSet();
    final fresh = [
      for (final id in now.difference(_found))
        if (s.found[id] == s.today) id,
    ];
    _found = now;
    if (fresh.isEmpty) return;
    _finding?.cancel();
    _finding = Timer(const Duration(milliseconds: 900), () {
      final still = fresh.where(s.found.containsKey).toList(); // or it was undone
      if (!mounted || still.isEmpty) return;
      FindBanner.show(context, s, still);
      // the last of a set is worth a medal
      Future.delayed(const Duration(milliseconds: 4400), () {
        if (mounted && (ModalRoute.of(context)?.isCurrent ?? false)) checkBadges(context, s);
      });
    });
  }

  /// The day's last page comes once the finished card has flown off, and only over Today: while a
  /// medal, a sheet or another page is up, it waits its turn.
  Timer? _ending;
  void _endSoon() {
    final s = widget.store;
    if (_ending != null || !dayEnds(s, DateTime.now(), steps: _steps)) return;
    _ending = Timer(const Duration(milliseconds: 2800), () {
      _ending = null;
      if (!mounted || !dayEnds(s, DateTime.now(), steps: _steps)) return;
      final clear =
          _tab == 0 &&
          !FindBanner.showing &&
          (ModalRoute.of(context)?.isCurrent ?? false) &&
          !(_opening.currentState?.greeting ?? false) &&
          (WidgetsBinding.instance.lifecycleState ??
                  AppLifecycleState.resumed) ==
              AppLifecycleState.resumed;
      clear ? showDayEnd(context, s) : _endSoon();
    });
  }

  void _notificationRoute() {
    final r = Reminders.route.value;
    if (r == null || !mounted) return;
    Reminders.route.value = null;
    _opening.currentState?.skip();
    final s = widget.store;
    void push(Widget w) =>
        Navigator.push(context, MaterialPageRoute(builder: (_) => w));
    if (r.startsWith('meal:')) {
      final m = meals.where((m) => m.id == r.substring(5)).firstOrNull;
      setState(() => _tab = 0);
      if (m != null)
        showMealSheet(context, s, meal: m, n: (meals.indexOf(m) + 1) * 100);
    } else if (r == 'weigh') {
      setState(() => _tab = 0);
      ProgressScreen.logWeight(context, s);
    } else if (r == 'water') {
      push(WaterScreen(store: s));
    } else if (r == 'walk') {
      push(WalkScreen(store: s, steps: _steps, onRefresh: _refreshSteps));
    } else if (r == 'students') {
      if (s.helps) {
        setState(() => _tab = 2);
        push(PeopleScreen(store: s));
      }
    } else if (r == 'burn') {
      push(
        BurnScreen(
          store: s,
          onWalk: () => push(
            WalkScreen(store: s, steps: _steps, onRefresh: _refreshSteps),
          ),
        ),
      );
    } else if (r == 'fasting') {
      push(FastingScreen(store: s));
    } else if (r == 'recap') {
      push(RecapScreen(store: s));
    } else {
      setState(() => _tab = 0);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      // hours later is a new visit: say hello again, unless they left in the middle of something
      final away = _leftAt == null
          ? Duration.zero
          : DateTime.now().difference(_leftAt!);
      if (away.inHours >= 4 &&
          _tab == 0 &&
          (ModalRoute.of(context)?.isCurrent ?? false)) {
        _opening.currentState?.greet();
      }
      // a widget button may have changed data meanwhile; reload also rolls over to a new day
      widget.store.reload().then((_) => _checkWelcomeBack());
      _refreshSteps();
      _startStepsTimer();
    } else if (state == AppLifecycleState.paused) {
      _leftAt = DateTime.now();
      _stepsTimer?.cancel();
      _ending?.cancel();
      _ending = null;
    }
  }

  /// While Daur is open, steps tick up on their own every 2 minutes.
  Timer? _stepsTimer;
  void _startStepsTimer() {
    _stepsTimer?.cancel();
    _stepsTimer = Timer.periodic(const Duration(minutes: 2), (_) {
      widget.store.rollover(); // past midnight on any tab
      _refreshSteps();
    });
  }

  Future<void> _refreshSteps() async {
    final v = await Steps.today();
    WidgetSync.steps = v;
    if (v != null)
      widget.store.noteSteps(v); // kept per day: perfect days, the weekly recap
    WidgetSync.schedule(widget.store);
    Reminders.schedule(
      widget.store,
    ); // the evening-walk reminder depends on steps
    // iOS hides read access: 0 steps by 15:00 usually means Health sharing is off
    if (defaultTargetPlatform == TargetPlatform.iOS &&
        v == 0 &&
        DateTime.now().hour >= 15) {
      widget.store.showHintNow('steps-ios');
    }
    if (mounted) setState(() => _steps = v);
    if (mounted) _endSoon(); // the walk may have been the last thing
    // steps work: ask once to read them in the background too, for the 30-minute widget refresh
    if (v != null && !widget.store.seenHints.contains('bg-steps')) {
      widget.store.dismissHint('bg-steps');
      await Steps.allowBackground();
    }
    final sleep = await Steps.sleepLastNight(); // never asks; the Sleep row's Connect does
    if (sleep != null) widget.store.setSleep(sleep);
  }

  void _widgetLink(Uri? uri) {
    final s = widget.store;
    if (uri == null || !mounted) return;
    _opening.currentState?.skip();
    final snap = s.snapshot();
    switch (uri.host) {
      case 'water':
        s.setWater(s.water + 1);
        undoToast(context, tr('Glass {0} logged', [s.water]), () => s.restore(snap));
      case 'meal':
        final m = s.nextMeal;
        if (m == null) return;
        s.logMeal(m);
        undoToast(
          context,
          tr('{0} logged: {1}', [tr(m.name), tr(s.chosen(m).name)]),
          () => s.restore(snap),
        );
    }
    setState(() => _tab = 0);
  }

  @override
  void dispose() {
    _stepsTimer?.cancel();
    _ending?.cancel();
    _links?.cancel();
    Reminders.route.removeListener(_notificationRoute);
    widget.store.removeListener(_watchLap);
    widget.store.removeListener(_watchFinds);
    _finding?.cancel();
    FindBanner.hide();
    Cloud.instance.planEvents.removeListener(_planEvent);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// A new diet chart from the trainer, or a helper's cooking picks, just applied: say so, with Undo.
  void _planEvent() {
    final e = Cloud.instance.planEvents.value;
    if (e == null || !mounted) return;
    Cloud.instance.planEvents.value = null;
    final s = widget.store;
    undoToast(context, e.text, () {
      s.restore(e.undo);
      s.markPlanSeen(e.kind, e.at); // undone stays undone, even after a restart
    });
  }

  Future<void> _addWidget(BuildContext context) async {
    if (defaultTargetPlatform != TargetPlatform.android) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text(tr('Hold the home screen → Edit → Add Widget → Daur')),
        ),
      );
      return;
    }
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) {
        final t = Daur.of(ctx);
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
                  child: Text(tr('Add a widget'), style: t.title()),
                ),
                for (final (cls, name, sub) in WidgetSync.catalog)
                  RowLine(
                    leading: SizedBox(
                      width: 92,
                      height: 72,
                      child: Image.asset(
                        'assets/widgets/$cls${t.isDark ? '-dark' : ''}.png',
                        excludeFromSemantics: true,
                      ),
                    ),
                    title: name,
                    sub: sub,
                    trailing: Icon(Icons.add_rounded, color: t.accent),
                    onTap: () async {
                      Navigator.pop(ctx);
                      await WidgetSync.pin(cls);
                    },
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _pickStart(BuildContext context) async {
    final s = widget.store;
    final d = await pickDate(
      context,
      initial: DateTime.parse(s.startDay),
      first: DateTime.now().subtract(const Duration(days: laps * 2)),
      last: DateTime.now(),
      help: tr('Day 1 of the 12-week plan'),
    );
    if (d != null) s.setStartDay(d);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.store,
    // Back returns to Today first, and only then leaves the app.
    builder: (context, _) => PopScope(
      canPop: _tab == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(() => _tab = 0);
      },
      child: DayOpening(
        key: _opening,
        store: widget.store,
        steps: _steps,
        child: Scaffold(
          body: FadeTabs(
            index: _tab,
            children: [
              TodayScreen(
                store: widget.store,
                steps: _steps,
                onRefreshSteps: _refreshSteps,
                onOpenPlan: () => setState(() => _tab = 1),
              ),
              PlanScreen(
                store: widget.store,
                onPickStart: () => _pickStart(context),
              ),
              // its boards are live: only while it's on screen
              _tab == 2
                  ? TogetherScreen(store: widget.store)
                  : const SizedBox.shrink(),
              ProgressScreen(
                store: widget.store,
                onSettings: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => SettingsScreen(
                      store: widget.store,
                      onAddWidget: _addWidget,
                    ),
                  ),
                ),
              ),
            ],
          ),
          extendBody: isIOS(
            context,
          ), // pages run under the floating glass tab bar
          bottomNavigationBar: Tabs(
            index: _tab,
            onTap: (i) {
              if (i != _tab)
                ScaffoldMessenger.of(context).hideCurrentSnackBar();
              setState(() => _tab = i);
            },
            onAdd: () => showAddSheet(
              context,
              widget.store,
              steps: _steps,
              onRefreshSteps: _refreshSteps,
            ),
            items: [
              (Icons.today_outlined, Icons.today_rounded, tr('Today')),
              (Icons.route_outlined, Icons.route_rounded, tr('Plan')),
              (Icons.group_outlined, Icons.group_rounded, tr('Together')),
              (Icons.person_outline_rounded, Icons.person_rounded, tr('You')),
            ],
          ),
        ),
      ),
    ),
  );
}
