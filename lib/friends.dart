import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import 'l10n.dart';
import 'activity_anim.dart';
import 'cloud.dart';
import 'store.dart';
import 'theme.dart';
import 'today.dart' show Cta, thousands;
import 'ui.dart';
import 'water_walk.dart' show litres;
import 'visuals.dart';

/// Together → Friends: a board of up to 20 friends and this week's leaderboard. Points are the couple
/// race's (up to 300 a day for meals, water and steps, each against your own targets), so a small
/// eater and a big one race fairly. The week runs Saturday to Friday.
class FriendsScreen extends StatefulWidget {
  const FriendsScreen({super.key, required this.store});
  final Store store;
  @override
  State<FriendsScreen> createState() => _FriendsScreenState();
}

class _FriendsScreenState extends State<FriendsScreen> {
  final _code = TextEditingController();
  bool _busy = false;
  String? _error;
  String _by = 'points'; // which leaderboard

  Future<void> _run(Future<String?> Function() f) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final e = await f();
    if (mounted) {
      setState(() {
        _busy = false;
        _error = e;
      });
    }
  }

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    final c = Cloud.instance;
    return ListenableBuilder(
      listenable: Listenable.merge([widget.store, c]),
      builder: (context, _) {
        final s = widget.store, code = s.friendsId;
        return Scaffold(
          body: SafeArea(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              children: [
                PageHeader(tr('Friends'), sub: tr('This week\'s leaderboard')),
                const SizedBox(height: 16),
                if (!c.signedIn || code == null) ...[
                  SlideIn(
                    i: 0,
                    after: Duration.zero,
                    child: Intro(
                      icon: Icons.emoji_events_outlined,
                      title: tr('Race your friends every week'),
                      points: [
                        (
                          Icons.restaurant_outlined,
                          tr('Points for meals, water and steps'),
                        ),
                        (
                          Icons.balance_rounded,
                          tr('Each against your own targets, so it\'s fair'),
                        ),
                        (
                          Icons.lock_outline_rounded,
                          tr('Only people with the code see the board'),
                        ),
                      ],
                      actions: [
                        if (!c.signedIn)
                          GoogleButton(
                            busy: c.busy,
                            onPressed: () => c.signInWithGoogle(),
                          )
                        else
                          Cta(
                            label: tr('Start a friends group'),
                            onTap: _busy
                                ? null
                                : () => _run(() => c.createBoard('friends')),
                          ),
                      ],
                    ),
                  ),
                  if (c.signedIn) ...[
                    SectionHead(tr('Or join one')),
                    CodeEntry(
                      controller: _code,
                      busy: _busy,
                      onJoin: () =>
                          _run(() => c.joinBoard('friends', _code.text)),
                    ),
                  ],
                ] else ...[
                  _Metrics(by: _by, onPick: (key) => setState(() => _by = key)),
                  const SizedBox(height: 12),
                  StreamBuilder<List<Map<String, dynamic>>>(
                    stream: c.board(code),
                    builder: (context, snap) {
                      final invite = CodeBlock(
                        label: tr('Group code'),
                        code: code,
                        share:
                            tr('Race me on Daur this week: install it, open Together → Friends and enter {0}', [code]),
                      );
                      // nobody to race yet: the code is the thing to use
                      final alone = snap.hasData && snap.data!.length < 2;
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (alone) ...[invite, const SizedBox(height: 10)],
                          // asking again keeps the old error until the answer comes
                          if (snap.hasError &&
                              snap.connectionState != ConnectionState.waiting)
                            Trouble(
                              what: tr('the board'),
                              onRetry: () => setState(() {}),
                            )
                          else if (!snap.hasData)
                            const Panel(
                              padding: EdgeInsets.all(48),
                              child: Center(
                                child: CircularProgressIndicator.adaptive(),
                              ),
                            )
                          else
                            // a new category raises the podium again
                            Leaderboard(
                              key: ValueKey(_by),
                              rows: snap.data!,
                              me: c.user?.uid,
                              today: s.today,
                              by: _by,
                            ),
                          if (!alone) ...[
                            SectionHead(tr('Add a friend')),
                            invite,
                          ],
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 16),
                  TextButton(
                    onPressed: () => c.leaveBoard('friends'),
                    child: Text(tr('Leave this group'), style: t.sec(t.ink)),
                  ),
                ],
                if (_error != null) ErrorNote(_error!),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// What to rank by, as a row of pills that scrolls.
class _Metrics extends StatelessWidget {
  const _Metrics({required this.by, required this.onPick});
  final String by;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      clipBehavior: Clip.none,
      child: Row(
        children: [
          for (final (key, label, icon, _, _) in boards)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(
                avatar: Icon(
                  icon,
                  size: 18,
                  color: key == by ? t.onAccent : t.ink2,
                ),
                label: Text(
                  label,
                  style: t
                      .sec(key == by ? t.onAccent : t.ink)
                      .copyWith(fontWeight: FontWeight.w600),
                ),
                selected: key == by,
                showCheckmark: false,
                selectedColor: t.accent,
                backgroundColor: t.card,
                side: BorderSide(color: key == by ? t.accent : t.rule),
                shape: const StadiumBorder(),
                onSelected: (_) {
                  HapticFeedback.selectionClick();
                  onPick(key);
                },
              ),
            ),
        ],
      ),
    );
  }
}

/// A person: their photo (or first letter), with their day as a ring round it when [ring] is set.
/// Shared by Friends, Family, Couple and the partner's day.
class Face extends StatelessWidget {
  const Face({
    super.key,
    required this.name,
    this.photo,
    this.size = 44,
    this.ring,
    this.stroke = 3,
    this.color,
    this.fill,
  });
  final String name;
  final String? photo;
  final double size, stroke;
  final double? ring; // 0..1
  final Color? color, fill; // the ring; the disc behind a letter

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    final n = name.trim();
    final inner = ring == null ? size : size - stroke * 4;
    final face = CircleAvatar(
      radius: inner / 2,
      backgroundColor: fill ?? t.accentSoft,
      foregroundImage: photo == null ? null : NetworkImage(photo!),
      child: Text(
        n.isEmpty ? '?' : String.fromCharCode(n.runes.first).toUpperCase(),
        textScaler: TextScaler.noScaling,
        style: t.x(inner * .4, color: t.accent),
      ),
    );
    return ExcludeSemantics(
      child: SizedBox.square(
        dimension: size,
        child: ring == null
            ? face
            : SpringValue(
                value: ring!.clamp(0, 1).toDouble(),
                delay: const Duration(milliseconds: 150),
                builder: (context, v) => CustomPaint(
                  painter: RingPainter(v, t, stroke: stroke, color: color),
                  child: Center(child: face),
                ),
              ),
      ),
    );
  }
}

/// A code to pass on: big on a green tint (tap to copy), with Copy and Share under it.
class CodeBlock extends StatelessWidget {
  const CodeBlock({
    super.key,
    required this.label,
    required this.code,
    required this.share,
    this.note,
    this.more,
  });
  final String label, code, share; // share: the message that goes out
  final String? note;
  final Widget? more; // a ⋯ menu beside the label

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    void copy() {
      Clipboard.setData(ClipboardData(text: code));
      HapticFeedback.selectionClick();
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(tr('Code copied'))));
    }

    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text(label, style: t.body())),
              ?more,
            ],
          ),
          const SizedBox(height: 10),
          Semantics(
            button: true,
            label: tr('{0} {1}. Copy', [label, code.split('').join(' ')]),
            excludeSemantics: true,
            child: Material(
              color: t.accentSoft,
              borderRadius: BorderRadius.circular(Daur.rInner),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: copy,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 18,
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      code,
                      style: t
                          .x(32, color: t.accent, weight: FontWeight.w800)
                          .copyWith(letterSpacing: 4),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _button(
                  t,
                  Icons.copy_rounded,
                  tr('Copy'),
                  tr('Copy'),
                  copy,
                  main: false,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _button(
                  t,
                  Icons.ios_share_rounded,
                  tr('Share'),
                  tr('Share the code'),
                  () => SharePlus.instance.share(ShareParams(text: share)),
                  main: true,
                ),
              ),
            ],
          ),
          if (note != null) ...[
            const SizedBox(height: 10),
            Text(note!, style: t.meta(), textAlign: TextAlign.center),
          ],
        ],
      ),
    );
  }

  static Widget _button(
    Daur t,
    IconData icon,
    String label,
    String tooltip,
    VoidCallback onTap, {
    required bool main,
  }) => Tooltip(
    message: tooltip,
    child: Press(
      child: FilledButton.icon(
        onPressed: onTap,
        icon: Icon(icon, size: 20),
        label: Text(label),
        style: FilledButton.styleFrom(
          backgroundColor: main ? t.accent : t.accentSoft,
          foregroundColor: main ? t.onAccent : t.accent,
          minimumSize: const Size.fromHeight(48),
          textStyle: t.body(),
        ),
      ),
    ),
  );
}

