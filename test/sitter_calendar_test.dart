import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:momiq_app/core/localization/app_language.dart';
import 'package:momiq_app/features/customer/data/customer_store.dart';
import 'package:momiq_app/features/home/data/sitter_work_store.dart';
import 'package:momiq_app/features/home/presentation/sitter_calendar.dart';
import 'package:momiq_app/features/home/presentation/sitter_work_views.dart';
import 'package:momiq_app/features/listings/data/listing_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'feed_fixture.dart';

Map<String, dynamic> _order(
  String id,
  String status,
  String from,
  String to, {
  int service = 0,
  int pets = 1,
}) => {
  'id': id,
  'status': status,
  'sitter': 'abc.boarding',
  'service': service,
  'price': 90000,
  'pet': {'id': 'p1', 'name': 'Momi', 'type': 'Mushuk', 'photo': null},
  'pets': [
    for (var i = 0; i < pets; i++)
      {'id': 'p$i', 'name': 'Momi$i', 'type': 'Mushuk', 'photo': null},
  ],
  'from': from,
  'to': to,
  'address': {'address': 'Chilonzor 5', 'lat': 41.3, 'lon': 69.2},
  'petPassports': <String, String>{},
  'customerId': 'c1',
  'customer': {'first': 'Madina', 'last': 'Karimova'},
};

/// Keeps the days off in memory, as the server would.
class _Work extends SitterWorkStore {
  final saved = <Set<String>>[];
  @override
  Future<void> setDaysOff(Set<String> days) async {
    saved.add(days);
    daysOff = days;
    notifyListeners();
  }
}

