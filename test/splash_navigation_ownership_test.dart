import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:momiq_app/features/customer/data/customer_api.dart';
import 'package:momiq_app/features/customer/presentation/customer_home_page.dart';
import 'package:momiq_app/features/customer/presentation/customer_registration_page.dart';
import 'package:momiq_app/features/splash/presentation/pages/splash_page.dart';
import 'session_recovery_races_test.dart' show RecoveryReadApi;

class ReplacementStartupApi extends CustomerApi {
  ReplacementStartupApi() : super('new', 'new');
  int reads = 0;
  @override
  Future<Map<String, dynamic>> request(
    String method,
    String path, [
    Map<String, dynamic>? body,
  ]) async {
    reads++;
    return {
      'account': {'profile': <String, dynamic>{}, 'language': 'uz'},
    };
  }
}

void main() {
  tearDown(() => CustomerApi.active = null);
  for (final scenario in ['covered', 'removed', 'session changed']) {
    final removed = scenario == 'removed';
    testWidgets('late startup respects foreground ownership: $scenario', (
      t,
    ) async {
      SharedPreferences.setMockInitialValues({});
      final api = RecoveryReadApi();
      CustomerApi.active = api;
      final nav = GlobalKey<NavigatorState>();
      await t.pumpWidget(
        MaterialApp(navigatorKey: nav, home: const SplashPage()),
      );
      await t.pump();
      expect(api.reads, 1);
      final other = MaterialPageRoute<void>(
        builder: (_) => const Scaffold(body: Text('new foreground')),
      );
      if (removed) {
        unawaited(nav.currentState!.pushReplacement(other));
      } else {
        unawaited(nav.currentState!.push(other));
      }
      await t.pump(const Duration(milliseconds: 500));
      api.gate.complete();
      await t.pump();
      await t.pump(const Duration(seconds: 3));
      await t.pump(const Duration(seconds: 1));
      expect(
        (await SharedPreferences.getInstance()).getString('momiq.api.account'),
        contains('TEST'),
      );
      expect(find.text('new foreground'), findsOneWidget);
      expect(find.byType(CustomerHomePage), findsNothing);
      expect(t.takeException(), isNull);
      if (!removed) {
        final replacement = ReplacementStartupApi();
        if (scenario == 'session changed') {
          CustomerApi.active = replacement;
        }
        nav.currentState!.pop();
        await t.pump();
        await t.pumpAndSettle(
          const Duration(milliseconds: 100),
          EnginePhase.sendSemanticsUpdate,
          const Duration(seconds: 5),
        );
        if (scenario == 'session changed') {
          expect(replacement.reads, greaterThan(0));
          expect(find.byType(CustomerRegistrationPage), findsOneWidget);
          expect(find.byType(CustomerHomePage), findsNothing);
        } else {
          expect(find.byType(CustomerHomePage), findsOneWidget);
        }
        expect(find.byType(SplashPage), findsNothing);
        expect(t.takeException(), isNull);
      }
    });
  }
}
