import 'feed_fixture.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:momiq_app/core/widgets/momiq_scaffold.dart';
import 'package:momiq_app/features/customer/data/customer_store.dart';
import 'package:momiq_app/features/customer/data/customer_location_service.dart';
import 'package:momiq_app/features/customer/presentation/customer_home_page.dart';
import 'package:momiq_app/features/home/presentation/pages/sitter_home_page.dart';

class NoLocation extends CustomerLocationService {
  @override
  Future<CustomerLocationStatus> status() async =>
      CustomerLocationStatus.unsupported;
}

void main() {
  testWidgets('shared backdrop has ten paws behind tappable content', (
    t,
  ) async {
    var tapped = false;
    await t.pumpWidget(
      MaterialApp(
        home: MomiqScaffold(
          body: Center(
            child: TextButton(
              onPressed: () => tapped = true,
              child: const Text('Tap'),
            ),
          ),
        ),
      ),
    );
    expect(
      find.descendant(
        of: find.byType(MomiqPawBackdrop),
        matching: find.byType(SvgPicture),
      ),
      findsNWidgets(10),
    );
    await t.tap(find.text('Tap'));
    expect(tapped, isTrue);
    expect(t.takeException(), isNull);
  });
  testWidgets(
    'both home roles keep navigation clear of animated pet overlays',
    (t) async {
      SharedPreferences.setMockInitialValues({});
      t.view.physicalSize = const Size(390, 844);
      t.view.devicePixelRatio = 1;
      t.view.viewPadding = const FakeViewPadding(top: 24, bottom: 24);
      addTearDown(t.view.reset);
      final store = CustomerStore(
        feedRepository: const FixtureCustomerFeedRepository(
          delay: Duration.zero,
        ),
      );
      addTearDown(store.dispose);
      await store.load();
      for (final customer in [false, true]) {
        await t.pumpWidget(const SizedBox());
        await t.pumpWidget(
          MaterialApp(
            home: customer
                ? CustomerHomePage(store: store, locationService: NoLocation())
                : const SitterHomePage(),
          ),
        );
        await t.pump();
        await t.pump(const Duration(seconds: 30));
        expect(find.byType(MomiqPawBackdrop), findsOneWidget);
        expect(find.byKey(const ValueKey('petVisitorsOverlay')), findsNothing);
        expect(find.byKey(const ValueKey('edgeCat')), findsNothing);
        final tab = customer ? 2 : 3;
        await t.tap(
          find.byKey(ValueKey(customer ? 'customerNav-$tab' : 'homeNav-$tab')),
        );
        await t.pumpAndSettle();
        expect(
          t.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
          tab,
        );
        expect(find.byKey(const ValueKey('petVisitorsOverlay')), findsNothing);
        expect(t.takeException(), isNull);
      }
      await t.pumpWidget(const SizedBox());
    },
  );
}
