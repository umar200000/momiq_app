import 'dart:async';
import 'dart:typed_data';
import 'package:image_picker/image_picker.dart';
import 'package:momiq_app/features/onboarding/data/profile_photo_source.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:momiq_app/features/customer/data/customer_api.dart';
import 'package:momiq_app/features/listings/data/listing_store.dart';
import 'package:momiq_app/features/onboarding/presentation/pages/sitter_registration_page.dart';
import 'package:momiq_app/features/onboarding/presentation/widgets/onboarding_shell.dart';
import 'package:momiq_app/features/role_selection/presentation/pages/role_selection_page.dart';

class SitterExitApi extends CustomerApi {
  SitterExitApi() : super('TEST', 'TEST-sitter');
  Completer<void>? readGate, logoutGate, writeGate;
  bool failRead = false;
  int logouts = 0, writes = 0;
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
    if (path == '/me/listings') {
      return {'housing': 'apartment', 'listings': [], '_revision': 0};
    }
    if (method == 'PUT') {
      writes++;
      await writeGate?.future;
      return {'account': body};
    }
    await readGate?.future;
    if (failRead) throw CustomerApiException('TEST offline');
    return {
      'account': {
        '_revision': 1,
        'profile': {'first': '', 'last': '', 'photo': null},
        'language': 'uz',
      },
    };
  }
}

class PendingPhotos extends ProfilePhotoSource {
  final picked = Completer<Uint8List?>();
  @override
  Future<Uint8List?> pickProfile({ImageSource source = ImageSource.gallery}) =>
      picked.future;
}

void main() {
  testWidgets(
    'sitter root registration: cancel, loading errors, pending exit and write exclusion',
    (t) async {
      Future<void> open(SitterExitApi api, {ProfilePhotoSource? photos}) async {
        SharedPreferences.setMockInitialValues({'momiq.testDraft': 'keep'});
        FlutterSecureStorage.setMockInitialValues({});
        CustomerApi.active = api;
        ListingStore.instance.resetSession();
        ListingStore.instance.api = api;
        await t.pumpWidget(
          MaterialApp(home: SitterRegistrationPage(photoSource: photos)),
        );
        await t.pumpAndSettle();
      }

      Future<void> prompt() async {
        expect(find.byKey(const ValueKey('exitRegistration')), findsOneWidget);
        await t.tap(find.byKey(const ValueKey('exitRegistration')));
        await t.pumpAndSettle();
      }

      Future<void> confirm() async {
        await t.tap(find.byKey(const ValueKey('confirmRegistrationExit')));
        for (var i = 0; i < 20; i++) {
          await t.pump(const Duration(milliseconds: 100));
        }
      }

      Future<void> dispose() async {
        await t.pumpWidget(const SizedBox.shrink());
        await t.pump(const Duration(milliseconds: 500));
        CustomerApi.active = null;
        ListingStore.instance.resetSession();
      }

      final api = SitterExitApi()..logoutGate = Completer<void>();
      await open(api);
      await t.enterText(find.byKey(const ValueKey('sitterFirst')), 'Draft');
      await prompt();
      await t.tap(find.text('Qolish'));
      await t.pumpAndSettle();
      expect(find.text('Draft'), findsOneWidget);
      expect(api.logouts, 0);
      expect(
        (await SharedPreferences.getInstance()).getString('momiq.testDraft'),
        'keep',
      );
      await prompt();
      await confirm();
      expect(api.logouts, 1);
      expect(
        t
            .widget<IconButton>(find.byKey(const ValueKey('exitRegistration')))
            .onPressed,
        isNull,
      );
      final submit = find.byKey(const ValueKey('registerSubmit'));
      expect(t.widget<ProfileButton>(submit).onPressed, isNull);
      expect(api.writes, 0);
      api.logoutGate!.complete();
      for (var i = 0; i < 20; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
      expect(find.byType(RoleSelectionPage), findsOneWidget);
      expect(CustomerApi.active, isNull);
      expect(
        (await SharedPreferences.getInstance()).getString('momiq.testDraft'),
        isNull,
      );
      await dispose();

      for (final pending in [true, false]) {
        final api = SitterExitApi()..failRead = !pending;
        if (pending) api.readGate = Completer<void>();
        await open(api);
        await prompt();
        await confirm();
        expect(api.logouts, 1);
        expect(find.byType(RoleSelectionPage), findsOneWidget);
        api.readGate?.complete();
        await t.pump(const Duration(milliseconds: 500));
        expect(find.byType(RoleSelectionPage), findsOneWidget);
        expect(api.writes, 0);
        await dispose();
      }

      final photos = PendingPhotos();
      await open(SitterExitApi(), photos: photos);
      await t.tap(find.byKey(const ValueKey('profileUpload')));
      await t.pumpAndSettle();
      expect(
        t
            .widget<IconButton>(find.byKey(const ValueKey('exitRegistration')))
            .onPressed,
        isNull,
      );
      await t.tap(find.byKey(const ValueKey('photoGallery')));
      await t.pump(const Duration(milliseconds: 500));
      expect(
        t
            .widget<IconButton>(find.byKey(const ValueKey('exitRegistration')))
            .onPressed,
        isNull,
      );
      photos.picked.complete(null);
      await t.pumpAndSettle();
      expect(
        t
            .widget<IconButton>(find.byKey(const ValueKey('exitRegistration')))
            .onPressed,
        isNotNull,
      );
      await dispose();

      final stale = SitterExitApi();
      await open(stale);
      await prompt();
      final replacement = SitterExitApi();
      CustomerApi.active = replacement;
      CustomerApi.sessionVersion++;
      await confirm();
      expect(stale.logouts, 0);
      expect(replacement.logouts, 0);
      expect(CustomerApi.active, same(replacement));
      expect(find.byType(RoleSelectionPage), findsNothing);
      await dispose();

      final saving = SitterExitApi()..writeGate = Completer<void>();
      await open(saving);
      await t.enterText(find.byKey(const ValueKey('sitterFirst')), 'TEST');
      await t.enterText(find.byKey(const ValueKey('sitterLast')), 'Sitter');
      FocusManager.instance.primaryFocus?.unfocus();
      await t.pumpAndSettle();
      await t.ensureVisible(submit);
      await t.pumpAndSettle();
      await t.tap(submit);
      await t.pump();
      expect(saving.writes, 1);
      expect(
        t
            .widget<IconButton>(find.byKey(const ValueKey('exitRegistration')))
            .onPressed,
        isNull,
      );
      // Leave while the request is pending; its late result cannot navigate.
      await dispose();
      saving.writeGate!.complete();
      await t.pump(const Duration(milliseconds: 500));
      expect(saving.logouts, 0);
      expect(t.takeException(), isNull);
    },
  );
}
