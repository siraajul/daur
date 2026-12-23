import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import 'activity_anim.dart';
import 'adaptive.dart' show backIcon;
import 'cloud.dart';
import 'coaching.dart' show SoftButton;
import 'dau.dart';
import 'l10n.dart' show foodLine, textIn;
import 'plan.dart' show Meal;
import 'store.dart';
import 'theme.dart';
import 'today.dart' show Cta;
import 'ui.dart';
import 'visuals.dart';

// A diet helper's page (a mother who cooks): what to cook today from the trainer's chart, did he
// eat, water, weight, and one-tap replies. Bangla by default, big text, nothing to learn.

const _bnDigits = ['০', '১', '২', '৩', '৪', '৫', '৬', '৭', '৮', '৯'];

/// Digits in the page's language: ২ বেলা in Bangla, 2 in English.
String bnNum(Object v, bool bn) => bn
    ? '$v'
          .split('')
          .map((c) => int.tryParse(c) == null ? c : _bnDigits[int.parse(c)])
          .join()
    : '$v';

const _mealBn = {
  'm1': 'সকালের নাশতা',
  'm2': 'দুপুরের খাবার',
  'm3': 'বিকেলের নাস্তা',
  'm4': 'রাতের খাবার',
};

/// A meal's Bangla name; in Ramadan the first two are Sehri and Iftar.
String _bn(String id, String name) =>
    const {'Sehri': 'সেহরি', 'Iftar': 'ইফতার'}[name] ?? _mealBn[id]!;

/// A dish or an amount off the chart, which is kept in English.
String _said(String en, bool bn) => bnNum(textIn(en, bangla: bn), bn);

/// One-tap replies a mother sends most: (Bangla, English).
const _replies = [
  ('খুব ভালো', 'Well done'),
  ('সময়মতো খেয়ে নাও', 'Eat on time'),
  ('ভাত কম খাও', 'Less rice'),
  ('পানি খাও', 'Drink water'),
  ('একটু হাঁটো', 'Go for a walk'),
  ('তাড়াতাড়ি ঘুমাও', 'Sleep early'),
];

/// This page's text: never under 16, and with room for Bangla's tall letters when it wraps.
extension on Daur {
  TextStyle big(double size, {Color? color}) =>
      x(size, color: color).copyWith(height: 1.3, letterSpacing: 0);
  TextStyle plain([Color? color]) =>
      body(color: color ?? ink2, weight: FontWeight.w500);
}

class MaPage extends StatefulWidget {
  const MaPage({
    super.key,
    required this.owner,
    required this.name,
    required this.store,
  });
  final String owner, name;
  final Store store;
  @override
  State<MaPage> createState() => _MaPageState();
}

class _MaPageState extends State<MaPage> {
  final Map<String, int> _picked =
      {}; // swaps sent, shown at once while his phone catches up
  late var _progress = Cloud.instance.progress(widget.owner);
  final _sent = <String>{}; // replies sent, ticked until the page closes

  @override
  void didUpdateWidget(MaPage old) {
    super.didUpdateWidget(old);
    if (old.owner == widget.owner) return;
    _progress = Cloud.instance.progress(widget.owner);
    _picked.clear();
    _sent.clear();
  }

  Future<void> _change(
    BuildContext context,
    Meal m,
    int current,
    bool bn,
  ) async {
    final t = Daur.of(context);
    final i = await showModalBottomSheet<int>(
      context: context,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 4, 14),
              child: Text(
                bn
                    ? '${_bn(m.id, m.name)} · কী রান্না করবেন?'
                    : '${m.name} · what will you cook?',
                style: t.big(22),
              ),
            ),
            for (final (j, o) in m.options.indexed)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Semantics(
                  selected: j == current,
                  inMutuallyExclusiveGroup: true,
                  child: Panel(
                    tint: j == current ? t.accentSoft : t.ground,
                    onTap: () => Navigator.pop(ctx, j),
                    child: Row(
                      children: [
                        Icon(
                          j == current
                              ? Icons.check_circle_rounded
                              : Icons.radio_button_off_rounded,
                          color: j == current ? t.accent : t.outline,
                          size: 32,
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(_said(o.name, bn), style: t.big(20)),
                              const SizedBox(height: 2),
                              Text([for (final x in o.items) _said(x, bn)].join(' · '), style: t.plain()),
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
    );
    if (i == null || i == current) return;
    HapticFeedback.mediumImpact();
    setState(() => _picked[m.id] = i);
    final msg = await Cloud.instance.pickToCook(widget.owner, m.id, i);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          msg ??
              (bn
                  ? 'পাঠানো হয়েছে · ${_said(m.options[i].name, true)}'
                  : 'Sent · ${m.options[i].name}'),
        ),
      ),
    );
  }

