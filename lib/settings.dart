import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoPageRoute;
import 'package:material_ui/material_ui.dart';

import 'l10n.dart';
import 'adaptive.dart';
import 'cloud.dart';
import 'reminders_screen.dart';
import 'store.dart';
import 'theme.dart';
import 'ui.dart';
import 'visuals.dart';
import 'your_data.dart';

/// You → Settings: the account and its backup, reminders, the home-screen widget, your data.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({
    super.key,
    required this.store,
    required this.onAddWidget,
  });
  final Store store;
  final void Function(BuildContext) onAddWidget;

  @override
  Widget build(BuildContext context) {
    final s = store;
    void open(Widget page) => Navigator.push(
      context,
      isIOS(context)
          ? CupertinoPageRoute(builder: (_) => page)
          : MaterialPageRoute(builder: (_) => page),
    );
    return Scaffold(
      body: SafeArea(
        child: ListenableBuilder(
          listenable: Listenable.merge([s, Cloud.instance]),
          builder: (context, _) => ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              PageHeader(tr('Settings')),
              const SizedBox(height: 16),
              _Account(s),
              _Group(tr('App'), [
                _Row(
                  Icons.translate_rounded,
                  tr('Language'),
                  bn ? 'বাংলা' : 'English',
                  () => pickLanguage(context, s),
                ),
                _Row(
                  Icons.notifications_outlined,
                  tr('Reminders'),
                  !s.remindersOn
                      ? tr('Off')
                      : s.pausedToday
                      ? tr('Paused')
                      : tr('On'),
                  () => open(RemindersScreen(store: s)),
                ),
                _Row(
                  Icons.widgets_outlined,
                  tr('Home-screen widget'),
                  null,
                  () => onAddWidget(context),
                ),
                _Row(
                  Icons.shield_outlined,
                  tr('Your data'),
                  Cloud.instance.conflict != null
                      ? tr('Two copies')
                      : Cloud.instance.signedIn
                      ? tr('Backed up')
                      : tr('This phone'),
                  () => open(DataScreen(store: s)),
                ),
              ]),
            ],
          ),
        ),
      ),
    );
  }
}

class _Name extends StatelessWidget {
  const _Name(this.name);
  final String name;

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 20, 4, 8),
      child: Semantics(
        header: true,
        child: Text(name, style: t.sec().copyWith(fontWeight: FontWeight.w700)),
      ),
    );
  }
}

class _Group extends StatelessWidget {
  const _Group(this.name, this.rows);
  final String name;
  final List<Widget> rows;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _Name(name),
      RowGroup(indent: 60, children: rows),
    ],
  );
}

/// One place to go: icon, name, and how it stands now on the right.
class _Row extends StatelessWidget {
  const _Row(this.icon, this.label, this.now, this.onTap);
  final IconData icon;
  final String label;
  final String? now;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context);
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 54),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
          child: Row(
            children: [
              IconDisc(icon, size: 36),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  label,
                  style: t.body(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (now != null) ...[
                const SizedBox(width: 8),
                Text(now!, style: t.meta()),
              ],
              Icon(Icons.chevron_right_rounded, size: 20, color: t.outline),
            ],
          ),
        ),
      ),
    );
  }
}

/// The Google account and its backup. Signed out it's a "Continue with Google" button.
class _Account extends StatelessWidget {
  const _Account(this.store);
  final Store store;

  Future<void> _signIn(BuildContext context) async {
    final toast = ScaffoldMessenger.of(context);
    final msg = await Cloud.instance.signInWithGoogle();
    if (msg != null) toast.showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _signOut(BuildContext context) async {
    if (Cloud.instance.conflict != null) {
      await askWhichCopy(context, store); // or this phone's copy would never reach the cloud
      if (Cloud.instance.conflict != null || !context.mounted) return;
    }
    final ok = await confirmPop(
      context,
      tr('Sign out?'),
      tr('Your data stays here and in the cloud.'),
      tr('Sign out'),
      destructive: true,
    );
    if (ok) await Cloud.instance.signOut();
  }

  @override
  Widget build(BuildContext context) {
    final t = Daur.of(context), c = Cloud.instance, u = c.user;
    if (u == null) {
      return Panel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(
                  c.error != null
                      ? Icons.cloud_off_outlined
                      : Icons.cloud_upload_outlined,
                  size: 20,
                  color: c.error != null ? t.alert : t.accent,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    c.error ?? tr('Back up and sync your data'),
                    style: t.sec(c.error != null ? t.alert : t.ink),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            GoogleButton(busy: c.busy, onPressed: () => _signIn(context)),
          ],
        ),
      );
    }
    final synced = c.lastSync != null;
    final name = u.displayName ?? u.email ?? tr('Signed in');
    return Panel(
      padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
      child: Row(
        children: [
          SizedBox.square(
            dimension: 44,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                u.photoURL != null
                    ? CircleAvatar(
                        radius: 22,
                        backgroundColor: t.accentSoft,
                        backgroundImage: NetworkImage(u.photoURL!),
                      )
                    : Avatar(name),
                const Positioned(
                  right: -4,
                  bottom: -4,
                  child: CircleAvatar(
                    radius: 10,
                    backgroundColor: Colors.white,
                    child: GoogleG(size: 13),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  style: t.body(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  c.error ??
                      (synced
                          ? tr('Backed up at {0}', [TimeOfDay.fromDateTime(c.lastSync!).format(context)])
                          : tr('Syncing…')),
                  style: t.meta(c.error != null ? t.alert : null),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          IconButton(
            icon: Icon(Icons.logout_rounded, color: t.ink2),
            tooltip: tr('Sign out'),
            onPressed: () => _signOut(context),
          ),
        ],
      ),
    );
  }
}

/// English or Bangla. Each is written in itself, so it can be found from the other one.
Future<void> pickLanguage(BuildContext context, Store s) => showModalBottomSheet<void>(
  context: context,
  builder: (sheet) {
    final t = Daur.of(sheet);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(tr('Language'), style: t.title(t.sheetInk)),
            const SizedBox(height: 8),
            for (final (code, name) in const [('en', 'English'), ('bn', 'বাংলা')])
              ListTile(
                contentPadding: EdgeInsets.zero,
                selected: lang == code,
                title: Text(name, style: t.body(color: t.sheetInk)),
                trailing: lang == code ? Icon(Icons.check_rounded, color: t.accent) : null,
                onTap: () {
                  Navigator.pop(sheet);
                  if (lang != code) s.setLanguage(code);
                },
              ),
          ],
        ),
      ),
    );
  },
);
