import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:momiq_app/core/widgets/accessible_time_picker.dart';
import 'package:momiq_app/core/widgets/accessible_date_picker.dart';
import 'package:momiq_app/features/customer/data/customer_api.dart';
import 'package:momiq_app/features/profile/presentation/sitter_profile_page.dart';
import 'package:momiq_app/features/wallet/presentation/wallet_page.dart';
import 'sitter_profile_test.dart' show ProfileApi;
import 'wallet_test.dart' show WalletApi, MemoryDraft;

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    CustomerApi.active = null;
    CustomerApi.sessionVersion = 0;
  });
  tearDown(() => CustomerApi.active = null);

  Future<void> mount(WidgetTester t, Widget page) async {
    final font = FontLoader('Quicksand')
      ..addFont(rootBundle.load('assets/fonts/Quicksand-400.ttf'))
      ..addFont(rootBundle.load('assets/fonts/Quicksand-600.ttf'));
    await font.load();
    t.view.physicalSize = const Size(320, 640);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        theme: ThemeData(fontFamily: 'Quicksand'),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: const TextScaler.linear(3)),
          child: child!,
        ),
        home: page,
      ),
    );
    await t.pumpAndSettle();
  }

  Future<void> revealAndTap(WidgetTester t, Finder target) async {
    await t.scrollUntilVisible(
      target,
      160,
      maxScrolls: 40,
      scrollable: find.byType(Scrollable).first,
    );
    await t.ensureVisible(target);
    await t.pumpAndSettle();
    await t.tap(target);
    await t.pumpAndSettle();
  }

  Future<void> choose(WidgetTester t) async {
    expect(find.byType(AccessibleTimePicker), findsOneWidget);
    t.view.viewInsets = const FakeViewPadding(bottom: 280);
    await t.pumpAndSettle();
    final hour = find.byKey(const ValueKey('timeHour'));
    final minute = find.byKey(const ValueKey('timeMinute'));
    await t.ensureVisible(hour);
    await t.enterText(hour, '08');
    await t.ensureVisible(minute);
    await t.enterText(minute, '15');
    await t.tap(find.text('OK'));
    t.view.resetViewInsets();
    await t.pumpAndSettle();
    expect(find.byType(AccessibleTimePicker), findsNothing);
    expect(t.takeException(), isNull);
  }

  testWidgets('receipt payment time remains reachable at 3x with keyboard', (
    t,
  ) async {
    final api = WalletApi();
    final draft = MemoryDraft()
      ..data = {
        'formatVersion': 1,
        'amount': '100',
        'paidAt': DateTime.now()
            .subtract(const Duration(days: 2))
            .toIso8601String(),
        'config': (await api.request('GET', '/wallet'))['config'],
      };
    await mount(t, WalletPage(api: api, draftStorage: draft));
    await revealAndTap(t, find.byKey(const ValueKey('topupPaidAt')));
    expect(find.byType(AccessibleDatePicker), findsOneWidget);
    expect(t.takeException(), isNull);
    await t.tap(find.text('OK'));
    await t.pumpAndSettle();
    await choose(t);
    final saved = DateTime.parse(draft.data!['paidAt']).toLocal();
    expect(saved.hour, 8);
    expect(saved.minute, 15);
    expect(api.sent, isEmpty);
  });

  testWidgets('sitter schedule time can be saved at 3x with keyboard', (
    t,
  ) async {
    final api = ProfileApi();
    CustomerApi.active = api;
    await mount(
      t,
      const SitterProfilePage(
        section: 1,
        firstName: 'TEST',
        lastName: 'Sitter',
      ),
    );
    await revealAndTap(t, find.text('Boshlanish'));
    await choose(t);
    await revealAndTap(t, find.byKey(const ValueKey('saveProfileSection')));
    expect(api.writes, 1);
    expect(api.saved!['sitterProfile']['schedule']['start'], 8 * 60 + 15);
    expect(t.takeException(), isNull);
  });
}