/// Typing someone else's code: one field with Join inside the same card.
class CodeEntry extends StatelessWidget {
  const CodeEntry({
    super.key,
    required this.controller,
    required this.busy,
    required this.onJoin,
    this.hint = 'CODE',
  });
  final TextEditingController controller;
  final bool busy;
  final VoidCallback onJoin;
  final String hint;

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    return Panel(
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: controller,
              textCapitalization: TextCapitalization.characters,
              autocorrect: false,
              enableSuggestions: false,
              style: t.x(20).copyWith(letterSpacing: 2),
              cursorColor: t.accent,
              onSubmitted: busy ? null : (_) => onJoin(),
              decoration: InputDecoration(
                hintText: tr(hint),
                hintStyle: t.x(18, color: t.ink2, weight: FontWeight.w600),
                filled: true,
                fillColor: t.ground,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(Daur.rInner),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Press(
            enabled: !busy,
            child: FilledButton(
              onPressed: busy ? null : onJoin,
              style: FilledButton.styleFrom(
                backgroundColor: t.accentSoft,
                foregroundColor: t.accent,
                minimumSize: const Size(0, 50),
                textStyle: t.body(),
              ),
              child: Text(tr('Join')),
            ),
          ),
        ],
      ),
    );
  }
}

/// Something went wrong with a code: said in clay, right under what was tapped.
class ErrorNote extends StatelessWidget {
  const ErrorNote(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Semantics(
        liveRegion: true,
        child: Panel(
          tint: t.alertSoft,
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          child: Row(
            children: [
              Icon(Icons.error_outline_rounded, size: 20, color: t.alert),
              const SizedBox(width: 10),
              Expanded(child: Text(text, style: t.sec(t.ink))),
            ],
          ),
        ),
      ),
    );
  }
}

