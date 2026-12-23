import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import 'l10n.dart';
import 'diet.dart';
import 'activity_anim.dart';
import 'adaptive.dart';
import 'cloud.dart';
import 'diet_chart.dart';
import 'gym.dart' show dayIcon, planText;
import 'ma_page.dart';
import 'partner_day.dart';
import 'students.dart';
import 'plan.dart' show Meal;
import 'store.dart';
import 'theme.dart';
import 'today.dart' show Cta, niceDate, thousands;
import 'ui.dart';
import 'visuals.dart';
import 'water_walk.dart' show litres;
import 'workout_editor.dart';

// Helpers follow someone's plan: a diet helper (a mother) and a trainer. The owner invites with a
// code per role; helpers see a live summary (cloud.dart coachSummary) and leave notes both ways.

List<String> get goalWords => [tr('losing'), tr('keeping'), tr('gaining')];

Map<String, String> get roleNames => {
  'diet': tr('Diet helper'),
  'trainer': tr('Trainer'),
  'partner': tr('Partner'),
  'owner': tr('You'),
};

String ago(DateTime? t) {
  if (t == null) return '';
  final d = DateTime.now().difference(t);
  if (d.inMinutes < 1) return tr('just now');
  if (d.inMinutes < 60) return tr('{0} min ago', [d.inMinutes]);
  if (d.inHours < 24) return tr('{0} h ago', [d.inHours]);
  return tr('{0} d ago', [d.inDays]);
}

/// A name that has to share its line with a heading.
String _short(String name) =>
    name.characters.length > 22 ? '${name.characters.take(21)}…' : name;

/// Someone's photo (or first letter) in a circle; [ring] draws their day round it.
class PersonFace extends StatelessWidget {
  const PersonFace(
    this.name, {
    super.key,
    this.photo,
    this.size = 44,
    this.ring,
  });
  final String name;
  final String? photo;
  final double size;
  final double? ring; // 0..1

  @override
  Widget build(BuildContext context) {
    final url = photo;
    if (url == null) return Avatar(name, size: size, ring: ring);
    final inner = ring == null ? size : size - 10;
    final face = CircleAvatar(
      radius: inner / 2,
      backgroundColor: Colors.transparent,
      foregroundImage: NetworkImage(url),
      child: Avatar(name, size: inner),
    );
    return ExcludeSemantics(
      child: ring == null
          ? face
          : Ring(frac: ring!, size: size, stroke: 3, child: face),
    );
  }
}

/// A full-width button in soft green: worth a tap, but not the one thing to do on the page.
class SoftButton extends StatelessWidget {
  const SoftButton({
    super.key,
    required this.label,
    required this.onTap,
    this.icon,
    this.trailing,
    this.fontSize = 16,
    this.height = 52,
  });
  final String label;
  final String? trailing;
  final IconData? icon;
  final VoidCallback? onTap;
  final double fontSize, height;

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    return Press(
      enabled: onTap != null,
      child: TextButton(
        onPressed: onTap,
        style: TextButton.styleFrom(
          backgroundColor: t.accentSoft,
          foregroundColor: t.accent,
          minimumSize: Size.fromHeight(height),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(Daur.rInner + 4),
          ),
        ),
        child: Row(
          mainAxisAlignment: trailing == null
              ? MainAxisAlignment.center
              : MainAxisAlignment.start,
          children: [
            if (icon != null) ...[
              Icon(icon, size: fontSize + 6),
              const SizedBox(width: 10),
            ],
            Flexible(
              fit: trailing == null ? FlexFit.loose : FlexFit.tight,
              child: Text(
                label,
                style: t
                    .body(color: t.accent, weight: FontWeight.w700)
                    .copyWith(fontSize: fontSize),
              ),
            ),
            if (trailing != null) ...[
              const SizedBox(width: 8),
              Text(trailing!, style: t.meta(t.accent)),
            ],
          ],
        ),
      ),
    );
  }
}

/// Why someone needs a look, in a small tag; clay only when they are over their target.
class ReasonTag extends StatelessWidget {
  const ReasonTag(this.text, {super.key, this.over = false});
  final String text;
  final bool over;

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: over ? t.alertSoft : t.faint,
        borderRadius: BorderRadius.circular(99),
      ),
      child: Text(
        text,
        style: t
            .meta(over ? t.alert : t.ink)
            .copyWith(fontWeight: FontWeight.w600),
      ),
    );
  }
}

/// Together → Coaches: invite a diet helper or a trainer, see who follows, notes; or help someone.
class CoachesScreen extends StatefulWidget {
  const CoachesScreen({super.key, required this.store});
  final Store store;
  @override
  State<CoachesScreen> createState() => _CoachesScreenState();
}

class _CoachesScreenState extends State<CoachesScreen> {
  String? _inviteError, _joinError;
  bool _busy = false;

  /// Codes already out when the page opened: the people and their notes come first, the codes after.
  /// Decided once, so a card never jumps away just as its code is made.
  late final bool _peopleFirst = widget.store.inviteCodes.isNotEmpty;

