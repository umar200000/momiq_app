import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:momiq_app/core/widgets/swipe_to_confirm.dart';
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
        {..._booking('B2', 'accepted', photo), 'from': '2020-01-10'},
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
          'booking': 'B2',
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
    // An accepted order leads to its page, where the pet is photographed.
    expect(find.byKey(const ValueKey('openStep-B2')), findsOneWidget);
    expect(find.text('Hayvonni qabul qilish'), findsOneWidget);
    expect(find.byKey(const ValueKey('acceptOrder-B1')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('sitterOrderTab-2')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('sitterOrder-B3')));
    await tester.pumpAndSettle();
    expect(find.text('Buyurtma tafsilotlari'), findsOneWidget);
    expect(find.text('+998900000000'), findsOneWidget);
    expect(find.text('Chilonzor 5'), findsOneWidget);
    expect(find.text('Rahmat'), findsOneWidget);
    expect(find.byType(SwipeToConfirm), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('taking the pet needs a photo and a full swipe', (tester) async {
    final sent = <String>[];
    SitterStepPanel.pickOverride = (source) async {
      sent.add(source.name);
      return photo;
    };
    addTearDown(() => SitterStepPanel.pickOverride = null);
    final store = await open(
      tester,
      (store) => SitterOrderDetail(store: store, id: 'B2'),
      page: true,
    );
    final swipe = find.byKey(const ValueKey('stepSwipe'));
    await tester.ensureVisible(swipe);
    await tester.pump();
    expect(find.text('Qabul qildim'), findsOneWidget);
    expect(tester.widget<SwipeToConfirm>(swipe).enabled, isFalse);
    // Without a photo the button only says what is missing.
    await tester.tap(swipe);
    await tester.pump();
    expect(find.text('Avval hayvonni rasmga oling.'), findsOneWidget);
    // The notice leaves: its timer starts once it has slid in.
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('stepCamera')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('stepGallery')));
    await tester.pump();
    expect(sent, [ImageSource.camera.name, ImageSource.gallery.name]);
    expect(find.text('2 / 5 ta rasm'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('stepShotRemove-1')));
    await tester.pump();
    expect(find.text('1 / 5 ta rasm'), findsOneWidget);
    expect(tester.widget<SwipeToConfirm>(swipe).enabled, isTrue);

    // A short drag springs back and confirms nothing.
    final thumb = find.byKey(const ValueKey('swipeThumb'));
    await tester.drag(thumb, const Offset(120, 0));
    await tester.pumpAndSettle();
    expect(store.bookings[1]['status'], 'accepted');
    expect(find.byType(CircularProgressIndicator), findsNothing);
    // The full drag confirms; without a server the step fails and resets.
    await tester.drag(thumb, const Offset(600, 0));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(
      find.text('Amal bajarilmadi. Qayta urinib ko‘ring.'),
      findsOneWidget,
    );
    expect(tester.widget<SwipeToConfirm>(swipe).enabled, isTrue); // again

    // In care, the same page asks for the handover instead.
    store
      ..bookings = [
        {
          ..._booking('B2', 'active', photo),
          // The last day has come: the pet can be handed back.
          'from': '2020-01-10',
          'to': '2020-01-12',
          'accepted': '2030-01-09T08:00:00+00:00',
          'received': {'time': '2030-01-10T09:30:00+00:00', 'count': 1},
        },
      ]
      ..notifyListeners();
    await tester.pump();
    expect(find.text('Topshirdim'), findsOneWidget);
    expect(find.text('0 / 5 ta rasm'), findsOneWidget); // photos start anew
    expect(find.text('Enaga hayvonni qabul qildi'), findsOneWidget);
    expect(find.byKey(const ValueKey('bookingSteps')), findsOneWidget);
  });

  testWidgets('the pet cannot be taken before the order starts', (
    tester,
  ) async {
    SitterStepPanel.pickOverride = (_) async => photo;
    addTearDown(() => SitterStepPanel.pickOverride = null);
    final store = await open(
      tester,
      (store) => SitterOrderDetail(store: store, id: 'B2'),
      page: true,
    );
    store
      ..bookings =
          [_booking('B2', 'accepted', photo)] // starts in 2030
      ..notifyListeners();
    await tester.pump();
    final swipe = find.byKey(const ValueKey('stepSwipe'));
    await tester.ensureVisible(swipe);
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('stepCamera')));
    await tester.pump();
    expect(tester.widget<SwipeToConfirm>(swipe).enabled, isFalse);
    expect(find.textContaining('kuni boshlanadi'), findsOneWidget);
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

  testWidgets('sitter opens the chat of an accepted order from the chat list', (
    tester,
  ) async {
    await open(tester, (store) => SitterChatsView(store: store));
    expect(find.byKey(const ValueKey('sitterThread-B2')), findsOneWidget);
    expect(find.text('Madina Karimova'), findsOneWidget);
    expect(find.text('Salom'), findsOneWidget);
    await tester.tap(find.text('Madina Karimova'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('sitterChatInput')), findsOneWidget);
    expect(find.text('Salom'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a chat opens with the accepted order and ends with it', (
    tester,
  ) async {
    final store = await open(
      tester,
      (store) =>
          SitterChatPage(store: store, booking: 'B2', name: 'Madina Karimova'),
      page: true,
    );
    final input = find.byKey(const ValueKey('sitterChatInput'));
    expect(tester.widget<TextField>(input).enabled, isTrue);
    store
      ..bookings = [_booking('B2', 'pending', photo)]
      ..notifyListeners();
    await tester.pump();
    expect(tester.widget<TextField>(input).enabled, isFalse);
    expect(
      find.text('Chat buyurtma qabul qilingach ochiladi.'),
      findsOneWidget,
    );
    // After the handover the messages stay, but there is nothing to type into.
    store
      ..bookings = [_booking('B2', 'completed', photo)]
      ..notifyListeners();
    await tester.pump();
    expect(store.threads, isEmpty);
    expect(find.text('Salom'), findsOneWidget);
    expect(input, findsNothing);
    expect(
      find.text('Buyurtma tugagan. Yozishmalar faqat o‘qish uchun.'),
      findsOneWidget,
    );
  });
}
