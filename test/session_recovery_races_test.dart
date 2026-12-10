import 'dart:async';
import 'package:flutter_secure_storage/test/test_flutter_secure_storage_platform.dart';
import 'package:flutter_secure_storage_platform_interface/flutter_secure_storage_platform_interface.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:momiq_app/features/auth/presentation/session_destination.dart';
import 'package:momiq_app/features/customer/data/customer_api.dart';
import 'package:momiq_app/features/customer/presentation/customer_home_page.dart';
import 'package:momiq_app/features/role_selection/presentation/pages/role_selection_page.dart';

class RecoveryReadApi extends CustomerApi {
  RecoveryReadApi() : super('TEST', 'TEST-owner');
  final gate = Completer<void>();
  int reads = 0;
  @override
  Future<Map<String, dynamic>> request(
    String method,
    String path, [
    Map<String, dynamic>? body,
  ]) async {
    reads++;
    await gate.future;
    return {
      'account': {
        '_revision': 1,
        'profile': {'first': 'TEST', 'last': 'Owner', 'photo': null},
        'language': 'uz',
      },
    };
  }
}

class PausedRecoveryVault extends TestFlutterSecureStoragePlatform {
  PausedRecoveryVault() : super({});
  final gate = Completer<void>();
  bool entered = false;
  @override
  Future<void> delete({
    required String key,
    required Map<String, String> options,
  }) async {
    entered = true;
    await gate.future;
    return super.delete(key: key, options: options);
  }
}

void main() {
  setUp(() {
    CustomerApi.active = null;
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });
  tearDown(() => CustomerApi.active = null);
  testWidgets(
    'old cleanup confirmation preserves replacement session and private drafts',
    (t) async {
      for (final bumpVersion in [true, false]) {
        CustomerApi.active = CustomerApi('old', 'old');
        await t.pumpWidget(
          const MaterialApp(
            home: SessionRecoveryPage(environmentMismatch: false),
          ),
        );
        await t.pumpAndSettle();
        await t.tap(find.byKey(const ValueKey('clearSavedSession')));
        await t.pumpAndSettle();
        final replacement = CustomerApi('new', 'new');
        CustomerApi.active = replacement;
        if (bumpVersion) CustomerApi.sessionVersion++;
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('momiq.newPrivateDraft', 'preserve');
        await t.tap(find.byKey(const ValueKey('confirmClearSession')));
        await t.pump();
        await t.pump(const Duration(seconds: 1));
        expect(CustomerApi.active, same(replacement));
        expect(prefs.getString('momiq.newPrivateDraft'), 'preserve');
        expect(find.byType(RoleSelectionPage), findsNothing);
        await t.pumpWidget(const SizedBox.shrink());
        await t.pump();
      }
    },
  );

  testWidgets('removing recovery page removes its confirmation dialog', (
    t,
  ) async {
    final nav = GlobalKey<NavigatorState>();
    await t.pumpWidget(
      MaterialApp(
        navigatorKey: nav,
        home: const Scaffold(body: Text('base')),
      ),
    );
    final route = MaterialPageRoute<void>(
      builder: (_) => const SessionRecoveryPage(environmentMismatch: false),
    );
    unawaited(nav.currentState!.push(route));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('clearSavedSession')));
    await t.pumpAndSettle();
    nav.currentState!.removeRoute(route);
    await t.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text('base'), findsOneWidget);
  });

  for (final replaceSession in [false, true]) {
    testWidgets(
      'late retry cannot replace a foreground page, newSession=$replaceSession',
      (t) async {
        final api = RecoveryReadApi();
        CustomerApi.active = api;
        final nav = GlobalKey<NavigatorState>();
        await t.pumpWidget(
          MaterialApp(
            navigatorKey: nav,
            home: const SessionRecoveryPage(environmentMismatch: false),
          ),
        );
        await t.pumpAndSettle();
        await t.tap(find.text('Qayta urinish'));
        await t.pump();
        expect(api.reads, 1);
        unawaited(
          nav.currentState!.push(
            MaterialPageRoute<void>(
              builder: (_) => const Scaffold(body: Text('other route')),
            ),
          ),
        );
        await t.pumpAndSettle();
        final replacement = CustomerApi('new', 'new');
        if (replaceSession) {
          CustomerApi.active = replacement;
          CustomerApi.sessionVersion++;
        }
        api.gate.complete();
        await t.pump();
        await t.pump(const Duration(seconds: 1));
        expect(find.text('other route'), findsOneWidget);
        expect(find.byType(CustomerHomePage), findsNothing);
        if (replaceSession) expect(CustomerApi.active, same(replacement));
        nav.currentState!.pop();
        await t.pumpAndSettle();
        expect(find.byType(SessionRecoveryPage), findsOneWidget);
        if (!replaceSession) {
          expect(
            t.widget<FilledButton>(find.byType(FilledButton)).onPressed,
            isNotNull,
            reason:
                'The retry must have finished, not merely remained pending behind the other route.',
          );
          expect(
            (await SharedPreferences.getInstance()).getString(
              'momiq.api.account',
            ),
            contains('TEST'),
          );
        }
        expect(t.takeException(), isNull);
      },
    );
  }
  testWidgets('foreground retry still opens the current account', (t) async {
    final api = RecoveryReadApi();
    CustomerApi.active = api;
    api.gate.complete();
    await t.pumpWidget(
      const MaterialApp(home: SessionRecoveryPage(environmentMismatch: false)),
    );
    await t.pumpAndSettle();
    await t.tap(find.text('Qayta urinish'));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    expect(find.byType(CustomerHomePage), findsOneWidget);
    expect(CustomerApi.active, same(api));
    expect(t.takeException(), isNull);
  });

  testWidgets(
    'cleanup finishing under another page preserves that page and leaves recovery usable',
    (t) async {
      final vault = PausedRecoveryVault();
      FlutterSecureStoragePlatform.instance = vault;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('momiq.draft', 'TEST');
      CustomerApi.active = CustomerApi('TEST', 'TEST');
      final nav = GlobalKey<NavigatorState>();
      await t.pumpWidget(
        MaterialApp(
          navigatorKey: nav,
          home: const SessionRecoveryPage(environmentMismatch: false),
        ),
      );
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('clearSavedSession')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('confirmClearSession')));
      await t.pump(const Duration(milliseconds: 500));
      expect(vault.entered, isTrue);
      unawaited(
        nav.currentState!.push(
          MaterialPageRoute<void>(
            builder: (_) => const Scaffold(body: Text('other route')),
          ),
        ),
      );
      await t.pumpAndSettle();
      vault.gate.complete();
      await t.pump();
      await t.pump(const Duration(seconds: 1));
      expect(find.text('other route'), findsOneWidget);
      expect(prefs.getString('momiq.draft'), isNull);
      nav.currentState!.pop();
      await t.pumpAndSettle();
      expect(find.byType(SessionRecoveryPage), findsOneWidget);
      expect(
        t
            .widget<TextButton>(find.byKey(const ValueKey('clearSavedSession')))
            .onPressed,
        isNotNull,
      );
      expect(t.takeException(), isNull);
    },
  );
}
