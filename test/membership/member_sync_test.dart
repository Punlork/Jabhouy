import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jabhouy/membership/membership.dart';
import 'package:jabhouy_core/jabhouy_core.dart';

void main() {
  late AppDatabase db;
  late MemberDao dao;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    dao = MemberDao(db);
  });
  tearDown(() => db.close());

  Future<Map<String, MemberRow>> membersOf(String shopId) async => {
    for (final m in await (db.select(
      db.memberTable,
    )..where((t) => t.shopId.equals(shopId))).get())
      m.userId: m,
  };

  test('stores each Member with name and role', () async {
    await dao.replaceMembers('s1', [
      {'userId': 'u1', 'displayName': 'Mom', 'role': 'owner'},
      {'userId': 'u2', 'displayName': 'Dara', 'role': 'viewer'},
    ]);
    final members = await membersOf('s1');
    expect(members.keys, unorderedEquals(['u1', 'u2']));
    expect(members['u1']!.displayName, 'Mom');
    expect(members['u2']!.role, 'viewer');
  });

  test('a new list renames and drops whoever left', () async {
    await dao.replaceMembers('s1', [
      {'userId': 'u1', 'displayName': 'Mom', 'role': 'owner'},
      {'userId': 'u2', 'displayName': 'Dara', 'role': 'viewer'},
    ]);
    await dao.replaceMembers('s1', [
      {'userId': 'u1', 'displayName': 'Mother', 'role': 'owner'},
    ]);
    final members = await membersOf('s1');
    expect(members.keys, ['u1']);
    expect(members['u1']!.displayName, 'Mother');
  });

  test("another Shop's Members stay", () async {
    await dao.replaceMembers('s2', [
      {'userId': 'u3', 'displayName': 'Dad', 'role': 'owner'},
    ]);
    await dao.replaceMembers('s1', [
      {'userId': 'u1', 'displayName': 'Mom', 'role': 'owner'},
    ]);
    expect((await membersOf('s2')).keys, ['u3']);
  });

  test('an empty list changes nothing', () async {
    await dao.replaceMembers('s1', [
      {'userId': 'u1', 'displayName': 'Mom', 'role': 'owner'},
    ]);
    await dao.replaceMembers('s1', []);
    expect((await membersOf('s1')).keys, ['u1']);
  });
}
