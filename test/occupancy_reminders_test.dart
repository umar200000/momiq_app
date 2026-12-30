import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:momiq_app/core/localization/app_language.dart';
import 'package:momiq_app/features/customer/data/occupancy.dart';
import 'package:momiq_app/features/customer/presentation/customer_availability.dart';
import 'package:momiq_app/features/customer/presentation/customer_bookings.dart';
import 'package:momiq_app/features/customer/presentation/customer_widgets.dart';
import 'package:momiq_app/features/customer/presentation/order_reminders.dart';
import 'package:momiq_app/features/home/data/sitter_work_store.dart';
import 'package:momiq_app/features/home/presentation/sitter_home_cards.dart';
import 'package:momiq_app/features/home/presentation/sitter_work_views.dart';
import 'package:momiq_app/features/listings/data/listing_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'feed_fixture.dart';

String _iso(int days) {
  final d = DateTime.now();
  return DateTime(
    d.year,
    d.month,
    d.day + days,
  ).toIso8601String().substring(0, 10);
}

DateTime _day(int days) {
  final d = DateTime.now();
  return DateTime(d.year, d.month, d.day + days);
}

Map<String, dynamic> _order(
  String id,
  String status, {
  int from = 0,
  int to = 2,
  int service = 0,
  String pet = 'Momi',
}) => {
  'id': id,
  'status': status,
  'sitter': 'abc.boarding',
  'sitterName': 'Nilufar Enaga',
  'service': service,
  'price': 90000,
  'pet': {'id': 'p1', 'name': pet, 'type': 'Mushuk', 'photo': null},
  'pets': [
    {'id': 'p1', 'name': pet, 'type': 'Mushuk', 'photo': null},
  ],
  'from': _iso(from),
  'to': _iso(to),
  'updated': '2030-01-09T08:00:00+00:00',
  'address': {'address': 'Chilonzor 5', 'lat': 41.3, 'lon': 69.2},
  'petPassports': <String, dynamic>{},
  'customerId': 'c1',
  'customer': {'first': 'Madina', 'last': 'Karimova', 'phone': '998900000000'},
};

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppLanguage.current.value = 'uz';
  });

  Future<void> show(WidgetTester t, Widget child) async {
    t.view.physicalSize = const Size(420, 2600);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(body: SingleChildScrollView(child: child)),
      ),
    );
    await t.pump();
  }

  Future<CustomerStore> customer([
    List<Map<String, dynamic>> orders = const [],
  ]) async {
    final s = CustomerStore(
      feedRepository: const FixtureCustomerFeedRepository(),
      petSession: CustomerPetSession(),
    );
    await s.load();
    await s.update((d) => d['bookings'] = orders);
    addTearDown(s.dispose);
    return s;
  }

  SitterWorkStore sitter(List<Map<String, dynamic>> orders) {
    final s = SitterWorkStore()
      ..bookings = orders
      ..customers = {
        'c1': {'name': 'Madina Karimova', 'photo': null, 'blocked': false},
      };
    addTearDown(s.dispose);
    return s;
  }

  test('an agreed order holds its place before it starts', () {
    // Three places: two pets at home, a third agreed for next week.
    final load = occupancyOf(
      capacity: 3,
      held: [
        {'from': _iso(-2), 'to': _iso(1), 'pets': 1},
        {'from': _iso(-1), 'to': _iso(3), 'pets': 1},
        {'from': _iso(7), 'to': _iso(9), 'pets': 1},
      ],
    );
    expect((load.occupied, load.free, load.full), (3, 0, true));
    expect(load.releases.map((r) => (r.day, r.places)), [
      (_day(2), 1),
      (_day(4), 1),
      (_day(10), 1),
    ]);
    // Orders ending the same day give their places back together.
    final pair = occupancyOf(
      capacity: 2,
      held: [
        {'to': _iso(1), 'pets': 1},
        {'to': _iso(1), 'pets': 1},
      ],
    );
    expect(pair.releases.single, (day: _day(2), places: 2));
    // One client at a time: busy until the last agreed order ends.
    final visits = occupancyOf(
      capacity: 3,
      oneClient: true,
      held: [
        {'to': _iso(5), 'pets': 1},
        {'to': _iso(2), 'pets': 2},
      ],
    );
    expect((visits.full, visits.releases.single.day), (true, _day(6)));
    expect(occupancyOf(capacity: 2, held: const []).free, 2);
  });

  testWidgets('a full sitter shows when places come free', (t) async {
    final s = await customer();
    final entry = <String, dynamic>{
      'id': 'abc.boarding',
      'service': 0,
      'capacity': 3,
      'busy': [
        {'from': _iso(-2), 'to': _iso(1), 'pets': 1},
        {'from': _iso(-1), 'to': _iso(3), 'pets': 1},
        {'from': _iso(7), 'to': _iso(9), 'pets': 1},
      ],
    };
    // The catalog card: full although only two pets are there today.
    await show(t, CustomerAvailability(store: s, sitter: entry));
    expect(find.text('To‘liq band · bo‘sh joy yo‘q'), findsOneWidget);
    expect(find.text('Jami 3 ta joy · 3 ta band · 0 ta bo‘sh'), findsOneWidget);
    final first = releaseShort(s.occupancy(entry))!;
    expect(first, '${dayMonth(_day(2))}dan 1 ta joy bo‘shaydi');
    expect(find.text(first), findsOneWidget);
    expect(find.byKey(const ValueKey('releaseDates')), findsNothing);
    // Chosen days are judged day by day: tomorrow one place is still free.
    expect(s.availablePlaces(entry, from: _day(0), to: _day(1)), 1);
    expect(s.availablePlaces(entry, from: _day(7), to: _day(8)), 2);
    expect(s.firstAvailableDate(entry), _day(0));

    // The sitter's page lists every release day.
    await show(t, CustomerAvailability(store: s, sitter: entry, detail: true));
    expect(find.byKey(const ValueKey('releaseDates')), findsOneWidget);
    expect(
      find.text('${dayMonth(_day(2))}dan — 1 ta joy bo‘sh'),
      findsOneWidget,
    );
    expect(
      find.text('${dayMonth(_day(10))}dan — 3 ta joy bo‘sh'),
      findsOneWidget,
    );

    // With room left nothing is said about release days.
    await show(
      t,
      CustomerAvailability(
        store: s,
        sitter: {
          ...entry,
          'busy': [
            {'from': _iso(0), 'to': _iso(1), 'pets': 1},
          ],
        },
      ),
    );
    expect(find.text('Bo‘sh · 2 ta joy mavjud'), findsOneWidget);
    expect(find.byKey(const ValueKey('releaseShort')), findsNothing);
  });

  testWidgets('the sitter is reminded of pets to hand back today', (t) async {
    final s = sitter([
      _order('B1', 'active', from: -2, to: 0, pet: 'Momi'),
      _order('B2', 'active', from: -5, to: -1, pet: 'Rex'),
      _order('B3', 'active', from: -1, to: 3, pet: 'Luna'), // not today
      _order('B4', 'accepted', from: 0, to: 0, pet: 'Bars'), // not taken yet
    ]);
    await show(t, SitterHandoverReminder(store: s));
    expect(find.text('Bugun 2 ta hayvonni topshirasiz'), findsOneWidget);
    expect(find.byKey(const ValueKey('reminder-B1')), findsOneWidget);
    expect(find.byKey(const ValueKey('reminder-B2')), findsOneWidget);
    expect(find.byKey(const ValueKey('reminder-B3')), findsNothing);
    expect(find.byKey(const ValueKey('reminder-B4')), findsNothing);
    expect(find.text('Bugun'), findsOneWidget);
    expect(find.textContaining('Muddati o‘tgan'), findsOneWidget);
    expect(find.text('Egasi: Madina Karimova'), findsNWidgets(2));
    await t.tap(find.byKey(const ValueKey('reminder-B1')));
    await t.pumpAndSettle();
    expect(find.text('Buyurtma tafsilotlari'), findsOneWidget);
  });

  testWidgets('nothing is shown on a day without handovers', (t) async {
    final s = sitter([_order('B3', 'active', from: -1, to: 3)]);
    await show(t, SitterHandoverReminder(store: s));
    expect(find.byKey(const ValueKey('handoverReminder')), findsNothing);
    final c = await customer([_order('B3', 'active', from: -1, to: 3)]);
    await show(t, CustomerPickupReminder(store: c));
    expect(find.byKey(const ValueKey('pickupReminder')), findsNothing);
  });

  testWidgets('the customer is reminded to collect the pet', (t) async {
    final c = await customer([
      _order('B1', 'active', from: -2, to: 0),
      _order('B9', 'completed', from: -9, to: -7),
    ]);
    await show(t, CustomerPickupReminder(store: c));
    expect(find.text('Bugun hayvoningizni olib ketasiz'), findsOneWidget);
    expect(find.text('Enaga: Nilufar Enaga'), findsOneWidget);
    expect(find.byKey(const ValueKey('reminder-B9')), findsNothing);
    await t.tap(find.byKey(const ValueKey('reminder-B1')));
    await t.pumpAndSettle();
    expect(find.text('Buyurtma tafsilotlari'), findsOneWidget);
  });

  testWidgets('the sitter sees their own places and release days', (t) async {
    final listings = ListingStore(preferences: SharedPreferences.getInstance);
    final s = sitter([
      _order('B1', 'active', from: -2, to: 1),
      _order('B2', 'accepted', from: 4, to: 6),
      _order('B3', 'pending', from: 0, to: 9), // holds nothing
      _order('B4', 'accepted', from: 1, to: 2, service: 2),
    ]);
    await show(t, SitterPlacesCard(store: s, listings: listings));
    expect(find.text('Joylaringiz'), findsOneWidget);
    expect(find.text('2 ta joydan 2 tasi band · to‘liq band'), findsOneWidget);
    expect(
      find.text('${dayMonth(_day(2))}dan — 1 ta joy bo‘sh'),
      findsOneWidget,
    );
    expect(
      find.text('${dayMonth(_day(7))}dan — 2 ta joy bo‘sh'),
      findsOneWidget,
    );
    // Personal care serves one client: busy until that order ends.
    expect(find.byKey(const ValueKey('places-2')), findsOneWidget);
    expect(find.text('${dayMonth(_day(3))}dan bo‘sh'), findsOneWidget);
    expect(find.byKey(const ValueKey('places-1')), findsNothing);

    await show(t, SitterPlacesCard(store: sitter([]), listings: listings));
    expect(find.byKey(const ValueKey('sitterPlaces')), findsNothing);
  });

  testWidgets('an unanswered request is explained and others are offered', (
    t,
  ) async {
    final c = await customer([
      {
        ..._order('B1', 'cancelled'),
        'cancelledBy': 'expired',
        'cancelReason': 'Enaga so‘rovga o‘z vaqtida javob bermadi',
      },
    ]);
    t.view.physicalSize = const Size(420, 2600);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        home: CustomerBookingDetail(store: c, id: 'B1'),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('Enaga javob bermadi'), findsOneWidget);
    expect(find.textContaining('avtomatik bekor qilindi'), findsOneWidget);
    // The fixture feed holds other sitters of this service, or none at all;
    // either way the page must stand.
    expect(
      find.byKey(const ValueKey('otherSitters')),
      c.sitters.any((s) => s['service'] == 0 && s['id'] != 'abc.boarding')
          ? findsOneWidget
          : findsNothing,
    );
    expect(t.takeException(), isNull);
  });

  testWidgets('a pet is not handed back before the last day', (t) async {
    final s = sitter([_order('B1', 'active', from: -1, to: 3)]);
    await show(t, SitterOrderCard(store: s, booking: s.bookings.single));
    expect(find.byKey(const ValueKey('handoverDay-B1')), findsOneWidget);
    expect(find.byKey(const ValueKey('openStep-B1')), findsNothing);
    await show(t, SitterStepPanel(store: s, booking: s.bookings.single));
    expect(find.byKey(const ValueKey('handoverWaits')), findsOneWidget);
    expect(find.text('Topshirdim'), findsNothing);
    expect(find.textContaining('supportga yozing'), findsOneWidget);
    // On the last day the step opens.
    final due = sitter([_order('B2', 'active', from: -3, to: 0)]);
    await show(t, SitterStepPanel(store: due, booking: due.bookings.single));
    expect(find.byKey(const ValueKey('handoverWaits')), findsNothing);
    expect(find.text('Topshirdim'), findsOneWidget);
  });

  testWidgets('a full sitter is booked from the day a place frees', (t) async {
    final s = await customer();
    final entry = <String, dynamic>{
      'id': 'abc.boarding',
      'service': 0,
      'capacity': 1,
      'busy': [
        {'from': _iso(0), 'to': _iso(2), 'pets': 1},
      ],
    };
    expect(s.availablePlaces(entry), 0);
    expect(s.firstAvailableDate(entry), _day(3));
    expect(fromDay(_day(3)), '${dayMonth(_day(3))}dan');
  });

  test('taking and handing back use two colours of the app', () {
    expect(stageReceive, listingGold);
    expect(stageReturn, isNot(stageReceive));
    expect(bookingStageColor('accepted'), stageReceive);
    expect(bookingStageColor('active'), stageReturn);
    expect(
      {
        for (final s in [
          'pending',
          'accepted',
          'active',
          'completed',
          'cancelled',
        ])
          bookingStageColor(s),
      }.length,
      5,
    );
  });
}