/// What the leaderboard can rank by: (row field, chip, icon, how a value reads, what it counts).
List<(String, String, IconData, String Function(int), String)> get boards => [
  (
    'points',
    tr('Overall'),
    Icons.emoji_events_outlined,
    _plain,
    tr('Up to 300 a day: 100 each for meals, water and steps, against your own targets'),
  ),
  (
    'steps',
    tr('Steps'),
    Icons.directions_walk_rounded,
    _plain,
    tr('Steps walked this week'),
  ),
  (
    'lifted',
    tr('Lifted'),
    Icons.fitness_center_rounded,
    _kg,
    tr('kg × reps over every set logged this week'),
  ),
  (
    'full',
    tr('Consistency'),
    Icons.event_available_rounded,
    _days,
    tr('Days with all four meals logged this week'),
  ),
  (
    'water',
    tr('Water'),
    Icons.water_drop_outlined,
    _litres,
    tr('Water drunk this week'),
  ),
  (
    'extra',
    tr('Extra kcal'),
    Icons.local_fire_department_outlined,
    _kcal,
    tr('kcal eaten over each one\'s own target this week · Burn shows how to walk it off'),
  ),
];

String _plain(int n) => thousands(n);
String _kg(int n) => tr('{0} kg', [thousands(n)]);
String _days(int n) => '$n ${n == 1 ? tr('day') : tr('days')}';
String _litres(int n) => tr('{0} L', [litres(n)]);
String _kcal(int n) => tr('{0}{1} kcal', [n > 0 ? '+' : '', thousands(n)]);

/// This week's ranking by one of [boards], on one card: the top three on a podium that rises in,
/// everyone else under it with a bar against the leader. A longer streak breaks a tie.
class Leaderboard extends StatelessWidget {
  const Leaderboard({
    super.key,
    required this.rows,
    required this.me,
    required this.today,
    this.by = 'points',
  });
  final List<Map<String, dynamic>>
  rows; // board rows: name, photoUrl, week, streak, legs, day, and the counts
  final String? me;
  final String today;
  final String by; // a field of [boards]

