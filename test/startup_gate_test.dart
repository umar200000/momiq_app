import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:momiq_app/core/localization/app_language.dart';
import 'package:momiq_app/core/startup/startup_gate.dart';

void main() {
  setUp(() => AppLanguage.current.value = 'uz');
  tearDown(() => AppLanguage.current.value = 'uz');
  Widget app(Future<void> Function() prepare) => AppLanguage(
    child: MaterialApp(
      home: StartupGate(
        prepare: prepare,
        timeout: const Duration(seconds: 1),
        child: const Scaffold(body: Text('Ready')),
      ),
    ),
  );

  testWidgets('first screen paints while platform storage is pending', (
    t,
  ) async {
    final gate = Completer<void>();
    await t.pumpWidget(app(() => gate.future));
    expect(find.text('Momiq'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('Ready'), findsNothing);
    gate.complete();
    await t.pumpAndSettle();
    expect(find.text('Ready'), findsOneWidget);
  });

  testWidgets(
    'startup error shows safe retry without opening protected content',
    (t) async {
      var calls = 0;
      await t.pumpWidget(
        app(() async {
          if (++calls == 1) throw StateError('PRIVATE-storage-detail');
        }),
      );
      await t.pumpAndSettle();
      expect(find.text('Ready'), findsNothing);
      expect(find.textContaining('PRIVATE'), findsNothing);
      await t.tap(find.text('Qayta urinish'));
      await t.pumpAndSettle();
      expect(calls, 2);
      expect(find.text('Ready'), findsOneWidget);
    },
  );

  testWidgets('timeout retry shares the pending platform operation', (t) async {
    var calls = 0;
    final gate = Completer<void>();
    await t.pumpWidget(
      app(() {
        calls++;
        return gate.future;
      }),
    );
    await t.pump(const Duration(seconds: 1));
    await t.pumpAndSettle();
    expect(find.text('Qayta urinish'), findsOneWidget);
    expect(find.text('Ready'), findsNothing);
    await t.tap(find.text('Qayta urinish'));
    await t.pump();
    expect(calls, 1);
    gate.complete();
    await t.pumpAndSettle();
    expect(find.text('Ready'), findsOneWidget);
  });

  testWidgets('late completion after timeout does not navigate without retry', (
    t,
  ) async {
    final gate = Completer<void>();
    await t.pumpWidget(app(() => gate.future));
    await t.pump(const Duration(seconds: 1));
    await t.pumpAndSettle();
    gate.complete();
    await t.pumpAndSettle();
    expect(find.text('Ready'), findsNothing);
    expect(find.text('Qayta urinish'), findsOneWidget);
  });

  testWidgets('disposed startup cannot replace a later screen', (t) async {
    final gate = Completer<void>();
    await t.pumpWidget(app(() => gate.future));
    await t.pumpWidget(const MaterialApp(home: Text('Other page')));
    gate.completeError(StateError('PRIVATE'));
    await t.pumpAndSettle();
    expect(find.text('Other page'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  for (final language in ['uz', 'en', 'ru']) {
    testWidgets(
      'recoverable error fits narrow large-text screen in $language',
      (t) async {
        AppLanguage.current.value = language;
        t.view.physicalSize = const Size(320, 480);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        await t.pumpWidget(
          AppLanguage(
            child: MaterialApp(
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: const TextScaler.linear(2)),
                child: child!,
              ),
              home: StartupGate(
                prepare: () async => throw StateError('PRIVATE'),
                child: const Text('Ready'),
              ),
            ),
          ),
        );
        await t.pumpAndSettle();
        expect(
          find.text(
            {
              'uz': 'Qayta urinish',
              'en': 'Retry',
              'ru': 'Повторить',
            }[language]!,
          ),
          findsOneWidget,
        );
        expect(t.takeException(), isNull);
      },
    );
  }
}
