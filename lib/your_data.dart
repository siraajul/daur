import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import 'l10n.dart';
import 'activity_anim.dart' show SlideIn;
import 'cloud.dart';
import 'store.dart';
import 'theme.dart';
import 'today.dart' show Cta, niceDate;
import 'ui.dart';
import 'visuals.dart';

/// What a saved copy holds, in one line: "23 days logged · last 18 Oct · 71.2 kg".
String copyLine(String data) {
  final j = jsonDecode(data) as Map;
  final days = [
    for (final e in (j['lapHistory'] as Map? ?? {}).entries)
      if ((e.value as num) > 0) e.key as String,
  ]..sort();
  final kg = (j['weights'] as List? ?? []).lastOrNull?['v'] as num?;
  return [
    days.isEmpty
        ? tr('No meals yet')
        : tr('{0} {1} logged · last {2}', [days.length, days.length == 1 ? tr('day') : tr('days'), niceDate(DateTime.parse(days.last))]),
    if (kg != null) tr('{0} kg', [kg.toStringAsFixed(1)]),
  ].join(' · ');
}

/// True for the backup, false for this app's copy, null when put off.
Future<bool?> whichCopyPop(BuildContext context, String cloud, String here) {
  final t = Daur.of(context);
  Widget copy(String name, String data) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(name, style: t.body()),
        Text(copyLine(data), style: t.sec()),
      ],
    ),
  );
  return eitherPop(
    context,
    tr('Which copy is yours?'),
    Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          tr('Your backup was changed somewhere else. The other copy stays in Your data.'),
          style: t.sec(),
        ),
        copy(tr('Backup'), cloud),
        copy(tr('This app'), here),
      ],
    ),
    first: tr('Use the backup'),
    second: tr('Keep this app\'s copy'),
  );
}

/// The cloud holds a copy this phone hasn't seen: which one to keep?
Future<void> askWhichCopy(BuildContext context, Store store) async {
  final c = Cloud.instance, cloud = c.conflict;
  if (cloud == null) return;
  final useCloud = await whichCopyPop(context, cloud, store.snapshot());
  if (useCloud != null) await c.resolveConflict(useCloud: useCloud);
}

/// Asks once, the moment two copies are found. Put off, it waits in Your data.
class CopyWatch extends StatefulWidget {
  const CopyWatch({super.key, required this.store, required this.child});
  final Store store;
  final Widget child;
  @override
  State<CopyWatch> createState() => _CopyWatchState();
}

class _CopyWatchState extends State<CopyWatch> {
  String? _asked;

  @override
  void initState() {
    super.initState();
    Cloud.instance.addListener(_check);
    WidgetsBinding.instance.addPostFrameCallback((_) => _check());
  }

  void _check() {
    final now = Cloud.instance.conflict;
    if (!mounted || now == null || now == _asked) return;
    _asked = now;
    askWhichCopy(context, widget.store);
  }