  /// Steps typed in by hand this week, on a board where steps count: marked ✎.
  bool typed(Map r) =>
      (by == 'steps' || by == 'points') &&
      r['typed'] == true &&
      r['week'] == raceWeekStart(today);

  /// What counts: this race week's only (a row from last week is 0 until they open Daur).
  int value(Map r) =>
      r['week'] == raceWeekStart(today) ? (r[by] as num? ?? 0).toInt() : 0;

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    final ranked = [...rows]
      ..sort((a, b) {
        final p = value(b).compareTo(value(a));
        return p != 0
            ? p
            : (b['streak'] as num? ?? 0).compareTo(a['streak'] as num? ?? 0);
      });
    final day =
        DateTime.parse(today)
            .difference(DateTime.parse(raceWeekStart(today)))
            .inDays +
        1;
    final top = math.max(1, ranked.isEmpty ? 1 : value(ranked.first));
    final (_, _, _, format, counts) = boards.firstWhere((b) => b.$1 == by);
    final mine = ranked.indexWhere((r) => r['uid'] == me);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Panel(
          padding: const EdgeInsets.fromLTRB(12, 14, 12, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        day >= 7
                            ? tr('Last day · resets tomorrow')
                            : tr('Day {0} of 7 · resets Saturday', [day]),
                        style: t.meta(),
                      ),
                    ),
                    if (mine >= 0) ...[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: ShapeDecoration(
                          color: t.accentSoft,
                          shape: const StadiumBorder(),
                        ),
                        child: Text(
                          tr('You\'re {0}', [_ordinal(mine + 1)]),
                          style: t
                              .meta(t.accent)
                              .copyWith(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 12),
              _Podium(
                top3: ranked.take(3).toList(),
                value: value,
                format: format,
                typed: typed,
                me: me,
                // most extra kcal gets a flame, not a trophy
                crownIcon: by == 'extra'
                    ? Icons.local_fire_department_rounded
                    : Icons.emoji_events_rounded,
              ),
              if (ranked.length > 3) const SizedBox(height: 10),
              for (final (i, r) in ranked.indexed.skip(3))
                SlideIn(
                  i: i - 3,
                  after: const Duration(milliseconds: 700),
                  child: _RankRow(
                    rank: i + 1,
                    row: r,
                    value: value(r),
                    text: format(value(r)),
                    typed: typed(r),
                    top: top,
                    me: r['uid'] == me,
                    today: today,
                  ),
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 10, 4, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(counts, style: t.meta()),
              if (ranked.any(typed))
                Text(
                  tr('✎ some steps typed in by hand, not from Health'),
                  style: t.meta(),
                ),
            ],
          ),
        ),
      ],
    );
  }

  static String _ordinal(int n) => bn
      ? tr('{0}th', [n])
      : '$n${n % 100 >= 11 && n % 100 <= 13 ? 'th' : switch (n % 10) {
              1 => 'st',
              2 => 'nd',
              3 => 'rd',
              _ => 'th',
            }}';
}

/// Second, first, third: the blocks grow up to the faces, third place first and the leader last,
/// whose trophy then springs in. Your own block is tinted green.
class _Podium extends StatelessWidget {
  const _Podium({
    required this.top3,
    required this.value,
    required this.format,
    required this.typed,
    required this.me,
    required this.crownIcon,
  });
  final List<Map<String, dynamic>> top3;
  final int Function(Map) value;
  final String Function(int) format;
  final bool Function(Map) typed;
  final IconData crownIcon; // over the leader
  final String? me;

