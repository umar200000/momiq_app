import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:momiq_app/core/localization/app_language.dart';
import 'package:momiq_app/features/customer/data/customer_store.dart';
import 'package:momiq_app/features/customer/presentation/customer_bookings.dart';
import 'package:momiq_app/features/customer/presentation/customer_home_page.dart';
import 'package:momiq_app/features/customer/presentation/order_contact.dart';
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
  'from': '2030-01-10',
  'to': '2030-01-12',
  'updated': '2030-01-09T08:00:00+00:00',
  if (status != 'pending') 'accepted': '2030-01-09T08:00:00+00:00',
  if (['active', 'completed'].contains(status))
    'received': {'time': '2030-01-10T09:30:00+00:00', 'count': 2},
  if (status == 'completed')
    'returned': {'time': '2030-01-12T18:00:00+00:00', 'count': 1},
};

Map<String, dynamic> _message(String booking, String text, bool mine) => {
  'id': '$booking-$text',
  'sitter': 'abc.boarding',
  'booking': booking,
  'mine': mine,
  'text': text,
  'image': null,
  'time': '2030-01-09T10:00:00+00:00',
};

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppLanguage.current.value = 'uz';
  });
  Future<CustomerStore> store(
    List<Map<String, dynamic>> orders, [
    List<Map<String, dynamic>> messages = const [],
  ]) async {
    final s = CustomerStore(
      feedRepository: const FixtureCustomerFeedRepository(),
      petSession: CustomerPetSession(),
    );
    await s.load();
    await s.update((d) {
      d['bookings'] = orders;
      d['messages'] = messages;
    });
    addTearDown(s.dispose);
    return s;
  }

  Future<void> open(WidgetTester t, Widget page) async {
    t.view.physicalSize = const Size(400, 2400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(home: page));
    await t.pumpAndSettle();
  }

  testWidgets('an accepted order is active, cancellable and opens its chat', (
    t,
  ) async {
    final s = await store([_order('B1', 'accepted'), _order('B0', 'pending')]);
    await open(
      t,
      Scaffold(
        body: SingleChildScrollView(child: CustomerOrders(store: s)),
      ),
    );
    expect(find.text('Faol 1'), findsOneWidget);
    expect(find.text('Kutilmoqda 1'), findsOneWidget);
    expect(find.text('Qabul qilingan'), findsOneWidget);
    await t.tap(find.text('Momi'));
    await t.pumpAndSettle();
    expect(find.text('Enaga so‘rovni qabul qildi'), findsOneWidget);
    expect(find.text('Enaga bilan yozishish'), findsOneWidget);
    // Cancelling moved to the support page of the order.
    expect(find.text('Bekor qilish'), findsNothing);
    expect(find.byKey(const ValueKey('orderSupport')), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets(
    'in care the order shows the photo step and cannot be cancelled',
    (t) async {
      final s = await store([_order('B1', 'active')]);
      await open(t, CustomerBookingDetail(store: s, id: 'B1'));
      expect(find.text('Enaga hayvonni qabul qildi'), findsOneWidget);
      expect(find.text('10.01.2030, ${_hour(9, 30)}'), findsOneWidget);
      expect(find.text('Bekor qilish'), findsNothing);
      expect(find.text('Enaga bilan yozishish'), findsOneWidget);
    },
  );

  testWidgets(
    'a finished order keeps its chat readable and asks for a review',
    (t) async {
      final s = await store(
        [_order('B2', 'accepted'), _order('B1', 'completed')],
        [
          _message('B1', 'Eski xabar', true),
          _message('B2', 'Yangi xabar', false),
        ],
      );
      // The chat list holds the open chat only.
      await open(
        t,
        Scaffold(
          body: SingleChildScrollView(child: CustomerChatList(store: s)),
        ),
      );
      expect(find.byKey(const ValueKey('customerThread-B2')), findsOneWidget);
      expect(find.byKey(const ValueKey('customerThread-B1')), findsNothing);
      expect(find.text('Yangi xabar'), findsOneWidget);
      expect(find.text('Eski xabar'), findsNothing);

      await open(t, CustomerBookingDetail(store: s, id: 'B1'));
      expect(find.text('Hayvon egasiga topshirildi'), findsOneWidget);
      expect(find.text('Baho va fikr'), findsOneWidget);
      await t.tap(find.text('Yozishmalarni ko‘rish'));
      await t.pumpAndSettle();
      expect(find.text('Eski xabar'), findsOneWidget);
      expect(find.text('Yangi xabar'), findsNothing); // the other order's chat
      expect(find.byKey(const ValueKey('customerChatInput')), findsNothing);
      expect(
        find.text('Buyurtma tugagan. Yozishmalar faqat o‘qish uchun.'),
        findsOneWidget,
      );
      expect(t.takeException(), isNull);
    },
  );

  // The home page animates without end; still it must come to rest here.
  Future<void> openHome(WidgetTester t, CustomerStore s) async {
    t.view.physicalSize = const Size(400, 2400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        key: UniqueKey(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: child!,
        ),
        home: CustomerHomePage(store: s),
      ),
    );
    for (var i = 0; i < 8; i++) {
      await t.pump(const Duration(milliseconds: 300));
    }
    // The page's timers end with it.
    addTearDown(() async {
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 30));
    });
  }

  testWidgets('a finished order asks for its review once', (t) async {
    final s = await store([_order('B1', 'completed'), _order('B0', 'active')]);
    await openHome(t, s);
    // The review comes up by itself, with no stars chosen.
    expect(find.byKey(const ValueKey('reviewSheet')), findsOneWidget);
    expect(find.text('Parvarish qanday o‘tdi?'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('reviewSheet')),
        matching: find.byIcon(Icons.star_rounded),
      ),
      findsNothing,
    );
    // Closed without a rating, it does not come back on the next update...
    await t.tap(find.byKey(const ValueKey('pageBack')));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    await t.pump(const Duration(seconds: 1));
    expect(find.byKey(const ValueKey('reviewSheet')), findsNothing);
    await s.update((d) => d['language'] = 'uz');
    await t.pump(const Duration(seconds: 1));
    expect(find.byKey(const ValueKey('reviewSheet')), findsNothing);
    // ...nor when the app is opened again; the order itself still offers it.
    await openHome(t, s);
    expect(find.byKey(const ValueKey('reviewSheet')), findsNothing);
    await open(t, CustomerBookingDetail(store: s, id: 'B1'));
    expect(find.byKey(const ValueKey('reviewFromDetail')), findsOneWidget);
    expect(find.byKey(const ValueKey('myReview')), findsNothing);
  });

  testWidgets('the sitter can be called only while the order is under way', (
    t,
  ) async {
    final dialled = <Uri>[];
    dialOverride = (uri) async {
      dialled.add(uri);
      return true;
    };
    addTearDown(() => dialOverride = null);
    // The server sends the number for an accepted or active order only.
    final s = await store([
      {..._order('B1', 'active'), 'sitterPhone': '998901112233'},
      _order('B2', 'pending'),
      _order('B3', 'completed'),
    ]);
    await open(t, CustomerBookingDetail(store: s, id: 'B1'));
    expect(find.byKey(const ValueKey('orderSitter')), findsOneWidget);
    expect(find.text('+998901112233'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('callPhone')));
    await t.pump();
    expect(dialled.single.toString(), 'tel:+998901112233');
    for (final id in ['B2', 'B3']) {
      await open(t, CustomerBookingDetail(store: s, id: id));
      // The sitter is named, but there is no number and nothing to call.
      expect(find.byKey(const ValueKey('orderSitter')), findsOneWidget);
      expect(find.byKey(const ValueKey('callPhone')), findsNothing);
      expect(find.textContaining('+998'), findsNothing);
    }
  });

  testWidgets('a given review is shown and cannot be changed', (t) async {
    final s = await store([
      {
        ..._order('B1', 'completed'),
        'review': {'stars': 4, 'text': 'Juda yaxshi qaradi', 'date': 'x'},
      },
    ]);
    await open(t, CustomerBookingDetail(store: s, id: 'B1'));
    expect(find.byKey(const ValueKey('myReview')), findsOneWidget);
    expect(find.text('Sizning bahoyingiz'), findsOneWidget);
    expect(find.text('Juda yaxshi qaradi'), findsOneWidget);
    expect(find.byIcon(Icons.star_rounded), findsNWidgets(4));
    expect(find.byKey(const ValueKey('reviewFromDetail')), findsNothing);
    expect(find.text('Fikrni tahrirlash'), findsNothing);
    // A reviewed order is not asked about again.
    await openHome(t, s);
    expect(find.byKey(const ValueKey('reviewSheet')), findsNothing);
  });

  testWidgets('ready phrases follow the stars and write the review', (t) async {
    final s = await store([_order('B1', 'completed')]);
    await open(
      t,
      CustomerReviewPage(store: s, booking: s.list('bookings').single),
    );
    String text() => t
        .widget<TextFormField>(find.byKey(const ValueKey('reviewText')))
        .controller!
        .text;
    // Nothing is chosen for the customer: no stars, so no phrases yet, and
    // the review cannot be sent.
    expect(find.byIcon(Icons.star_rounded), findsNothing);
    expect(find.byType(FilterChip), findsNothing);
    await t.tap(find.byKey(const ValueKey('sendReview')));
    await t.pump();
    expect(find.text('Avval yulduzchalar bilan baho qo‘ying.'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('reviewStar-5')));
    await t.pump();
    expect(find.byIcon(Icons.star_rounded), findsNWidgets(5));
    expect(find.text('Sizga nima yoqdi?'), findsOneWidget);
    expect(find.byType(FilterChip), findsNWidgets(6));
    await t.tap(find.text('Uyi toza va xavfsiz'));
    await t.pump();
    await t.tap(find.text('Albatta yana murojaat qilaman'));
    await t.pump();
    expect(text(), 'Uyi toza va xavfsiz. Albatta yana murojaat qilaman.');
    // A second tap takes the phrase out again.
    await t.tap(find.text('Uyi toza va xavfsiz'));
    await t.pump();
    expect(text(), 'Albatta yana murojaat qilaman.');

    // Fewer stars bring phrases about what to improve; praise leaves the text.
    await t.tap(find.byKey(const ValueKey('reviewStar-2')));
    await t.pump();
    expect(find.text('Enaga nimani yaxshilashi kerak?'), findsOneWidget);
    expect(find.text('Albatta yana murojaat qilaman'), findsNothing);
    expect(text(), '');
    await t.tap(find.text('Xabarlarga javob bermadi'));
    await t.pump();
    expect(text(), 'Xabarlarga javob bermadi.');
    for (var stars = 1; stars <= 5; stars++) {
      expect(reviewSuggestions(stars).length, 6);
    }
  });
}

/// The steps are shown in the phone's time zone.
String _hour(int hour, int minute) {
  final t = DateTime.utc(2030, 1, 10, hour, minute).toLocal();
  return '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
}
