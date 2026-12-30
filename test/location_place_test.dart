import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:momiq_app/core/localization/app_language.dart';
import 'package:momiq_app/features/customer/data/customer_feed_repository.dart';
import 'package:momiq_app/features/customer/data/customer_location_service.dart';
import 'package:momiq_app/features/customer/data/customer_store.dart';
import 'package:momiq_app/features/customer/presentation/customer_booking_form.dart';
import 'package:momiq_app/features/customer/presentation/customer_discovery.dart';
import 'package:momiq_app/features/customer/presentation/location_prompt.dart';
import 'package:momiq_app/features/home/data/sitter_work_store.dart';
import 'package:momiq_app/features/home/presentation/sitter_work_views.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'feed_fixture.dart';
import 'support/pet_fixtures.dart';

/// Location that is off until asked, then on at a fixed point.
class _Location extends CustomerLocationService {
  CustomerLocationStatus value = CustomerLocationStatus.disabled;
  int turnedOn = 0;
  @override
  Future<CustomerLocationStatus> status() async => value;
  @override
  Future<void> requestPermission() async {}
  @override
  Future<bool> turnOn() async {
    turnedOn++;
    value = CustomerLocationStatus.ready;
    return true;
  }

  @override
  Future<CustomerCoordinates> locate() async =>
      const CustomerCoordinates(41.3, 69.2);
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppLanguage.current.value = 'uz';
  });

  Future<CustomerStore> store() async {
    final s = CustomerStore(
      feedRepository: const FixtureCustomerFeedRepository(delay: Duration.zero),
      petSession: CustomerPetSession(),
    );
    await s.load();
    await seedTestPets(s);
    addTearDown(s.dispose);
    return s;
  }

  Future<void> open(WidgetTester t, Widget page) async {
    t.view.physicalSize = const Size(400, 3000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: child!,
        ),
        home: page,
      ),
    );
    await t.pumpAndSettle();
  }

  test('distances read as approximate kilometres', () {
    expect(kmText(2.44), '≈ 2,4 km');
    expect(kmText(14.6), '≈ 15 km');
  });

  testWidgets(
    'a personal sitter is booked at the client’s home or at the sitter’s',
    (t) async {
      final s = await store();
      final loc = _Location();
      final personal = <String, dynamic>{
        ...customerSitters.firstWhere((x) => x['service'] == 2),
        'distance': null,
        'location': {'lat': 41.3, 'lon': 69.21, 'address': 'Enaga ko‘chasi 5'},
      };
      final pet = s
          .list('pets')
          .firstWhere((p) => (personal['pets'] as List).contains(p['type']));
      await open(
        t,
        CustomerBookingForm(store: s, sitter: personal, locationService: loc),
      );
      await t.tap(find.text('${pet['name']}'));
      await t.pump();
      await t.tap(find.byKey(const ValueKey('bookingNext')));
      await t.pumpAndSettle();
      // The customer is asked where; nothing is chosen for them.
      expect(find.byKey(const ValueKey('carePlace')), findsOneWidget);
      expect(find.byKey(const ValueKey('homeAddressNote')), findsNothing);
      expect(find.byKey(const ValueKey('sitterHome')), findsNothing);
      // At my home: the address is asked for, and it is the home's, not
      // wherever the customer is now.
      await t.tap(find.byKey(const ValueKey('place-customer')));
      await t.pump();
      expect(find.byKey(const ValueKey('homeAddressNote')), findsOneWidget);
      expect(
        find.textContaining('Hozir turgan joyingizni emas, uyingiz manzilini'),
        findsOneWidget,
      );
      // At the sitter's: their address, and how far once location is on.
      await t.tap(find.byKey(const ValueKey('place-sitter')));
      await t.pump();
      expect(find.byKey(const ValueKey('homeAddressNote')), findsNothing);
      expect(find.text('Enaga ko‘chasi 5'), findsOneWidget);
      expect(find.byKey(const ValueKey('locationHint')), findsOneWidget);
      await t.tap(find.byKey(const ValueKey('enableLocationHint')));
      await t.pumpAndSettle();
      // Turned on inside the app; the distance replaces the hint.
      expect(loc.turnedOn, 1);
      expect(find.byKey(const ValueKey('locationHint')), findsNothing);
      expect(find.text('Sizdan ≈ 0,8 km'), findsOneWidget);
    },
  );

  testWidgets('a visit asks for the home address with the same note', (
    t,
  ) async {
    final s = await store();
    final visit = customerSitters.firstWhere((x) => x['service'] == 1);
    final pet = s.list('pets').first;
    await open(t, CustomerBookingForm(store: s, sitter: visit));
    await t.tap(find.text('${pet['name']}'));
    await t.pump();
    await t.tap(find.byKey(const ValueKey('bookingNext')));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('carePlace')), findsNothing);
    expect(find.byKey(const ValueKey('homeAddressNote')), findsOneWidget);
  });

  testWidgets('the sitter list explains location and re-sorts when it is on', (
    t,
  ) async {
    final s = await store();
    final loc = _Location();
    Future<void> enable() async {
      s.locating = true;
      final answer = await loc.ask();
      s.coordinates = answer.point;
      await s.refreshSitters();
      s.locating = false;
    }

    await open(t, CustomerSearchPage(store: s, enableLocation: enable));
    expect(find.byKey(const ValueKey('locationHint')), findsOneWidget);
    expect(find.textContaining('Joylashuv o‘chiq'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('enableLocationHint')));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('locationHint')), findsNothing);
    expect(find.byKey(const ValueKey('nearbyShimmer')), findsNothing);
    // Nearest first, each with its distance.
    final shown = s.sitters.map((x) => x['distance'] as num).toList();
    expect(shown, [...shown]..sort());
    expect(find.textContaining('≈ '), findsWidgets);
    // Saved sitters are a fixed list: no hint there.
    await open(t, CustomerSearchPage(store: s, favoritesOnly: true));
    expect(find.byKey(const ValueKey('locationHint')), findsNothing);
  });

  test('the trip to the client’s home: from home for visits, from here for '
      'a personal sitter with location on', () {
    final work = SitterWorkStore();
    addTearDown(work.dispose);
    final home = {'lat': 41.3, 'lon': 69.21, 'address': 'x'};
    final visit = {'service': 1, 'place': 'customer', 'address': home};
    final personal = {'service': 2, 'place': 'customer', 'address': home};
    // The server's figure, from the sitter's own home.
    expect(sitterTripKm(work, {...visit, 'distance': 3.2}), 3.2);
    expect(sitterTripKm(work, {...personal, 'distance': 3.2}), 3.2);
    expect(sitterTripKm(work, visit), isNull);
    // Care at the sitter's own home is no trip.
    expect(
      sitterTripKm(work, {'service': 2, 'place': 'sitter', 'distance': 3.2}),
      isNull,
    );
    expect(sitterTripKm(work, {'service': 0, 'place': 'sitter'}), isNull);
    work.locate(const CustomerCoordinates(41.3, 69.2));
    // Location on: a personal sitter is measured from where they are...
    expect(
      sitterTripKm(work, {...personal, 'distance': 3.2})!.toStringAsFixed(1),
      '0.8',
    );
    // ...a visiting sitter still from home.
    expect(sitterTripKm(work, {...visit, 'distance': 3.2}), 3.2);
    expect(sitterPlaceRows(work, {...personal, 'distance': 3.2}).length, 2);
    expect(sitterPlaceRows(work, {'service': 0, 'place': 'sitter'}), isEmpty);
  });
}
