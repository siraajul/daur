import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'l10n.dart';
import 'diet.dart';
import 'activity_anim.dart';
import 'adaptive.dart';
import 'build_channel.dart';
import 'cloud.dart';
import 'dau.dart';
import 'day_end.dart' show GoalDays;
import 'journey.dart' show TrainingDays;
import 'motion.dart';
import 'food.dart' show pickDiet;
import 'plan.dart';
import 'splash.dart' show DaurMark;
import 'steps.dart';
import 'store.dart';
import 'targets.dart';
import 'theme.dart';
import 'today.dart' show Cta, niceDate, thousands;
import 'ui.dart';
import 'visuals.dart';
import 'water_walk.dart' show litres;

/// The very first screens: make an account (Google), then say how Daur will be used. A trainer or
/// a family helper may also track their own fitness; without that they go straight to the people
/// they help. Returning users get their backup back at sign-in and skip the rest.
class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({super.key, required this.store});
  final Store store;
  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen> {
  bool _account = false; // past the sign-in step (signed in, or "not now")
  String _role = 'me';
  bool _own = true; // also tracks their own fitness
  String? _error;

  static List<(String, IconData, String, String)> get _roles => [
    ('me', Icons.person_rounded, tr('Just me'), tr('My own diet and fitness')),
    (
      'trainer',
      Icons.sports_rounded,
      tr('I\'m a trainer'),
      tr('Follow my students\' progress'),
    ),
    (
      'family',
      Icons.family_restroom_rounded,
      tr('I help family'),
      tr('Follow a family member\'s diet'),
    ),
  ];

  Future<void> _signIn() async {
    final msg = await Cloud.instance.signInWithGoogle();
    if (!mounted) return;
    setState(() {
      _error = msg;
      if (msg == null) _account = true;
    });
  }

  void _go() {
    HapticFeedback.mediumImpact();
    final s = widget.store;
    s.setRole(_role);
    if (_role != 'me' && !_own)
      s.setHelperOnly(true); // straight to the people they help
  }

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    return ListenableBuilder(
      listenable: Cloud.instance,
      builder: (context, _) {
        final c = Cloud.instance;
        final signedIn = c.signedIn;
        return PopScope(
          // Back from the role goes to the sign-in, not out of the app
          canPop: !_account || signedIn,
          onPopInvokedWithResult: (popped, _) {
            if (!popped) setState(() => _account = false);
          },
          child: Scaffold(
            body: SafeArea(
              child: Column(
                children: [
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(16, 20, 16, 16),
                      children: [
                        Row(
                          children: [
                            const DaurMark(size: 44),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                appDisplayName,
                                style: t.x(30, weight: FontWeight.w800),
                              ),
                            ),
                            TextButton(
                              onPressed: () => widget.store.setLanguage(bn ? 'en' : 'bn'),
                              child: Text(
                                bn ? 'English' : 'বাংলা',
                                style: t.body(color: t.accent),
                              ),
                            ),
                          ],
                        ),
                        // the day card shows what Daur is; it folds away once there's an account
                        AnimatedSize(
                          duration: reduceMotion(context)
                              ? Duration.zero
                              : const Duration(milliseconds: 420),
                          curve: Curves.easeOutCubic,
                          alignment: Alignment.topCenter,
                          child: _account || signedIn
                              ? const SizedBox(width: double.infinity)
                              : const Padding(
                                  padding: EdgeInsets.only(top: 24),
                                  child: DayPreview(),
                                ),
                        ),
                        const SizedBox(height: 28),
                        if (!_account && !signedIn) ...[
                          Text(
                            tr('12 weeks, one step at a time'),
                            style: t.title(),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            tr('Make your account to start'),
                            style: t.body(
                              weight: FontWeight.w400,
                              color: t.ink2,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Tip(
                            Icons.cloud_done_outlined,
                            tr('Backed up, and safe on a new phone'),
                          ),
                          Tip(
                            Icons.family_restroom_rounded,
                            tr('Needed to follow, or be followed by, a trainer or family'),
                          ),
                          if (isPreview)
                            Tip(
                              Icons.science_outlined,
                              tr('Beside your Daur app, with the same backup when you sign in'),
                            ),
                          const SizedBox(height: 16),
                          GoogleButton(busy: c.busy, onPressed: _signIn),
                          const SizedBox(height: 4),
                          Center(
                            child: TextButton(
                              onPressed: () => setState(() => _account = true),
                              child: Text(
                                tr('Not now · this phone only'),
                                style: t.sec(t.ink),
                              ),
                            ),
                          ),
                        ] else ...[
                          Text(tr('How will you use Daur?'), style: t.title()),
                          const SizedBox(height: 16),
                          for (final (r, icon, title, sub) in _roles)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: Semantics(
                                selected: _role == r,
                                inMutuallyExclusiveGroup: true,
                                child: Panel(
                                  tint: _role == r ? t.accentSoft : null,
                                  onTap: () {
                                    HapticFeedback.selectionClick();
                                    setState(() {
                                      _role = r;
                                      _own = r != 'family'; // a family helper usually just follows; a trainer trains too
                                      _error = null;
                                    });
                                  },
                                  child: Row(
                                    children: [
                                      IconDisc(
                                        icon,
                                        size: 48,
                                        fill: _role == r ? t.card : null,
                                      ),
                                      const SizedBox(width: 14),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(title, style: t.body()),
                                            Text(sub, style: t.sec()),
                                          ],
                                        ),
                                      ),
                                      Icon(
                                        _role == r
                                            ? Icons.check_circle_rounded
                                            : Icons.circle_outlined,
                                        color: _role == r
                                            ? t.accent
                                            : t.outline,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          if (_role != 'me')
                            SwitchListTile.adaptive(
                              contentPadding: EdgeInsets.zero,
                              value: _own,
                              onChanged: (v) => setState(() => _own = v),
                              title: Text(
                                tr('Also track my own fitness'),
                                style: t.body(),
                              ),
                              subtitle: Text(
                                _own
                                    ? tr('Your own plan, with {0} under Together', [_role == 'trainer' ? tr('your students') : tr('the people you help')])
                                    : tr('Only follow others'),
                                style: t.meta(),
                              ),
                            ),
                        ],
                        // following people needs an account: sign in right here (skipped earlier)
                        if ((_account || signedIn) &&
                            _role != 'me' &&
                            !signedIn) ...[
                          const SizedBox(height: 8),
                          Tip(
                            Icons.vpn_key_outlined,
                            tr('Following someone needs an account'),
                          ),
                          const SizedBox(height: 8),
                          GoogleButton(busy: c.busy, onPressed: _signIn),
                        ],
                        if (_error != null) ...[
                          const SizedBox(height: 12),
                          Text(_error!, style: t.body()),
                        ],
                      ],
                    ),
                  ),
                  if (_account || signedIn)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                      child: _role != 'me' && !signedIn
                          ? Cta(label: tr('Sign in to continue'), muted: true)
                          : Cta(
                              label: _role != 'me' && !_own
                                  ? tr('Enter their code')
                                  : tr('Set up my plan'),
                              onTap: _go,
                            ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// First run, five steps: where you start, about you (the targets), the days you train, steps, and a
/// first goal.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key, required this.store});
  final Store store;
  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _pages = PageController();
  int _page = 0;
  late DateTime _start = DateTime.parse(widget.store.startDay);
  double? _kg; // asked, never assumed: every target is worked out from it
  double? _todayKg; // only when day 1 is in the past
  Profile _profile = const Profile(male: true, age: 30, heightCm: 170);
  int? _steps;
  bool _connecting = false, _triedConnect = false;

  int get _lap {
    final n = DateTime.now();
    return DateTime.utc(n.year, n.month, n.day)
            .difference(DateTime.utc(_start.year, _start.month, _start.day))
            .inDays +
        1;
  }

  void _next() {
    HapticFeedback.selectionClick();
    if (_page == 4) return _finish(goal: Store.firstGoal);
    _pages.nextPage(
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeOutCubic,
    );
  }

  bool get _isToday => DateUtils.isSameDay(_start, DateTime.now());

  void _back() => _pages.previousPage(
    duration: const Duration(milliseconds: 350),
    curve: Curves.easeOutCubic,
  );

  /// Also what Skip does, once the weight and the targets are in: the rest can wait.
  void _finish({int? goal}) {
    if (goal != null) widget.store.setStreakGoal(goal);
    widget.store.setProfile(_profile);
    widget.store.finishOnboarding(
      start: _start,
      kg: _kg!,
      // just typed: day 1's weigh-in is done
      todayKg: _isToday ? _kg : _todayKg,
    );
    HapticFeedback.heavyImpact();
  }

  Future<double?> _askKg(double? now) => askNumber(
    context,
    tr('Weight'),
    hint: now?.toStringAsFixed(1) ?? 'e.g. 70.5',
    suffix: tr('kg'),
    decimal: true,
    min: 30,
    max: 300,
  );

  /// One ask only: Android locks an app out after repeated denials, so a cancel is respected.
  Future<void> _connect() async {
    setState(() => _connecting = true);
    widget.store.setHealthAsked();
    if (await Steps.available()) {
      _steps = await Steps.today(ask: true);
    } else if (Steps.supported) {
      await Steps.installHealthConnect();
    }
    if (mounted) {
      setState(() {
        _connecting = false;
        _triedConnect = true;
      });
    }
  }

  Future<void> _pickStart() async {
    final d = await pickDate(
      context,
      initial: _start,
      first: DateTime.now().subtract(const Duration(days: laps * 2)),
      last: DateTime.now(),
      help: tr('Day 1 of the 12-week plan'),
    );
    if (d != null) setState(() => _start = d);
  }

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    return PopScope(
      // the phone's Back goes a page back, and keeps what's been typed
      canPop: _page == 0,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) _back();
      },
      child: Scaffold(
        body: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 8, 0),
                child: SizedBox(
                  height: 48,
                  child: Row(
                    children: [
                      if (_page > 0)
                        BackArrow(onTap: _back),
                      Expanded(
                        child: Semantics(
                          label: tr('Step {0} of 5', [_page + 1]),
                          child: Meter(frac: (_page + 1) / 5, height: 6),
                        ),
                      ),
                      if (_page == 2)
                        TextButton(
                          onPressed: _finish,
                          child: Text(tr('Skip'), style: t.sec(t.ink)),
                        )
                      else
                        const SizedBox(width: 12),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: PageView(
                  controller: _pages,
                  // no swiping past the weight
                  physics: _kg == null
                      ? const NeverScrollableScrollPhysics()
                      : null,
                  onPageChanged: (i) => setState(() => _page = i),
                  children: [
                    _startPage(t),
                    _aboutPage(t),
                    _trainPage(t),
                    _stepsPage(t),
                    _goalPage(t),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                child: _kg == null
                    ? Cta(
                        label: tr('Enter your weight'),
                        onTap: () async {
                          final v = await _askKg(null);
                          if (v != null && mounted) setState(() => _kg = v);
                        },
                      )
                    : Cta(
                        label: _page == 4 ? tr('I\'m in') : tr('Next'),
                        trailing: switch (_page) {
                          0 => tr('{0} kg', [_kg!.toStringAsFixed(1)]),
                          4 => tr('Start day {0}', [_lap]),
                          _ => null,
                        },
                        onTap: _lap < 1 ? null : _next,
                      ),
              ),
              if (_page == 4)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: TextButton(
                    onPressed: () => _finish(goal: 0),
                    child: Text(tr('Start without a goal'), style: t.sec(t.ink)),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _trainPage(Daur t) => ListView(
    padding: const EdgeInsets.fromLTRB(16, 20, 16, 16),
    children: [
      Text(tr('When do you train?'), style: t.title()),
      const SizedBox(height: 8),
      Text(tr('On these days the gym is one of your steps.'), style: t.sec()),
      const SizedBox(height: 20),
      Panel(child: TrainingDays(store: widget.store)),
      const SizedBox(height: 14),
      Tip(
        Icons.fitness_center_rounded,
        tr('Three days is the plan. None is fine too'),
      ),
      Tip(Icons.edit_calendar_outlined, tr('Change it any time in Plan')),
    ],
  );

  Widget _startPage(Daur t) {
    final today = DateUtils.isSameDay(_start, DateTime.now());
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 16),
      children: [
        Text(tr('Where you start'), style: t.title()),
        const SizedBox(height: 8),
        Text(tr('Started earlier? Pick your real day 1.'), style: t.sec()),
        const SizedBox(height: 20),
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(tr('Day 1'), style: t.body()),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                children: [
                  groundChip(
                    context,
                    tr('Today'),
                    today,
                    () => setState(() => _start = DateTime.now()),
                  ),
                  groundChip(
                    context,
                    today ? tr('Earlier…') : niceDate(_start),
                    !today,
                    _pickStart,
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(tr('Today is day {0} of {1}', [_lap, laps]), style: t.sec()),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                _isToday ? tr('Starting weight') : tr('Weight on day 1'),
                style: t.body(),
              ),
              const SizedBox(height: 8),
              _kgRow(t, _kg, 52, (v) => setState(() => _kg = v)),
              const SizedBox(height: 8),
              Text(
                tr('Morning, before breakfast · tap the number to type it'),
                style: t.meta(),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
        if (!_isToday) ...[
          const SizedBox(height: 10),
          // a past day 1 leaves no current weight: offer today's, optional
          if (_todayKg == null)
            OutlinedButton(
              onPressed: () => setState(() => _todayKg = _kg ?? 70),
              style: OutlinedButton.styleFrom(
                foregroundColor: t.ink,
                side: BorderSide(color: t.outline),
                minimumSize: const Size.fromHeight(48),
                shape: const StadiumBorder(),
              ),
              child: Text(tr('Add today\'s weight too')),
            )
          else ...[
            Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(tr('Today\'s weight'), style: t.body()),
                  const SizedBox(height: 8),
                  _kgRow(t, _todayKg!, 40, (v) => setState(() => _todayKg = v)),
                ],
              ),
            ),
          ],
        ],
      ],
    );
  }

  /// A weight between − and +; tap the number to type it.
  Widget _kgRow(Daur t, double? kg, double size, ValueChanged<double> set) {
    void nudge(double by) =>
        set(kg == null ? 70 : (kg + by).clamp(30, 300).toDouble());
    return Row(
      children: [
        _round(t, Icons.remove, () => nudge(-.1), () => nudge(-1)),
        Expanded(
          child: Semantics(
            button: true,
            label: kg == null
                ? tr('No weight yet. Type it')
                : tr('{0} kilograms. Type it', [kg.toStringAsFixed(1)]),
            excludeSemantics: true,
            child: InkWell(
              borderRadius: BorderRadius.circular(Daur.rInner),
              onTap: () async {
                final v = await _askKg(kg);
                if (v != null && mounted) set(v);
              },
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: kg?.toStringAsFixed(1) ?? '–– ',
                        style: t
                            .x(
                              size,
                              weight: FontWeight.w800,
                              color: kg == null ? t.ink2 : null,
                            )
                            .copyWith(
                              decoration: TextDecoration.underline,
                              decorationStyle: TextDecorationStyle.dotted,
                              decorationColor: t.outline,
                              decorationThickness: 1.5,
                            ),
                      ),
                      TextSpan(text: tr(' kg'), style: t.x(size * .4)),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        _round(t, Icons.add, () => nudge(.1), () => nudge(1)),
      ],
    );
  }

  Widget _round(Daur t, IconData i, VoidCallback f, VoidCallback hold) =>
      GestureDetector(
        excludeFromSemantics: true, // the button inside says what it does
        onLongPress: () {
          hold();
          HapticFeedback.selectionClick();
        },
        child: IconButton.filledTonal(
          tooltip: i == Icons.add ? tr('Increase') : tr('Decrease'),
          onPressed: () {
            f();
            HapticFeedback.selectionClick();
          },
          icon: Icon(i, color: t.accent),
          iconSize: 28,
          style: IconButton.styleFrom(
            backgroundColor: t.accentSoft,
            minimumSize: const Size(56, 56),
          ),
        ),
      );

  Widget _chips() {
    final kg = _kg ?? 70;
    return TargetChips(
      kcal: _profile.kcal(kg),
      protein: _profile.protein(kg),
      litres: litres(_profile.glasses(kg)),
    );
  }

  Widget _aboutPage(Daur t) => ListView(
    padding: const EdgeInsets.fromLTRB(16, 20, 16, 16),
    children: [
      Text(tr('About you'), style: t.title()),
      const SizedBox(height: 8),
      Text(tr('Sets your targets · {0}', [_profile.paceText]), style: t.sec()),
      const SizedBox(height: 20),
      Panel(
        child: ProfileFields(
          value: _profile,
          onChanged: (p) => setState(() => _profile = p),
        ),
      ),
      const SizedBox(height: 10),
      ListenableBuilder(
        listenable: widget.store,
        builder: (context, _) => RowGroup(
          children: [
            RowLine(
              icon: Icons.eco_outlined,
              title: tr('What you eat'),
              value: dietName(widget.store.eats),
              onTap: () => pickDiet(context, widget.store),
            ),
          ],
        ),
      ),
      const SizedBox(height: 10),
      Panel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(tr('Your day'), style: t.body()),
            const SizedBox(height: 10),
            _chips(),
          ],
        ),
      ),
    ],
  );

  Widget _goalPage(Daur t) => LayoutBuilder(
    builder: (context, box) => SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 16),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          minHeight: (box.maxHeight - 32).clamp(0, 2000),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Dau(mood: DauMood.cheer, size: 150),
            const SizedBox(height: 16),
            Text(tr('Your first goal'), style: t.sec()),
            const SizedBox(height: 4),
            Text(
              tr('{0} days in a row', [Store.firstGoal]),
              style: t.x(34, weight: FontWeight.w800),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              tr('One logged meal a day is enough.'),
              style: t.body(weight: FontWeight.w400, color: t.ink2),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 28),
            const GoalDays(done: 0),
          ],
        ),
      ),
    ),
  );

  Widget _stepsPage(Daur t) {
    final connected = _steps != null;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 16),
      children: [
        Text(tr('Steps from your phone'), style: t.title()),
        const SizedBox(height: 12),
        Steps.supported
            ? Tip(
                Icons.favorite_border_rounded,
                defaultTargetPlatform == TargetPlatform.iOS
                    ? tr('From Apple Health · steps only, stays on your phone')
                    : tr('From Health Connect · steps only, stays on your phone'),
              )
            : Tip(
                Icons.edit_outlined,
                tr('Type your steps with the + button'),
              ),
        const SizedBox(height: 28),
        if (Steps.supported) ...[
          if (connected)
            Row(
              children: [
                Icon(Icons.check_circle, color: t.accent),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    tr('Connected · {0} steps today', [thousands(_steps!)]),
                    style: t.body(),
                  ),
                ),
              ],
            )
          else if (!_triedConnect)
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: _connecting ? null : _connect,
                    icon: _connecting
                        ? SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator.adaptive(
                              strokeWidth: 2,
                              valueColor: AlwaysStoppedAnimation(t.accent),
                            ),
                          )
                        : Icon(Icons.favorite_border, color: t.accent),
                    label: Text(tr('Connect'), style: t.body(color: t.accent)),
                    style: FilledButton.styleFrom(
                      backgroundColor: t.accentSoft,
                      minimumSize: const Size.fromHeight(54),
                      shape: const StadiumBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                TextButton(
                  onPressed: () => setState(() => _triedConnect = true),
                  child: Text(tr('Later'), style: t.body(color: t.ink)),
                ),
              ],
            ),
          if (_triedConnect && !connected) ...[
            const SizedBox(height: 12),
            Text(
              defaultTargetPlatform == TargetPlatform.iOS
                  ? tr('Later: Health → Sharing → Apps → Daur')
                  : tr('Later: Settings → Health Connect → Daur'),
              style: t.sec(),
            ),
          ],
        ],
        const SizedBox(height: 32),
        Text(tr('Your targets'), style: t.head()),
        const SizedBox(height: 10),
        _chips(),
      ],
    );
  }
}

