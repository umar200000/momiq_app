import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:momiq_app/core/widgets/accessible_time_picker.dart';
import 'package:momiq_app/core/widgets/accessible_date_picker.dart';
import 'package:momiq_app/features/customer/data/customer_store.dart';
import 'package:momiq_app/features/bookings/data/booking_composer.dart';
import 'package:momiq_app/features/bookings/presentation/booking_request_page.dart';
import 'booking_composer_test.dart' show ComposerApi, formFields;
import 'booking_controller_test.dart' show BookingMemory;

void main() {
  for (final scale in [1.0, 2.0, 3.0]) {
    testWidgets(
      'booking date/time remain usable at 320px, ${scale}x and with keyboard',
      (t) async {
        SharedPreferences.setMockInitialValues({});
        final font = FontLoader('Quicksand')
          ..addFont(rootBundle.load('assets/fonts/Quicksand-400.ttf'))
          ..addFont(rootBundle.load('assets/fonts/Quicksand-600.ttf'));
        await font.load();
        t.view.physicalSize = const Size(320, 640);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.resetPhysicalSize);
        addTearDown(t.view.resetDevicePixelRatio);
        addTearDown(t.view.resetViewInsets);
        final api = ComposerApi();
        final store = CustomerStore()..api = api;
        final composer = BookingComposer(
          api,
          'sitter:boarding',
          storage: BookingMemory()
            ..value = {'draft': formFields(), 'quote': null, 'pending': null},
        );
        addTearDown(store.dispose);
        addTearDown(composer.dispose);
        await store.load();
        await t.pumpWidget(
          MaterialApp(
            theme: ThemeData(fontFamily: 'Quicksand'),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(scale)),
              child: child!,
            ),
            home: BookingRequestPage(
              store: store,
              composer: composer,
              sitter: {
                'id': 'sitter:boarding',
                'service': 0,
                'pets': ['Mushuk'],
                'name': 'TEST sitter',
                'price': 1,
              },
            ),
          ),
        );
        await t.pumpAndSettle();
        final next = find.byKey(const ValueKey('submitBookingStep'));
        await t.ensureVisible(next);
        await t.pumpAndSettle();
        await t.tap(next);
        await t.pumpAndSettle();
        final start = find.byKey(const ValueKey('bookingStart'));
        await t.ensureVisible(start);
        await t.pumpAndSettle();
        await t.tap(start);
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
        expect(
          find.byType(scale > 2 ? AccessibleDatePicker : DatePickerDialog),
          findsOneWidget,
        );
        final okay = find.text('OK');
        await t.ensureVisible(okay);
        await t.tap(okay);
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
        if (scale == 1) {
          expect(find.byType(TimePickerDialog), findsOneWidget);
          await t.tap(find.byTooltip('Switch to text input mode'));
          await t.pumpAndSettle();
          expect(t.takeException(), isNull);
        } else {
          expect(find.byType(AccessibleTimePicker), findsOneWidget);
        }
        t.view.viewInsets = const FakeViewPadding(bottom: 280);
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
        await t.ensureVisible(okay);
        await t.tap(okay);
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
        expect(find.byType(AccessibleTimePicker), findsNothing);
        expect(find.byType(TimePickerDialog), findsNothing);
        expect(api.submissions, isEmpty);
        await t.pumpWidget(const SizedBox());
      },
    );
  }
}
