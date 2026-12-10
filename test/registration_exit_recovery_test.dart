import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/test/test_flutter_secure_storage_platform.dart';
import 'package:flutter_secure_storage_platform_interface/flutter_secure_storage_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:momiq_app/features/customer/data/customer_api.dart';
import 'package:momiq_app/features/customer/presentation/customer_registration_page.dart';
import 'package:momiq_app/features/onboarding/presentation/pages/sitter_registration_page.dart';
import 'package:momiq_app/features/listings/data/listing_store.dart';
import 'package:momiq_app/features/auth/presentation/session_destination.dart';
import 'package:momiq_app/features/role_selection/presentation/pages/role_selection_page.dart';
import 'registration_exit_test.dart' show ExitApi;

class FailingClearVault extends TestFlutterSecureStoragePlatform {
  FailingClearVault() : super({});
  bool fail = true;
  @override
  Future<void> delete({
    required String key,
    required Map<String, String> options,
  }) async {
    if (fail) throw StateError('TEST secure storage unavailable');
    return super.delete(key: key, options: options);
  }
}

void main() {
  testWidgets(
    'registration logout cleanup failure keeps a recovery route and retry finishes cleanup',
    (t) async {
      for (final customer in [true, false]) {
        final vault = FailingClearVault();
        FlutterSecureStoragePlatform.instance = vault;
        SharedPreferences.setMockInitialValues({'momiq.testDraft': 'private'});
        final api = ExitApi();
        CustomerApi.active = api;
        ListingStore.instance.resetSession();
        await t.pumpWidget(
          MaterialApp(
            home: customer
                ? const CustomerRegistrationPage()
                : const SitterRegistrationPage(),
          ),
        );
        await t.pumpAndSettle();
        await t.tap(find.byKey(const ValueKey('exitRegistration')));
        await t.pumpAndSettle();
        await t.tap(find.byKey(const ValueKey('confirmRegistrationExit')));
        await t.pumpAndSettle();
        expect(api.logouts, 1);
        expect(CustomerApi.active, isNull);
        expect(find.byType(SessionRecoveryPage), findsOneWidget);
        expect(find.byType(RoleSelectionPage), findsNothing);
        expect(
          (await SharedPreferences.getInstance()).getString('momiq.testDraft'),
          'private',
        );
        // Still failing: preserve the recovery action, do not claim success.
        await t.tap(find.byKey(const ValueKey('clearSavedSession')));
        await t.pumpAndSettle();
        await t.tap(find.byKey(const ValueKey('confirmClearSession')));
        await t.pumpAndSettle();
        expect(find.byType(SessionRecoveryPage), findsOneWidget);
        vault.fail = false;
        await t.tap(find.byKey(const ValueKey('clearSavedSession')));
        await t.pumpAndSettle();
        await t.tap(find.byKey(const ValueKey('confirmClearSession')));
        for (var i = 0; i < 20; i++) {
          await t.pump(const Duration(milliseconds: 100));
        }
        expect(find.byType(RoleSelectionPage), findsOneWidget);
        expect(
          (await SharedPreferences.getInstance()).getString('momiq.testDraft'),
          isNull,
        );
        await t.pumpWidget(const SizedBox.shrink());
        await t.pump(const Duration(milliseconds: 500));
        CustomerApi.active = null;
        ListingStore.instance.resetSession();
      }
    },
  );
}
