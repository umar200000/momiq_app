import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:momiq_app/features/customer/data/customer_api.dart';
import 'package:momiq_app/features/customer/data/customer_feed_repository.dart';
import 'package:momiq_app/features/customer/data/customer_store.dart';
import 'package:momiq_app/features/home/data/sitter_work_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Runs against a real backend:
/// flutter test --dart-define=MOMIQ_INTEGRATION=true
///   --dart-define=MOMIQ_API_URL=http://127.0.0.1:8080/api test/marketplace_integration_test.dart
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'customer books a published sitter; both sides chat, finish and review',
    () async {
      HttpOverrides.global = null;
      String image(String name) =>
          base64Encode(File('assets/images/$name').readAsBytesSync());
      final run = (DateTime.now().millisecondsSinceEpoch % 100000)
          .toString()
          .padLeft(5, '0');

      SharedPreferences.setMockInitialValues({});
      await CustomerApi.login('9989011$run', '111111', customer: false);
      final sitterApi = CustomerApi.active!;
      final sitterAccount = Map<String, dynamic>.from(
        (await sitterApi.request('GET', '/me'))['account'],
      );
      sitterAccount['profile'] = {
        'first': 'Sinov',
        'last': 'Enaga',
        'photo': null,
      };
      sitterAccount['sitterProfile'] = {
        'years': 2,
        'about': 'TEST',
        'housing': 'house',
        'homePhotos': [
          image('momiq_wordmark.png'),
          image('auth_animals.png'),
          image('daily_pet_care.png'),
        ],
      };
      await sitterApi.request('PUT', '/me', sitterAccount);
      await sitterApi.request('PUT', '/me/listings', {
        'housing': 'house',
        'listings': [
          {
            'type': 'boarding',
            'pets': ['cat'],
            'price': 90000,
            'capacity': 2,
            'location': {
              'lat': 41.3112,
              'lon': 69.2797,
              'address': 'TEST street',
            },
            'active': true,
          },
        ],
      });
      final listing = '${sitterApi.userId}.boarding';

      CustomerApi.active = null;
      SharedPreferences.setMockInitialValues({});
      await CustomerApi.login('9989012$run', '111111');
      final store = CustomerStore()..api = CustomerApi.active;
      addTearDown(store.dispose);
      await store.load();
      expect(store.list('bookings'), isEmpty);
      await store.update(
        (d) =>
            d['profile'] = {'first': 'Sinov', 'last': 'Mijoz', 'photo': null},
      );
      await store.saveItem('pets', {
        'id': 'cat1',
        'name': 'Momi',
        'type': 'Mushuk',
        'photo': image('momiq_wordmark.png'),
      });

      await store.refreshSitters(
        location: const CustomerCoordinates(41.30, 69.27),
      );
      var entry = store.sitters.firstWhere((s) => s['id'] == listing);
      expect(entry['name'], 'Sinov Enaga');
      expect(entry['distance'], inInclusiveRange(0.5, 3));
      expect(store.availablePlaces(entry), 2);

      // The server keeps the Tashkent calendar.
      final today = DateTime.now().toUtc().add(const Duration(hours: 5));
      final id = await store.book(
        sitterId: listing,
        petIds: ['cat1'],
        petPassports: {'cat1': image('momiq_wordmark.png')},
        from: today,
        // One day, so the pet can be handed back today.
        to: today,
        address: {},
      );
      expect(store.list('bookings').single['status'], 'pending');
      expect(bookingSitterName(store.list('bookings').single), 'Sinov Enaga');
      await store.refreshSitters();
      entry = store.sitters.firstWhere((s) => s['id'] == listing);
      // A request still waiting for the sitter holds no place.
      expect(store.availablePlaces(entry, from: today), 2);
      // The chat is closed for both sides until the sitter accepts.
      expect(store.canChat(listing), isFalse);
      await expectLater(
        store.send(null, 'Salom', booking: id),
        throwsA(isA<CustomerApiException>()),
      );

      final work = SitterWorkStore()..api = sitterApi;
      addTearDown(work.dispose);
      await work.refresh(orders: true);
      expect(work.error, isNull);
      expect(work.bookings.single['id'], id);
      expect(work.bookings.single['customer']['first'], 'Sinov');
      expect(work.threads, isEmpty);
      final customerId = work.bookings.single['customerId'] as String;
      expect(work.canChat(id), isFalse);
      await expectLater(
        work.send(id, text: 'Erta'),
        throwsA(isA<CustomerApiException>()),
      );
      await work.act(id, 'accept');
      expect(work.bookings.single['status'], 'accepted');
      // An accepted order is listed as a chat before anyone has written.
      expect(work.canChat(id), isTrue);
      expect(work.threads.single['customer'], customerId);
      expect(work.customerName(customerId), 'Sinov Mijoz');
      // An ordinary poll, as the timer runs it, must bring the news.
      await store.refreshRemote();
      // Once agreed, the order takes its place and names the day it frees.
      await store.refreshSitters();
      entry = store.sitters.firstWhere((s) => s['id'] == listing);
      expect(store.availablePlaces(entry), 1);
      expect(store.occupancy(entry).releases.single.places, 1);
      expect(store.canChat(listing), isTrue);
      expect(store.openBooking(listing), id);
      await store.send(null, 'Salom', booking: id);
      await work.refresh();
      expect(work.threads.single['text'], 'Salom');
      await work.send(id, text: 'Xush kelibsiz');
      expect(work.thread(id).last['mine'], isTrue);

      // The sitter takes the pet and hands it back, each with a photo.
      final shot = image('momiq_wordmark.png');
      await expectLater(
        work.act(id, 'receive'),
        throwsA(isA<CustomerApiException>()),
      );
      await work.act(id, 'receive', photos: [shot]);
      expect(work.bookings.single['status'], 'active');
      expect(work.bookings.single['received']['count'], 1);
      expect(work.canChat(id), isTrue);
      await store.refreshRemote();
      expect(store.list('bookings').single['status'], 'active');
      expect((await store.bookingDetail(id))['received']['photos'], [shot]);
      await work.act(id, 'handover', photos: [shot, shot]);
      expect(work.bookings.single['status'], 'completed');
      expect((await work.detail(id))['returned']['photos'], [shot, shot]);
      // The handover ends the chat for both; it stays readable with the order.
      expect(work.canChat(id), isFalse);
      expect(work.threads, isEmpty);
      expect(work.thread(id).length, 2);
      await expectLater(
        work.send(id, text: 'Kech'),
        throwsA(isA<CustomerApiException>()),
      );
      await store.refreshRemote();
      expect(store.chatOpen(id), isFalse);
      expect(store.thread(booking: id).length, 2);
      await expectLater(
        store.send(null, 'Kech', booking: id),
        throwsA(isA<CustomerApiException>()),
      );

      await store.review(id, 5, 'TEST zo‘r');
      expect(store.list('bookings').single['review']['stars'], 5);
      await store.refreshRemote();
      final chat = store.list('messages');
      expect(chat.map((m) => m['text']), ['Salom', 'Xush kelibsiz']);
      expect(chat.last['mine'], isFalse);
      await store.refreshSitters();
      await store.loadSitter(listing);
      entry = store.sitters.firstWhere((s) => s['id'] == listing);
      expect(entry['rating'], 5.0);
      expect((entry['homePhotos'] as List).length, 3);
      expect(entry['reviewList'].single['text'], 'TEST zo‘r');
      expect(
        (await sitterApi.request(
          'GET',
          '/sitter/reviews',
        ))['reviews'].single['stars'],
        5,
      );

      final second = await store.book(
        sitterId: listing,
        petIds: ['cat1'],
        from: today.add(const Duration(days: 5)),
        to: today.add(const Duration(days: 6)),
        address: {},
      );
      await store.cancel(second, 'TEST reja o‘zgardi');
      expect(
        store.list('bookings').firstWhere((b) => b['id'] == second)['status'],
        'cancelled',
      );
      await work.refresh();
      expect(
        work.bookings.firstWhere((b) => b['id'] == second)['cancelReason'],
        'TEST reja o‘zgardi',
      );

      // The sitter cancels an accepted order too, and must say why.
      final third = await store.book(
        sitterId: listing,
        petIds: ['cat1'],
        from: today.add(const Duration(days: 8)),
        to: today.add(const Duration(days: 9)),
        address: {},
      );
      await work.refresh();
      await work.act(third, 'accept');
      await expectLater(
        work.act(third, 'cancel'),
        throwsA(isA<CustomerApiException>()),
      );
      await work.act(third, 'cancel', reason: 'TEST band bo‘lib qoldim');
      await store.refreshRemote(orders: true);
      final gone = store.list('bookings').firstWhere((b) => b['id'] == third);
      expect(
        [gone['status'], gone['cancelledBy'], gone['cancelReason']],
        ['cancelled', 'sitter', 'TEST band bo‘lib qoldim'],
      );
      // The apps read the support contact the operator set.
      expect((await CustomerApi('', '').request('GET', '/support')), {
        'telegram': 'Rakhmdjonov',
      });
    },
    skip: !const bool.fromEnvironment('MOMIQ_INTEGRATION'),
    timeout: const Timeout(Duration(minutes: 2)),
  );
}
