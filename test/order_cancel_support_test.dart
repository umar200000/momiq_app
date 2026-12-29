import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:momiq_app/core/localization/app_language.dart';
import 'package:momiq_app/features/customer/data/customer_store.dart';
import 'package:momiq_app/features/customer/presentation/cancel_reason_page.dart';
import 'package:momiq_app/features/customer/presentation/customer_bookings.dart';
import 'package:momiq_app/features/customer/presentation/order_support.dart';
import 'package:momiq_app/features/home/data/sitter_work_store.dart';
import 'package:momiq_app/features/home/presentation/sitter_work_views.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'feed_fixture.dart';

Map<String, dynamic> _order(String id, String status) => {
  'id': id,
  'status': status,
  'sitter': 'abc.boarding',
  'sitterName': 'Nilufar Enaga',
  'service': 0,
  'price': 90000,
  'pet': {'id': 'p1', 'name': 'Momi', 'type': 'Mushuk', 'photo': null},
  'pets': [
    {'id': 'p1', 'name': 'Momi', 'type': 'Mushuk', 'photo': null},
  ],
  'from': '2020-01-10',
  'to': '2030-01-12',
  'updated': '2030-01-09T08:00:00+00:00',
  'address': {'address': 'Chilonzor 5', 'lat': 41.3, 'lon': 69.2},
  'petPassports': <String, dynamic>{},
  'customerId': 'c1',
  'customer': {'first': 'Madina', 'last': 'Karimova', 'phone': '998900000000'},
  if (status != 'pending') 'accepted': '2030-01-09T08:00:00+00:00',
  if (status == 'active')
    'received': {'time': '2030-01-10T09:30:00+00:00', 'count': 1},
};

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppLanguage.current.value = 'uz';
    SupportContact.debugSet('Rakhmdjonov');
  });
  tearDown(() {
    SupportContact.debugSet(null);
    SupportContact.openOverride = null;
  });

  Future<void> show(WidgetTester t, Widget page) async {
    t.view.physicalSize = const Size(420, 2600);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(home: page));
    await t.pumpAndSettle();
  }

  Future<CustomerStore> customer(List<Map<String, dynamic>> orders) async {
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

  /// Opens the reason page from a button and reports what it popped with.
  Future<List<String?>> reasonPage(
    WidgetTester t, {
    required bool sitter,
  }) async {
    final got = <String?>[];
    await show(
      t,
      Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () async => got.add(
              await Navigator.push<String>(
                context,
                MaterialPageRoute(
                  builder: (_) => CancelReasonPage(sitter: sitter),
                ),
              ),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    return got;
  }

  testWidgets('cancelling needs one of the ready reasons', (t) async {
    final got = await reasonPage(t, sitter: false);
    expect(cancelReasons(sitter: false).length, 8);
    expect(cancelReasons(sitter: true).length, 8);
    expect(find.text('Rejalarim o‘zgardi'), findsOneWidget);
    expect(find.text('Sabab enagaga ko‘rinadi.'), findsOneWidget);

    await t.tap(find.byKey(const ValueKey('confirmCancel')));
    await t.pump();
    expect(find.text('Sababni tanlang yoki o‘zingiz yozing.'), findsOneWidget);
    expect(got, isEmpty);

    await t.tap(find.byKey(const ValueKey('cancelReason-2')));
    await t.pump();
    await t.tap(find.byKey(const ValueKey('confirmCancel')));
    await t.pumpAndSettle();
    expect(got, ['Boshqa enaga topdim']);
  });

  testWidgets('or a reason in the user’s own words', (t) async {
    final got = await reasonPage(t, sitter: true);
    expect(find.text('Bu sanalarda band bo‘lib qoldim'), findsOneWidget);
    expect(find.text('Sabab mijozga ko‘rinadi.'), findsOneWidget);
    expect(find.byKey(const ValueKey('cancelReasonText')), findsNothing);

    await t.tap(find.byKey(const ValueKey('cancelReason-8')));
    await t.pump();
    await t.tap(find.byKey(const ValueKey('confirmCancel')));
    await t.pump();
    expect(find.text('Sababni yozing.'), findsOneWidget);
    expect(got, isEmpty);

    await t.enterText(
      find.byKey(const ValueKey('cancelReasonText')),
      '  Ta’mir boshlandi  ',
    );
    await t.tap(find.byKey(const ValueKey('confirmCancel')));
    await t.pumpAndSettle();
    expect(got, ['Ta’mir boshlandi']);
  });

  testWidgets('with the pet in care the customer is sent to support', (
    t,
  ) async {
    final opened = <Uri>[];
    SupportContact.openOverride = (uri) async {
      opened.add(uri);
      return true;
    };
    final s = await customer([_order('BCARE', 'active')]);
    await show(t, CustomerBookingDetail(store: s, id: 'BCARE'));
    expect(find.byKey(const ValueKey('cancelBooking')), findsNothing);
    expect(find.byKey(const ValueKey('supportCard')), findsOneWidget);
    expect(find.widgetWithText(SelectableText, 'BCARE'), findsOneWidget);
    expect(find.text('Telegram · @Rakhmdjonov'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('contactSupport')));
    await t.pump();
    expect(opened, [Uri.parse('https://t.me/Rakhmdjonov')]);
    expect(t.takeException(), isNull);
  });

  testWidgets('before that the customer cancels with a reason', (t) async {
    final s = await customer([_order('B1', 'accepted')]);
    await show(t, CustomerBookingDetail(store: s, id: 'B1'));
    expect(find.byKey(const ValueKey('supportCard')), findsNothing);
    await t.tap(find.byKey(const ValueKey('cancelBooking')));
    await t.pumpAndSettle();
    expect(find.text('Sababini ko‘rsating'), findsOneWidget);
    expect(find.text('Safarim bekor bo‘ldi'), findsOneWidget);
  });

  testWidgets('the sitter cancels an accepted order with a reason', (t) async {
    final s = sitter([_order('B2', 'accepted')]);
    await show(t, SitterOrderDetail(store: s, id: 'B2'));
    expect(find.byKey(const ValueKey('supportCard')), findsNothing);
    final cancel = find.byKey(const ValueKey('cancelOrder-B2'));
    await t.ensureVisible(cancel);
    await t.tap(cancel);
    await t.pumpAndSettle();
    expect(find.text('Buyurtmani bekor qilish'), findsWidgets);
    expect(find.text('Sog‘lig‘im yomonlashdi'), findsOneWidget);
    // Leaving the page without a reason cancels nothing.
    await t.pageBack();
    await t.pumpAndSettle();
    expect(s.bookings.single['status'], 'accepted');
  });

  testWidgets('a new request is declined with a reason too', (t) async {
    final s = sitter([_order('B1', 'pending')]);
    await show(
      t,
      Scaffold(
        body: SingleChildScrollView(child: SitterOrdersView(store: s)),
      ),
    );
    await t.tap(find.byKey(const ValueKey('rejectOrder-B1')));
    await t.pumpAndSettle();
    expect(find.text('So‘rovni rad etish'), findsWidgets);
    expect(find.text('Uyimda joy qolmadi'), findsOneWidget);
  });

  testWidgets('with the pet in care the sitter is sent to support', (t) async {
    final s = sitter([_order('BCARE', 'active')]);
    await show(t, SitterOrderDetail(store: s, id: 'BCARE'));
    expect(find.byKey(const ValueKey('cancelOrder-BCARE')), findsNothing);
    expect(find.byKey(const ValueKey('supportCard')), findsOneWidget);
    expect(find.textContaining('faqat support yakunlay oladi'), findsOneWidget);
  });

  testWidgets('no support button when the operator removed the contact', (
    t,
  ) async {
    SupportContact.debugSet('');
    final s = sitter([_order('BCARE', 'active')]);
    await show(t, SitterOrderDetail(store: s, id: 'BCARE'));
    expect(find.byKey(const ValueKey('supportCard')), findsNothing);
    expect(find.byKey(const ValueKey('contactSupport')), findsNothing);
  });

  testWidgets('both sides see who ended the order and why', (t) async {
    final s = await customer([
      {
        ..._order('B1', 'cancelled'),
        'cancelledBy': 'sitter',
        'cancelReason': 'Sog‘lig‘im yomonlashdi',
      },
    ]);
    await show(t, CustomerBookingDetail(store: s, id: 'B1'));
    expect(find.text('Enaga bekor qildi'), findsOneWidget);
    expect(find.text('Sog‘lig‘im yomonlashdi'), findsOneWidget);

    final w = sitter([
      {
        ..._order('B3', 'completed'),
        'adminClosed': {
          'time': '2030-01-11T10:00:00+00:00',
          'note': 'Egasi erta qaytdi',
          'from': 'active',
        },
      },
    ]);
    await show(t, SitterOrderDetail(store: w, id: 'B3'));
    expect(
      find.text('Support buyurtmani muddatidan oldin yakunladi'),
      findsOneWidget,
    );
    expect(find.text('Egasi erta qaytdi'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