void main() {
  final now = DateTime(2030, 1, 1);
  DateTime d(int day) => DateTime(2030, 1, day);
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppLanguage.current.value = 'uz';
  });

  test('a day is free, partly taken, full or off; the last day counts', () {
    final orders = [
      _order('A', 'accepted', '2030-01-02', '2030-01-04'),
      _order('B', 'accepted', '2030-01-04', '2030-01-06', pets: 2),
      _order('R', 'pending', '2030-01-03', '2030-01-05'),
      _order('X', 'cancelled', '2030-01-08', '2030-01-09'),
      _order('V', 'accepted', '2030-01-12', '2030-01-13', service: 1),
    ];
    SitterDay day(int n) =>
        sitterDay(orders, {'2030-01-20'}, d(n), boardingCapacity: 3, now: now);
    expect(day(1).load, DayLoad.free);
    expect(
      (day(2).load, day(2).pets, day(2).arrivals),
      (DayLoad.partial, 1, 1),
    );
    // Both orders are there on the 4th: one leaves, one arrives.
    expect(
      (day(4).load, day(4).pets, day(4).arrivals, day(4).departures),
      (DayLoad.full, 3, 1, 1),
    );
    expect((day(5).load, day(5).pets), (DayLoad.partial, 2));
    expect(day(7).load, DayLoad.free);
    // A request holds no place but is shown on its days.
    expect(day(3).requests.single['id'], 'R');
    expect(day(8).load, DayLoad.free);
    // A visit takes the sitter whole.
    expect(day(12).load, DayLoad.full);
    expect(day(20).load, DayLoad.off);
    // One place: any pet fills the day.
    expect(
      sitterDay(orders, {}, d(2), boardingCapacity: 1, now: now).load,
      DayLoad.full,
    );
  });

  testWidgets('the calendar opens a day, shows its orders and closes it', (
    t,
  ) async {
    t.view.physicalSize = const Size(420, 2400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final work = _Work()
      ..loaded = true
      ..bookings = [
        _order('A', 'accepted', '2030-01-02', '2030-01-04'),
        _order('R', 'pending', '2030-01-10', '2030-01-11'),
      ];
    addTearDown(work.dispose);
    final listings = ListingStore(preferences: SharedPreferences.getInstance);
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: SitterCalendarCard(
              store: work,
              listings: listings,
              now: now,
            ),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('Yanvar 2030'), findsOneWidget);
    expect(find.text('Dam olish'), findsOneWidget);
    // A day with an agreed order lists it and cannot be closed.
    await t.tap(find.byKey(const ValueKey('day-2030-01-03')));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('daySheet')), findsOneWidget);
    expect(find.text('Madina Karimova'), findsOneWidget);
    expect(find.byKey(const ValueKey('toggleDayOff')), findsNothing);
    Navigator.pop(t.element(find.byKey(const ValueKey('daySheet'))));
    await t.pumpAndSettle();
    // A day with only a request warns that closing declines it.
    await t.tap(find.byKey(const ValueKey('day-2030-01-10')));
    await t.pumpAndSettle();
    expect(find.textContaining('1 ta so‘rov rad etiladi'), findsOneWidget);
    Navigator.pop(t.element(find.byKey(const ValueKey('daySheet'))));
    await t.pumpAndSettle();
    // A free day is closed and reopened from its sheet.
    await t.tap(find.byKey(const ValueKey('day-2030-01-20')));
    await t.pumpAndSettle();
    expect(find.text('Bo‘sh'), findsWidgets);
    await t.tap(find.byKey(const ValueKey('toggleDayOff')));
    await t.pumpAndSettle();
    expect(work.daysOff, {'2030-01-20'});
    expect(find.textContaining('Dam olish kuni — bu kunga'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('toggleDayOff')));
    await t.pumpAndSettle();
    expect(work.daysOff, isEmpty);
    Navigator.pop(t.element(find.byKey(const ValueKey('daySheet'))));
    await t.pumpAndSettle();
    // The months turn, and not back into the past.
    await t.tap(find.byKey(const ValueKey('calendarNext')));
    await t.pump();
    expect(find.text('Fevral 2030'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('calendarPrev')));
    await t.pump();
    expect(
      t
          .widget<IconButton>(find.byKey(const ValueKey('calendarPrev')))
          .onPressed,
      isNull,
    );
    expect(t.takeException(), isNull);
  });

  testWidgets('a request says when it competes or no longer fits', (t) async {
    t.view.physicalSize = const Size(420, 2400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final work = SitterWorkStore()
      ..loaded = true
      ..bookings = [
        {
          ..._order('A', 'pending', '2030-01-01', '2030-01-03'),
          'fits': true,
          'rivals': 1,
        },
        {
          ..._order('B', 'pending', '2030-01-02', '2030-01-04'),
          'fits': false,
          'rivals': 0,
        },
        {
          ..._order('C', 'pending', '2030-01-06', '2030-01-10'),
          'fits': true,
          'rivals': 0,
        },
      ];
    addTearDown(work.dispose);
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: Column(
              children: [
                for (final b in work.bookings)
                  SitterOrderActions(store: work, booking: b),
              ],
            ),
          ),
        ),
      ),
    );
    await t.pump();
    expect(find.byKey(const ValueKey('requestRivals-A')), findsOneWidget);
    expect(find.byKey(const ValueKey('acceptOrder-A')), findsOneWidget);
    // No place left: it can only be declined.
    expect(find.byKey(const ValueKey('requestFull-B')), findsOneWidget);
    expect(find.byKey(const ValueKey('acceptOrder-B')), findsNothing);
    expect(find.byKey(const ValueKey('rejectOrder-B')), findsOneWidget);
    expect(find.byKey(const ValueKey('requestRivals-C')), findsNothing);
    expect(find.byKey(const ValueKey('requestFull-C')), findsNothing);
    expect(find.byKey(const ValueKey('acceptOrder-C')), findsOneWidget);
  });

  test('a closed day has no places and the first free day skips it', () async {
    final s = CustomerStore(
      feedRepository: const FixtureCustomerFeedRepository(delay: Duration.zero),
      petSession: CustomerPetSession(),
    );
    addTearDown(s.dispose);
    final today = calendarDate(DateTime.now());
    String key(int n) =>
        CustomerStore.dayKey(DateTime(today.year, today.month, today.day + n));
    final sitter = <String, dynamic>{
      'id': 'x.boarding',
      'service': 0,
      'capacity': 2,
      'busy': <Object>[],
      'closed': [key(0), key(1), key(5)],
    };
    DateTime day(int n) => DateTime(today.year, today.month, today.day + n);
    expect(s.availablePlaces(sitter, from: day(0)), 0);
    expect(s.availablePlaces(sitter, from: day(2)), 2);
    // A stay through a closed day is not possible.
    expect(s.availablePlaces(sitter, from: day(4), to: day(6)), 0);
    expect(s.firstAvailableDate(sitter), day(2));
    expect(CustomerStore.bookingHorizonDays, 30);
  });
}
