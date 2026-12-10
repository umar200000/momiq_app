import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:momiq_app/core/localization/app_language.dart';
import 'package:momiq_app/features/customer/data/customer_api.dart';
import 'package:momiq_app/features/customer/data/customer_feed_repository.dart';
import 'package:momiq_app/features/customer/presentation/customer_discovery.dart';
import 'customer_home_lifecycle_test.dart' show HomeApi, homeStore, openHome;
import 'customer_refresh_location_test.dart' show FakeFeed;

class FilteredFeed extends FakeFeed {
  final queries = <Map<String, String>>[];
  Completer<CustomerFeedPage>? filteredGate;
  bool failHome = false;

  @override
  Future<CustomerFeedPage> fetchPage({
    CustomerCoordinates? location,
    DateTime? startsAt,
    DateTime? endsAt,
    Map<String, String> filters = const {},
    String? after,
  }) async {
    queries.add(Map.of(filters));
    if (filters.isNotEmpty) {
      return filteredGate == null
          ? const CustomerFeedPage([])
          : filteredGate!.future;
    }
    if (failHome) throw StateError('Offline');
    return CustomerFeedPage(await fetchSitters(location: location));
  }
}

Future<void> openSearch(WidgetTester t, {bool favorites = false}) async {
  if (favorites) {
    await t.tap(find.byKey(const ValueKey('customerNav-3')));
    await t.pumpAndSettle();
    await t.scrollUntilVisible(
      find.text('Saqlangan enagalar'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await Scrollable.ensureVisible(
      t.element(find.text('Saqlangan enagalar')),
      alignment: .5,
    );
    await t.pumpAndSettle();
    await t.tap(find.text('Saqlangan enagalar'));
  } else {
    final service = find.byKey(const ValueKey('customerService-2'));
    await Scrollable.ensureVisible(t.element(service), alignment: .5);
    await t.pumpAndSettle();
    await t.tap(service);
  }
  await t.pumpAndSettle();
  expect(find.byType(CustomerSearchPage), findsOneWidget);
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    CustomerApi.active = null;
    AppLanguage.current.value = 'uz';
  });
  tearDown(() => CustomerApi.active = null);

  for (final favorites in [false, true]) {
    testWidgets(
      'return restores unfiltered home catalog: favorites=$favorites',
      (t) async {
        final feed = FilteredFeed();
        final store = await homeStore(HomeApi(), feed: feed);
        await openHome(t, store);
        final ids = store.sitters.map((s) => s['id']).toList();
        expect(ids, isNotEmpty);
        await openSearch(t, favorites: favorites);
        expect(store.sitters, isEmpty);
        await t.pageBack();
        await t.pumpAndSettle();
        expect(store.sitters.map((s) => s['id']), ids);
        expect(feed.queries.last, isEmpty);
        expect(t.takeException(), isNull);
      },
    );
  }

  testWidgets('late filtered response cannot erase restored recommendations', (
    t,
  ) async {
    final feed = FilteredFeed();
    final store = await homeStore(HomeApi(), feed: feed);
    await openHome(t, store);
    final ids = store.sitters.map((s) => s['id']).toList();
    feed.filteredGate = Completer<CustomerFeedPage>();
    final service = find.byKey(const ValueKey('customerService-2'));
    await Scrollable.ensureVisible(t.element(service), alignment: .5);
    await t.pumpAndSettle();
    await t.tap(service);
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    expect(find.byType(CustomerSearchPage), findsOneWidget);
    await t.pageBack();
    await t.pumpAndSettle();
    feed.filteredGate!.complete(const CustomerFeedPage([]));
    await t.pumpAndSettle();
    expect(store.sitters.map((s) => s['id']), ids);
    expect(t.takeException(), isNull);
  });

  testWidgets(
    'failed return refresh offers retry instead of a false empty catalog',
    (t) async {
      final feed = FilteredFeed();
      final store = await homeStore(HomeApi(), feed: feed);
      await openHome(t, store);
      await openSearch(t);
      feed.failHome = true;
      await t.pageBack();
      await t.pumpAndSettle();
      expect(
        find.text('Ma’lumotlar yuklanmadi. Qayta urinib ko‘ring.'),
        findsOneWidget,
      );
      expect(
        find.text(
          'Hozircha xizmatga tayyor enagalar yo‘q. Keyinroq qayta tekshiring.',
        ),
        findsNothing,
      );
      expect(t.takeException(), isNull);
    },
  );

  testWidgets('return after session expiry does not reload the old account', (
    t,
  ) async {
    final feed = FilteredFeed();
    final store = await homeStore(HomeApi(), feed: feed);
    await openHome(t, store);
    await openSearch(t);
    final calls = feed.queries.length;
    CustomerApi.sessionVersion++;
    await t.pumpAndSettle();
    t.state<NavigatorState>(find.byType(Navigator).first).pop();
    await t.pumpAndSettle();
    expect(feed.queries.length, calls);
    expect(find.byKey(const ValueKey('customerService-2')), findsNothing);
    expect(t.takeException(), isNull);
  });
}
