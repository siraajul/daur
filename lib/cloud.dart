import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'l10n.dart';
import 'plan.dart';
import 'store.dart';

/// Google Sign-In + Firestore backup/sync for Daur.
///
/// Data model (see firestore.rules, database `daur`):
///   users/{uid}            profile: uid, displayName, email, photoUrl, createdAt, updatedAt
///   users/{uid}/state/app  the whole app state as JSON (the Store), schema, device, updatedAt
///
/// The app keeps working offline from the phone's own storage. When signed in, every change is
/// pushed a few seconds later. A cloud copy this phone hasn't seen is never overwritten without asking.
class Cloud extends ChangeNotifier {
  Cloud._()
    : _auth = FirebaseAuth.instance,
      _db = FirebaseFirestore.instanceFor(app: Firebase.app(), databaseId: _databaseId);

  @visibleForTesting
  Cloud.forTesting(this._auth, this._db, Store store) : _store = store;

  static Cloud instance = Cloud._(); // tests and tool/screens.dart put a stand-in here

  static const _databaseId = 'daur'; // Enterprise edition requires a named database
  static const _schema = 1;
  static const _maxBytes = 900000; // matches the size limit in firestore.rules

  final FirebaseAuth _auth;
  final FirebaseFirestore _db;

  Store? _store;
  Timer? _debounce;
  bool _pulling = false;
  bool _deleting = false; // deleting the account: no sync may write anything back
  bool busy = false;
  String? error;
  DateTime? lastSync;

  User? get user => _auth.currentUser;
  bool get signedIn => user != null;

  DocumentReference<Map<String, dynamic>> _profile(String uid) => _db.collection('users').doc(uid);
  DocumentReference<Map<String, dynamic>> _state(String uid) => _profile(uid).collection('state').doc('app');

  /// Call once after Firebase.initializeApp. Syncs whenever the user is signed in.
  Future<void> attach(Store s) async {
    _store = s;
    s.signedIn = _auth.currentUser != null; // before the first frame asks for a coach card
    if (!kIsWeb) {
      // google_sign_in 7.x must be initialised once before use; Android reads the web client
      // from google-services.json, iOS reads GIDClientID from Info.plist.
      try {
        await GoogleSignIn.instance.initialize();
      } catch (e) {
        debugPrint('GoogleSignIn.initialize: $e');
      }
    }
    s.addListener(_onLocalChange);
    _auth.authStateChanges().listen((u) {
      s.signedIn = u != null;
      _ready = null;
      conflict = null;
      notifyListeners();
      if (u != null) _push(); // compares the two copies first
      _watchPlan();
    });
  }

  // ---- sign in / out ----