  Future<void> _run(Future<String?> Function() f, {bool join = false}) async {
    setState(() {
      _busy = true;
      _inviteError = _joinError = null;
    });
    final e = await f();
    if (mounted) {
      setState(() {
        _busy = false;
        join ? _joinError = e : _inviteError = e;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    final c = Cloud.instance;
    return ListenableBuilder(
      listenable: Listenable.merge([widget.store, c]),
      builder: (context, _) {
        final s = widget.store;
        final invites = [
          SectionHead(_peopleFirst ? tr('Invite codes') : tr('Invite someone')),
          for (final (i, (role, icon, sees)) in [
            ('diet', Icons.restaurant_rounded, tr('Meals, kcal, water, weight')),
            (
              'trainer',
              Icons.fitness_center_rounded,
              tr('All that, plus gym and strength'),
            ),
          ].indexed)
            SlideIn(
              key: ValueKey(role),
              i: i,
              after: Duration.zero,
              child: InviteCard(
                role: role,
                icon: icon,
                sees: sees,
                code: s.inviteCodes[role],
                busy: _busy,
                onMake: () => _run(() => c.createInvite(role)),
                onRevoke: () => c.revokeInvite(role),
              ),
            ),
          if (_inviteError != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Text(_inviteError!, style: t.sec(t.alert)),
            ),
        ];
        final people = [
          if (s.inviteCodes.isNotEmpty) ...[
            SectionHead(tr('Following you')),
            _Followers(stream: c.helpers()),
            SectionHead(tr('Notes')),
            NotesThread(owner: c.user?.uid ?? '', role: 'owner', store: s),
          ],
        ];
        return Scaffold(
          body: SafeArea(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              children: [
                PageHeader(tr('Coaches'), sub: tr('People who follow your plan')),
                if (!c.signedIn) ...[
                  const SizedBox(height: 16),
                  Intro(
                    icon: Icons.family_restroom_rounded,
                    title: tr('Someone in your corner'),
                    sub: tr('Your mother, your trainer: they see your day, you get their notes'),
                    points: [
                      (
                        Icons.restaurant_rounded,
                        tr('A diet helper sees meals, water and weight'),
                      ),
                      (
                        Icons.fitness_center_rounded,
                        tr('A trainer sees the gym too, and can write your workout'),
                      ),
                      (
                        Icons.lock_outline_rounded,
                        tr('Only people with your code, until you stop it'),
                      ),
                    ],
                    actions: [
                      GoogleButton(
                        busy: c.busy,
                        onPressed: () => c.signInWithGoogle(),
                      ),
                    ],
                  ),
                ] else ...[
                  if (_peopleFirst) ...[
                    ...people,
                    ...invites,
                  ] else ...[
                    ...invites,
                    ...people,
                  ],
                  SectionHead(tr('Helping someone?')),
                  _HelpedList(store: s),
                  _JoinRow(
                    busy: _busy,
                    error: _joinError,
                    onJoin: (code) =>
                        _run(() => c.joinAsHelper(code), join: true),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Who follows this plan: their role, what that lets them see, and since when.
class _Followers extends StatelessWidget {
  const _Followers({required this.stream});
  final Stream<List<Map<String, dynamic>>> stream;

  static Map<String, String> get _sees => {
    'diet': tr('Sees meals, water and weight'),
    'trainer': tr('Sees everything, gym too'),
    'partner': tr('Sees what you share in Couple'),
  };

  @override
  Widget build(
    BuildContext context,
  ) => StreamBuilder<List<Map<String, dynamic>>>(
    stream: stream,
    builder: (context, snap) {
      final t = Daur.of(context);
      final rows = snap.data ?? const [];
      if (rows.isEmpty) {
        return Panel(
          child: Row(
            children: [
              const IconDisc(Icons.person_add_alt_rounded, size: 40),
              const SizedBox(width: 14),
              Expanded(
                child: Text(tr('No one yet · share a code'), style: t.sec()),
              ),
            ],
          ),
        );
      }
      return RowGroup(
        children: [
          for (final (i, h) in rows.indexed)
            SlideIn(
              key: ValueKey(h['uid']),
              i: i,
              after: Duration.zero,
              child: RowLine(
                leading: PersonFace(
                  h['name'] as String? ?? '',
                  photo: h['photoUrl'] as String?,
                  size: 40,
                ),
                title: h['name'] as String? ?? '',
                sub: [
                  [
                    roleNames[h['role']] ?? '',
                    if (h['joinedAt'] != null)
                      tr('joined {0}', [ago((h['joinedAt'] as dynamic)?.toDate() as DateTime?)]),
                  ].where((x) => x.isNotEmpty).join(' · '),
                  ?_sees[h['role']],
                ].join('\n'),
                trailing: IconButton(
                  tooltip: tr('Remove'),
                  icon: Icon(Icons.close_rounded, color: t.ink2),
                  onPressed: () async {
                    if (await confirmPop(
                      context,
                      tr('Remove {0}?', [h['name']]),
                      tr('They stop seeing your progress.'),
                      tr('Remove'),
                      destructive: true,
                    )) {
                      await Cloud.instance.removeHelper(h['uid'] as String);
                    }
                  },
                ),
              ),
            ),
        ],
      );
    },
  );
}

/// One role's invite: who it's for and what they'd see; once made, the code big on green with
/// copy and share beside it.
class InviteCard extends StatelessWidget {
  const InviteCard({
    super.key,
    required this.role,
    required this.icon,
    required this.sees,
    required this.code,
    required this.busy,
    required this.onMake,
    required this.onRevoke,
  });
  final String role, sees;
  final IconData icon;
  final String? code;
  final bool busy;
  final VoidCallback onMake, onRevoke;

  void _copy(BuildContext context) {
    Clipboard.setData(ClipboardData(text: code!));
    HapticFeedback.selectionClick();
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(tr('Code copied'))));
  }

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Panel(
        child: AnimatedSize(
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 280),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: Column(
            children: [
              Row(
                children: [
                  IconDisc(icon),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(roleNames[role]!, style: t.body()),
                        Text(sees, style: t.meta()),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  code == null
                      ? FilledButton(
                          onPressed: busy ? null : onMake,
                          style: FilledButton.styleFrom(
                            backgroundColor: t.accent,
                            foregroundColor: t.onAccent,
                            minimumSize: const Size(64, 44),
                            padding: const EdgeInsets.symmetric(horizontal: 18),
                          ),
                          child: Text(tr('Invite')),
                        )
                      : MoreButton([
                          MenuItem(
                            tr('Stop this code'),
                            onRevoke,
                            destructive: true,
                          ),
                        ]),
                ],
              ),
              if (code != null) ...[
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
                  decoration: BoxDecoration(
                    color: t.accentSoft,
                    borderRadius: BorderRadius.circular(Daur.rInner + 2),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => _copy(context),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              code!,
                              style: t
                                  .x(28, weight: FontWeight.w800)
                                  .copyWith(letterSpacing: 2),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton(
                        tooltip: tr('Copy'),
                        icon: Icon(Icons.copy_rounded, color: t.accent),
                        onPressed: () => _copy(context),
                      ),
                      RoundAction(
                        icon: Icons.ios_share_rounded,
                        label: tr('Share the code'),
                        primary: true,
                        onTap: () => SharePlus.instance.share(
                          ShareParams(
                            text: role == 'partner'
                                ? tr('Let\'s see each other\'s progress on Daur: install it, open Together → Partner and enter {0}', [code])
                                : tr('Follow my diet on Daur as my {0}: install Daur, choose "Helping someone?" and enter {1}', [roleNames[role]!.toLowerCase(), code]),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// A card to type someone's code into; what went wrong shows under it.
class _JoinRow extends StatefulWidget {
  const _JoinRow({required this.busy, required this.onJoin, this.error});
  final bool busy;
  final String? error;
  final ValueChanged<String> onJoin;
  @override
  State<_JoinRow> createState() => _JoinRowState();
}

class _JoinRowState extends State<_JoinRow> {
  final _code = TextEditingController();

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    final shape = OutlineInputBorder(
      borderRadius: BorderRadius.circular(Daur.rInner),
      borderSide: BorderSide.none,
    );
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _code,
                  textCapitalization: TextCapitalization.characters,
                  autocorrect: false,
                  textInputAction: TextInputAction.done,
                  onSubmitted: widget.busy ? null : widget.onJoin,
                  style: t.x(18).copyWith(letterSpacing: 1),
                  cursorColor: t.accent,
                  decoration: InputDecoration(
                    hintText: tr('THEIR CODE'),
                    hintStyle: t.x(16, color: t.ink2, weight: FontWeight.w600),
                    filled: true,
                    fillColor: t.ground,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 14,
                    ),
                    enabledBorder: shape,
                    focusedBorder: shape.copyWith(
                      borderSide: BorderSide(color: t.accent, width: 2),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Press(
                enabled: !widget.busy,
                child: FilledButton(
                  onPressed: widget.busy
                      ? null
                      : () => widget.onJoin(_code.text),
                  style: FilledButton.styleFrom(
                    backgroundColor: t.accent,
                    foregroundColor: t.onAccent,
                    minimumSize: const Size(72, 50),
                    padding: const EdgeInsets.symmetric(horizontal: 18),
                  ),
                  child: Text(tr('Join')),
                ),
              ),
            ],
          ),
          if (widget.error != null) ...[
            const SizedBox(height: 10),
            Text(widget.error!, style: t.sec(t.alert)),
          ],
        ],
      ),
    );
  }
}

/// Notes on [owner]'s plan as a chat, straight on the page: mine green on the right, theirs white on
/// the left, the newest at the bottom above the box to write in. [role] is the writer's.
class NotesThread extends StatefulWidget {
  const NotesThread({
    super.key,
    required this.owner,
    required this.role,
    required this.store,
  });
  final String owner, role;
  final Store store;
  @override
  State<NotesThread> createState() => _NotesThreadState();
}

class _NotesThreadState extends State<NotesThread> {
  static const _few = 6; // shown before "Earlier notes"

  final _text = TextEditingController();
  late Stream<List<Map<String, dynamic>>> _notes = Cloud.instance.notes(
    widget.owner,
  );
  bool _sending = false, _all = false;
  String? _open; // the note tapped, showing Delete

  @override
  void didUpdateWidget(NotesThread old) {
    super.didUpdateWidget(old);
    if (old.owner != widget.owner) _notes = Cloud.instance.notes(widget.owner);
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_sending || _text.text.trim().isEmpty) return;
    setState(() => _sending = true);
    final msg = await Cloud.instance.addNote(
      widget.owner,
      _text.text,
      widget.role,
    );
    if (!mounted) return;
    setState(() => _sending = false);
    if (msg != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    } else {
      _text.clear();
      HapticFeedback.lightImpact();
    }
  }

  static DateTime? _at(Map<String, dynamic> n) =>
      (n['at'] as dynamic)?.toDate() as DateTime?;

  static String _day(DateTime d) {
    final now = DateTime.now();
    final days = DateTime.utc(
      now.year,
      now.month,
      now.day,
    ).difference(DateTime.utc(d.year, d.month, d.day)).inDays;
    return days <= 0
        ? tr('Today')
        : days == 1
        ? tr('Yesterday')
        : niceDate(d);
  }

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    final me = Cloud.instance.user?.uid;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StreamBuilder<List<Map<String, dynamic>>>(
          stream: _notes,
          builder: (context, snap) {
            final notes = snap.data ?? const [];
            if (notes.isNotEmpty && widget.role == 'owner') {
              final newest = _at(notes.first)?.toIso8601String();
              if (newest != null)
                WidgetsBinding.instance.addPostFrameCallback(
                  (_) => widget.store.seeNotes(newest),
                );
            }
            if (snap.hasError &&
                snap.connectionState != ConnectionState.waiting) {
              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Trouble(
                  what: tr('the notes'),
                  small: true,
                  onRetry: () => setState(
                    () => _notes = Cloud.instance.notes(widget.owner),
                  ),
                ),
              );
            }
            if (notes.isEmpty) {
              return Padding(
                padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
                child: Text(
                  snap.connectionState == ConnectionState.waiting
                      ? ''
                      : tr('No notes yet'),
                  style: t.sec(),
                ),
              );
            }
            // the newest at the bottom, as in any chat
            final shown = notes
                .take(_all ? notes.length : _few)
                .toList()
                .reversed
                .toList();
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (notes.length > shown.length)
                  TextButton(
                    onPressed: () => setState(() => _all = true),
                    style: TextButton.styleFrom(foregroundColor: t.accent),
                    child: Text(
                      tr('Earlier notes · {0}', [notes.length - shown.length]),
                      style: t.sec(t.accent),
                    ),
                  ),
                for (final (i, n) in shown.indexed) ...[
                  if (i == 0 ||
                      _day(_at(n) ?? DateTime.now()) !=
                          _day(_at(shown[i - 1]) ?? DateTime.now()))
                    Padding(
                      key: ValueKey('day-${n['id']}'),
                      padding: const EdgeInsets.fromLTRB(0, 10, 0, 8),
                      child: Text(
                        _day(_at(n) ?? DateTime.now()),
                        style: t.meta(),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  SlideIn(
                    key: ValueKey(n['id']),
                    i: i,
                    after: Duration.zero,
                    child: _Bubble(
                      n: n,
                      at: _at(n),
                      mine: n['fromUid'] == me,
                      named: i == 0 || shown[i - 1]['fromUid'] != n['fromUid'],
                      open: _open == n['id'],
                      onTap: n['fromUid'] == me || widget.role == 'owner'
                          ? () => setState(
                              () => _open = _open == n['id']
                                  ? null
                                  : n['id'] as String,
                            )
                          : null,
                      onDelete: () => Cloud.instance.deleteNote(
                        widget.owner,
                        n['id'] as String,
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 12),
              ],
            );
          },
        ),
        Container(
          padding: const EdgeInsets.fromLTRB(18, 4, 6, 4),
          decoration: BoxDecoration(
            color: t.card,
            borderRadius: BorderRadius.circular(28),
            boxShadow: t.lift,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: TextField(
                  controller: _text,
                  maxLength: 500,
                  minLines: 1,
                  maxLines: 3,
                  textInputAction: TextInputAction.send,
                  textCapitalization: TextCapitalization.sentences,
                  style: t.body(weight: FontWeight.w400),
                  cursorColor: t.accent,
                  decoration: InputDecoration(
                    hintText: switch (widget.role) {
                      'owner' => tr('Write to your helpers'),
                      'trainer' => tr('e.g. Bench 50 kg next push day'),
                      'partner' => tr('e.g. Gym together at 7?'),
                      _ => tr('e.g. Less rice tonight'),
                    },
                    hintStyle: t.sec(),
                    hintMaxLines: 1,
                    counterText: '',
                    border: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(vertical: 13),
                  ),
                  onSubmitted: (_) => _send(),
                ),
              ),
              const SizedBox(width: 8),
              Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: ValueListenableBuilder(
                  valueListenable: _text,
                  builder: (context, v, _) => RoundAction(
                    icon: Icons.arrow_upward_rounded,
                    label: tr('Send'),
                    primary: true,
                    onTap: _sending || v.text.trim().isEmpty ? null : _send,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// One note in the chat; tapping one you may delete shows Delete under it.
class _Bubble extends StatelessWidget {
  const _Bubble({
    required this.n,
    required this.at,
    required this.mine,
    required this.named,
    required this.open,
    required this.onTap,
    required this.onDelete,
  });
  final Map<String, dynamic> n;
  final DateTime? at;
  final bool mine, named, open;
  final VoidCallback? onTap;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    const r = Radius.circular(18), tail = Radius.circular(6);
    final fg = mine ? t.onAccent : t.ink;
    return Padding(
      padding: EdgeInsets.only(top: named ? 8 : 4),
      child: Column(
        crossAxisAlignment: mine
            ? CrossAxisAlignment.end
            : CrossAxisAlignment.start,
        children: [
          if (named && !mine)
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 4, 4),
              child: Text(
                [
                  '${n['name'] ?? ''}',
                  roleNames[n['role']] ?? '',
                ].where((x) => x.isNotEmpty).join(' · '),
                style: t.meta(),
              ),
            ),
          ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: MediaQuery.sizeOf(context).width * .76,
            ),
            child: Semantics(
              button: onTap != null,
              hint: onTap == null ? null : tr('Tap to delete'),
              child: Material(
                color: mine ? t.accent : t.card,
                borderRadius: BorderRadius.only(
                  topLeft: r,
                  topRight: r,
                  bottomLeft: mine ? r : tail,
                  bottomRight: mine ? tail : r,
                ),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: onTap,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 9, 14, 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          n['text'] as String? ?? '',
                          style: t.body(color: fg, weight: FontWeight.w500),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          at == null
                              ? tr('Sending')
                              : TimeOfDay.fromDateTime(at!).format(context),
                          style: t
                              .meta(mine ? t.onAccent : t.ink2)
                              .copyWith(fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (open)
            Tooltip(
              message: tr('Delete note'),
              child: TextButton.icon(
                onPressed: onDelete,
                style: TextButton.styleFrom(foregroundColor: t.alert),
                icon: const Icon(Icons.delete_outline_rounded, size: 18),
                label: Text(tr('Delete'), style: t.sec(t.alert)),
              ),
            ),
        ],
      ),
    );
  }
}

/// The page for someone this person helps: a diet helper (a mother) gets Ma's page, simple and in
/// Bangla, with what to cook; a trainer gets the full view with the week, gym and the chart editor.
Widget helperPage(Map<String, String> h, Store store) => switch (h['role']) {
  'diet' => MaPage(owner: h['owner']!, name: h['name']!, store: store),
  'partner' => PartnerPage(owner: h['owner']!, name: h['name']!, store: store),
  _ => HelperView(
    owner: h['owner']!,
    name: h['name']!,
    role: h['role']!,
    store: store,
  ),
};

/// What a helper sees: why [owner] needs a look, their day, weight, (trainer) gym and strength, and
/// the notes, which the button at the top jumps to.
class HelperView extends StatefulWidget {
  const HelperView({
    super.key,
    required this.owner,
    required this.name,
    required this.role,
    required this.store,
  });
  final String owner, name, role;
  final Store store;
  @override
  State<HelperView> createState() => _HelperViewState();
}

class _HelperViewState extends State<HelperView> {
  late var _progress = Cloud.instance.progress(widget.owner);
  final _notes = GlobalKey();
  final _sent = <String>{}; // quick feedback sent from this page

  void _toNotes() {
    final at = _notes.currentContext;
    if (at == null) return;
    Scrollable.ensureVisible(
      at,
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 450),
      curve: Curves.easeOutCubic,
    );
  }

  Future<void> _quick(String text) async {
    HapticFeedback.lightImpact();
    final msg = await Cloud.instance.addNote(widget.owner, text, widget.role);
    if (!mounted) return;
    if (msg == null) setState(() => _sent.add(text));
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(msg ?? tr('Sent'))));
  }

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    final owner = widget.owner, name = widget.name, role = widget.role;
    final trainer = role == 'trainer';
    return Scaffold(
      body: SafeArea(
        child: StreamBuilder(
          stream: _progress,
          builder: (context, snap) {
            final p = snap.data;
            final d = p?.data ?? const <String, dynamic>{};
            int n(String k) => (d[k] as num?)?.toInt() ?? 0;
            final now = DateTime.now();
            final stale = p != null && d['day'] != dayKey(now);
            final flags = trainer && p != null
                ? studentFlags(d, p.at, now)
                : const <String>[];
            final parts = [
              if (p != null) ...[
                if (stale || flags.isNotEmpty)
                  _Attention(
                    flags: flags,
                    stale: stale
                        ? tr('From {0} · they haven\'t opened Daur today', [d['day']])
                        : null,
                  ),
                _DayPanel(d: d),
                if ((d['days'] as List? ?? const []).isNotEmpty)
                  _WeekPanel(days: (d['days'] as List).cast<List>()),
                _Meals(d: d),
                _Weight(d: d),
                if (trainer) ...[
                  _Gym(d: d, owner: owner, ownerName: p.name),
                  _ChartSection(
                    d: d,
                    owner: owner,
                    ownerName: p.name,
                    store: widget.store,
                  ),
                ],
              ],
            ];
            // all built at once (not a lazy list), so the button at the top can find the notes
            return SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  PageHeader(
                    p?.name ?? name,
                    sub: p == null
                        ? tr('Waiting for their first update')
                        : tr('Day {0} of 84 · {1}-day streak · {2}', [n('lap'), n('streak'), ago(p.at)]),
                    actions: [
                      RoundAction(
                        icon: Icons.chat_bubble_outline_rounded,
                        label: tr('Write a note'),
                        onTap: _toNotes,
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  if (snap.connectionState == ConnectionState.waiting)
                    const Padding(
                      padding: EdgeInsets.all(40),
                      child: Center(
                        child: CircularProgressIndicator.adaptive(),
                      ),
                    ),
                  if (snap.hasError &&
                      snap.connectionState != ConnectionState.waiting)
                    Trouble(
                      what: tr('{0}\'s day', [name]),
                      onRetry: () => setState(
                        () => _progress = Cloud.instance.progress(owner),
                      ),
                    )
                  else if (p == null &&
                      snap.connectionState != ConnectionState.waiting)
                    Panel(
                      child: Tip(
                        Icons.schedule_rounded,
                        tr('Shows up once they open Daur'),
                      ),
                    ),
                  for (final (i, w) in parts.indexed)
                    SlideIn(i: i, after: Duration.zero, child: w),
                  SizedBox(key: _notes, height: 0),
                  SectionHead(tr('Notes')),
                  NotesThread(owner: owner, role: role, store: widget.store),
                  if (trainer) ...[
                    SectionHead(tr('Quick feedback'), side: tr('one tap sends')),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        for (final text in [
                          tr('Great week, keep going'),
                          tr('Missed sessions · back on it Monday'),
                          tr('Add 2.5 kg next time'),
                          tr('More protein, please'),
                          tr('Log every meal this week'),
                        ])
                          ActionChip(
                            avatar: _sent.contains(text)
                                ? Icon(
                                    Icons.check_rounded,
                                    size: 18,
                                    color: t.accent,
                                  )
                                : null,
                            label: Text(
                              text,
                              style: t
                                  .sec(t.accent)
                                  .copyWith(fontWeight: FontWeight.w600),
                            ),
                            backgroundColor: t.accentSoft,
                            side: BorderSide.none,
                            shape: const StadiumBorder(),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 9,
                            ),
                            onPressed: () => _quick(text),
                          ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 28),
                  Center(
                    child: TextButton(
                      onPressed: () async {
                        if (await confirmPop(
                          context,
                          tr('Stop helping {0}?', [name]),
                          tr('You stop seeing their progress.'),
                          tr('Stop'),
                          destructive: true,
                        )) {
                          await Cloud.instance.leaveHelping(owner);
                          if (context.mounted) Navigator.maybePop(context);
                        }
                      },
                      child: Text(tr('Stop helping'), style: t.sec()),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Why this student needs the trainer, and whether the day below is an old one.
class _Attention extends StatelessWidget {
  const _Attention({required this.flags, required this.stale});
  final List<String> flags;
  final String? stale;

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Panel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (flags.isNotEmpty) ...[
              Text(tr('Needs a look'), style: t.body()),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final f in flags)
                    ReasonTag(f, over: isOver(f)),
                ],
              ),
            ],
            if (flags.isNotEmpty && stale != null) const SizedBox(height: 10),
            if (stale != null)
              Row(
                children: [
                  Icon(Icons.history_rounded, size: 20, color: t.ink2),
                  const SizedBox(width: 10),
                  Expanded(child: Text(stale!, style: t.sec())),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

/// Their day on one card: calories as a ring, what's left in words, then water, steps and sleep.
class _DayPanel extends StatelessWidget {
  const _DayPanel({required this.d});
  final Map<String, dynamic> d;

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    int n(String k) => (d[k] as num?)?.toInt() ?? 0;
    final over = n('burnLeft') > 0;
    Widget bar(String label, String value, double frac) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Figure(value, label, size: 18),
          const SizedBox(height: 8),
          Meter(frac: frac, height: 6),
        ],
      ),
    );
    return Panel(
      child: Column(
        children: [
          Row(
            children: [
              Semantics(
                label: tr('{0} of {1} kilocalories', [n('kcal'), n('kcalGoal')]),
                excludeSemantics: true,
                child: Ring(
                  frac: n('kcal') / math.max(1, n('kcalGoal')),
                  size: 132,
                  stroke: 12,
                  over: over,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(thousands(n('kcal')), style: t.x(28)),
                          const SizedBox(height: 2),
                          Text(
                            tr('of {0} kcal', [thousands(n('kcalGoal'))]),
                            style: t.meta(),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 18),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      over
                          ? tr('{0} kcal over', [thousands(n('burnLeft'))])
                          : n('eatLeft') > 0
                          ? tr('{0} kcal still to eat', [thousands(n('eatLeft'))])
                          : tr('{0} kcal left', [thousands(math.max(0, n('kcalGoal') - n('kcal')))]),
                      style: t.head(over ? t.alert : null),
                    ),
                    const SizedBox(height: 12),
                    Figure(tr('{0} g', [n('protein')]), tr('protein'), size: 18),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        ReasonTag(goalWords[n('goal')]),
                        if (diets.skip(1).contains(d['diet'])) ReasonTag(dietName(d['diet'] as String)),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              bar(
                tr('of {0} L water', [litres(n('waterGoal'))]),
                tr('{0} L', [litres(n('water'))]),
                n('water') / math.max(1, n('waterGoal')),
              ),
              const SizedBox(width: 14),
              bar(
                tr('of {0} steps', [thousands(n('stepTarget'))]),
                thousands(n('steps')),
                n('steps') / math.max(1, n('stepTarget')),
              ),
              const SizedBox(width: 14),
              bar(
                tr('of 8 h sleep'),
                d['sleepMin'] == null
                    ? '–'
                    : tr('{0} h', [(n('sleepMin') / 60).toStringAsFixed(1)]),
                n('sleepMin') / 480,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// The last seven days, a ring each for meals eaten.
class _WeekPanel extends StatelessWidget {
  const _WeekPanel({required this.days});
  final List<List> days; // [day, meals done, …], oldest first

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SectionHead(tr('Last 7 days'), side: tr('meals eaten')),
      WeekStrip(
        label: tr('Meals eaten over the last 7 days'),
        days: [
          for (final (i, x) in days.indexed)
            (
              letter: dayLetter(DateTime.parse(x[0] as String).weekday),
              date: DateTime.parse(x[0] as String).day,
              frac: ((x[1] as num) / 4).clamp(0, 1).toDouble(),
              today: i == days.length - 1,
              off: false,
              frozen: false,
            ),
        ],
      ),
    ],
  );
}

class _Meals extends StatelessWidget {
  const _Meals({required this.d});
  final Map<String, dynamic> d;

  @override
  Widget build(BuildContext context) {
    final meals = (d['meals'] as List? ?? const []).cast<Map>(),
        extras = (d['extras'] as List? ?? const []).cast<Map>();
    if (meals.isEmpty && extras.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHead(
          tr('Meals'),
          side:
              tr('{0} of {1} eaten', [meals.where((m) => m['status'] == 'done').length, meals.length]),
        ),
        RowGroup(
          children: [
            for (final m in meals) MealRow(m: m),
            for (final e in extras)
              MealRow(
                m: {
                  'name': 'Extra',
                  'status': 'extra',
                  'food': e['name'],
                  'kcal': e['kcal'],
                },
              ),
          ],
        ),
      ],
    );
  }
}

/// One meal of theirs: eaten (green tick, time and kcal), next, planned, skipped or fasting.
class MealRow extends StatelessWidget {
  const MealRow({super.key, required this.m});
  final Map m;

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    final status = m['status'] as String? ?? 'todo';
    final eaten = status == 'done' || status == 'extra';
    final when = (m['time'] ?? m['window'] ?? '') as String;
    // a partner may not see the food itself (couple.dart privacy)
    final what = eaten
        ? foodLine(m['food'] as String? ?? 'Done')
        : status == 'skipped'
        ? tr('Skipped')
        : m['food'] == null
        ? ''
        : tr('Planned: {0}', [foodLine(m['food'] as String)]);
    return RowLine(
      icon: switch (status) {
        'done' => Icons.check_rounded,
        'skipped' => Icons.remove_rounded,
        'fasting' => Icons.hourglass_bottom_rounded,
        'extra' => Icons.add_rounded,
        'next' => Icons.restaurant_rounded,
        _ => Icons.schedule_rounded,
      },
      color: status == 'done'
          ? t.onAccent
          : status == 'next' || status == 'extra'
          ? t.accent
          : t.ink2,
      fill: status == 'done'
          ? t.accent
          : status == 'next' || status == 'extra'
          ? t.accentSoft
          : t.faint,
      title: tr(m['name'] as String? ?? ''),
      sub: [what, when].where((x) => x.isNotEmpty).join(' · '),
      value: eaten ? tr('{0} kcal', [m['kcal']]) : null,
    );
  }
}

class _Weight extends StatelessWidget {
  const _Weight({required this.d});
  final Map<String, dynamic> d;

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    final now = (d['nowKg'] as num?)?.toDouble(),
        start = (d['startKg'] as num?)?.toDouble();
    final pts = [
      for (final w in (d['weights'] as List? ?? const []))
        ((w as List)[1] as num).toDouble(),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHead(tr('Weight')),
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: Text(
                      now == null
                          ? tr('No weigh-in yet')
                          : tr('{0} kg', [now.toStringAsFixed(1)]),
                      style: now == null ? t.sec() : t.x(28),
                    ),
                  ),
                  if (now != null && start != null)
                    Flexible(
                      child: Text(
                        tr('{0}{1} kg since day 1', [now <= start ? '−' : '+', (now - start).abs().toStringAsFixed(1)]),
                        style: t.sec(t.ink),
                        textAlign: TextAlign.end,
                      ),
                    ),
                ],
              ),
              if (pts.length > 1) ...[
                const SizedBox(height: 14),
                SizedBox(
                  height: 84,
                  child: Play(
                    delay: const Duration(milliseconds: 200),
                    duration: const Duration(milliseconds: 1000),
                    builder: (context, v, _) => CustomPaint(
                      painter: _Line(pts, t, v),
                      size: Size.infinite,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// For the trainer: sessions, strength, and the workout this person follows, with Edit.
class _Gym extends StatelessWidget {
  const _Gym({required this.d, required this.owner, required this.ownerName});
  final Map<String, dynamic> d;
  final String owner, ownerName;

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    final sessions = (d['sessions'] as List? ?? const []).cast<List>();
    final strength = (d['strength'] as List? ?? const []).cast<Map>();
    // older phones don't send the workout yet: no editor until they update
    final workout = d['workout'] is Map
        ? workoutFrom(d['workout'] as Map)
        : null;
    final by = d['gymBy'] as String? ?? '';
    final week = (d['gymThisWeek'] as num?)?.toInt() ?? 0;
    String amount(num v, String unit) => unit == 's'
        ? tr('{0} s', [v.round()])
        : unit == 'reps'
        ? tr('{0} reps', [v.round()])
        : tr('{0} kg', [v.toStringAsFixed(1)]);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHead(tr('Gym')),
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(tr('{0} of 3–5 this week', [week]), style: t.body()),
              const SizedBox(height: 10),
              StepBar(n: 5, done: math.min(5, week)),
              if (sessions.isNotEmpty) const SizedBox(height: 8),
              for (final x in sessions.take(4))
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Row(
                    children: [
                      Icon(dayIcon('${x[1]}'), size: 20, color: t.accent),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          tr('{0} day', [tr('${x[1] ?? 'Gym'}')]),
                          style: t.body(weight: FontWeight.w500),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        tr('{0} · {1} done', [niceDate(DateTime.parse(x[0] as String)), x[2]]),
                        style: t.meta(),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        if (strength.isNotEmpty) ...[
          SectionHead(tr('Strength'), side: tr('since the first session')),
          RowGroup(
            indent: 16,
            children: [
              for (final x in strength)
                RowLine(
                  title: x['ex'] as String? ?? '',
                  sub: tr('from {0}', [amount(x['start'] as num, x['unit'] as String)]),
                  value: amount(x['now'] as num, x['unit'] as String),
                  trailing: (x['now'] as num) > (x['start'] as num)
                      ? Icon(
                          Icons.trending_up_rounded,
                          size: 22,
                          color: t.accent,
                        )
                      : const SizedBox(width: 22),
                ),
            ],
          ),
        ],
        if (workout != null) ...[
          SectionHead(
            tr('Workout'),
            side: by.isEmpty ? tr('their own plan') : tr('by {0}', [_short(by)]),
          ),
          RowGroup(
            children: [
              for (final MapEntry(key: day, value: list) in workout.entries)
                RowLine(
                  icon: dayIcon(day),
                  title: tr('{0} day', [tr(day)]),
                  sub: list.isEmpty
                      ? tr('nothing yet')
                      : [for (final (n, p) in list) '$n · ${planText(p)}']
                            .join('\n'),
                ),
            ],
          ),
          const SizedBox(height: 10),
          SoftButton(
            icon: Icons.edit_outlined,
            label: tr('Edit workout'),
            trailing:
                tr('{0} exercises', [workout.values.fold<int>(0, (a, l) => a + l.length)]),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => WorkoutEditor(
                  owner: owner,
                  ownerName: ownerName,
                  initial: workout,
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// For the trainer: the diet chart this person follows, one line per meal, and Edit.
class _ChartSection extends StatelessWidget {
  const _ChartSection({
    required this.d,
    required this.owner,
    required this.ownerName,
    required this.store,
  });
  final Map<String, dynamic> d;
  final String owner, ownerName;
  final Store store;

  @override
  Widget build(BuildContext context) {
    final chart = [
      for (final m in (d['chart'] as List? ?? const [])) Meal.from(m as Map),
    ];
    if (chart.length != 4) return const SizedBox.shrink();
    final by = d['chartBy'] as String? ?? '';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHead(
          tr('Diet chart'),
          side: by.isEmpty ? tr('the starting plan') : tr('by {0}', [_short(by)]),
        ),
        RowGroup(
          children: [
            for (final m in chart)
              RowLine(
                icon: mealIcon(m.id),
                title: tr(m.name),
                sub: m.options.map((o) => tr(o.name)).join(' · '),
              ),
          ],
        ),
        const SizedBox(height: 10),
        SoftButton(
          icon: Icons.edit_outlined,
          label: tr('Edit diet chart'),
          trailing: tr('{0} kcal a day', [(d['kcalGoal'] as num?)?.toInt() ?? 0]),
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => DietChartEditor(
                owner: owner,
                ownerName: ownerName,
                initial: chart,
                kcalGoal: (d['kcalGoal'] as num?)?.toInt() ?? 1800,
                eats: d['diet'] as String? ?? 'any',
                store: store,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// The weight line, drawn from left to right as [v] goes 0 → 1, a soft fill under it.
class _Line extends CustomPainter {
  _Line(this.pts, this.t, this.v);
  final List<double> pts;
  final Daur t;
  final double v;

  @override
  void paint(Canvas canvas, Size size) {
    final lo = pts.reduce(math.min),
        hi = pts.reduce(math.max),
        span = math.max(.5, hi - lo);
    const r = 6.0; // room for the end dot
    final w = size.width - r, h = size.height - 2 * r;
    final path = Path();
    for (final (i, v) in pts.indexed) {
      final p = Offset(w * i / (pts.length - 1), r + h * (1 - (v - lo) / span));
      i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
    }
    canvas.save();
    canvas.clipRect(Rect.fromLTWH(-3, 0, (w + 3) * v, size.height));
    canvas.drawPath(
      Path.from(path)
        ..lineTo(w, size.height)
        ..lineTo(0, size.height)
        ..close(),
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            t.accent.withValues(alpha: .2),
            t.accent.withValues(alpha: 0),
          ],
        ).createShader(Offset.zero & size),
    );
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = t.accent,
    );
    canvas.restore();
    if (v < .98) return;
    final last = Offset(w, r + h * (1 - (pts.last - lo) / span));
    canvas.drawCircle(last, r, Paint()..color = t.accent);
  }

  @override
  bool shouldRepaint(_Line o) => o.pts != pts || o.v != v || o.t != t;
}

/// A phone that only helps someone (a mother, a trainer): straight to the one person it helps,
/// or the list when there are several.
class HelperHome extends StatelessWidget {
  const HelperHome({super.key, required this.store});
  final Store store;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([store, Cloud.instance]),
    builder: (context, _) {
      if (Cloud.instance.signedIn &&
          store.helping.length == 1 &&
          store.role != 'trainer') {
        return KeyedSubtree(
          key: ValueKey(store.helping.first['owner']),
          child: helperPage(store.helping.first, store),
        );
      }
      return PeopleScreen(store: store, standalone: true);
    },
  );
}

/// The people this person helps (a trainer's students, a mother's children), each with their day at
/// a glance; joining one more with their code. A tab for those who track their own plan too.
class PeopleScreen extends StatelessWidget {
  const PeopleScreen({super.key, required this.store, this.standalone = false});
  final Store store;
  final bool standalone; // the whole app (helper-only phone), not a tab

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    final c = Cloud.instance;
    return ListenableBuilder(
      listenable: Listenable.merge([store, c]),
      builder: (context, _) {
        final s = store;
        if (s.role == 'trainer')
          return StudentsScreen(store: s, standalone: standalone);
        final title = s.role == 'trainer'
            ? tr('Students')
            : s.role == 'family'
            ? tr('Family')
            : tr('People');
        return Scaffold(
          body: SafeArea(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              children: [
                Row(
                  children: [
                    if (!standalone) const BackArrow(),
                    Expanded(
                      child: Text(
                        standalone ? 'Daur' : title,
                        style: t.title(),
                      ),
                    ),
                  ],
                ),
                Text(
                  standalone
                      ? tr('Helping with their plan')
                      : tr('Their day at a glance · who needs a look comes first'),
                  style: t.sec(),
                ),
                const SizedBox(height: 16),
                if (!c.signedIn)
                  Intro(
                    icon: Icons.volunteer_activism_outlined,
                    title: tr('Follow their day'),
                    sub: tr('Sign in, then enter the code they sent you'),
                    points: [
                      (
                        Icons.restaurant_rounded,
                        tr('What they ate and what comes next'),
                      ),
                      (Icons.forum_outlined, tr('Notes both ways')),
                    ],
                    actions: [
                      GoogleButton(
                        busy: c.busy,
                        onPressed: () => c.signInWithGoogle(),
                      ),
                    ],
                  )
                else ...[
                  if (s.helping.isEmpty)
                    Intro(
                      icon: Icons.vpn_key_outlined,
                      title: tr('Start with their code'),
                      sub: tr('Ask for their code: in their Daur, Together → Coaches → Invite'),
                    ),
                  _HelpedList(store: s),
                  SectionHead(tr('Add someone')),
                  JoinByCode(store: s),
                ],
                if (standalone) ...[
                  const SizedBox(height: 28),
                  Cta(
                    label: tr('Start my own plan too'),
                    muted: true,
                    onTap: () => s.setHelperOnly(false),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

/// A code box on its own card that joins and says what went wrong.
class JoinByCode extends StatefulWidget {
  const JoinByCode({super.key, required this.store});
  final Store store;
  @override
  State<JoinByCode> createState() => JoinByCodeState();
}

class JoinByCodeState extends State<JoinByCode> {
  String? _error;
  bool _busy = false;

  @override
  Widget build(BuildContext context) => _JoinRow(
    busy: _busy,
    error: _error,
    onJoin: (code) async {
      setState(() => _busy = true);
      final e = await Cloud.instance.joinAsHelper(code);
      if (mounted) {
        setState(() {
          _busy = false;
          _error = e;
        });
      }
    },
  );
}

/// Everyone this person helps, live: those who need a look first, the rest by name.
class _HelpedList extends StatefulWidget {
  const _HelpedList({required this.store});
  final Store store;
  @override
  State<_HelpedList> createState() => _HelpedListState();
}

class _HelpedListState extends State<_HelpedList> {
  final _subs = <String, StreamSubscription<Progress?>>{};
  final _data = <String, Progress?>{};

  /// One live subscription per person; added and dropped as the list changes.
  void _sync() {
    final want = {
      for (final h in widget.store.helping) h['owner']!: h['role'] == 'partner',
    };
    for (final o in _subs.keys.where((o) => !want.containsKey(o)).toList()) {
      _subs.remove(o)?.cancel();
      _data.remove(o);
    }
    for (final MapEntry(key: o, value: partner) in want.entries) {
      if (_subs.containsKey(o)) continue;
      _subs[o] = Cloud.instance.progress(o, partner: partner).listen(
        (p) {
          if (mounted) setState(() => _data[o] = p);
        },
        onError: (_) {}, // no longer allowed: they stay "waiting"
      );
    }
  }

  @override
  void dispose() {
    for (final s in _subs.values) {
      s.cancel();
    }
    super.dispose();
  }

  /// Why they need a look: not opened today; over target (losing, keeping); short in the evening
  /// (gaining). Null when nothing is wrong.
  static (String, bool)? _reason(Progress? p, DateTime now) {
    if (p == null) return null;
    int n(String k) => (p.data[k] as num?)?.toInt() ?? 0;
    if (p.data['day'] != dayKey(now)) return (tr('Not opened today'), false);
    if (n('burnLeft') > 0)
      return (tr('{0} kcal over', [thousands(n('burnLeft'))]), true);
    if (n('goal') == 2 && n('eatLeft') > 0 && now.hour >= 18)
      return (tr('{0} kcal still to eat', [thousands(n('eatLeft'))]), false);
    return null;
  }

  @override
  Widget build(BuildContext context) {
    _sync();
    final now = DateTime.now();
    final rows =
        [
          for (final h in widget.store.helping)
            (h: h, p: _data[h['owner']], why: _reason(_data[h['owner']], now)),
        ]..sort((a, b) {
          final f = (a.why == null ? 1 : 0) - (b.why == null ? 1 : 0);
          return f != 0 ? f : (a.h['name'] ?? '').compareTo(b.h['name'] ?? '');
        });
    return Column(
      children: [
        for (final (i, r) in rows.indexed)
          SlideIn(
            key: ValueKey(r.h['owner']),
            i: i,
            after: Duration.zero,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _Helped(h: r.h, p: r.p, why: r.why, store: widget.store),
            ),
          ),
      ],
    );
  }
}

/// One person you help, with their day at a glance (live): their calories as a ring round the face,
/// why they need a look, then kcal against target, gym this week and weight since day 1.
class _Helped extends StatelessWidget {
  const _Helped({
    required this.h,
    required this.p,
    required this.why,
    required this.store,
  });
  final Map<String, String> h;
  final Progress? p;
  final (String, bool)? why; // the reason, and whether it's over target
  final Store store;

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    final d = p?.data ?? const <String, dynamic>{};
    int n(String k) => (d[k] as num?)?.toInt() ?? 0;
    final today = d['day'] == dayKey(DateTime.now());
    final now = (d['nowKg'] as num?)?.toDouble(),
        start = (d['startKg'] as num?)?.toDouble();
    return Panel(
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => helperPage(h, store)),
      ),
      child: Column(
        children: [
          Row(
            children: [
              PersonFace(
                h['name'] ?? '',
                photo: p?.photo,
                size: 56,
                ring: today ? n('kcal') / math.max(1, n('kcalGoal')) : 0,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      h['name'] ?? '',
                      style: t.head(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 3),
                    Text(
                      p == null
                          ? tr('Waiting for their first update')
                          : [
                              goalWords[n('goal')],
                              ago(p!.at),
                            ].where((x) => x.isNotEmpty).join(' · '),
                      style: t.meta(),
                    ),
                    if (why != null) ...[
                      const SizedBox(height: 7),
                      ReasonTag(why!.$1, over: why!.$2),
                    ],
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: t.ink2),
            ],
          ),
          if (p != null) ...[
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: Figure(
                    today ? thousands(n('kcal')) : '–',
                    tr('of {0} kcal', [thousands(n('kcalGoal'))]),
                    size: 18,
                  ),
                ),
                if (h['role'] != 'diet') ...[
                  const SizedBox(width: 10),
                  Expanded(
                    child: Figure(
                      '${n('gymThisWeek')}',
                      tr('gym / week'),
                      size: 18,
                    ),
                  ),
                ],
                if (now != null && start != null) ...[
                  const SizedBox(width: 10),
                  Expanded(
                    child: Figure(
                      tr('{0}{1} kg', [now <= start ? '−' : '+', (now - start).abs().toStringAsFixed(1)]),
                      tr('since day 1'),
                      size: 18,
                    ),
                  ),
                ],
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// On Today: the newest note from a helper not yet seen, with a close button.
class NoteCard extends StatelessWidget {
  const NoteCard({super.key, required this.store});
  final Store store;

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    final c = Cloud.instance, me = c.user?.uid;
    if (me == null || store.inviteCodes.isEmpty) return const SizedBox.shrink();
    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: c.notes(me),
      builder: (context, snap) {
        final n = (snap.data ?? const [])
            .where((n) => n['fromUid'] != me)
            .firstOrNull;
        final at =
            (n?['at'] as dynamic)?.toDate()?.toIso8601String() as String?;
        if (n == null || at == null || at.compareTo(store.notesSeen) <= 0)
          return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Panel(
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => CoachesScreen(store: store)),
            ),
            padding: const EdgeInsets.fromLTRB(14, 12, 4, 12),
            child: Row(
              children: [
                const IconDisc(Icons.chat_bubble_outline_rounded, size: 40),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${n['name']} · ${roleNames[n['role']] ?? ''}',
                        style: t.meta(),
                      ),
                      Text(
                        n['text'] as String? ?? '',
                        style: t.body(),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: tr('Dismiss'),
                  icon: Icon(Icons.close_rounded, color: t.ink2),
                  onPressed: () => store.seeNotes(at),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
