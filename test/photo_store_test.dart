import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:momiq_app/core/data/photo_store.dart';

void main() {
  final a = 'photo:${'a' * 64}', b = 'photo:${'b' * 64}';
  List<int> bytesOf(String ref) => List.filled(300, ref.codeUnitAt(6));

  test('references become photos, each fetched once', () async {
    final asked = <String>[];
    final store = PhotoStore(
      folder: () async => null,
      fetch: (url) async {
        asked.add(url.pathSegments.last);
        return bytesOf('photo:${url.pathSegments.last}');
      },
    );
    final answer = await store.resolve({
      'account': {
        'profile': {'first': 'Ali', 'photo': a},
        'sitterProfile': {
          'homePhotos': [a, b],
          'about': 'photo: not a reference',
        },
      },
      'count': 2,
    }, 'http://server/api');
    final account = answer['account'] as Map<String, dynamic>;
    expect(account['profile']['photo'], base64Encode(bytesOf(a)));
    expect(account['sitterProfile']['homePhotos'], [
      base64Encode(bytesOf(a)),
      base64Encode(bytesOf(b)),
    ]);
    expect(account['sitterProfile']['about'], 'photo: not a reference');
    expect(answer['count'], 2);
    expect(asked..sort(), ['a' * 64, 'b' * 64]);

    // Asked again, nothing is downloaded.
    await store.resolve({'photo': b}, 'http://server/api');
    expect(asked.length, 2);

    // A photo the server holds goes back as its reference; a new one whole.
    final fresh = base64Encode(List.filled(400, 7));
    expect(
      store.outline({
        'photos': [base64Encode(bytesOf(b)), fresh],
        'name': 'Ali',
        'n': 1,
      }),
      {
        'photos': [b, fresh],
        'name': 'Ali',
        'n': 1,
      },
    );
  });

  test('photos are kept on the device and survive a restart', () async {
    final folder = await Directory.systemTemp.createTemp('momiq_photos');
    addTearDown(() async {
      if (await folder.exists()) await folder.delete(recursive: true);
    });
    var downloads = 0;
    PhotoStore open() => PhotoStore(
      folder: () async => folder,
      fetch: (url) async {
        downloads++;
        return bytesOf(a);
      },
    );
    await open().resolve({'photo': a}, 'http://server/api');
    final again = await open().resolve({'photo': a}, 'http://server/api');
    expect(again['photo'], base64Encode(bytesOf(a)));
    expect(downloads, 1);
    // Signing out removes them.
    final store = open();
    await store.clear();
    await store.resolve({'photo': a}, 'http://server/api');
    expect(downloads, 2);
  });

  test(
    'a photo that cannot be fetched fails the answer after a retry',
    () async {
      var tries = 0;
      final store = PhotoStore(
        folder: () async => null,
        fetch: (url) async {
          tries++;
          throw const SocketException('offline');
        },
      );
      await expectLater(
        store.resolve({'photo': a}, 'http://server/api'),
        throwsA(isA<SocketException>()),
      );
      expect(tries, 2);
      // Data without references needs no network at all.
      expect(await store.resolve({'name': 'Ali'}, 'http://server/api'), {
        'name': 'Ali',
      });
    },
  );
}
