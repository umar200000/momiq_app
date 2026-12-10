import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:momiq_app/core/localization/app_language.dart';
import 'package:momiq_app/core/storage/session_vault.dart';
import 'package:momiq_app/features/customer/data/customer_api.dart';
import 'package:momiq_app/features/role_selection/presentation/pages/role_selection_page.dart';
import 'package:momiq_app/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  HttpOverrides.global =
      null; // Exercise real loopback HTTP, not Flutter's 400 stub.
  setUp(() {
    CustomerApi.active = null;
    SharedPreferences.setMockInitialValues({'momiq.api.account': 'private'});
  });
  tearDown(() => CustomerApi.active = null);

  Future<(HttpServer, CustomerApi)> server(
    int status, {
    Future<void>? wait,
    Completer<void>? received,
  }) async {
    final http = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    http.listen((request) async {
      if (received != null && !received.isCompleted) received.complete();
      if (wait != null) await wait;
      request.response.statusCode = status;
      // Rejection must work even when the body is not valid JSON.
      request.response.write('invalid json');
      await request.response.close();
    });
    return (
      http,
      CustomerApi('TEST', 'owner', baseUrl: 'http://127.0.0.1:${http.port}'),
    );
  }

  for (final status in [401, 403]) {
    test(
      'active /me $status clears private state and emits revocation',
      () async {
        final (http, api) = await server(status);
        addTearDown(() => http.close(force: true));
        CustomerApi.active = api;
        final before = CustomerApi.sessionVersion;
        await expectLater(
          api.request('GET', '/me'),
          throwsA(isA<CustomerApiException>()),
        );
        expect(CustomerApi.active, isNull);
        expect(CustomerApi.sessionVersion, before + 1);
        expect(CustomerApi.revokedSessions.value, before + 1);
        expect(await SessionVault.read(), isNull);
        expect((await SharedPreferences.getInstance()).getKeys(), isEmpty);
      },
    );
  }

  for (final status in [403, 429, 503]) {
    test('resource rejection $status keeps the current login', () async {
      final (http, api) = await server(status);
      addTearDown(() => http.close(force: true));
      CustomerApi.active = api;
      final version = CustomerApi.sessionVersion;
      await expectLater(
        api.request('GET', '/conversations/foreign'),
        throwsA(isA<CustomerApiException>()),
      );
      expect(CustomerApi.active, same(api));
      expect(CustomerApi.sessionVersion, version);
      expect(
        (await SharedPreferences.getInstance()).getString('momiq.api.account'),
        'private',
      );
    });
  }

  test('a late 401 never removes a replacement login', () async {
    final release = Completer<void>(), received = Completer<void>();
    final (http, old) = await server(
      401,
      wait: release.future,
      received: received,
    );
    addTearDown(() => http.close(force: true));
    CustomerApi.active = old;
    final response = old.request('GET', '/me');
    final rejected = expectLater(
      response,
      throwsA(isA<CustomerApiException>()),
    );
    await received.future;
    final replacement = CustomerApi('new', 'another-user');
    CustomerApi.active = replacement;
    CustomerApi.sessionVersion++;
    release.complete();
    await rejected;
    expect(CustomerApi.active, same(replacement));
    expect(
      (await SharedPreferences.getInstance()).getString('momiq.api.account'),
      'private',
    );
  });

  testWidgets(
    'revocation removes a protected nested route and its back stack',
    (t) async {
      late HttpServer http;
      late CustomerApi api;
      await t.runAsync(() async {
        HttpOverrides.global = null;
        (http, api) = await server(401);
      });
      final preparing = Completer<void>();
      await t.pumpWidget(
        AppLanguage(child: Momiq(prepare: () => preparing.future)),
      );
      final navigator = t.state<NavigatorState>(find.byType(Navigator));
      navigator.push(
        MaterialPageRoute<void>(
          builder: (_) => const Scaffold(body: Text('PRIVATE CHAT')),
        ),
      );
      await t.pump();
      await t.pump(const Duration(seconds: 1));
      CustomerApi.active = api;
      await t.runAsync(() async {
        await expectLater(
          api.request('GET', '/conversations'),
          throwsA(
            isA<CustomerApiException>().having((e) => e.status, 'status', 401),
          ),
        );
        await http.close(force: true);
      });
      expect(CustomerApi.active, isNull);
      await t.pump();
      await t.pump();
      await t.pump(const Duration(seconds: 1));
      expect(find.byType(RoleSelectionPage), findsOneWidget);
      expect(find.text('PRIVATE CHAT'), findsNothing);
      expect(navigator.canPop(), isFalse);
      await t.pumpWidget(const SizedBox());
      preparing.complete();
      await t.pump();
    },
  );
}
