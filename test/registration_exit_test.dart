import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:momiq_app/features/customer/data/customer_api.dart';
import 'package:momiq_app/features/customer/presentation/customer_registration_page.dart';
import 'package:momiq_app/features/role_selection/presentation/pages/role_selection_page.dart';

class ExitApi extends CustomerApi {
  ExitApi() : super('TEST', 'TEST-owner');
  Completer<void>? loadGate, logoutGate;
  bool failLoad = false;
  int logouts = 0;
  @override
  Future<Map<String, dynamic>> request(
    String method,
    String path, [
    Map<String, dynamic>? body,
  ]) async {
    if (path == '/auth/logout') {
      logouts++;
      await logoutGate?.future;
      return {'ok': true};
    }
    await loadGate?.future;
    if (failLoad) throw CustomerApiException('TEST offline');
    if (path == '/messages') return {'messages': []};
    return {
      'account': {
        '_revision': 1,
        'profile': {'first': '', 'last': '', 'photo': null},
        'language': 'uz',
      },
    };
  }
}

void main() {
  void reset() {
    SharedPreferences.setMockInitialValues({'momiq.unsent': 'TEST draft'});
    FlutterSecureStorage.setMockInitialValues({});
    CustomerApi.active = null;
  }

  tearDown(() => CustomerApi.active = null);
  Future<void> finishExit(WidgetTester t) async {
    for (
      var i = 0;
      i < 20 && find.byType(RoleSelectionPage).evaluate().isEmpty;
      i++
    ) {
      await t.pump(const Duration(milliseconds: 100));
    }
    await t.pump(const Duration(milliseconds: 500));
  }

  Future<void> open(WidgetTester t, ExitApi api) async {
    CustomerApi.active = api;
    await t.pumpWidget(const MaterialApp(home: CustomerRegistrationPage()));
    await t.pump();
    if (api.loadGate == null) await t.pumpAndSettle();
  }

  Future<void> exitPrompt(WidgetTester t) async {
    await t.tap(find.byKey(const ValueKey('exitRegistration')));
    await t.pumpAndSettle();
  }

  final cases = <String, Future<void> Function(WidgetTester)>{};
  void scenario(String name, Future<void> Function(WidgetTester) body) =>
      cases[name] = body;
  scenario(
    'cancel preserves the form and confirmed exit leaves cold-start registration',
    (t) async {
      final api = ExitApi();
      await open(t, api);
      await t.enterText(
        find.byKey(const ValueKey('customerFirst')),
        'TEST Name',
      );
      await exitPrompt(t);
      await t.tap(find.text('Qolish'));
      await t.pumpAndSettle();
      expect(find.text('TEST Name'), findsOneWidget);
      expect(api.logouts, 0);
      expect(
        (await SharedPreferences.getInstance()).getString('momiq.unsent'),
        'TEST draft',
      );
      await exitPrompt(t);
      await t.runAsync(() async {
        await t.tap(find.byKey(const ValueKey('confirmRegistrationExit')));
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await finishExit(t);
      expect(api.logouts, 1);
      expect(CustomerApi.active, isNull);
      expect(find.byType(RoleSelectionPage), findsOneWidget);
      expect(
        (await SharedPreferences.getInstance()).getString('momiq.unsent'),
        isNull,
      );
    },
  );
  scenario('a pending confirmation cannot sign out a replacement session', (
    t,
  ) async {
    final api = ExitApi();
    await open(t, api);
    await exitPrompt(t);
    final replacement = ExitApi();
    CustomerApi.active = replacement;
    CustomerApi.sessionVersion++;
    await t.runAsync(() async {
      await t.tap(find.byKey(const ValueKey('confirmRegistrationExit')));
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await t.pumpAndSettle();
    expect(api.logouts, 0);
    expect(replacement.logouts, 0);
    expect(CustomerApi.active, same(replacement));
    expect(find.byType(RoleSelectionPage), findsNothing);
  });
  for (final loading in [false, true]) {
    scenario(
      'exit is available when profile load is ${loading ? 'pending' : 'failed'}',
      (t) async {
        final api = ExitApi()..failLoad = !loading;
        if (loading) api.loadGate = Completer<void>();
        await open(t, api);
        await t.tap(find.byKey(const ValueKey('exitRegistration')));
        await t.pump(const Duration(milliseconds: 400));
        await t.runAsync(() async {
          await t.tap(find.byKey(const ValueKey('confirmRegistrationExit')));
          await Future<void>.delayed(const Duration(milliseconds: 50));
        });
        await finishExit(t);
        expect(api.logouts, 1);
        expect(
          find.byType(RoleSelectionPage),
          findsOneWidget,
          reason: t
              .widgetList<Text>(find.byType(Text))
              .map((x) => x.data)
              .join(' | '),
        );
        api.loadGate?.complete();
        await t.pump(const Duration(milliseconds: 500));
        expect(find.byType(RoleSelectionPage), findsOneWidget);
        expect(t.takeException(), isNull);
      },
    );
  }
  scenario('pending logout disables form submission and duplicate exit', (
    t,
  ) async {
    final api = ExitApi()..logoutGate = Completer<void>();
    await open(t, api);
    await exitPrompt(t);
    await t.runAsync(() async {
      await t.tap(find.byKey(const ValueKey('confirmRegistrationExit')));
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await t.pump(const Duration(milliseconds: 500));
    expect(
      t
          .widget<IconButton>(find.byKey(const ValueKey('exitRegistration')))
          .onPressed,
      isNull,
    );
    final save = find.byKey(const ValueKey('registerCustomer'));
    expect(t.widget<FilledButton>(save).onPressed, isNull);
    expect(api.logouts, 1);
    await t.runAsync(() async {
      api.logoutGate!.complete();
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await finishExit(t);
    expect(find.byType(RoleSelectionPage), findsOneWidget);
  });
  // Secure draft storage serializes platform operations in one application
  // zone. Keep the sequential sessions in one widget-test zone as well.
  testWidgets(
    'registration exit: form, stale session, failed/pending load and pending logout',
    (t) async {
      for (final entry in cases.entries) {
        reset();
        await entry.value(t);
        await t.pumpWidget(const SizedBox.shrink());
        await t.pump(const Duration(milliseconds: 500));
      }
    },
  );
}
