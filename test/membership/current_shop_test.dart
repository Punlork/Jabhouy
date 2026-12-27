import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:jabhouy/membership/membership.dart';
import 'package:jabhouy_core/jabhouy_core.dart';
import 'package:jabhouy_net/jabhouy_net.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MockApiService extends Mock implements ApiService {}

class _StubMeApi implements MeApi {
  _StubMeApi(this.answer);

  Result<List<ShopMembership>> answer;

  @override
  Future<Result<List<ShopMembership>>> shops(String userId) async => answer;
}

/// Answers only when the test completes [answer].
class _SlowMeApi implements MeApi {
  Completer<Result<List<ShopMembership>>> answer = Completer();

  @override
  Future<Result<List<ShopMembership>>> shops(String userId) => answer.future;
}

const _home = ShopMembership(id: 'a', name: 'ហាងខ្ញុំ', role: MemberRole.owner);
const _mum = ShopMembership(id: 'b', name: 'ហាងម្តាយ', role: MemberRole.viewer);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('the fake gives one owned shop with a stable id', () async {
    final shop = CurrentShop(const FakeMeApi());
    await shop.load('u1');
    expect(shop.id, 'local-u1');
    expect(shop.role, MemberRole.owner);
  });

  test('first load picks the first shop and remembers it', () async {
    final api = _StubMeApi(const Ok([_home, _mum]));
    await CurrentShop(api).load('u1');

    final again = CurrentShop(_StubMeApi(const Ok([_mum, _home])));
    await again.load('u1');
    expect(again.id, 'a', reason: 'the remembered shop wins over order');
    expect(again.shops, hasLength(2));
  });

  test('a remembered shop the user left is dropped', () async {
    await CurrentShop(_StubMeApi(const Ok([_home, _mum]))).load('u1');
    final again = CurrentShop(_StubMeApi(const Ok([_mum])));
    await again.load('u1');
    expect(again.id, 'b');
    expect(again.role, MemberRole.viewer);
  });

  test('offline falls back to the cache', () async {
    await CurrentShop(_StubMeApi(const Ok([_home]))).load('u1');
    final offline = CurrentShop(
      _StubMeApi(const Err(AppException('offline'))),
    );
    await offline.load('u1');
    expect(offline.id, 'a');
    expect(offline.role, MemberRole.owner);
  });

  test('clear forgets the shop and its cache', () async {
    final shop = CurrentShop(_StubMeApi(const Ok([_home])));
    await shop.load('u1');
    await shop.clear();
    expect(shop.id, isNull);

    final offline = CurrentShop(
      _StubMeApi(const Err(AppException('offline'))),
    );
    await offline.load('u1');
    expect(offline.id, isNull);
  });

  test('removed from the remembered shop: falls back to the own shop', () async {
    const aunt = ShopMembership(id: 'c', name: 'ហាងមីង', role: MemberRole.editor);
    final shop = CurrentShop(_StubMeApi(const Ok([_mum, aunt, _home])));
    await shop.load('u1');
    await shop.switchTo('c');

    final again = CurrentShop(_StubMeApi(const Ok([_mum, _home])));
    await again.load('u1');
    expect(again.id, 'a', reason: 'own shop, not just the first in the list');
  });

  test('switchTo notifies and is remembered', () async {
    final shop = CurrentShop(_StubMeApi(const Ok([_home, _mum])));
    await shop.load('u1');
    var notified = 0;
    shop.addListener(() => notified++);

    await shop.switchTo('b');
    await shop.switchTo('b');
    expect((shop.id, shop.role, notified), ('b', MemberRole.viewer, 1));

    final again = CurrentShop(_StubMeApi(const Ok([_home, _mum])));
    await again.load('u1');
    expect(again.id, 'b');
  });

  // Home is built while sign-in still loads, keyed on the empty shop. A
  // silent load left that key stale, so the next rebuild of the route (the
  // first pushed page) replaced Home and dropped the user back on Shop.
  test('load notifies when it sets the shop, and only then', () async {
    final shop = CurrentShop(_StubMeApi(const Ok([_home, _mum])));
    var notified = 0;
    shop.addListener(() => notified++);
    await shop.load('u1');
    expect((shop.id, notified), ('a', 1));
    await shop.load('u1');
    expect(notified, 1, reason: 'same shop and role: nothing to rebuild');
  });

  test('refresh notifies only when the shop or role changed', () async {
    final api = _StubMeApi(const Ok([_home, _mum]));
    final shop = CurrentShop(api);
    await shop.load('u1');
    await shop.switchTo('b');
    var notified = 0;
    shop.addListener(() => notified++);

    await shop.refresh();
    expect(notified, 0);

    api.answer = const Ok([
      _home,
      ShopMembership(id: 'b', name: 'ហាងម្តាយ', role: MemberRole.editor),
    ]);
    await shop.refresh();
    expect((shop.role, notified), (MemberRole.editor, 1));
  });

  // Opening the switcher refreshes. On a slow connection the user taps a Shop
  // before the answer lands. [onScreen] is the Shop Home last rebuilt for:
  // saves go to shop.id, so the two must never differ.
  group('switching while a refresh is still waiting', () {
    late _SlowMeApi api;
    late CurrentShop shop;
    late String? onScreen;

    setUp(() async {
      await CurrentShop(_StubMeApi(const Ok([_home, _mum]))).load('u1');
      api = _SlowMeApi();
      shop = CurrentShop(api);
      final loading = shop.load('u1');
      await pumpEventQueue();
      api.answer.complete(const Ok([_home, _mum]));
      await loading;
      onScreen = shop.id;
      shop.addListener(() => onScreen = shop.id);
      api.answer = Completer();
    });

    Future<void> switchDuringRefresh(
      Result<List<ShopMembership>> answer,
    ) async {
      final refreshing = shop.refresh();
      await pumpEventQueue();
      await shop.switchTo('b');
      expect(onScreen, 'b');
      api.answer.complete(answer);
      await refreshing;
    }

    test('keeps the tapped shop, also after a restart', () async {
      await switchDuringRefresh(const Ok([_home, _mum]));
      expect((shop.id, onScreen), ('b', 'b'));

      final again = CurrentShop(_StubMeApi(const Ok([_home, _mum])));
      await again.load('u1');
      expect(again.id, 'b');
    });

    test('keeps the tapped shop when the refresh fails', () async {
      await switchDuringRefresh(const Err(AppException('timeout')));
      expect((shop.id, onScreen), ('b', 'b'));
    });

    test('removed from the tapped shop: the screen falls back too', () async {
      // Another Shop joined, so the list is as long as before.
      const aunt = ShopMembership(
        id: 'c',
        name: 'ហាងមីង',
        role: MemberRole.editor,
      );
      await switchDuringRefresh(const Ok([_home, aunt]));
      expect((shop.id, onScreen), ('a', 'a'));
    });
  });

  // Sign-out clears the Shop; an answer still on its way must not set it again.
  for (final (name, answer) in <(String, Result<List<ShopMembership>>)>[
    ('arrives', const Ok([_home, _mum])),
    ('fails', const Err(AppException('timeout'))),
  ]) {
    test('signed out during a refresh that $name: stays signed out', () async {
      await CurrentShop(_StubMeApi(const Ok([_home, _mum]))).load('u1');
      final api = _SlowMeApi();
      final shop = CurrentShop(api);
      final loading = shop.load('u1');
      await pumpEventQueue();
      await shop.clear();
      api.answer.complete(answer);
      await loading;
      expect((shop.id, shop.userId, shop.shops.length), (null, null, 0));

      final offline = CurrentShop(
        _StubMeApi(const Err(AppException('offline'))),
      );
      await offline.load('u1');
      expect(offline.id, isNull, reason: 'nothing was remembered either');
    });
  }

  test('FEATURE_SERVER_SHOPS picks the real API, otherwise the fake', () {
    final api = _MockApiService();
    expect(meApiFor(const FixedFeatureFlags({}), api), isA<FakeMeApi>());
    expect(
      meApiFor(const FixedFeatureFlags({Feature.serverShops}), api),
      isA<HttpMeApi>(),
    );
    final local = meApiFor(
      const FixedFeatureFlags({Feature.userScopedApi}),
      api,
    );
    expect(CurrentShop(local).syncs, isTrue);
    expect(
      CurrentShop(meApiFor(const FixedFeatureFlags({}), api)).syncs,
      isFalse,
    );
  });

  test('viewers cannot edit prices', () {
    expect(MemberRole.viewer.canEditPrices, isFalse);
    expect(MemberRole.editor.canEditPrices, isTrue);
    expect(MemberRole.parse('nonsense'), MemberRole.viewer);
  });
}
