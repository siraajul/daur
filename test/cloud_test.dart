import 'dart:convert';

import 'package:daur/cloud.dart';
import 'package:daur/store.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// One account open in two places (Daur and Daur Preview): neither may wipe the other's days.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const uid = 'person-a';
  late FakeFirebaseFirestore db;
  late MockFirebaseAuth auth;
  late Store store;
  late Cloud cloud;

  Map<String, dynamic> json(String s) => jsonDecode(s) as Map<String, dynamic>;
  Future<String> remote() async => (await db.doc('users/$uid/state/app').get()).data()!['data'] as String;

  /// The other app backs up: [kg] as its start weight, saved [later] ms after what's there.
  Future<String> otherApp(double kg, {int later = 1000}) async {
    final j = json(await remote());
    final data = jsonEncode({...j, 'startKg': kg, 'savedAt': (j['savedAt'] as int) + later});
    await db.doc('users/$uid/state/app').update({'data': data});
    return data;
  }

  Cloud open() => Cloud.forTesting(auth, db, store);

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    store = await Store.load();
    store.finishOnboarding(start: DateTime.now(), kg: 75);
    db = FakeFirebaseFirestore();
    auth = MockFirebaseAuth(
      signedIn: true,
      mockUser: MockUser(uid: uid, email: 'a@example.com'),
    );
    cloud = open();
    await cloud.syncNow();
    expect(cloud.error, isNull);
    expect(json(await remote())['startKg'], 75);
  });

  test('changes go up, one after another, with nothing to ask', () async {
    for (var i = 1; i <= 3; i++) {
      store.setWater(i);
      await cloud.syncNow();
    }
    expect(json(await remote())['water'], 3);
    cloud = open(); // the next launch
    store.setWater(4);
    await cloud.syncNow();
    expect(cloud.conflict, isNull);
    expect(json(await remote())['water'], 4);
  });

  test('a backup changed elsewhere is not overwritten, before or after a restart', () async {
    final other = await otherApp(81);
    await Future<void>.delayed(const Duration(milliseconds: 2));
    store.setWater(3); // this phone is the newer one now
    await cloud.syncNow();
    expect(cloud.conflict, other);
    expect(await remote(), other);
    cloud = open();
    await cloud.syncNow();
    expect(cloud.conflict, other);
    expect(await remote(), other);
  });

  test('keep this copy: it goes up, the backup is put aside and can come back', () async {
    final other = await otherApp(81);
    store.setWater(3);
    await cloud.syncNow();
    await cloud.resolveConflict(useCloud: false);
    expect(cloud.conflict, isNull);
    expect(cloud.error, isNull);
    expect(json(await remote())['startKg'], 75);
    expect(await cloud.otherCopy(), other);
    await cloud.bringBackOther();
    await cloud.syncNow();
    expect(store.startKg, 81);
    expect(json(await remote())['startKg'], 81);
    expect(json((await cloud.otherCopy())!)['startKg'], 75);
  });

  test('use the backup: it comes down, this copy is put aside', () async {
    await otherApp(81);
    store.setWater(3);
    await cloud.syncNow();
    await cloud.resolveConflict(useCloud: true);
    expect(store.startKg, 81);
    expect(json((await cloud.otherCopy())!)['water'], 3);
    store.setWater(1);
    await cloud.syncNow();
    expect(cloud.conflict, isNull);
    expect(json(await remote())['water'], 1);
  });

  test('nothing new on this phone: the backup comes down without a question', () async {
    await otherApp(81);
    cloud = open();
    // claimed and uploaded in setUp, untouched since
    await cloud.syncNow();
    expect(cloud.conflict, isNull);
    expect(store.startKg, 81);
  });

  test('updating from Preview 121: its record of the last backup still counts', () async {
    final p = await SharedPreferences.getInstance();
    await p.remove('daur.synced.$uid');
    await p.setString('daur.syncBase.$uid', await remote());
    store.setWater(2);
    cloud = open();
    await cloud.syncNow();
    expect(cloud.conflict, isNull); // the backup is the one it knew
    await p.remove('daur.synced.$uid');
    final other = await otherApp(90);
    store.setWater(5);
    cloud = open();
    await cloud.syncNow();
    expect(cloud.conflict, other);
  });
}