  /// Returns null on success (or cancel), or a short message to show the user.
  Future<String?> signInWithGoogle() async {
    error = null;
    _set(busy: true);
    try {
      if (kIsWeb) {
        await _auth.signInWithPopup(GoogleAuthProvider());
      } else {
        final account = await GoogleSignIn.instance.authenticate();
        final idToken = account.authentication.idToken;
        if (idToken == null) return await _fail(tr('Google did not return a sign-in token. Try again.'));
        await _auth.signInWithCredential(GoogleAuthProvider.credential(idToken: idToken));
      }
      return null;
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled) return null;
      return await _fail(tr('Google sign-in failed ({0}).', [e.code.name]));
    } on FirebaseAuthException catch (e) {
      return await _fail(
        e.code == 'network-request-failed'
            ? tr('No internet. Daur keeps working offline; sign in later.')
            : tr('Sign-in failed ({0}).', [e.code]),
      );
    } catch (e) {
      return await _fail(tr('Sign-in failed: {0}', [e]));
    } finally {
      _set(busy: false);
    }
  }

  /// Delete this account's cloud data and the sign-in itself. The phone keeps its data.
  /// Google may ask to sign in again first (a recent sign-in is required to delete an account).
  Future<String?> deleteAccount() async {
    final u = user, s = _store;
    if (u == null || s == null) return tr('Not signed in.');
    _debounce?.cancel();
    for (final kind in const ['family', 'friends']) {
      if (s.boardId(kind) != null) await leaveBoard(kind);
    }
    _deleting = true;
    try {
      await _state(u.uid).delete();
      await _profile(u.uid).delete();
      try {
        await u.delete();
      } on FirebaseAuthException catch (e) {
        if (e.code != 'requires-recent-login') rethrow;
        final err = await signInWithGoogle();
        if (err != null) return err;
        await _auth.currentUser?.delete();
      }
      s.releaseOwner();
      if (!kIsWeb) {
        try {
          await GoogleSignIn.instance.signOut();
        } catch (_) {}
      }
      await _auth.signOut();
      lastSync = null;
      notifyListeners();
      return null;
    } catch (e) {
      return tr('Couldn\'t delete: {0}', [e]);
    } finally {
      _deleting = false;
    }
  }

  Future<void> signOut() async {
    _debounce?.cancel();
    if (signedIn) await _push(); // last changes up before leaving
    if (!kIsWeb) {
      try {
        await GoogleSignIn.instance.signOut();
      } catch (_) {}
    }
    await _auth.signOut();
    lastSync = null;
    notifyListeners(); // the phone keeps its local copy
  }

  // ---- sync ----

  // One account can be open in two places (a second phone, or Daur and Daur Preview side by side).
  // Every copy is known by its savedAt; a cloud copy this phone has never seen is not replaced
  // until the person says which one to keep, and the other stays on the phone.

  String? conflict; // a cloud copy that differs from this phone's, waiting for a choice
  // savedAt of the cloud copies this phone wrote or took in, the last confirmed one first; the
  // others were sent without an answer, so they may or may not have arrived
  Set<int> _seen = {};
  String? _ready; // the uid whose cloud copy has been compared with this phone since launch
  Future<void> _queue = Future.value(); // syncs run one at a time

  static int _savedAt(String data) => ((jsonDecode(data) as Map)['savedAt'] as num?)?.toInt() ?? 0;

  Future<void> _remember(String uid, Set<int> seen) async {
    _seen = seen;
    await (await SharedPreferences.getInstance()).setStringList('daur.synced.$uid', [for (final v in seen) '$v']);
  }

  Future<void> _loadSeen(String uid) async {
    final p = await SharedPreferences.getInstance();
    final base = p.getString('daur.syncBase.$uid'); // how Preview build 121 kept it: the whole copy
    _seen = {
      for (final v in p.getStringList('daur.synced.$uid') ?? const <String>[]) int.parse(v),
      if (base != null) _savedAt(base),
    };
  }

  Future<void> _keepOther(String uid, String data) async =>
      (await SharedPreferences.getInstance()).setString('daur.syncRecovery.$uid', data);

  Future<void> _ask(String remote) async {
    conflict = remote;
    await _fail(tr('Two copies. Choose one in Your data.'));
  }

  /// Keep the cloud copy or this phone's. The other one can be brought back from Your data.
  Future<void> resolveConflict({required bool useCloud}) => _enqueue(() async {
    final u = user, s = _store, remote = conflict;
    if (u == null || s == null || remote == null) return;
    await _keepOther(u.uid, useCloud ? s.snapshot() : remote);
    await _remember(u.uid, {..._seen, _savedAt(remote)});
    conflict = null;
    if (useCloud) _adopt(s, remote, u.uid);
    _ready = u.uid;
    await _upload();
  });

  Future<String?> otherCopy() async {
    final u = user;
    return u == null ? null : (await SharedPreferences.getInstance()).getString('daur.syncRecovery.${u.uid}');
  }

  /// Swap this phone's copy with the one put aside.
  Future<void> bringBackOther() async {
    final u = user, s = _store, other = await otherCopy();
    if (u == null || s == null || other == null) return;
    await _keepOther(u.uid, s.snapshot());
    s.restore(other);
    s.claim(u.uid);
  }

  void _adopt(Store s, String data, String uid) {
    _pulling = true;
    try {
      s.adoptCloud(data);
      s.claim(uid);
    } finally {
      _pulling = false;
    }
  }

  Future<void> _enqueue(Future<void> Function() job) =>
      _queue = _queue.then((_) => job()).catchError((Object e) async {
        await _fail(tr('Sync failed: {0}', [e]));
      });

  void _onLocalChange() {
    if (!signedIn || _pulling || _deleting) return;
    _debounce?.cancel();
    _debounce = Timer(const Duration(seconds: 3), _push);
  }

  @visibleForTesting
  Future<void> syncNow() => _push();

  Future<void> _push() => _enqueue(() async {
    final u = user;
    if (u == null) return;
    await (_ready == u.uid && _store?.ownerUid == u.uid ? _upload() : _compare(u));
  });

  /// No internet: say so, and try again on its own.
  Future<void> _syncFailed(Object e, String what) async {
    if (e is FirebaseException && e.code == 'unavailable') {
      await _fail(tr('Offline. Backs up when you\'re online.'));
      _debounce?.cancel();
      _debounce = Timer(const Duration(minutes: 1), _push);
    } else {
      await _fail(tr('{0} failed: {1}', [what, e]));
    }
  }

  /// Signed in or just opened: this phone's copy against the one in the cloud.
  Future<void> _compare(User u) async {
    final s = _store;
    if (s == null || _deleting) return;
    try {
      await _loadSeen(u.uid);
      await _writeProfile(u);
      final data = (await _state(u.uid).get(const GetOptions(source: Source.server))).data()?['data'];
      if (user?.uid != u.uid) return; // signed out meanwhile
      // someone else's laps are on this phone (a shared phone, a family member signing in)
      final otherPerson = s.ownerUid != null && s.ownerUid != u.uid;
      if (data is String) {
        final at = _savedAt(data);
        // synced by a version that kept no record: the newer copy wins, as it did then
        final noRecord = _seen.isEmpty && s.ownerUid == u.uid;
        // A fresh install or another person's data always restores; so does a phone with nothing new.
        if (otherPerson ||
            !s.onboarded ||
            (!_seen.contains(at) && _seen.firstOrNull == s.savedAt) ||
            (noRecord && at > s.savedAt)) {
          if (noRecord) await _keepOther(u.uid, s.snapshot());
          _adopt(s, data, u.uid);
          await _remember(u.uid, {at});
          conflict = null;
          _ready = u.uid;
          _set(synced: true);
          return;
        }
        if (!_seen.contains(at) && !noRecord && data != s.snapshot()) return await _ask(data);
        await _remember(u.uid, {..._seen, at});
      } else if (otherPerson) {
        _pulling = true;
        s.startFresh(u.uid); // nothing of theirs in the cloud yet: onboarding, not the last person's laps
        _pulling = false;
        _ready = u.uid;
        return;
      }
      _pulling = true;
      s.claim(u.uid);
      _pulling = false;
      _ready = u.uid;
      await _upload();
    } catch (e) {
      _pulling = false;
      await _syncFailed(e, tr('Sync'));
    }
  }

  Future<void> _writeProfile(User u) async {
    final ref = _profile(u.uid);
    final fields = <String, Object>{
      if ((u.displayName ?? '').isNotEmpty)
        'displayName': u.displayName!.substring(0, u.displayName!.length.clamp(0, 100)),
      if ((u.email ?? '').isNotEmpty) 'email': u.email!,
      if ((u.photoURL ?? '').startsWith('https://')) 'photoUrl': u.photoURL!,
      'updatedAt': FieldValue.serverTimestamp(),
    };
    final snap = await ref.get();
    if (snap.exists) {
      await ref.update(fields);
    } else {
      await ref.set({...fields, 'uid': u.uid, 'createdAt': FieldValue.serverTimestamp()});
    }
  }

  Future<void> _upload() async {
    final u = user, s = _store;
    if (u == null || s == null || _deleting || conflict != null || s.ownerUid != u.uid) return;
    final data = s.snapshot(), at = s.savedAt;
    if (utf8.encode(data).length > _maxBytes) {
      await _fail(tr('Too much data to back up ({0} KB).', [data.length ~/ 1000]));
      return;
    }
    try {
      // noted before it's sent: if the answer never arrives, this copy is still known as ours
      await _remember(u.uid, {..._seen, at});
      final unseen = await _db.runTransaction<String?>((tx) async {
        final remote = (await tx.get(_state(u.uid))).data()?['data'];
        if (remote is String && !_seen.contains(_savedAt(remote))) return remote;
        tx.set(_state(u.uid), {
          'data': data,
          'schema': _schema,
          'device': kIsWeb ? 'web' : defaultTargetPlatform.name,
          'updatedAt': FieldValue.serverTimestamp(),
        });
        return null;
      });
      if (unseen != null) return await _ask(unseen);
      await _remember(u.uid, {at});
      _set(synced: true);
    } catch (e) {
      await _syncFailed(e, tr('Backup'));
      return;
    }
    await pushBoard();
    await pushCoaching();
  }

  // ---- boards: family, and friends with a leaderboard ----
  //
  // families/{code}           members (uids); the same for a friends' board
  // families/{code}/board/{uid}  each member's row: streak, today's meals, this race week's points,
  //                              steps, kg lifted, full days, water and kcal over target

  DocumentReference<Map<String, dynamic>> _family(String code) => _db.collection('families').doc(code);

  /// This person's row on each board they're on: streak, today's meals, a perfect day, this week's
  /// race points. No email.
  Future<void> pushBoard() async {
    final u = user, s = _store;
    if (u == null || s == null) return;
    for (final kind in const ['family', 'friends']) {
      final code = s.boardId(kind);
      if (code == null) continue;
      try {
        await _family(code).collection('board').doc(u.uid).set({
          'name': (u.displayName ?? '').isEmpty
              ? (kind == 'friends' ? 'Friend' : 'Family member')
              : u.displayName!.substring(0, u.displayName!.length.clamp(0, 60)),
          if ((u.photoURL ?? '').startsWith('https://')) 'photoUrl': u.photoURL!,
          'streak': s.streak,
          'legs': s.legsDone,
          'day': s.today,
          'perfect': s.perfect(s.today),
          'points': s.weekPoints,
          'steps': s.weekSteps,
          'lifted': s.weekLifted,
          'full': s.weekFullDays,
          'water': s.weekWater,
          'extra': s.weekExtra,
          if (s.weekStepsTyped) 'typed': true,
          'week': raceWeekStart(s.today),
          'updatedAt': FieldValue.serverTimestamp(),
        });
      } catch (e) {
        debugPrint('Cloud.pushBoard($kind): $e');
      }
    }
  }

  /// A new board with a random 8-character code to share (no 0/O or 1/I to misread).
  Future<String?> createBoard(String kind) async {
    final u = user, s = _store;
    if (u == null || s == null) return tr('Sign in first.');
    const abc = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final r = Random.secure();
    final code = List.generate(8, (_) => abc[r.nextInt(abc.length)]).join();
    try {
      await _family(code).set({
        'ownerUid': u.uid,
        'members': [u.uid],
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
      s.setBoard(kind, code);
      await pushBoard();
      return null;
    } catch (e) {
      return tr('Couldn\'t create it: {0}', [e]);
    }
  }

  Future<String?> joinBoard(String kind, String input) async {
    final u = user, s = _store;
    if (u == null || s == null) return tr('Sign in first.');
    final code = input.trim().toUpperCase();
    if (!RegExp(r'^[A-HJ-NP-Z2-9]{8}$').hasMatch(code)) return tr('A code is 8 letters and numbers.');
    if (code == s.boardId(kind == 'friends' ? 'family' : 'friends')) {
      return tr('That\'s your {0} board.', [kind == 'friends' ? tr('family') : tr('friends\'')]);
    }
    try {
      await _family(code).update({
        'members': FieldValue.arrayUnion([u.uid]),
        'updatedAt': FieldValue.serverTimestamp(),
      });
      s.setBoard(kind, code);
      await pushBoard();
      return null;
    } on FirebaseException catch (e) {
      return e.code == 'not-found' ? tr('No board with that code.') : tr('Couldn\'t join ({0}). Is the board full (20)?', [e.code]);
    }
  }

  Future<void> leaveBoard(String kind) async {
    final u = user, s = _store, code = s?.boardId(kind);
    if (u == null || s == null || code == null) return;
    try {
      await _family(code).collection('board').doc(u.uid).delete();
      final members = List<String>.from((await _family(code).get()).data()?['members'] ?? const []);
      if (members.length <= 1) {
        await _family(code).delete(); // the last one out closes the board
      } else {
        await _family(code).update({
          'members': FieldValue.arrayRemove([u.uid]),
          'updatedAt': FieldValue.serverTimestamp(),
        });
      }
    } catch (e) {
      debugPrint('Cloud.leaveBoard($kind): $e');
    }
    s.setBoard(kind, null);
  }

  Future<String?> createFamily() => createBoard('family');
  Future<String?> joinFamily(String input) => joinBoard('family', input);
  Future<void> leaveFamily() => leaveBoard('family');

  // ---- coaching: a mother for the diet, a trainer; they follow this person's plan ----
  //
  // invites/{code}              who made the code and for which role (diet | trainer | partner)
  // coaching/{owner}            the owner's progress summary, readable by their helpers
  // coaching/{owner}/helpers/{uid}  one per helper, written by the helper with a valid code; a
  //                                  partner adds `back`, their own partner code, so it goes both ways
  // coaching/{owner}/notes/{id}     notes both ways ("less rice tonight")
  // coaching/{owner}/share/partner  what a partner sees instead: the summary minus what's kept back

  DocumentReference<Map<String, dynamic>> _coach(String owner) => _db.collection('coaching').doc(owner);

  String _name(User u, String fallback) =>
      (u.displayName ?? '').isEmpty ? fallback : u.displayName!.substring(0, u.displayName!.length.clamp(0, 60));

  /// Publishes today's summary for helpers, once this person has invited someone.
  Future<void> pushCoaching() async {
    final u = user, s = _store;
    if (u == null || s == null || s.inviteCodes.isEmpty || s.helperOnly) return;
    Map<String, Object> doc(Map<String, Object?> data) => {
      'ownerUid': u.uid,
      'name': _name(u, 'Daur'),
      if ((u.photoURL ?? '').startsWith('https://')) 'photoUrl': u.photoURL!,
      'data': jsonEncode(data),
      'updatedAt': FieldValue.serverTimestamp(),
    };
    try {
      await _coach(u.uid).set(doc(s.coachSummary()));
      if (s.inviteCodes.containsKey('partner')) {
        await _coach(u.uid).collection('share').doc('partner').set(doc(s.partnerSummary()));
      }
    } catch (e) {
      debugPrint('Cloud.pushCoaching: $e');
    }
  }

  /// A code for a helper with [role] ('diet', 'trainer' or 'partner'), reusable until revoked.
  Future<String?> createInvite(String role) async {
    final u = user, s = _store;
    if (u == null || s == null) return tr('Sign in first.');
    const abc = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final r = Random.secure();
    final code = List.generate(8, (_) => abc[r.nextInt(abc.length)]).join();
    try {
      await _db.collection('invites').doc(code).set({
        'ownerUid': u.uid,
        'role': role,
        'createdAt': FieldValue.serverTimestamp(),
      });
      s.setInvite(role, code);
      _watchPlan();
      await pushCoaching();
      return null;
    } catch (e) {
      return tr('Couldn\'t make a code: {0}', [e]);
    }
  }

  Future<void> revokeInvite(String role) async {
    final s = _store, code = s?.inviteCodes[role];
    if (s == null || code == null) return;
    try {
      await _db.collection('invites').doc(code).delete();
    } catch (e) {
      debugPrint('Cloud.revokeInvite: $e');
    }
    s.setInvite(role, null);
  }

  /// Join someone as their helper with the code they shared. Returns an error message or null.
  Future<String?> joinAsHelper(String input) async {
    final u = user, s = _store;
    if (u == null || s == null) return tr('Sign in first.');
    final code = input.trim().toUpperCase();
    if (!RegExp(r'^[A-HJ-NP-Z2-9]{8}$').hasMatch(code)) return tr('A code is 8 letters and numbers.');
    try {
      final inv = (await _db.collection('invites').doc(code).get()).data();
      if (inv == null) return tr('No invite with that code.');
      final owner = inv['ownerUid'] as String, role = inv['role'] as String;
      if (owner == u.uid) return tr('That\'s your own code: share it with your helper.');
      // a partner sees this person back: hand over our own partner code with the join
      if (role == 'partner' && s.inviteCodes['partner'] == null) {
        final e = await createInvite('partner');
        if (e != null) return e;
      }
      await _coach(owner).collection('helpers').doc(u.uid).set({
        'name': _name(u, 'Helper'),
        if ((u.photoURL ?? '').startsWith('https://')) 'photoUrl': u.photoURL!,
        'role': role,
        'code': code,
        if (role == 'partner') 'back': s.inviteCodes['partner']!,
        'joinedAt': FieldValue.serverTimestamp(),
      });
      final name = (await _coach(owner).get()).data()?['name'] as String? ?? 'Your person';
      s.addHelping(owner, name, role);
      return null;
    } on FirebaseException catch (e) {
      return tr('Couldn\'t join ({0}).', [e.code]);
    }
  }

  /// Stop helping [owner] (the helper), or remove helper [helperUid] (the owner).
  Future<void> leaveHelping(String owner) async {
    final u = user;
    if (u == null) return;
    try {
      await _coach(owner).collection('helpers').doc(u.uid).delete();
    } catch (e) {
      debugPrint('Cloud.leaveHelping: $e');
    }
    _store?.removeHelping(owner);
  }

  Future<void> removeHelper(String helperUid) async {
    final u = user;
    if (u == null) return;
    try {
      await _coach(u.uid).collection('helpers').doc(helperUid).delete();
    } catch (e) {
      debugPrint('Cloud.removeHelper: $e');
    }
  }

  /// Unlink a partner: neither sees the other any more, and the old code stops working.
  Future<void> unlinkPartner(String uid) async {
    await removeHelper(uid);
    await leaveHelping(uid);
    await revokeInvite('partner');
  }

  /// This person's helpers, live: name, photo, role.
  Stream<List<Map<String, dynamic>>> helpers() {
    final u = user;
    if (u == null) return const Stream.empty();
    return _coach(u.uid)
        .collection('helpers')
        .snapshots()
        .map(
          (q) => [
            for (final d in q.docs) {...d.data(), 'uid': d.id},
          ],
        );
  }

  /// [owner]'s summary as a helper sees it, live (null until they have published one). A partner
  /// reads their own copy, without what [owner] keeps back.
  Stream<({String name, String? photo, Map<String, dynamic> data, DateTime? at})?> progress(
    String owner, {
    bool partner = false,
  }) => (partner ? _coach(owner).collection('share').doc('partner') : _coach(owner)).snapshots().map((d) {
    final x = d.data();
    if (x == null) return null;
    return (
      name: x['name'] as String? ?? '',
      photo: x['photoUrl'] as String?,
      data: jsonDecode(x['data'] as String? ?? '{}') as Map<String, dynamic>,
      at: (x['updatedAt'] as Timestamp?)?.toDate(),
    );
  });

  /// Notes on [owner]'s plan, newest first.
  Stream<List<Map<String, dynamic>>> notes(String owner) => _coach(owner)
      .collection('notes')
      .orderBy('at', descending: true)
      .limit(30)
      .snapshots()
      .map(
        (q) => [
          for (final d in q.docs) {...d.data(), 'id': d.id},
        ],
      );

  /// [role] is 'owner' when the person writes on their own plan, else their helper role.
  Future<String?> addNote(String owner, String text, String role) async {
    final u = user;
    final t = text.trim();
    if (u == null) return tr('Sign in first.');
    if (t.isEmpty) return null;
    try {
      await _coach(owner).collection('notes').add({
        'fromUid': u.uid,
        'name': _name(u, role == 'owner' ? 'Me' : 'Helper'),
        'role': role,
        'text': t.substring(0, t.length.clamp(0, 500)),
        'at': FieldValue.serverTimestamp(),
      });
      return null;
    } catch (e) {
      return tr('Couldn\'t send: {0}', [e]);
    }
  }

  Future<void> deleteNote(String owner, String id) async {
    try {
      await _coach(owner).collection('notes').doc(id).delete();
    } catch (e) {
      debugPrint('Cloud.deleteNote: $e');
    }
  }

  // ---- the diet chart (the trainer writes it) and today's cooking (a helper picks options) ----
  //
  // coaching/{owner}/plan/diet  data: the chart as JSON, changes: what changed in words
  // coaching/{owner}/plan/cook  picks: {meal id: option} for one day
  // coaching/{owner}/plan/gym   data: the workout as JSON (Store.workout), changes: in words
  // The owner's phone applies both as they arrive (with Undo); everyone reads the chart back from
  // the owner's summary, so it always shows what the owner actually has.

  DocumentReference<Map<String, dynamic>> _plan(String owner, String doc) => _coach(owner).collection('plan').doc(doc);

  /// Plan changes applied on this phone: a message to show and the state to restore on Undo.
  final planEvents = ValueNotifier<({String text, String undo, String kind, String at})?>(null);
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _dietSub, _cookSub, _gymSub;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _partnerSub;
  Set<String> _partners = {};

  static String? _at(Map<String, dynamic> d) => (d['at'] as Timestamp?)?.toDate().toIso8601String();

  /// Listen for a new chart or cooking picks while this person has helpers.
  void _watchPlan() {
    _dietSub?.cancel();
    _cookSub?.cancel();
    _gymSub?.cancel();
    _partnerSub?.cancel();
    _partners = {};
    final u = user, s = _store;
    if (u == null || s == null || s.inviteCodes.isEmpty || s.helperOnly) return;
    // a partner joined with our code: join them back with theirs; one who left: let go of them too.
    // ponytail: an unlink while this phone was closed isn't seen; their page just stops updating
    _partnerSub = _coach(u.uid).collection('helpers').where('role', isEqualTo: 'partner').snapshots().listen((q) async {
      final now = {for (final d in q.docs) d.id: d.data()['back'] as String?};
      final gone = _partners.difference(now.keys.toSet());
      _partners = now.keys.toSet();
      for (final uid in gone) {
        await leaveHelping(uid);
      }
      for (final MapEntry(key: uid, value: back) in now.entries) {
        if (back != null && !s.helping.any((h) => h['owner'] == uid)) await joinAsHelper(back);
      }
    });
    _dietSub = _plan(u.uid, 'diet').snapshots().listen((snap) {
      final d = snap.data(), at = d == null ? null : _at(d);
      if (d == null || at == null || at.compareTo(s.chartAt) <= 0 || d['byUid'] == u.uid) return;
      try {
        final chart = [for (final m in jsonDecode(d['data'] as String) as List) Meal.from(m as Map)];
        final undo = s.snapshot();
        final by = d['byName'] as String? ?? 'Your trainer';
        s.setChart(chart, by: by, changes: [for (final c in d['changes'] as List? ?? const []) c as String], at: at);
        planEvents.value = (text: tr('New diet chart from {0}', [by]), undo: undo, kind: 'diet', at: at);
      } catch (e) {
        debugPrint('Cloud.diet: $e');
      }
    });
    _gymSub = _plan(u.uid, 'gym').snapshots().listen((snap) {
      final d = snap.data(), at = d == null ? null : _at(d);
      if (d == null || at == null || at.compareTo(s.gymAt) <= 0 || d['byUid'] == u.uid) return;
      try {
        final undo = s.snapshot();
        final by = d['byName'] as String? ?? 'Your trainer';
        s.setWorkout(
          jsonDecode(d['data'] as String) as Map,
          by: by,
          changes: [for (final c in d['changes'] as List? ?? const []) c as String],
          at: at,
        );
        planEvents.value = (text: tr('New workout from {0}', [by]), undo: undo, kind: 'gym', at: at);
      } catch (e) {
        debugPrint('Cloud.gym: $e');
      }
    });
    _cookSub = _plan(u.uid, 'cook').snapshots().listen((snap) {
      final d = snap.data(), at = d == null ? null : _at(d);
      if (d == null || at == null || at.compareTo(s.cookAt) <= 0 || d['byUid'] == u.uid) return;
      if (d['day'] != s.today) return; // yesterday's cooking is over
      final undo = s.snapshot();
      final said = s.applyCook(Map<String, int>.from(d['picks'] as Map), at: at);
      if (said.isNotEmpty) {
        planEvents.value = (
          text: tr('{0} is cooking · {1}', [d['byName'] ?? tr('Your helper'), said.join(', ')]),
          undo: undo,
          kind: 'cook',
          at: at,
        );
      }
    });
  }

  /// The trainer (or the owner) saves [owner]'s diet chart; [changes] says what changed, briefly.
  Future<String?> saveChart(String owner, List<Meal> chart, List<String> changes) async {
    final u = user;
    if (u == null) return tr('Sign in first.');
    try {
      await _plan(owner, 'diet').set({
        'data': jsonEncode([for (final m in chart) m.toJson()]),
        'changes': [for (final c in changes.take(10)) c.substring(0, c.length.clamp(0, 120))],
        'byUid': u.uid,
        'byName': _name(u, 'Your trainer'),
        'at': FieldValue.serverTimestamp(),
      });
      return null;
    } on FirebaseException catch (e) {
      return tr('Couldn\'t save ({0}).', [e.code]);
    }
  }

  /// The trainer saves [owner]'s workout ([Store.workout] shape); [changes] says what changed.
  Future<String?> saveWorkout(String owner, Map<String, List<List<Object>>> workout, List<String> changes) async {
    final u = user;
    if (u == null) return tr('Sign in first.');
    try {
      await _plan(owner, 'gym').set({
        'data': jsonEncode(workout),
        'changes': [for (final c in changes.take(10)) c.substring(0, c.length.clamp(0, 120))],
        'byUid': u.uid,
        'byName': _name(u, 'Your trainer'),
        'at': FieldValue.serverTimestamp(),
      });
      return null;
    } on FirebaseException catch (e) {
      return tr('Couldn\'t save ({0}).', [e.code]);
    }
  }

  /// A helper picks what to cook for [mealId] today; picks for other meals today stay.
  Future<String?> pickToCook(String owner, String mealId, int option) async {
    final u = user;
    if (u == null) return tr('Sign in first.');
    final today = dayKey(DateTime.now());
    try {
      final cur = (await _plan(owner, 'cook').get()).data();
      final picks = cur != null && cur['day'] == today ? Map<String, int>.from(cur['picks'] as Map) : <String, int>{};
      picks[mealId] = option;
      await _plan(owner, 'cook').set({
        'picks': picks,
        'day': today,
        'byUid': u.uid,
        'byName': _name(u, 'Your helper'),
        'at': FieldValue.serverTimestamp(),
      });
      return null;
    } on FirebaseException catch (e) {
      return tr('Couldn\'t save ({0}).', [e.code]);
    }
  }

  // ---- AI quota: one shared count per Pacific day, because Google's free limit is per project ----

  /// Estimates made today by everyone (signed in), or null when signed out / offline.
  Future<Map<String, int>?> aiUsage(String day) async {
    if (user == null) return null;
    try {
      final d = (await _db.collection('aiUsage').doc(day).get()).data() ?? const {};
      return {
        for (final k in const ['flash', 'lite']) k: (d[k] as num?)?.toInt() ?? 0,
      };
    } catch (e) {
      debugPrint('Cloud.aiUsage: $e');
      return null;
    }
  }

  Future<void> countAi(String day, String key) async {
    if (user == null) return;
    try {
      await _db.collection('aiUsage').doc(day).set({
        key: FieldValue.increment(1),
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    } catch (e) {
      debugPrint('Cloud.countAi: $e');
    }
  }

  /// Everyone's row, live.
  Stream<List<Map<String, dynamic>>> board(String code) => _family(code)
      .collection('board')
      .snapshots()
      .map(
        (q) => [
          for (final d in q.docs) {...d.data(), 'uid': d.id},
        ],
      );

  Future<String?> _fail(String msg) async {
    debugPrint('Cloud: $msg');
    _set(error: msg);
    return msg;
  }

  void _set({bool? busy, String? error, bool synced = false}) {
    if (busy != null) this.busy = busy;
    if (error != null || synced) this.error = error;
    if (synced) lastSync = DateTime.now();
    notifyListeners();
  }
}