  @override
  Widget build(BuildContext context) {
    if (top3.isEmpty) return const SizedBox.shrink();
    // place → (index in top3, block height, when it rises)
    const places = [(1, 84.0, 200), (0, 112.0, 380), (2, 64.0, 40)];
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (final (i, h, delay) in places)
          Expanded(
            child: i >= top3.length
                ? const SizedBox.shrink()
                : Play(
                    delay: Duration(milliseconds: delay),
                    duration: const Duration(milliseconds: 1100),
                    curve: Curves.linear,
                    builder: (context, v, _) => _place(context, i, h, v),
                  ),
          ),
      ],
    );
  }

  Widget _place(BuildContext context, int i, double h, double v) {
    final t = Daur.of(context);
    final r = top3[i];
    final rise = Curves.easeOutCubic.transform((v / .6).clamp(0, 1));
    final land = Curves.easeOutBack.transform(((v - .15) / .5).clamp(0, 1));
    final crown = Curves.elasticOut.transform(((v - .6) / .4).clamp(0, 1));
    final name = (r['name'] as String? ?? '').split(' ').first;
    final first = i == 0, mine = r['uid'] == me;
    final streak = (r['streak'] as num? ?? 0).toInt();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (first)
            Transform.scale(
              scale: crown,
              child: Icon(crownIcon, color: t.accent, size: 28),
            ),
          const SizedBox(height: 2),
          Opacity(
            opacity: land.clamp(0, 1),
            child: Transform.translate(
              offset: Offset(0, 24 * (1 - land)),
              child: Face(
                name: name,
                photo: r['photoUrl'] as String?,
                size: first ? 68 : 54,
                ring: 1,
                color: first ? t.accent : t.outline,
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            mine ? tr('You') : name,
            style: t.body(color: mine ? t.accent : t.ink),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              '${format((value(r) * rise).round())}${typed(r) ? ' ✎' : ''}',
              style: t.x(15, color: t.ink2),
              maxLines: 1,
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: MediaQuery.textScalerOf(context).scale(h),
            width: double.infinity,
            child: Stack(
              alignment: Alignment.topCenter,
              children: [
                Positioned.fill(
                  child: Transform.scale(
                    scaleY: rise,
                    alignment: Alignment.bottomCenter,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: mine ? t.accentSoft : t.faint,
                        borderRadius: BorderRadius.circular(Daur.rInner),
                      ),
                    ),
                  ),
                ),
                Opacity(
                  opacity: ((rise - .6) / .4).clamp(0, 1).toDouble(),
                  child: Padding(
                    padding: const EdgeInsets.only(top: 9),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '${i + 1}',
                          style: t.x(
                            first ? 30 : 24,
                            weight: FontWeight.w800,
                            color: first ? t.accent : t.ink,
                          ),
                        ),
                        const SizedBox(height: 4),
                        _Flame(streak),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A streak, small: the flame is green while it's alive.
class _Flame extends StatelessWidget {
  const _Flame(this.streak);
  final int streak;

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    return Semantics(
      label: tr('{0} day streak', [streak]),
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.local_fire_department_rounded,
            size: 15,
            color: streak > 0 ? t.accent : t.outline,
          ),
          const SizedBox(width: 2),
          Text('$streak', style: t.meta()),
        ],
      ),
    );
  }
}

/// Fourth place on: rank, face with today's meals as its ring, name, a bar against the leader,
/// the value and the streak. Your own row sits on green.
class _RankRow extends StatelessWidget {
  const _RankRow({
    required this.rank,
    required this.row,
    required this.value,
    required this.text,
    required this.typed,
    required this.top,
    required this.me,
    required this.today,
  });
  final int rank, value, top;
  final String text;
  final bool typed; // steps typed in by hand
  final Map<String, dynamic> row;
  final bool me;
  final String today;

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    final name = row['name'] as String? ?? '';
    final streak = (row['streak'] as num? ?? 0).toInt();
    final legs = row['day'] == today ? (row['legs'] as num? ?? 0).toInt() : 0;
    return Container(
      margin: const EdgeInsets.only(top: 2),
      padding: const EdgeInsets.fromLTRB(4, 9, 10, 9),
      decoration: BoxDecoration(
        color: me ? t.accentSoft : null,
        borderRadius: BorderRadius.circular(Daur.rInner),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 28,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text('$rank', style: t.x(16, color: t.ink2)),
            ),
          ),
          const SizedBox(width: 4),
          Semantics(
            label: tr('{0} of 4 meals today', [legs]),
            child: Face(
              name: name,
              photo: row['photoUrl'] as String?,
              size: 42,
              stroke: 2.5,
              ring: legs / 4,
              fill: me ? t.card : null,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        me ? tr('{0} (you)', [name]) : name,
                        style: t.body(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(typed ? '$text ✎' : text, style: t.x(15)),
                  ],
                ),
                const SizedBox(height: 7),
                Row(
                  children: [
                    Expanded(
                      child: Meter(
                        frac: value / top,
                        height: 7,
                        delay: const Duration(milliseconds: 700),
                        color: me ? t.accent : t.accent.withValues(alpha: .5),
                      ),
                    ),
                    const SizedBox(width: 10),
                    _Flame(streak),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