  Future<void> _send(BuildContext context, String text, bool bn) async {
    HapticFeedback.lightImpact();
    final msg = await Cloud.instance.addNote(widget.owner, text, 'diet');
    if (!context.mounted) return;
    if (msg == null) setState(() => _sent.add(text));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg ?? (bn ? 'পাঠানো হয়েছে' : 'Sent'))),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final s = widget.store, bn = s.helperLang == 'bn';
        String tr(String b, String e) => bn ? b : e;
        final first = widget.name.split(' ').first;
        return Scaffold(
          body: SafeArea(
            child: StreamBuilder(
              stream: _progress,
              builder: (context, snap) {
                final p = snap.data;
                final d = p?.data ?? const <String, dynamic>{};
                final meals = (d['meals'] as List? ?? const []).cast<Map>();
                final chart = [
                  for (final m in (d['chart'] as List? ?? const []))
                    Meal.from(m as Map),
                ];
                final eaten = meals.where((m) => m['status'] == 'done').length;
                final today = d['day'] == dayKey(DateTime.now());
                final chartAt = d['chartAt'] as String? ?? '';
                final changes = (d['chartChanges'] as List? ?? const [])
                    .cast<String>();
                final newChart =
                    chartAt.isNotEmpty &&
                    chartAt.compareTo(s.chartSeen[widget.owner] ?? '') > 0;
                final water = (d['water'] as num?)?.toInt() ?? 0,
                    waterGoal = (d['waterGoal'] as num?)?.toInt() ?? 15;
                final now = (d['nowKg'] as num?)?.toDouble(),
                    start = (d['startKg'] as num?)?.toDouble();
                Widget head(String text, [String? sub]) => Padding(
                  padding: const EdgeInsets.fromLTRB(4, 28, 4, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Semantics(
                        header: true,
                        child: Text(text, style: t.big(22)),
                      ),
                      if (sub != null) Text(sub, style: t.plain()),
                    ],
                  ),
                );
                return ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                  children: [
                    Row(
                      children: [
                        if (Navigator.canPop(context))
                          IconButton(
                            tooltip: 'Back',
                            onPressed: () => Navigator.maybePop(context),
                            icon: Icon(backIcon(context), color: t.ink),
                          )
                        else
                          const SizedBox(width: 4),
                        Expanded(child: Text(first, style: t.big(28))),
                        const SizedBox(width: 8),
                        // the language switch: one tap, says what it switches to
                        TextButton(
                          onPressed: () => s.setHelperLang(bn ? 'en' : 'bn'),
                          style: TextButton.styleFrom(
                            foregroundColor: t.accent,
                            backgroundColor: t.accentSoft,
                            minimumSize: const Size(88, 48),
                            padding: const EdgeInsets.symmetric(horizontal: 18),
                            shape: const StadiumBorder(),
                            textStyle: t.plain().copyWith(fontSize: 16, fontWeight: FontWeight.w700),
                          ),
                          child: Text(bn ? 'English' : 'বাংলা'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    if (p == null)
                      snap.connectionState == ConnectionState.waiting
                          ? const Padding(
                              padding: EdgeInsets.all(40),
                              child: Center(
                                child: CircularProgressIndicator.adaptive(),
                              ),
                            )
                          : Panel(
                              child: _Line(
                                Icons.schedule_rounded,
                                tr(
                                  '$first Daur খুললেই এখানে দেখাবে',
                                  'Shows up once $first opens Daur',
                                ),
                              ),
                            ),
                    if (p != null) ...[
                      // a new chart from the trainer: what changed, until she says she's seen it
                      if (newChart)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Panel(
                            tint: t.accentSoft,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  tr(
                                    'নতুন ডায়েট চার্ট · ${d['chartBy'] ?? ''}',
                                    'New diet chart · ${d['chartBy'] ?? ''}',
                                  ),
                                  style: t.big(20),
                                ),
                                const SizedBox(height: 6),
                                for (final c in changes.take(5))
                                  Padding(
                                    padding: const EdgeInsets.only(top: 4),
                                    child: Text('· $c', style: t.plain(t.ink)),
                                  ),
                                const SizedBox(height: 14),
                                FilledButton.icon(
                                  onPressed: () =>
                                      s.seeChart(widget.owner, chartAt),
                                  icon: const Icon(Icons.check_rounded),
                                  label: Text(tr('দেখেছি', 'Seen it')),
                                  style: FilledButton.styleFrom(
                                    backgroundColor: t.accent,
                                    foregroundColor: t.onAccent,
                                    minimumSize: const Size.fromHeight(54),
                                    textStyle: const TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      // one plain sentence, then the four meals as big circles
                      Panel(
                        padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      if (today && eaten == 4)
                                        Text(
                                          tr(
                                            'আজ সব খেয়েছে!',
                                            'Ate everything today!',
                                          ),
                                          style: t.big(18, color: t.accent),
                                        ),
                                      Text(
                                        tr(
                                          '$first আজ ${bnNum(4, true)} বেলার ${bnNum(eaten, true)} বেলা খেয়েছে',
                                          '$first has eaten $eaten of 4 meals today',
                                        ),
                                        style: t.big(24),
                                      ),
                                    ],
                                  ),
                                ),
                                if (today && eaten == 4)
                                  const Dau(
                                    mood: DauMood.cheer,
                                    size: 72,
                                    facesLeft: true,
                                  )
                                else if (today &&
                                    eaten < 3 &&
                                    DateTime.now().hour >= 20)
                                  const Dau(
                                    mood: DauMood.tired,
                                    size: 72,
                                    facesLeft: true,
                                  ),
                              ],
                            ),
                            const SizedBox(height: 18),
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                for (final (i, m) in meals.indexed)
                                  Expanded(
                                    child: _MealDot(
                                      i: i,
                                      status: m['status'] as String? ?? 'todo',
                                      name: bn
                                          ? _bn(
                                              'm${i + 1}',
                                              '${m['name']}',
                                            ).split(' ').first
                                          : '${m['name']}',
                                    ),
                                  ),
                              ],
                            ),
                            if (!today) ...[
                              const SizedBox(height: 16),
                              _Line(
                                Icons.history_rounded,
                                tr(
                                  '$first আজ এখনো Daur খোলেনি',
                                  '$first hasn\'t opened Daur today',
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      head(
                        tr('আজ কী রান্না', 'What to cook today'),
                        tr(
                          'ট্রেনারের চার্ট থেকে · বদলাতে চাইলে চাপুন',
                          'From the trainer\'s chart · tap Change to swap',
                        ),
                      ),
                      for (final (i, m) in meals.indexed)
                        if (i < chart.length)
                          SlideIn(
                            i: i,
                            after: Duration.zero,
                            child: _CookCard(
                              mealName: bn
                                  ? _bn(chart[i].id, chart[i].name)
                                  : chart[i].name,
                              window: m['window'] as String? ?? '',
                              meal: chart[i],
                              option:
                                  _picked[chart[i].id] ??
                                  (m['option'] as num?)?.toInt() ??
                                  0,
                              status: m['status'] as String? ?? 'todo',
                              ate: m['food'] as String? ?? '',
                              time: m['time'] as String?,
                              bn: bn,
                              onChange: () => _change(
                                context,
                                chart[i],
                                _picked[chart[i].id] ??
                                    (m['option'] as num?)?.toInt() ??
                                    0,
                                bn,
                              ),
                            ),
                          ),
                      SoftButton(
                        icon: Icons.menu_book_rounded,
                        label: tr('পুরো চার্ট দেখুন', 'See the whole chart'),
                        fontSize: 18,
                        height: 60,
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) =>
                                _WholeChart(name: first, chart: chart, bn: bn),
                          ),
                        ),
                      ),
                      const SizedBox(height: 28),
                      // water as glasses, weight in one sentence
                      Panel(
                        padding: const EdgeInsets.all(18),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              tr(
                                'পানি · ${bnNum(waterGoal, true)} গ্লাসের ${bnNum(water, true)} গ্লাস',
                                'Water · $water of $waterGoal glasses',
                              ),
                              style: t.big(20),
                            ),
                            const SizedBox(height: 14),
                            Wrap(
                              spacing: 6,
                              runSpacing: 8,
                              children: [
                                for (var i = 0; i < waterGoal; i++)
                                  Container(
                                    width: 24,
                                    height: 34,
                                    decoration: BoxDecoration(
                                      color: i < water ? t.accent : t.faint,
                                      borderRadius: const BorderRadius.vertical(
                                        top: Radius.circular(4),
                                        bottom: Radius.circular(9),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      if (now != null && start != null) ...[
                        const SizedBox(height: 10),
                        Panel(
                          padding: const EdgeInsets.all(18),
                          child: Row(
                            children: [
                              IconDisc(
                                now <= start
                                    ? Icons.trending_down_rounded
                                    : Icons.trending_up_rounded,
                                size: 52,
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Text(
                                  tr(
                                    'শুরুর চেয়ে ${bnNum((now - start).abs().toStringAsFixed(1), true)} কেজি ${now <= start ? 'কম' : 'বেশি'}',
                                    '${(now - start).abs().toStringAsFixed(1)} kg ${now <= start ? 'less' : 'more'} than at the start',
                                  ),
                                  style: t.big(20),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                    // replies without typing: one tap sends, a tick says it went
                    head(tr('$first-কে বলুন', 'Tell $first')),
                    for (var i = 0; i < _replies.length; i += 2)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: IntrinsicHeight(
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              for (final (k, (b, e))
                                  in _replies.skip(i).take(2).indexed) ...[
                                if (k > 0) const SizedBox(width: 10),
                                Expanded(
                                  child: _Reply(
                                    text: tr(b, e),
                                    sent: _sent.contains(tr(b, e)),
                                    onTap: () => _send(context, tr(b, e), bn),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    const SizedBox(height: 22),
                    Center(
                      child: TextButton(
                        style: TextButton.styleFrom(
                          minimumSize: const Size(120, 48),
                        ),
                        onPressed: () async {
                          if (await confirmPop(
                            context,
                            tr(
                              '$first-কে আর দেখবেন না?',
                              'Stop helping $first?',
                            ),
                            tr(
                              'আর তার খাবার দেখতে পাবেন না।',
                              'You stop seeing their meals.',
                            ),
                            tr('বন্ধ করুন', 'Stop'),
                            destructive: true,
                          )) {
                            await Cloud.instance.leaveHelping(widget.owner);
                            if (context.mounted) Navigator.maybePop(context);
                          }
                        },
                        child: Text(
                          tr('দেখা বন্ধ করুন', 'Stop helping'),
                          style: t.plain(t.ink),
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        );
      },
    );
  }
}

/// An icon and one plain sentence, in this page's larger text.
class _Line extends StatelessWidget {
  const _Line(this.icon, this.text);
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    return Row(
      children: [
        Icon(icon, size: 26, color: t.ink2),
        const SizedBox(width: 12),
        Expanded(
          child: Text(text, style: t.plain(t.ink).copyWith(fontSize: 18)),
        ),
      ],
    );
  }
}

/// One of the day's meals as a big circle: green with a tick once eaten, soft green when it's next.
class _MealDot extends StatelessWidget {
  const _MealDot({required this.i, required this.status, required this.name});
  final int i;
  final String status, name;

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    final done = status == 'done', next = status == 'next';
    return Column(
      children: [
        Stamp(
          on: done,
          child: IconDisc(
            done
                ? Icons.check_rounded
                : status == 'skipped'
                ? Icons.remove_rounded
                : mealIcon('m${i + 1}'),
            size: 56,
            color: done
                ? t.onAccent
                : next
                ? t.accent
                : t.ink2,
            fill: done
                ? t.accent
                : next
                ? t.accentSoft
                : t.faint,
          ),
        ),
        const SizedBox(height: 8),
        // one line each, so the four names stay level
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(name, style: t.plain(next || done ? t.ink : t.ink2)),
        ),
      ],
    );
  }
}

/// A one-tap reply: big, soft green; solid with a tick once it's sent.
class _Reply extends StatelessWidget {
  const _Reply({required this.text, required this.sent, required this.onTap});
  final String text;
  final bool sent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    final fg = sent ? t.onAccent : t.accent;
    return Panel(
      tint: sent ? t.accent : t.accentSoft,
      radius: 18,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 32),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (sent) ...[
              Icon(Icons.check_rounded, size: 22, color: fg),
              const SizedBox(width: 6),
            ],
            Flexible(
              child: Text(
                text,
                style: t.big(18, color: fg),
                textAlign: TextAlign.center,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One meal to cook: what's planned (with amounts) and a big Change button, the next one tagged; once
/// eaten it folds to one line.
class _CookCard extends StatelessWidget {
  const _CookCard({
    required this.mealName,
    required this.window,
    required this.meal,
    required this.option,
    required this.status,
    required this.ate,
    required this.time,
    required this.bn,
    required this.onChange,
  });
  final String mealName, window, status, ate;
  final String? time;
  final Meal meal;
  final int option;
  final bool bn;
  final VoidCallback onChange;

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    final o = meal.options[option.clamp(0, meal.options.length - 1)];
    final eaten = status == 'done', next = status == 'next';
    final when = eaten
        ? (bn ? 'খেয়েছে ${bnNum(time ?? '', true)}' : 'Eaten ${time ?? ''}')
        : bnNum(window, bn);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Panel(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                IconDisc(
                  eaten ? Icons.check_rounded : mealIcon(meal.id),
                  size: 48,
                  color: eaten
                      ? t.onAccent
                      : next
                      ? t.accent
                      : t.ink2,
                  fill: eaten
                      ? t.accent
                      : next
                      ? t.accentSoft
                      : t.faint,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(mealName, style: t.big(20)),
                      Text(when, style: t.plain()),
                      if (eaten) Text(bnNum(foodLine(ate, bangla: bn), bn), style: t.plain(t.ink)),
                    ],
                  ),
                ),
                if (next)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: ShapeDecoration(
                      color: t.accentSoft,
                      shape: const StadiumBorder(),
                    ),
                    child: Text(bn ? 'এরপর' : 'Next', style: t.plain(t.accent)),
                  ),
              ],
            ),
            if (!eaten) ...[
              const SizedBox(height: 14),
              Text(_said(o.name, bn), style: t.big(20)),
              for (final item in o.items)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    '· ${_said(item, bn)}',
                    style: t.plain(t.ink).copyWith(fontSize: 18),
                  ),
                ),
              if (meal.options.length > 1) ...[
                const SizedBox(height: 14),
                SoftButton(
                  icon: Icons.swap_horiz_rounded,
                  label: bn ? 'বদলান' : 'Change',
                  fontSize: 18,
                  height: 54,
                  onTap: onChange,
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

/// The whole chart: every meal and its options with amounts, and Share (WhatsApp, print).
class _WholeChart extends StatelessWidget {
  const _WholeChart({
    required this.name,
    required this.chart,
    required this.bn,
  });
  final String name;
  final List<Meal> chart;
  final bool bn;

  String get _text => [
    bn ? '$name-এর ডায়েট চার্ট' : '$name\'s diet chart',
    for (final m in chart) ...[
      '',
      '${bn ? _bn(m.id, m.name) : m.name} (${bnNum(m.window, bn)})',
      for (final (i, o) in m.options.indexed) ...[
        '${i == 0
            ? ''
            : bn
            ? 'অথবা: '
            : 'or: '}${_said(o.name, bn)}',
        for (final item in o.items) '  · ${_said(item, bn)}',
      ],
    ],
  ].join('\n');

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                children: [
                  PageHeader(bn ? 'পুরো চার্ট' : 'Whole chart', sub: name),
                  const SizedBox(height: 14),
                  for (final (k, m) in chart.indexed)
                    SlideIn(
                      i: k,
                      after: Duration.zero,
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Panel(
                          padding: const EdgeInsets.all(18),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                children: [
                                  IconDisc(mealIcon(m.id), size: 48),
                                  const SizedBox(width: 14),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          bn ? _bn(m.id, m.name) : m.name,
                                          style: t.big(20),
                                        ),
                                        Text(bnNum(m.window, bn), style: t.plain()),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              for (final (i, o) in m.options.indexed) ...[
                                if (i == 0)
                                  const SizedBox(height: 14)
                                else
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 12,
                                    ),
                                    child: Row(
                                      children: [
                                        const Expanded(child: Divider()),
                                        Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 12,
                                          ),
                                          child: Text(
                                            bn ? 'অথবা' : 'or',
                                            style: t.plain(),
                                          ),
                                        ),
                                        const Expanded(child: Divider()),
                                      ],
                                    ),
                                  ),
                                Text(_said(o.name, bn), style: t.big(19)),
                                for (final item in o.items)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 3),
                                    child: Text(
                                      '· ${_said(item, bn)}',
                                      style: t.plain(t.ink),
                                    ),
                                  ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
              child: Cta(
                label: bn
                    ? 'শেয়ার করুন · WhatsApp, প্রিন্ট'
                    : 'Share · WhatsApp, print',
                onTap: () => SharePlus.instance.share(ShareParams(text: _text)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
