import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:momiq_app/core/widgets/accessible_time_picker.dart';

void main() {
  for (final scale in [2.0, 3.0]) {
    testWidgets('time validates, returns midnight and cancels at ${scale}x', (
      t,
    ) async {
      final font = FontLoader('Quicksand')
        ..addFont(rootBundle.load('assets/fonts/Quicksand-400.ttf'))
        ..addFont(rootBundle.load('assets/fonts/Quicksand-600.ttf'));
      await font.load();
      t.view.physicalSize = const Size(320, 640);
      t.view.devicePixelRatio = 1;
      t.view.viewInsets = const FakeViewPadding(bottom: 280);
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      addTearDown(t.view.resetViewInsets);
      TimeOfDay? selected;
      var completions = 0;
      await t.pumpWidget(
        MaterialApp(
          theme: ThemeData(fontFamily: 'Quicksand'),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () async {
                  selected = await showDialog<TimeOfDay>(
                    context: context,
                    builder: (_) => const AccessibleTimePicker(
                      initialTime: TimeOfDay(hour: 23, minute: 59),
                      helpText: 'Toshkent vaqti',
                    ),
                  );
                  completions++;
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );
      await t.tap(find.text('Open'));
      await t.pumpAndSettle();
      final hour = find.byKey(const ValueKey('timeHour'));
      final minute = find.byKey(const ValueKey('timeMinute'));
      expect(t.widget<TextFormField>(hour).initialValue, '23');
      expect(t.widget<TextFormField>(minute).initialValue, '59');
      await t.ensureVisible(hour);
      await t.enterText(hour, '24');
      await t.ensureVisible(minute);
      await t.enterText(minute, '60');
      await t.tap(find.text('OK'));
      await t.pumpAndSettle();
      expect(completions, 0);
      expect(find.text('Enter a valid time'), findsNWidgets(2));
      expect(t.takeException(), isNull);
      await t.ensureVisible(hour);
      await t.enterText(hour, '00');
      await t.ensureVisible(minute);
      await t.enterText(minute, '00');
      await t.tap(find.text('OK'));
      await t.pumpAndSettle();
      expect(selected, const TimeOfDay(hour: 0, minute: 0));
      expect(completions, 1);
      await t.tap(find.text('Open'));
      await t.pumpAndSettle();
      await t.tap(find.text('Cancel'));
      await t.pumpAndSettle();
      expect(completions, 2);
      expect(selected, isNull);
      expect(t.takeException(), isNull);
    });
  }
}
