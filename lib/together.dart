import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'l10n.dart';
import 'cloud.dart';
import 'coaching.dart';
import 'couple.dart';
import 'family.dart';
import 'friends.dart';
import 'store.dart';
import 'students.dart' show Progress;
import 'theme.dart';
import 'today.dart' show thousands;
import 'ui.dart';
import 'visuals.dart';

/// Together: everyone who shares the plan, live on one page: the people you help, your partner's
/// day beside yours, where you stand among friends, who has closed the day at home, and who
/// follows you. Each card opens its own page.
class TogetherScreen extends StatefulWidget {
  const TogetherScreen({super.key, required this.store});
  final Store store;
  @override
  State<TogetherScreen> createState() => _TogetherScreenState();
}

class _TogetherScreenState extends State<TogetherScreen> {
  // one live stream per board or person, kept while the page is open
  final _boards = <String, Stream<List<Map<String, dynamic>>>>{};
  final _people = <String, Stream<Progress?>>{};

  void _open(Widget page) =>
      Navigator.push(context, MaterialPageRoute(builder: (_) => page));

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context), c = Cloud.instance;
    return ListenableBuilder(
      listenable: Listenable.merge([widget.store, c]),
      builder: (context, _) {
        final s = widget.store;
        final partner = s.helping
            .where((h) => h['role'] == 'partner')
            .firstOrNull;
        return SafeArea(
          bottom: false,
          child: ListView(
            padding: EdgeInsets.fromLTRB(
              16,
              8,
              16,
              32 + MediaQuery.paddingOf(context).bottom,
            ),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 4, 4, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(tr('Together'), style: t.title()),
                    Text(tr('The people on this with you'), style: t.meta()),
                  ],
                ),
              ),
              if (!c.signedIn)
                Intro(
                  icon: Icons.group_outlined,
                  title: tr('Easier with someone'),
                  points: [
                    (
                      Icons.favorite_outline_rounded,
                      tr('Your partner\'s day beside yours'),
                    ),
                    (Icons.emoji_events_outlined, tr('A weekly race with friends')),
                    (Icons.groups_outlined, tr('Who has closed the day at home')),
                    (
                      Icons.sports_outlined,
                      tr('A trainer or your mother following your plan'),
                    ),
                  ],
                  actions: [
                    GoogleButton(
                      busy: c.busy,
                      onPressed: () => c.signInWithGoogle(),
                    ),
                  ],
                )
              else ...[
                if (s.role == 'trainer' ||
                    s.role == 'family' ||
                    s.helping.any((h) => h['role'] != 'partner'))
                  _helping(t, s),
                _head(tr('Partner')),
                partner == null
                    ? _invite(
                        Icons.favorite_outline_rounded,
                        tr('See each other\'s day'),
                        tr('Share a code with your partner'),
                        CoupleScreen(store: s),
                      )
                    : _partner(t, s, partner),
                _head(tr('Friends')),
                s.friendsId == null
                    ? _invite(
                        Icons.emoji_events_outlined,
                        tr('Race your friends'),
                        tr('Points for meals, water and steps'),
                        FriendsScreen(store: s),
                      )
                    : _friends(t, s),
                _head(tr('Family')),
                s.familyId == null
                    ? _invite(
                        Icons.groups_outlined,
                        tr('Close the day as a family'),
                        tr('See who has logged all four meals'),
                        FamilyScreen(store: s),
                      )
                    : _family(t, s),
                _head(tr('Coaches')),
                _invite(
                  Icons.sports_outlined,
                  s.inviteCodes.keys.any((r) => r != 'partner')
                      ? tr('Coaches and notes')
                      : tr('Get a trainer or diet helper'),
                  s.inviteCodes.keys.any((r) => r != 'partner')
                      ? tr('Who follows you, what they wrote')
                      : tr('They see your day and send notes'),
                  CoachesScreen(store: s),
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _head(String name) => SectionHead(name);

  Widget _invite(IconData icon, String title, String sub, Widget page) =>
      RowGroup(
        children: [
          RowLine(icon: icon, title: title, sub: sub, onTap: () => _open(page)),
        ],
      );

  /// Trainers and family helpers: the people who count on them come before anything else.
  Widget _helping(Daur t, Store s) {
    final trainer = s.role == 'trainer';
    final n = trainer && s.studentsTotal > 0
        ? s.studentsTotal
        : s.helping.where((h) => h['role'] != 'partner').length;
    return Panel(
      tint: t.accentSoft,
      onTap: () => _open(PeopleScreen(store: s)),
      child: Row(
        children: [
          IconDisc(
            trainer ? Icons.groups_rounded : Icons.volunteer_activism_outlined,
            size: 52,
            fill: t.card,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  trainer ? tr('Your students') : tr('People you help'),
                  style: t.head(),
                ),
                Text(
                  n == 0
                      ? tr('Add the first with their code')
                      : trainer && s.studentsNeed > 0
                      ? tr('{0} of {1} need a look', [s.studentsNeed, n])
                      : '$n ${n == 1 ? tr('person') : tr('people')}',
                  style: t.sec(t.ink),
                ),
              ],
            ),
          ),
          Icon(Icons.chevron_right_rounded, color: t.ink2),
        ],
      ),
    );
  }

  /// The two days side by side: a ring of meals round each face, and what's eaten under it.
  Widget _partner(Daur t, Store s, Map<String, String> partner) {
    final owner = partner['owner']!, name = partner['name']!.split(' ').first;
    Widget side(String who, bool me, int meals, String line) => Expanded(
      child: Column(
        children: [
          Avatar(who, size: 72, ring: meals / 4, me: me),
          const SizedBox(height: 8),
          Text(me ? tr('You') : who, style: t.body(), maxLines: 1),
          Text(line, style: t.meta(), textAlign: TextAlign.center),
        ],
      ),
    );
    return StreamBuilder<Progress?>(
      stream: _people.putIfAbsent(
        owner,
        () => Cloud.instance.progress(owner, partner: true),
      ),
      builder: (context, snap) {
        final d = snap.data?.data;
        final today = d?['day'] == s.today;
        final eaten = today
            ? [
                for (final m in d!['meals'] as List? ?? const [])
                  if ((m as Map)['status'] == 'done') m,
              ].length
            : 0;
        String line(int n) => n == 4 ? tr('All meals in') : tr('{0} of 4 meals', [n]);
        return Panel(
          onTap: () => _open(CoupleScreen(store: s)),
          child: Row(
            children: [
              side(
                Cloud.instance.user?.displayName ?? tr('You'),
                true,
                s.legsDone,
                line(s.legsDone),
              ),
              side(
                name,
                false,
                eaten,
                d == null
                    ? tr('Waiting for their day')
                    : !today
                    ? tr('Not opened today')
                    : line(eaten),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _board(
    String code,
    Widget Function(List<Map<String, dynamic>> rows) show,
  ) => StreamBuilder<List<Map<String, dynamic>>>(
    stream: _boards.putIfAbsent(code, () => Cloud.instance.board(code)),
    builder: (context, snap) {
      if (snap.hasError && snap.connectionState != ConnectionState.waiting) {
        return Trouble(
          what: tr('the board'),
          small: true,
          onRetry: () => setState(() => _boards.remove(code)),
        );
      }
      return snap.hasData
          ? show(snap.data!)
          : const Panel(child: SizedBox(height: 64));
    },
  );

  /// Your place this week and the three around the top.
  Widget _friends(Daur t, Store s) => _board(s.friendsId!, (rows) {
    final week = raceWeekStart(s.today), me = Cloud.instance.user?.uid;
    int pts(Map r) =>
        r['week'] == week ? (r['points'] as num? ?? 0).toInt() : 0;
    final ranked = [...rows]..sort((a, b) => pts(b).compareTo(pts(a)));
    final place = ranked.indexWhere((r) => r['uid'] == me);
    // the top three, or the top two and you
    final shown = {
      0,
      1,
      if (place > 2) place else 2,
    }.where((i) => i < ranked.length);
    final top = math.max(1, ranked.isEmpty ? 1 : pts(ranked.first));
    return Panel(
      onTap: () => _open(FriendsScreen(store: s)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            ranked.length < 2
                ? tr('Share the code to start the race')
                : place < 0
                ? tr('This week\'s race')
                : place == 0
                ? tr('You\'re leading this week')
                : tr('You\'re {0} of {1}', [_nth(place + 1), ranked.length]),
            style: t.body(),
          ),
          for (final i in shown)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Row(
                children: [
                  SizedBox(
                    width: 24,
                    child: Text('${i + 1}', style: t.x(16, color: t.ink2)),
                  ),
                  Expanded(
                    flex: 2,
                    child: Text(
                      ranked[i]['uid'] == me
                          ? tr('You')
                          : (ranked[i]['name'] as String? ?? '')
                                .split(' ')
                                .first,
                      style: t
                          .sec(t.ink)
                          .copyWith(
                            fontWeight: ranked[i]['uid'] == me
                                ? FontWeight.w700
                                : FontWeight.w500,
                          ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Expanded(flex: 3, child: Meter(frac: pts(ranked[i]) / top)),
                  SizedBox(
                    width: 58,
                    child: Text(
                      thousands(pts(ranked[i])),
                      style: t.x(15),
                      textAlign: TextAlign.end,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  });

  static String _nth(int n) => switch (n) {
    1 => tr('1st'),
    2 => tr('2nd'),
    3 => tr('3rd'),
    _ => tr('{0}th', [n]),
  };

  /// Everyone at home with a ring as full as their day.
  Widget _family(Daur t, Store s) => _board(s.familyId!, (rows) {
    final me = Cloud.instance.user?.uid;
    int legs(Map r) =>
        r['day'] == s.today ? (r['legs'] as num? ?? 0).toInt() : 0;
    final closed = rows.where((r) => legs(r) >= 4).length;
    return Panel(
      onTap: () => _open(FamilyScreen(store: s)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            rows.length < 2
                ? tr('Share the code with your family')
                : closed == rows.length
                ? tr('Everyone has closed the day')
                : tr('{0} of {1} have closed the day', [closed, rows.length]),
            style: t.body(),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 14,
            runSpacing: 12,
            children: [
              for (final r in rows)
                SizedBox(
                  width: 60,
                  child: Column(
                    children: [
                      Avatar(
                        r['name'] as String? ?? '',
                        size: 54,
                        ring: legs(r) / 4,
                        me: r['uid'] == me,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        r['uid'] == me
                            ? tr('You')
                            : (r['name'] as String? ?? '').split(' ').first,
                        style: t.meta(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  });
}
