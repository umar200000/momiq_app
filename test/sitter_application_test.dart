import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:momiq_app/core/localization/app_language.dart';
import 'package:momiq_app/features/customer/data/customer_api.dart';
import 'package:momiq_app/features/listings/data/listing_store.dart';
import 'package:momiq_app/features/listings/presentation/listings_panel.dart';

class ApplicationApi extends CustomerApi {
  ApplicationApi(this.status) : super('TEST', 'TEST');
  String? status;
  bool unavailable = false;
  int writes = 0;
  @override
  Future<Map<String, dynamic>> request(
    String method,
    String path, [
    Map<String, dynamic>? body,
  ]) async {
    if (unavailable) throw CustomerApiException('TEST offline', 503);
    if (method == 'POST') {
      writes++;
      expect(path, '/me/sitter-application/resubmit');
      expect(body, {'revision': 2, 'profileHash': 'TEST hash'});
      status = 'pending';
      return {'status': status, 'revision': 3};
    }
    return {
      'housing': 'house',
      'listings': [],
      '_revision': 0,
      if (status != null)
        'sitterApplication': {
          'status': status,
          'reason': status == 'rejected' ? 'TEST: rasmlar xira' : '',
          'revision': 2,
          'profileHash': 'TEST hash',
        },
    };
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppLanguage.current.value = 'uz';
  });
  tearDown(() {
    CustomerApi.active = null;
  });
  Future<ListingStore> open(WidgetTester tester, ApplicationApi api) async {
    CustomerApi.active = api;
    final store = ListingStore(api: api);
    addTearDown(store.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(child: ListingsPanel(store: store)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return store;
  }

  for (final status in ['pending', 'rejected', 'draft', null]) {
    testWidgets('unapproved or missing status blocks all services: $status', (
      tester,
    ) async {
      final store = await open(tester, ApplicationApi(status));
      for (final type in ServiceType.values) {
        expect(find.byKey(ValueKey('service-${type.name}')), findsNothing);
      }
      await expectLater(
        store.save(
          ServiceListing(
            type: ServiceType.homeVisit,
            pets: {PetType.cat},
            dailyPrice: 50000,
          ),
        ),
        throwsA(isA<CustomerApiException>()),
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('admin approval refresh unlocks all three services', (
    tester,
  ) async {
    final api = ApplicationApi('pending');
    await open(tester, api);
    api.status = 'approved';
    await tester.tap(find.text('Holatni yangilash'));
    await tester.pumpAndSettle();
    for (final type in ServiceType.values) {
      expect(find.byKey(ValueKey('service-${type.name}')), findsOneWidget);
    }
  });

  testWidgets('rejection shows reason and resubmission stays locked', (
    tester,
  ) async {
    final api = ApplicationApi('rejected');
    await open(tester, api);
    expect(find.text('TEST: rasmlar xira'), findsOneWidget);
    await tester.tap(find.text('Qayta tekshiruvga yuborish'));
    await tester.pumpAndSettle();
    expect(api.writes, 1);
    expect(find.text('Admin tasdig‘i kutilmoqda'), findsOneWidget);
    expect(find.byKey(const ValueKey('service-homeVisit')), findsNothing);
  });

  testWidgets('failed approval refresh never unlocks creation', (tester) async {
    final api = ApplicationApi('pending');
    await open(tester, api);
    api.unavailable = true;
    await tester.tap(find.text('Holatni yangilash'));
    await tester.pumpAndSettle();
    expect(find.text('E’lonlarni yuklab bo‘lmadi.'), findsOneWidget);
    expect(find.byKey(const ValueKey('service-homeVisit')), findsNothing);
  });
}
