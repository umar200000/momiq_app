import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:momiq_app/core/localization/app_language.dart';
import 'package:momiq_app/features/auth/presentation/pages/phone_page.dart';
import 'package:momiq_app/features/customer/presentation/customer_registration_page.dart';
import 'package:momiq_app/features/onboarding/presentation/pages/sitter_registration_page.dart';
import 'package:momiq_app/features/role_selection/presentation/pages/role_selection_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Registration is the only page when the app reopens on an unfinished
/// profile; back must still lead to the phone number, never to the code.
void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppLanguage.current.value = 'uz';
  });

  for (final customer in [false, true]) {
    for (final systemBack in [false, true]) {
      testWidgets('back from a lone registration page opens the phone page '
          '(customer=$customer, systemBack=$systemBack)', (t) async {
        t.view.physicalSize = const Size(420, 1800);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        await t.pumpWidget(
          MaterialApp(
            home: customer
                ? const CustomerRegistrationPage()
                : const SitterRegistrationPage(),
          ),
        );
        await t.pump();
        await t.pump(const Duration(seconds: 1));
        if (systemBack) {
          await t.binding.handlePopRoute();
        } else {
          await t.tap(
            find.byKey(ValueKey(customer ? 'pageBack' : 'onboardingBack')),
          );
        }
        await t.pump();
        await t.pump(const Duration(seconds: 1));
        expect(find.byType(OtpPage), findsNothing);
        expect(find.byType(SitterRegistrationPage), findsNothing);
        expect(find.byType(CustomerRegistrationPage), findsNothing);
        final phone = t.widget<PhonePage>(find.byType(PhonePage));
        expect(phone.customer, customer);
        // Back once more reaches the role choice.
        await t.binding.handlePopRoute();
        await t.pump();
        await t.pump(const Duration(seconds: 1));
        expect(find.byType(PhonePage), findsNothing);
        expect(find.byType(RoleSelectionPage), findsOneWidget);
        await t.pumpWidget(const SizedBox());
      });
    }
  }
}