  @override
  void dispose() {
    Cloud.instance.removeListener(_check);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Settings → Your data: where it lives, a full export, and real deletion.
class DataScreen extends StatelessWidget {
  const DataScreen({super.key, required this.store});
  final Store store;

  Future<bool> _confirm(
    BuildContext context,
    String title,
    String body,
    String action,
  ) => confirmPop(context, title, body, action, destructive: true);

  void _say(BuildContext context, String msg) => ScaffoldMessenger.of(context)
      .showSnackBar(
        SnackBar(behavior: SnackBarBehavior.floating, content: Text(msg)),
      );

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    final c = Cloud.instance;
    return ListenableBuilder(
      listenable: Listenable.merge([c, store]),
      builder: (context, _) => Scaffold(
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              PageHeader(tr('Your data')),
              const SizedBox(height: 16),
              SlideIn(
                i: 0,
                child: Panel(
                  padding: const EdgeInsets.fromLTRB(20, 24, 20, 14),
                  child: Column(
                    children: [
                      IconDisc(
                        c.signedIn
                            ? Icons.cloud_done_outlined
                            : Icons.phone_android_rounded,
                        size: 72,
                      ),
                      const SizedBox(height: 14),
                      Text(
                        c.conflict != null
                            ? tr('Two copies')
                            : c.signedIn
                            ? tr('Saved and backed up')
                            : tr('Saved on this phone'),
                        style: t.x(22),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        c.conflict != null
                            ? tr('Backup waits until you choose one')
                            : c.signedIn
                            ? tr('On this phone and in your Google account')
                            : tr('Not backed up'),
                        style: t.sec(),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          for (final (n, label) in [
                            (
                              {
                                ...store.lapHistory.keys,
                                if (store.mealsDone > 0) store.today,
                              }.length,
                              tr('days logged'),
                            ),
                            (store.weights.length, tr('weigh-ins')),
                            (store.expenses.length, tr('expenses')),
                          ])
                            Expanded(
                              child: Column(
                                children: [
                                  Text('$n', style: t.x(20)),
                                  const SizedBox(height: 2),
                                  FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(label, style: t.meta()),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      if (c.conflict != null) ...[
                        const SizedBox(height: 8),
                        Cta(
                          label: tr('Choose a copy'),
                          onTap: () => askWhichCopy(context, store),
                        ),
                      ],
                      if (!c.signedIn) ...[
                        const SizedBox(height: 8),
                        GoogleButton(
                          busy: c.busy,
                          onPressed: () async {
                            final msg = await c.signInWithGoogle();
                            if (msg != null && context.mounted)
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  behavior: SnackBarBehavior.floating,
                                  content: Text(msg),
                                ),
                              );
                          },
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Tip(
                Icons.notifications_none_rounded,
                tr('Reminders are scheduled on the phone, no server'),
              ),
              const SizedBox(height: 10),
              Cta(
                label: tr('Export my data'),
                trailing: 'JSON',
                onTap: () async {
                  final name = 'daur-${store.today}.json';
                  await SharePlus.instance.share(
                    ShareParams(
                      subject: tr('Daur data'),
                      files: [
                        XFile.fromData(
                          utf8.encode(store.snapshot()),
                          mimeType: 'application/json',
                        ),
                      ],
                      fileNameOverrides: [name],
                    ),
                  );
                },
              ),
              FutureBuilder(
                future: c.otherCopy(),
                builder: (context, other) => other.data == null || c.conflict != null
                    ? const SizedBox.shrink()
                    : Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: RowGroup(
                          children: [
                            RowLine(
                              icon: Icons.restore_rounded,
                              title: tr('Bring back the other copy'),
                              sub: copyLine(other.data!),
                              onTap: () async {
                                if (!await confirmPop(
                                  context,
                                  tr('Swap copies?'),
                                  tr('{0}. The one you use now is kept in its place.', [copyLine(other.data!)]),
                                  tr('Swap'),
                                )) {
                                  return;
                                }
                                await c.bringBackOther();
                                if (context.mounted) _say(context, tr('Copies swapped'));
                              },
                            ),
                          ],
                        ),
                      ),
              ),
              SectionHead(tr('Delete')),
              RowGroup(
                children: [
                  if (c.signedIn)
                    RowLine(
                      icon: Icons.cloud_off_rounded,
                      color: t.alert,
                      fill: t.alertSoft,
                      title: tr('Delete my cloud data and account'),
                      sub: tr('This phone keeps its data'),
                      onTap: () async {
                        if (!await _confirm(
                          context,
                          tr('Delete cloud data?'),
                          tr('Your backup, your account and your family board place are deleted. This phone keeps everything.'),
                          tr('Delete'),
                        )) {
                          return;
                        }
                        final err = await c.deleteAccount();
                        if (context.mounted)
                          _say(
                            context,
                            err ?? tr('Cloud data and account deleted'),
                          );
                      },
                    ),
                  RowLine(
                    icon: Icons.delete_forever_outlined,
                    color: t.alert,
                    fill: t.alertSoft,
                    title: tr('Erase this phone'),
                    sub: c.signedIn
                        ? tr('Your cloud backup stays')
                        : tr('Everything, for good'),
                    onTap: () async {
                      if (!await _confirm(
                        context,
                        tr('Erase this phone?'),
                        c.signedIn
                            ? tr('You\'ll be signed out first, so your cloud backup stays. Sign in again to bring it back.')
                            : tr('Meals, weights, gym, spending: all of it. It can\'t be undone.'),
                        tr('Erase'),
                      )) {
                        return;
                      }
                      if (c.signedIn) await c.signOut();
                      store.eraseAll();
                      if (context.mounted)
                        Navigator.of(context).popUntil((r) => r.isFirst);
                    },
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
