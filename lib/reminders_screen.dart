import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'l10n.dart';
import 'motion.dart' show reduceMotion;
import 'reminders.dart';
import 'store.dart';
import 'theme.dart';
import 'ui.dart';
import 'visuals.dart';
import 'widget_sync.dart';

/// Reminders (design: design/notifications.html, app-reminders): what nudges, when, on this phone only.
class RemindersScreen extends StatelessWidget {
  const RemindersScreen({super.key, required this.store});
  final Store store;

  static List<(IconData, String, String, String)> get _types => [
    (
      Icons.restaurant_outlined,
      'meals',
      tr('Meals'),
      tr('08:00 · 13:00 · 16:30 · 20:00, quiet once logged'),
    ),
    (
      Icons.water_drop_outlined,
      'water',
      tr('Water'),
      tr('11:00 · 14:30 · 18:00, with + glass'),
    ),
    (
      Icons.monitor_weight_outlined,
      'weigh',
      tr('Weigh-in'),
      tr('07:30, quiet once you have weighed'),
    ),
    (
      Icons.directions_walk_rounded,
      'walk',
      tr('Evening walk'),
      tr('21:15, only if you are short of steps'),
    ),
    (
      Icons.local_fire_department_outlined,
      'streak',
      tr('Streak'),
      tr('21:30, only if today isn\'t complete'),
    ),
    (
      Icons.hourglass_bottom_rounded,
      'fasting',
      tr('Fasting'),
      tr('Window opens, and 30 min before it closes'),
    ),
    (
      Icons.event_available_outlined,
      'checkins',
      tr('Check-ins'),
      tr('Sunday recap, day 28 pace, day 84, a nudge after 2 days away'),
    ),
  ];

  /// Turn reminders on, asking for notification permission right here (in context).
  /// [only] keeps it to the kinds the person was just asked about.
  static Future<bool> turnOn(BuildContext context, Store s, {Set<String>? only}) async {
    final ok = await Reminders.requestPermission();
    if (!ok) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text(tr('Notifications are off · allow them in Settings')),
          ),
        );
      }
      return false;
    }
    s.setReminders(true, only: only);
    HapticFeedback.mediumImpact();
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final s = store;
        final next = Reminders.plan(s, DateTime.now(), steps: WidgetSync.steps)
          ..sort((a, b) => a.when.compareTo(b.when));
        Widget toggle(
          IconData icon,
          String title,
          String sub,
          bool value,
          ValueChanged<bool> onChanged, {
          bool enabled = true,
        }) => MergeSemantics(
          child: AnimatedOpacity(
            duration: const Duration(milliseconds: 220),
            opacity: enabled ? 1 : .5,
            child: RowLine(
              icon: icon,
              color: value && enabled ? null : t.ink2,
              fill: value && enabled ? null : t.faint,
              title: title,
              sub: sub,
              onTap: enabled ? () => onChanged(!value) : null,
              trailing: Switch.adaptive(
                value: value,
                onChanged: enabled ? onChanged : null,
              ),
            ),
          ),
        );
        final first = next.firstOrNull;
        return Scaffold(
          body: SafeArea(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              children: [
                PageHeader(tr('Reminders')),
                const SizedBox(height: 16),
                // the main switch, and what it will say next
                Panel(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      toggle(
                        s.remindersOn
                            ? Icons.notifications_active_outlined
                            : Icons.notifications_off_outlined,
                        tr('Reminders'),
                        s.remindersOn
                            ? tr('On · quiet 22:00–07:00')
                            : tr('Off: Daur stays quiet'),
                        s.remindersOn,
                        (v) async {
                          v ? await turnOn(context, s) : s.setReminders(false);
                        },
                      ),
                      AnimatedSize(
                        duration: reduceMotion(context)
                            ? Duration.zero
                            : const Duration(milliseconds: 280),
                        curve: Curves.easeOutCubic,
                        alignment: Alignment.topCenter,
                        child: !s.remindersOn || first == null
                            ? const SizedBox(width: double.infinity)
                            : Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  12,
                                  4,
                                  12,
                                  12,
                                ),
                                child: Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.all(14),
                                  decoration: BoxDecoration(
                                    color: t.accentSoft,
                                    borderRadius: BorderRadius.circular(
                                      Daur.rInner,
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            _hm(first.when),
                                            style: t.x(22, color: t.accent),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            _dayWord(first.when).isEmpty
                                                ? tr('today')
                                                : tr('tomorrow'),
                                            style: t.meta(),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(width: 16),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              tr('Next: {0}', [first.title]),
                                              style: t.body(),
                                            ),
                                            Text(
                                              first.body,
                                              style: t.meta(),
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                      ),
                    ],
                  ),
                ),
                SectionHead(tr('What to remind you about')),
                RowGroup(
                  children: [
                    for (final (icon, key, title, sub) in _types)
                      toggle(
                        icon,
                        title,
                        sub,
                        s.reminderOn(key),
                        (v) => s.setReminderType(key, v),
                        enabled: s.remindersOn,
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                RowGroup(
                  children: [
                    toggle(
                      Icons.pause_rounded,
                      tr('Pause for today'),
                      tr('Back tomorrow at 07:30'),
                      s.pausedToday,
                      (v) => s.setPausedToday(v),
                      enabled: s.remindersOn,
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Text(
                  tr('Scheduled on this phone · no server'),
                  style: t.meta(),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  static String _hm(DateTime d) =>
      '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
  static String _dayWord(DateTime d) {
    final n = DateTime.now();
    return d.day == n.day ? '' : tr(' tomorrow');
  }
}