/// What a day in Daur looks like, playing itself: one step is "now", it gets its tick, and the next
/// one takes over. Shown before there's any data, on the first screen.
class DayPreview extends StatelessWidget {
  const DayPreview({super.key});

  static List<(IconData, String, String)> get _day => [
    (Icons.monitor_weight_outlined, tr('Weigh in'), tr('Morning')),
    (mealIcon('m1'), tr('Breakfast'), '08:00'),
    (mealIcon('m2'), tr('Lunch'), '13:00'),
    (Icons.fitness_center_rounded, tr('Gym'), '18:00'),
    (Icons.directions_walk_rounded, tr('Walk'), tr('Evening')),
  ];

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    return Semantics(
      label: tr('Your day as steps: weigh in, breakfast, lunch, gym, walk'),
      excludeSemantics: true,
      child: Panel(
        padding: const EdgeInsets.all(12),
        child: Play(
          delay: const Duration(milliseconds: 700),
          duration: const Duration(milliseconds: 3600),
          curve: Curves.linear,
          builder: (context, v, _) {
            // it stops on Gym: a day under way, not a finished one
            final now = (v * 3.2).floor().clamp(0, 3);
            return Column(
              children: [
                for (final (i, x) in _day.indexed)
                  AnimatedContainer(
                    duration: MediaQuery.disableAnimationsOf(context)
                        ? Duration.zero
                        : const Duration(milliseconds: 380),
                    curve: Curves.easeOutCubic,
                    padding: EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: i == now ? 14 : 7,
                    ),
                    decoration: BoxDecoration(
                      color: i == now
                          ? t.accent
                          : t.accent.withValues(alpha: 0),
                      borderRadius: BorderRadius.circular(Daur.rInner),
                    ),
                    child: Row(
                      children: [
                        Stamp(
                          on: i < now,
                          child: IconDisc(
                            i < now ? Icons.check_rounded : x.$1,
                            size: 36,
                            fill: i < now
                                ? t.accent
                                : i == now
                                ? t.onAccent
                                : null,
                            color: i < now ? t.onAccent : t.accent,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            x.$2,
                            style: t.body(color: i == now ? t.onAccent : t.ink),
                          ),
                        ),
                        Text(
                          i == now ? tr('Now') : x.$3,
                          style: t.sec(i == now ? t.onAccent : t.ink2),
                        ),
                      ],
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}
