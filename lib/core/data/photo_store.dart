import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

/// Photos fetched apart from the JSON they belong to.
///
/// The server answers with a short reference (`photo:<hash>`) in place of each
/// photo. Every picture is downloaded once, kept on the device under its hash
/// and put back into the answer as base64, so the screens read the data as
/// they always did. A photo the server already has is sent back as its
/// reference, not uploaded again.
class PhotoStore {
  PhotoStore({Future<Directory?> Function()? folder, this.fetch})
    : _folder = folder ?? _cacheFolder;
  static PhotoStore instance = PhotoStore();
  static const prefix = 'photo:';
  static final _ref = RegExp(r'^photo:[0-9a-f]{64}$');

  final Future<Directory?> Function() _folder;

  /// Downloads one photo; replaced in tests.
  final Future<List<int>> Function(Uri url)? fetch;
  final _photos = <String, String>{}; // reference -> base64, recent last
  final _refs = <String, String>{}; // base64 -> reference
  final _loading = <String, Future<String>>{};
  Future<Directory?>? _directory;

  static Future<Directory?> _cacheFolder() async {
    try {
      final root = await getApplicationCacheDirectory();
      final folder = Directory('${root.path}/photos');
      await folder.create(recursive: true);
      return folder;
    } catch (_) {
      return null; // no disk here: photos live in memory only
    }
  }

  static bool isRef(Object? value) =>
      value is String && value.length == 70 && _ref.hasMatch(value);

  void _remember(String ref, String photo) {
    _photos.remove(ref);
    _photos[ref] = photo;
    _refs[photo] = ref;
    if (_photos.length > 120) {
      final oldest = _photos.keys.first;
      _refs.remove(_photos.remove(oldest));
    }
  }

  /// The request body with a reference for every photo the server holds.
  Object? outline(Object? value) => switch (value) {
    String text => text.length > 255 ? _refs[text] ?? text : text,
    List list => [for (final v in list) outline(v)],
    Map map => {for (final e in map.entries) e.key: outline(e.value)},
    _ => value,
  };

  void _collect(Object? value, Set<String> found) {
    if (value is String) {
      if (isRef(value)) found.add(value);
    } else if (value is List) {
      for (final v in value) {
        _collect(v, found);
      }
    } else if (value is Map) {
      for (final v in value.values) {
        _collect(v, found);
      }
    }
  }

  Object? _fill(Object? value) => switch (value) {
    String text => isRef(text) ? _photos[text] ?? text : text,
    List list => [for (final v in list) _fill(v)],
    Map map => <String, dynamic>{
      for (final e in map.entries) '${e.key}': _fill(e.value),
    },
    _ => value,
  };

  /// The answer with every reference replaced by its photo. Throws when a
  /// photo cannot be fetched, so half-loaded data is never shown or saved.
  Future<Map<String, dynamic>> resolve(
    Map<String, dynamic> body,
    String baseUrl,
  ) async {
    final wanted = <String>{};
    _collect(body, wanted);
    if (wanted.isEmpty) return body;
    final missing = wanted.where((r) => !_photos.containsKey(r)).toList();
    // A few at a time: enough to be quick, gentle on a weak connection.
    var next = 0;
    Future<void> worker() async {
      while (next < missing.length) {
        final ref = missing[next++];
        _remember(ref, await _load(ref, baseUrl));
      }
    }

    await Future.wait([for (var i = 0; i < 4; i++) worker()]);
    for (final ref in wanted) {
      final photo = _photos[ref];
      if (photo != null) _remember(ref, photo); // keep this answer's photos
    }
    return _fill(body) as Map<String, dynamic>;
  }

  Future<String> _load(String ref, String baseUrl) =>
      _loading[ref] ??= _read(ref, baseUrl).whenComplete(() {
        _loading.remove(ref);
      });

  Future<String> _read(String ref, String baseUrl) async {
    final name = ref.substring(prefix.length);
    final folder = await (_directory ??= _folder());
    final file = folder == null ? null : File('${folder.path}/$name');
    try {
      if (file != null && await file.exists()) {
        final saved = await file.readAsBytes();
        if (saved.isNotEmpty) return base64Encode(saved);
      }
    } catch (_) {
      // An unreadable copy is fetched again.
    }
    final url = Uri.parse('$baseUrl/photos/$name');
    Object? failure;
    for (var attempt = 0; attempt < 2; attempt++) {
      try {
        final bytes = await (fetch ?? _download)(url);
        if (bytes.isEmpty) throw const HttpException('empty photo');
        try {
          if (file != null) {
            final draft = File('${file.path}.tmp');
            await draft.writeAsBytes(bytes, flush: true);
            await draft.rename(file.path);
          }
        } catch (_) {
          // Without a saved copy the photo is fetched again next time.
        }
        return base64Encode(bytes);
      } catch (e) {
        failure = e;
      }
    }
    throw failure!;
  }

  static Future<List<int>> _download(Uri url) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    try {
      final request = await client
          .getUrl(url)
          .timeout(const Duration(seconds: 8));
      final response = await request.close().timeout(
        const Duration(seconds: 30),
      );
      if (response.statusCode != 200) {
        throw HttpException('photo ${response.statusCode}');
      }
      final bytes = BytesBuilder(copy: false);
      await response.forEach(bytes.add).timeout(const Duration(seconds: 60));
      return bytes.takeBytes();
    } finally {
      client.close(force: true);
    }
  }

  /// Forgets every photo, on this device too: the next account starts clean.
  Future<void> clear() async {
    _photos.clear();
    _refs.clear();
    try {
      final folder = await (_directory ??= _folder());
      if (folder != null && await folder.exists()) {
        await folder.delete(recursive: true);
      }
    } catch (_) {
      // Nothing to clear, or it is cleared with the app's cache.
    }
    _directory = null;
  }
}
