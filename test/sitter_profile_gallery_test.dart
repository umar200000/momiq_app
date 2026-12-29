import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:momiq_app/core/localization/app_language.dart';
import 'package:momiq_app/features/customer/data/customer_api.dart';
import 'package:momiq_app/features/onboarding/data/profile_photo_source.dart';
import 'package:momiq_app/features/profile/presentation/sitter_profile_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Photos extends ProfilePhotoSource {
  _Photos(this.bytes);
  final Uint8List bytes;
  int count = 1;
  int? requestedLimit;
  @override
  Future<List<Uint8List>> pickHome(
    int remaining, {
    ImageSource source = ImageSource.gallery,
  }) async {
    requestedLimit = remaining;
    return List.generate(count, (_) => bytes);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  HttpOverrides.global = null;
  tearDown(() => CustomerApi.active = null);

  testWidgets('sitter edits home photos and cannot save fewer than three', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    AppLanguage.current.value = 'uz';
    // Tall enough for the lazily built list to include the gallery.
    tester.view.physicalSize = const Size(500, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final bytes = File('assets/images/service_cat.png').readAsBytesSync();
    final photo = base64Encode(bytes);
    Map<String, dynamic> account = {
      'profile': {'first': 'Johon', 'last': 'Jorayiv', 'photo': null},
      'sitterProfile': {
        'years': null,
        'about': '',
        'housing': 'house',
        'homePhotos': [photo, photo],
      },
    };
    var writes = 0;
    late final HttpServer server;
    await tester.runAsync(() async {
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((request) async {
        if (request.method == 'PUT') {
          account = Map<String, dynamic>.from(
            jsonDecode(await utf8.decoder.bind(request).join()) as Map,
          );
          writes++;
        }
        request.response.headers.contentType = ContentType.json;
        request.response.write(jsonEncode({'account': account}));
        await request.response.close();
      });
    });
    addTearDown(() => server.close(force: true));
    CustomerApi.active = CustomerApi(
      'test-token',
      'test-user',
      baseUrl: 'http://127.0.0.1:${server.port}/api',
    );
    Future<void> settle() async {
      // Real socket I/O only advances outside the fake clock; keep that clock
      // still so the request timeouts cannot fire while the spinner animates.
      for (var i = 0; i < 20; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 30)),
        );
        await tester.pump();
      }
      await tester.pumpAndSettle();
    }

    Future<void> tapVisible(Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    final photos = _Photos(bytes);
    await tester.pumpWidget(
      AppLanguage(
        child: MaterialApp(
          home: SitterProfilePage(
            section: 0,
            firstName: 'Johon',
            lastName: 'Jorayiv',
            photoSource: photos,
          ),
        ),
      ),
    );
    await settle();
    expect(find.text('2 / 9 ta rasm'), findsOneWidget);

    // Experience is optional, but two photos are not enough.
    await tapVisible(find.byKey(const ValueKey('saveProfileSection')));
    await settle();
    expect(writes, 0);
    expect(find.text('Kamida 3 ta uy rasmini yuklang.'), findsOneWidget);

    await tapVisible(find.byKey(const ValueKey('homeUpload-2')));
    await tapVisible(find.byKey(const ValueKey('photoGallery')));
    expect(photos.requestedLimit, 7);
    expect(find.text('3 / 9 ta rasm'), findsOneWidget);

    photos.count = 12;
    await tapVisible(find.byKey(const ValueKey('homeUpload-3')));
    await tapVisible(find.byKey(const ValueKey('photoCamera')));
    expect(find.text('9 / 9 ta rasm'), findsOneWidget);
    expect(find.byKey(const ValueKey('homeUpload-9')), findsNothing);
    await tapVisible(find.byKey(const ValueKey('removeHome-0')));
    expect(find.text('8 / 9 ta rasm'), findsOneWidget);

    // The save spinner animates until the real request finishes.
    await tester.ensureVisible(
      find.byKey(const ValueKey('saveProfileSection')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('saveProfileSection')));
    await tester.pump();
    await settle();
    expect(writes, 1);
    final saved = account['sitterProfile'] as Map;
    expect((saved['homePhotos'] as List).length, 8);
    expect(saved['housing'], 'house');
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
