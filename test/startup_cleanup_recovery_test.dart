import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage_platform_interface/flutter_secure_storage_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:momiq_app/features/auth/presentation/session_destination.dart';
import 'package:momiq_app/features/customer/data/customer_api.dart';
import 'package:momiq_app/features/splash/presentation/pages/splash_page.dart';
import 'registration_exit_recovery_test.dart' show FailingClearVault;

class ExpiredStartupApi extends CustomerApi {
  ExpiredStartupApi(this.status) : super('TEST', 'TEST-expired');
  final int status;
  @override
  Future<Map<String, dynamic>> request(
    String method,
    String path, [
    Map<String, dynamic>? body,
  ]) async {
    throw CustomerApiException('TEST expired', status);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({
      'momiq.unsent': 'preserve until cleanup succeeds',
    });
    FlutterSecureStoragePlatform.instance = FailingClearVault();
  });
  tearDown(() => CustomerApi.active = null);
  for (final status in [401, 403]) {
    test(
      'startup returns actionable recovery after $status and vault cleanup failure',
      () async {
        CustomerApi.active = ExpiredStartupApi(status);
        final page = await restoreDestination();
        expect(page, isA<SessionRecoveryPage>());
        expect((page as SessionRecoveryPage).signOutIncomplete, isTrue);
        expect(CustomerApi.active, isNull);
        expect(
          (await SharedPreferences.getInstance()).getString('momiq.unsent'),
          isNotNull,
        );
      },
    );
  }
  testWidgets(
    'expired login plus cleanup failure leaves splash for recovery without an uncaught error',
    (t) async {
      CustomerApi.active = ExpiredStartupApi(401);
      await t.pumpWidget(const MaterialApp(home: SplashPage()));
      await t.pump();
      await t.pump(const Duration(seconds: 3));
      await t.pump(const Duration(seconds: 1));
      // Foreground ownership is checked after the frame, then the route fades.
      await t.pump(const Duration(seconds: 1));
      expect(find.byType(SessionRecoveryPage), findsOneWidget);
      expect(find.byType(SplashPage), findsNothing);
      expect(find.byKey(const ValueKey('clearSavedSession')), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );
}
