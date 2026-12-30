import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:momiq_app/core/localization/app_language.dart';
import 'package:momiq_app/features/customer/presentation/cancel_reason_page.dart';
import 'package:momiq_app/features/customer/presentation/customer_bookings.dart';
import 'package:momiq_app/features/customer/presentation/order_support.dart';
import 'package:momiq_app/features/customer/presentation/customer_widgets.dart';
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

  Future<void> openSupport(WidgetTester t) async {
    final button = find.byKey(const ValueKey('orderSupport'));
    await t.ensureVisible(button);
    await t.tap(button);
    await t.pumpAndSettle();
    expect(find.text('Qanday yordam kerak?'), findsOneWidget);
  }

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
    // The order page itself only leads to support; nothing is cancelled there.
    expect(find.text('Bekor qilish'), findsNothing);
    await openSupport(t);
    expect(find.widgetWithText(SelectableText, 'BCARE'), findsOneWidget);
    expect(find.text('Muddatidan oldin tugatish'), findsOneWidget);
    expect(find.byKey(const ValueKey('cancelFromSupport')), findsNothing);
    expect(find.text('Telegram · @Rakhmdjonov'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('contactSupport')));
    await t.pump();
    expect(opened, [Uri.parse('https://t.me/Rakhmdjonov')]);
    expect(t.takeException(), isNull);
  });

  testWidgets('before that the customer cancels from the support page', (
    t,
  ) async {
    final s = await customer([_order('B1', 'accepted')]);
    await show(t, CustomerBookingDetail(store: s, id: 'B1'));
    expect(find.text('Bekor qilish'), findsNothing);
    await openSupport(t);
    expect(find.textContaining('enagaga ko‘rinadi'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('cancelFromSupport')));
    await t.pumpAndSettle();
    expect(find.text('Sababini ko‘rsating'), findsOneWidget);
    await t.tap(find.text('Safarim bekor bo‘ldi'));
    await t.pump();
    await t.tap(find.byKey(const ValueKey('confirmCancel')));
    await t.pumpAndSettle();
    // Both pages close and the cancel is sent; this store has no server, so
    // the order page reports that it failed.
    expect(find.text('Qanday yordam kerak?'), findsNothing);
    expect(find.text('Sababini ko‘rsating'), findsNothing);
    expect(
      find.text('Amal bajarilmadi. Qayta urinib ko‘ring.'),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('orderSupport')), findsOneWidget);
  });

  testWidgets('the sitter cancels an accepted order from the support page', (
    t,
  ) async {
    final s = sitter([_order('B2', 'accepted')]);
    await show(t, SitterOrderDetail(store: s, id: 'B2'));
    expect(find.text('Buyurtmani bekor qilish'), findsNothing);
    await openSupport(t);
    expect(find.textContaining('mijozga ko‘rinadi'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('cancelFromSupport')));
    await t.pumpAndSettle();
    expect(find.text('Sog‘lig‘im yomonlashdi'), findsOneWidget);
    // Leaving without a reason cancels nothing and returns to support.
    await t.pageBack();
    await t.pumpAndSettle();
    expect(find.text('Qanday yordam kerak?'), findsOneWidget);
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
    await openSupport(t);
    expect(find.byKey(const ValueKey('cancelFromSupport')), findsNothing);
    expect(find.textContaining('o‘zingiz bekor qila olmaysiz'), findsOneWidget);
    expect(find.byKey(const ValueKey('contactSupport')), findsOneWidget);
  });

  testWidgets('without a support contact the page still explains cancelling', (
    t,
  ) async {
    SupportContact.debugSet('');
    final s = sitter([_order('B2', 'accepted')]);
    await show(t, SitterOrderDetail(store: s, id: 'B2'));
    await openSupport(t);
    expect(find.byKey(const ValueKey('contactSupport')), findsNothing);
    expect(find.byKey(const ValueKey('cancelFromSupport')), findsOneWidget);
  });

  testWidgets('taking and handing back look different', (t) async {
    final s = sitter([
      _order('B2', 'accepted'),
      {..._order('B3', 'active'), 'to': '2020-01-12'}, // its last day has come
    ]);
    await show(
      t,
      Scaffold(
        body: SingleChildScrollView(child: SitterOrdersView(store: s)),
      ),
    );
    await t.tap(find.byKey(const ValueKey('sitterOrderTab-1')));
    await t.pump();
    Color? fill(String id) => t
        .widget<FilledButton>(find.byKey(ValueKey('openStep-$id')))
        .style
        ?.backgroundColor
        ?.resolve({});
    expect(fill('B2'), stageReceive);
    expect(fill('B3'), stageReturn);
    expect(find.byIcon(Icons.login_rounded), findsOneWidget);
    expect(find.byIcon(Icons.logout_rounded), findsOneWidget);
    expect(find.byKey(const ValueKey('statusChip-accepted')), findsOneWidget);
    expect(find.byKey(const ValueKey('statusChip-active')), findsOneWidget);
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
