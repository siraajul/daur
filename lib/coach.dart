import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'l10n.dart';
import 'activity_anim.dart' show Play;
import 'cloud.dart';
import 'dau.dart';
import 'day_end.dart' show WeekRow;
import 'food.dart' show FoodScreen;
import 'progress.dart' show ProgressScreen;
import 'reminders_screen.dart';
import 'store.dart';
import 'plan.dart' show meals;
import 'today.dart' show Cta, niceDate, thousands, undoToast;
import 'ui.dart';
import 'visuals.dart';
import 'theme.dart';
import 'widget_sync.dart';

/// Onboarding after onboarding (design/onboarding-research.md): one contextual
/// hint a day, and the end-of-cut choice, as a single card at the top of Today.
class CoachCard extends StatelessWidget {
  const CoachCard({super.key, required this.store, this.dayDone = false});
  final Store store;
  final bool dayDone; // nothing is asked for under a finished day

  /// Starts the two weeks, says the new target, and offers Undo.
  void _push(BuildContext context, String kind) {
    final s = store, snap = store.snapshot();
    s.startPush(kind);
    HapticFeedback.mediumImpact();
    final until = niceDate(DateTime.parse(s.pushUntil!));
    undoToast(
      context,
      kind == 'steps'
          ? tr('{0} steps a day until {1}', [thousands(s.stepTargetOn(s.today)), until])
          : tr('{0} kcal a day{1} until {2}', [thousands(s.baseKcal - s.kcalCut), s.pushFrom == s.today ? '' : tr(' from tomorrow'), until]),
      () => s.restore(snap),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = store;
    if (s.needsFinishChoice) return _finish(context);
    // a stall is about now, so it skips the one-card-a-day queue (once per cut week)
    final stall = 'stall-${s.cutWeek}';
    if (s.stalled && s.push == null && !s.seenHints.contains(stall)) {
      return _Card(
        icon: Icons.trending_flat_rounded,
        title: tr('Two weeks flat'),
        body:
            tr('−{0} kg in 2 weeks. {1} for 2 weeks, every day:', [(s.twoWeekDrop ?? 0).toStringAsFixed(1), s.kcalCut > 0 ? tr('Pick one') : tr('Walk more')]),
        secondary: s.kcalCut > 0
            ? (tr('−{0} kcal', [s.kcalCut]), () => _push(context, 'kcal'))
            : (tr('+2,000 steps'), () => _push(context, 'steps')),
        tertiary: s.kcalCut > 0
            ? (tr('+2,000 steps'), () => _push(context, 'steps'))
            : null,
        onClose: () => s.dismissHint(stall),
      );
    }
    // a hint about what just happened may still show; the queue waits for tomorrow
    if (dayDone && (s.hintDay != s.today || Store.cardHints.contains(s.hintToday))) return const SizedBox.shrink();
    final h = s.coachCard();
    if (h == null) return const SizedBox.shrink();
    void done() => s.dismissHint(h);
    final ios = defaultTargetPlatform == TargetPlatform.iOS;
    return switch (h) {
      'reminders' => _Card(
        icon: Icons.notifications_outlined,
        title: tr('A nudge at each meal?'),
        body: tr('And one at 21:30 if your streak needs it. Quiet once logged.'),
        visual: Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final m in meals)
              _Pill(mealIcon(m.id), m.window.split('–').first),
          ],
        ),
        primary: (
          tr('Turn on reminders'),
          () async {
            if (await RemindersScreen.turnOn(context, s, only: const {'meals', 'streak'})) done();
          },
        ),
        secondary: (tr('Not now'), done),
      ),
      'more-reminders' => _Card(
        icon: Icons.notifications_outlined,
        title: tr('Remind you of anything else?'),
        body: tr('You only get meals and the streak now.'),
        visual: Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _Pill(Icons.water_drop_outlined, tr('Water')),
            _Pill(Icons.directions_walk_rounded, tr('Evening walk')),
            _Pill(Icons.insights_rounded, tr('Sunday recap')),
          ],
        ),
        primary: (
          tr('Pick'),
          () {
            done();
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => RemindersScreen(store: s)),
            );
          },
        ),
        secondary: (tr('This is enough'), done),
      ),
      'backup' => _Card(
        icon: Icons.cloud_upload_outlined,
        title: tr('Back up your data'),
        body: tr('Safe on a new phone. One account each.'),
        primary: (
          tr('Sign in with Google'),
          () async {
            if (await Cloud.instance.signInWithGoogle() == null &&
                Cloud.instance.signedIn)
              done();
          },
        ),
        secondary: (tr('Not now'), done),
      ),
      'widget' => _Card(
        icon: Icons.widgets_outlined,
        title: tr('Day 1 done. Add the home-screen widget?'),
        body: ios
            ? tr('Hold the home screen → Edit → Add Widget → Daur')
            : tr('Log water and meals in one tap.'),
        primary: ios
            ? (tr('Got it'), done)
            : (
                tr('Add widget'),
                () async {
                  await WidgetSync.pin();
                  done();
                },
              ),
        secondary: ios ? null : (tr('Not now'), done),
      ),
      'pace' => _pace(s, done),
      'junk-rule' => _Card(
        icon: Icons.fastfood_outlined,
        title: tr('Now: 1 junk meal a week'),
        body: tr('One meal, never a cheat day.'),
        visual: Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _Pill(Icons.lunch_dining_outlined, tr('1 burger')),
            _Pill(Icons.local_pizza_outlined, tr('2 slices')),
          ],
        ),
        primary: (
          tr('Food guide'),
          () {
            done();
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => FoodScreen(store: s)),
            );
          },
        ),
        secondary: (tr('Got it'), done),
      ),
      'junk-first' => _Card(
        icon: Icons.fastfood_outlined,
        title: tr('First junk meal'),
        body: tr('Fine once. Month 1: keep it rare.'),
        primary: (
          tr('Junk rule'),
          () {
            done();
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => FoodScreen(store: s)),
            );
          },
        ),
        secondary: (tr('Got it'), done),
      ),
      'steps-ios' => _Card(
        icon: Icons.directions_walk_rounded,
        title: tr('No steps from Apple Health'),
        body: tr('Health → Sharing → Apps → Daur → Steps'),
        primary: (tr('Got it'), done),
      ),
      _ => const SizedBox.shrink(),
    };
  }

  /// Lap 28: four weeks of change on the same gauge as Progress, against the goal's pace.
  Widget _pace(Store s, VoidCallback done) {
    final now = s.trendKg ?? s.latestKg ?? s.startKg;
    final d = now - s.startKg;
    return _Card(
      icon: Icons.flag_outlined,
      title: tr('Four weeks in'),
      body: tr('{0}{1} kg so far', [d <= 0 ? '−' : '+', d.abs().toStringAsFixed(1)]),
      visual: PaceGauge(change: d / 4, goal: s.goal, kcal: s.kcalGoal),
      primary: (tr('Got it'), done),
    );
  }

  Widget _finish(BuildContext context) {
    final s = store;
    final d = (s.latestKg ?? s.startKg) - s.startKg;
    return _Card(
      icon: Icons.military_tech_outlined,
      title: tr('Day 84. The plan is done'),
      body:
          tr('{0}maintenance is ~{1} kcal', [d.abs() >= .1 ? tr('{0}{1} kg · ', [d < 0 ? '−' : '+', d.abs().toStringAsFixed(1)]) : '', thousands(s.bodyBurn)]),
      primary: (
        tr('Another 12 weeks'),
        () {
          HapticFeedback.heavyImpact();
          s.chooseFinish('again');
        },
      ),
      secondary: (
        tr('2 weeks at maintenance'),
        () => s.chooseFinish('maintenance'),
      ),
      tertiary: (tr('Keep logging'), () => s.chooseFinish('keep')),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({
    required this.icon,
    required this.title,
    this.body,
    this.visual,
    this.primary,
    this.secondary,
    this.tertiary,
    this.onClose,
  });
  final IconData icon;
  final String title;
  final String? body; // one short line at most
  final Widget? visual;
  final (String, VoidCallback)? primary, secondary, tertiary;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    return Play(
      duration: const Duration(milliseconds: 520),
      builder: (context, v, child) => Opacity(
        opacity: v.clamp(0, 1),
        child: Transform.translate(
          offset: Offset(0, 14 * (1 - v)),
          child: child,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Panel(
          padding: const EdgeInsets.fromLTRB(16, 14, 8, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  IconDisc(icon, size: 40),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title, style: t.body()),
                        if (body != null) Text(body!, style: t.sec()),
                      ],
                    ),
                  ),
                  if (onClose != null)
                    IconButton(
                      onPressed: onClose,
                      icon: Icon(Icons.close, color: t.ink2, size: 20),
                      tooltip: tr('Dismiss'),
                      visualDensity: VisualDensity.compact,
                    ),
                ],
              ),
              if (visual != null)
                Padding(
                  padding: const EdgeInsets.only(top: 12, right: 8),
                  child: visual,
                ),
              if (primary != null || secondary != null) ...[
                const SizedBox(height: 14),
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  children: [
                    if (primary != null)
                      FilledButton(
                        onPressed: primary!.$2,
                        style: FilledButton.styleFrom(
                          // tinted: the one solid green thing on Today is the step to do now
                          backgroundColor: t.accentSoft,
                          foregroundColor: t.accent,
                          minimumSize: const Size(0, 44),
                          shape: const StadiumBorder(),
                        ),
                        child: Text(
                          primary!.$1,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    for (final b in [secondary, tertiary])
                      if (b != null)
                        OutlinedButton(
                          onPressed: b.$2,
                          style: OutlinedButton.styleFrom(
                            foregroundColor: t.ink,
                            side: BorderSide(color: t.outline),
                            minimumSize: const Size(0, 44),
                            shape: const StadiumBorder(),
                          ),
                          child: Text(
                            b.$1,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// After 2+ days away: no guilt, no reset. Today is just the next lap.
Future<void> welcomeBack(BuildContext context, Store s, int daysAway) =>
    showModalBottomSheet(
      context: context,
      builder: (ctx) {
        final t = Daur.of(ctx);
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(tr('Day {0}', [s.lap]), style: t.x(17, color: t.accent)),
                Text(tr('Welcome back'), style: t.title(t.sheetInk)),
                const SizedBox(height: 6),
                Text(
                  tr('{0} days away · nothing to make up', [daysAway]),
                  style: t.sec(t.sheetInk2),
                ),
                const SizedBox(height: 20),
                Cta(
                  label: tr('Weigh in'),
                  onTap: () async {
                    Navigator.pop(ctx);
                    await ProgressScreen.logWeight(context, s);
                  },
                ),
                Center(
                  child: TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: Text(tr('Go to today'), style: t.sec(t.sheetInk2)),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );

List<String> get _weekdays => [
  tr('Monday'),
  tr('Tuesday'),
  tr('Wednesday'),
  tr('Thursday'),
  tr('Friday'),
  tr('Saturday'),
  tr('Sunday'),
];

/// A freeze covered [days] while they were away: say so, once, and what it kept.
Future<void> freezeSaved(BuildContext context, Store s, List<String> days) {
  final n = s.streak;
  final names = [for (final d in days) _weekdays[DateTime.parse(d).weekday - 1]];
  final next = 7 - n % 7;
  HapticFeedback.mediumImpact();
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    builder: (ctx) {
      final t = Daur.of(ctx);
      return SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Dau(mood: DauMood.cheer, size: 112),
              const SizedBox(height: 8),
              Text(
                tr('Your {0}-day streak is safe', [n]),
                style: t.title(t.sheetInk),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 6),
              Text(
                names.length == 1
                    ? tr('A freeze covered {0}.', [names.first])
                    : tr('{0} freezes covered {1}.', [names.length, names.join(tr(' and '))]),
                style: t.sec(t.sheetInk2),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 20),
              WeekRow(store: s, ahead: 0),
              const SizedBox(height: 20),
              Text(
                '${switch (s.freezes) {
                  0 => tr('No freezes left'),
                  1 => tr('1 freeze left'),
                  final f => tr('{0} freezes left', [f]),
                }}${s.freezes < 2 ? tr(' · {0} more {1} one', [next, next == 1 ? tr('day earns') : tr('days earn')]) : ''}',
                style: t.sec(t.sheetInk2),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              Cta(label: tr('Keep it going'), onTap: () => Navigator.pop(ctx)),
            ],
          ),
        ),
      );
    },
  );
}

/// A small icon + label fact inside a coach card.
class _Pill extends StatelessWidget {
  const _Pill(this.icon, this.label);
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    // no filled shape: a pill that looks like a button gets tapped
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Stat(icon, label, color: t.ink, size: 14),
    );
  }
}
