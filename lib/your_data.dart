import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import 'activity_anim.dart' show SlideIn;
import 'cloud.dart';
import 'store.dart';
import 'theme.dart';
import 'today.dart' show Cta;
import 'ui.dart';
import 'visuals.dart';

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
              const PageHeader('Your data'),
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
                        c.signedIn
                            ? 'Saved and backed up'
                            : 'Saved on this phone',
                        style: t.x(22),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        c.signedIn
                            ? 'On this phone and in your Google account'
                            : 'Not backed up',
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
                              'days logged',
                            ),
                            (store.weights.length, 'weigh-ins'),
                            (store.expenses.length, 'expenses'),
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
              const Tip(
                Icons.notifications_none_rounded,
                'Reminders are scheduled on the phone, no server',
              ),
              const SizedBox(height: 10),
              Cta(
                label: 'Export my data',
                trailing: 'JSON',
                onTap: () async {
                  final name = 'daur-${store.today}.json';
                  await SharePlus.instance.share(
                    ShareParams(
                      subject: 'Daur data',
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
              const SectionHead('Delete'),
              RowGroup(
                children: [
                  if (c.signedIn)
                    RowLine(
                      icon: Icons.cloud_off_rounded,
                      color: t.alert,
                      fill: t.alertSoft,
                      title: 'Delete my cloud data and account',
                      sub: 'This phone keeps its data',
                      onTap: () async {
                        if (!await _confirm(
                          context,
                          'Delete cloud data?',
                          'Your backup, your account and your family board place are deleted. This phone keeps everything.',
                          'Delete',
                        )) {
                          return;
                        }
                        final err = await c.deleteAccount();
                        if (context.mounted)
                          _say(
                            context,
                            err ?? 'Cloud data and account deleted',
                          );
                      },
                    ),
                  RowLine(
                    icon: Icons.delete_forever_outlined,
                    color: t.alert,
                    fill: t.alertSoft,
                    title: 'Erase this phone',
                    sub: c.signedIn
                        ? 'Your cloud backup stays'
                        : 'Everything, for good',
                    onTap: () async {
                      if (!await _confirm(
                        context,
                        'Erase this phone?',
                        c.signedIn
                            ? 'You\'ll be signed out first, so your cloud backup stays. Sign in again to bring it back.'
                            : 'Meals, weights, gym, spending: all of it. It can\'t be undone.',
                        'Erase',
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
