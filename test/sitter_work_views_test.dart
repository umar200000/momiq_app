import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:momiq_app/core/localization/app_language.dart';
import 'package:momiq_app/features/home/data/sitter_work_store.dart';
import 'package:momiq_app/features/home/presentation/sitter_work_views.dart';

Map<String, dynamic> _booking(String id, String status, String photo) => {
  'id': id,
  'status': status,
  'sitter': 'abc.boarding',
  'service': 0,
  'price': 90000,
  'pet': {'id': 'p1', 'name': 'Momi', 'type': 'Mushuk', 'photo': photo},
  'pets': [
    {'id': 'p1', 'name': 'Momi', 'type': 'Mushuk', 'photo': photo},
  ],
  'from': '2030-01-10',
  'to': '2030-01-12',
  'address': {'address': 'Chilonzor 5', 'lat': 41.3, 'lon': 69.2},
  'petPassports': {'p1': photo},
  'customerId': 'c1',
  'customer': {'first': 'Madina', 'last': 'Karimova', 'phone': '998900000000'},
};

void main() {
  final photo = base64Encode(
    File('assets/images/momiq_wordmark.png').readAsBytesSync(),
  );
  Future<SitterWorkStore> open(
    WidgetTester tester,
    Widget Function(SitterWorkStore) view, {
    bool page = false,
  }) async {
    AppLanguage.current.value = 'uz';
    tester.view.physicalSize = const Size(420, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final store = SitterWorkStore()
      ..bookings = [
        _booking('B1', 'pending', photo),
        _booking('B2', 'active', photo),
        {
          ..._booking('B3', 'completed', photo),
          'review': {'stars': 4, 'text': 'Rahmat'},
        },
      ]
      ..customers = {
        'c1': {'name': 'Madina Karimova', 'photo': null, 'blocked': false},
      }
      ..messages = [
        {
          'id': 'm1',
          'customer': 'c1',
          'sitter': 'abc.boarding',
          'mine': false,
          'text': 'Salom',
          'image': null,
          'time': '2030-01-01T10:00:00+00:00',
        },
      ];
    addTearDown(store.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: page
            ? view(store)
            : Scaffold(body: SingleChildScrollView(child: view(store))),
      ),
    );
    await tester.pump();
    return store;
  }

  testWidgets('sitter sees requests by status with the matching actions', (
    tester,
  ) async {
    await open(tester, (store) => SitterOrdersView(store: store));
    expect(find.text('Yangi 1'), findsOneWidget);
    expect(find.text('Faol 1'), findsOneWidget);
    expect(find.text('Tarix 1'), findsOneWidget);
    expect(find.byKey(const ValueKey('acceptOrder-B1')), findsOneWidget);
    expect(find.byKey(const ValueKey('rejectOrder-B1')), findsOneWidget);
    expect(find.text('Madina Karimova'), findsOneWidget);
    expect(find.text('270 000 so‘m'), findsOneWidget); // 90 000 × 3 days

    await tester.tap(find.byKey(const ValueKey('sitterOrderTab-1')));
    await tester.pump();
    expect(find.byKey(const ValueKey('completeOrder-B2')), findsOneWidget);
    expect(find.byKey(const ValueKey('acceptOrder-B1')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('sitterOrderTab-2')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('sitterOrder-B3')));
    await tester.pumpAndSettle();
    expect(find.text('Buyurtma tafsilotlari'), findsOneWidget);
    expect(find.text('+998900000000'), findsOneWidget);
    expect(find.text('Chilonzor 5'), findsOneWidget);
    expect(find.text('Rahmat'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('an empty status tab explains itself', (tester) async {
    final store = await open(tester, (store) => SitterOrdersView(store: store));
    store
      ..bookings = [_booking('B2', 'active', photo)]
      ..notifyListeners();
    await tester.pump();
    expect(find.byKey(const ValueKey('emptySitterOrders-0')), findsOneWidget);
    expect(find.text('Yangi so‘rov yo‘q'), findsOneWidget);
  });

  testWidgets('sitter opens a client thread from the chat list', (
    tester,
  ) async {
    await open(tester, (store) => SitterChatsView(store: store));
    expect(find.text('Madina Karimova'), findsOneWidget);
    expect(find.text('Salom'), findsOneWidget);
    await tester.tap(find.text('Madina Karimova'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('sitterChatInput')), findsOneWidget);
    expect(find.text('Salom'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the chat stays closed until the sitter accepts the order', (
    tester,
  ) async {
    final store = await open(
      tester,
      (store) => SitterChatPage(
        store: store,
        customer: 'c1',
        listing: 'abc.boarding',
        name: 'Madina Karimova',
      ),
      page: true,
    );
    TextField input() =>
        tester.widget(find.byKey(const ValueKey('sitterChatInput')));
    expect(input().enabled, isTrue);
    store
      ..bookings = [_booking('B1', 'pending', photo)]
      ..notifyListeners();
    await tester.pump();
    expect(input().enabled, isFalse);
    expect(store.threads.single['text'], 'Salom'); // old messages stay readable
    expect(
      find.text('Chat buyurtma qabul qilingach ochiladi.'),
      findsOneWidget,
    );
  });
}
