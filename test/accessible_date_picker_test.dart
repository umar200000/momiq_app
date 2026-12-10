import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:momiq_app/core/widgets/accessible_date_picker.dart';

void main() {
  for (final language in ['uz', 'en', 'ru']) {
    testWidgets(
      'large date input validates bounds and cancellation in $language',
      (t) async {
        final font = FontLoader('Quicksand')
          ..addFont(rootBundle.load('assets/fonts/Quicksand-400.ttf'))
          ..addFont(rootBundle.load('assets/fonts/Quicksand-600.ttf'));
        await font.load();
        t.view.physicalSize = const Size(320, 640);
        t.view.devicePixelRatio = 1;
        t.view.viewInsets = const FakeViewPadding(bottom: 280);
        addTearDown(t.view.reset);
        DateTime? selected;
        var completions = 0;
        await t.pumpWidget(
          MaterialApp(
            locale: Locale(language),
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            supportedLocales: const [Locale('uz'), Locale('en'), Locale('ru')],
            theme: ThemeData(fontFamily: 'Quicksand'),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: const TextScaler.linear(3)),
              child: child!,
            ),
            home: Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () async {
                    selected = await showDialog<DateTime>(
                      context: context,
                      builder: (_) => AccessibleDatePicker(
                        initialDate: DateTime(2026, 6, 15),
                        firstDate: DateTime(2026),
                        lastDate: DateTime(2026, 12, 31),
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
        final labels = MaterialLocalizations.of(
          t.element(find.byType(AccessibleDatePicker)),
        );
        for (final invalid in [
          'bad',
          labels.formatCompactDate(DateTime(2025, 12, 31)),
          labels.formatCompactDate(DateTime(2027)),
        ]) {
          await t.ensureVisible(find.byType(TextFormField));
          await t.enterText(find.byType(TextFormField), invalid);
          await t.tap(find.text(labels.okButtonLabel));
          await t.pumpAndSettle();
          expect(completions, 0);
          expect(t.takeException(), isNull);
        }
        await t.ensureVisible(find.byType(TextFormField));
        await t.enterText(
          find.byType(TextFormField),
          labels.formatCompactDate(DateTime(2026, 12, 31)),
        );
        await t.tap(find.text(labels.okButtonLabel));
        await t.pumpAndSettle();
        expect(selected, DateTime(2026, 12, 31));
        expect(completions, 1);
        await t.tap(find.text('Open'));
        await t.pumpAndSettle();
        await t.tap(find.text(labels.cancelButtonLabel));
        await t.pumpAndSettle();
        expect(completions, 2);
        expect(selected, isNull);
        expect(t.takeException(), isNull);
      },
    );
  }
}
