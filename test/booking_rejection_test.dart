import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:momiq_app/features/customer/data/customer_api.dart';
import 'package:momiq_app/features/bookings/data/booking_controller.dart';
import 'package:momiq_app/features/bookings/presentation/bookings_page.dart';
import 'booking_controller_test.dart';

class RejectApi extends BookingApiFake {
  bool lost = false, mismatched = false;
  @override
  Future<BookingJson> request(
    String method,
    String path, [
    BookingJson? body,
  ]) async {
    if (method == 'GET') return copy(booking);
    posts.add({'path': path, 'body': copy(body!)});
    if (lost) {
      lost = false;
      throw TimeoutException('lost');
    }
    throw CustomerApiException('TEST rejection', 409, {
      'bookingId': mismatched ? 'b' * 32 : booking['id'],
      'action': path.split('/').last,
      'requestId': body['requestId'],
    });
  }
}

void main() {
  test(
    'definite fresh rejection unlocks without retaining a command',
    () async {
      final api = RejectApi(), storage = BookingMemory();
      final c = BookingController(api, 'a' * 32, storage: storage);
      addTearDown(c.dispose);
      await c.load();
      expect(await c.act('accept'), false);
      expect(c.actionRejected, true);
      expect(c.pending, isNull);
      expect(storage.value, isNull);
      await c.load();
      expect(c.actionRejected, false);
    },
  );
  test(
    'lost response and mismatched receipts retain exact retry key',
    () async {
      for (final mismatch in [false, true]) {
        final api = RejectApi()
          ..lost = !mismatch
          ..mismatched = mismatch;
        final c = BookingController(api, 'a' * 32, storage: BookingMemory());
        addTearDown(c.dispose);
        await c.load();
        await c.act('accept');
        final saved = copy(c.pending!);
        await c.act('cancel', reason: 'TEST');
        expect(c.pending, saved);
        expect(c.actionRejected, false);
        expect(api.posts.first, api.posts.last);
      }
    },
  );
  test('failed local clear retains rejection draft', () async {
    final c = BookingController(
      RejectApi(),
      'a' * 32,
      storage: BookingMemory()..failClear = true,
    );
    addTearDown(c.dispose);
    await c.load();
    await c.act('accept');
    expect(c.pending, isNotNull);
    expect(c.actionRejected, false);
  });
  testWidgets(
    'future start is explained and disabled while cancel remains usable',
    (t) async {
      final api = HandoverApi();
      api.booking['snapshot']['startsAt'] = '2099-01-01T10:00:00Z';
      api.booking['snapshot']['endsAt'] = '2099-01-02T10:00:00Z';
      final c = BookingController(api, 'a' * 32, storage: BookingMemory());
      await t.pumpWidget(
        MaterialApp(
          home: BookingDetailPage(api: api, id: 'a' * 32, controller: c),
        ),
      );
      await t.pumpAndSettle();
      final button = find.byKey(const ValueKey('confirmBooking-start'));
      await t.scrollUntilVisible(button, 300);
      expect(t.widget<FilledButton>(button).onPressed, isNull);
      expect(find.textContaining('01.01.2099 15:00'), findsWidgets);
      await t.pumpWidget(const SizedBox());
      c.dispose();
    },
  );
}
