import 'customer_store.dart' show CustomerPetSession;
import '../../listings/data/listing_store.dart';
import 'package:flutter/painting.dart';
import 'package:path_provider/path_provider.dart';
import 'dart:convert';
import '../../../core/data/photo_store.dart';
import '../../../core/localization/app_language.dart';
import 'dart:io';
import 'dart:async';
import 'package:shared_preferences/shared_preferences.dart';

class CustomerApiException implements Exception {
  CustomerApiException(this.message, [this.status]);
  final String message;
  final int? status;
  @override
  String toString() => message;
}

/// Override MOMIQ_API_URL to use a local development server.
class CustomerApi {
  CustomerApi(this.token, this.userId, {String? baseUrl})
    : baseUrl = baseUrl ?? configuredUrl;
  static const configuredUrl = String.fromEnvironment(
    'MOMIQ_API_URL',
    defaultValue: 'https://api.momiq.cloud/api',
  );
  static bool get enabled =>
      !Platform.environment.containsKey('FLUTTER_TEST') &&
      const bool.fromEnvironment('MOMIQ_API_ENABLED', defaultValue: true);
  static CustomerApi? active;
  static int sessionVersion = 0;
  static bool hasProfile(Map<String, dynamic> account, {bool customer = true}) {
    final profile = account['profile'] as Map? ?? {};
    return '${profile['first'] ?? ''}'.trim().isNotEmpty &&
        '${profile['last'] ?? ''}'.trim().isNotEmpty &&
        (customer || account['sitterProfile'] is Map);
  }

  static Future<bool> customerRole() async =>
      (await SharedPreferences.getInstance()).getString('momiq.api.role') !=
      'sitter';
  static Future<void> rememberAccount(Map<String, dynamic> account) async {
    final current = active;
    if (current == null) return;
    final prefs = await SharedPreferences.getInstance();
    if (!identical(active, current)) return;
    if (!await prefs.setString('momiq.api.account', jsonEncode(account))) {
      throw StateError(
        lt('Profil saqlanmadi', 'Profile was not saved', 'Профиль не сохранён'),
      );
    }
  }

  final String token, userId, baseUrl;
  static Future<Map<String, dynamic>> login(
    String phone,
    String code, {
    bool customer = true,
  }) async {
    final anonymous = CustomerApi('', '');
    final data = await anonymous.request('POST', '/auth/login', {
      'phone': phone,
      'code': code,
      'role': customer ? 'customer' : 'sitter',
    });
    final prefs = await SharedPreferences.getInstance();
    if (!await prefs.setString('momiq.api.user', data['userId']) ||
        !await prefs.setString(
          'momiq.api.role',
          customer ? 'customer' : 'sitter',
        ) ||
        !await prefs.setString(
          'momiq.api.account',
          jsonEncode(data['account']),
        ) ||
        !await prefs.setString('momiq.api.token', data['token'])) {
      await clearLocal();
      throw StateError(
        lt(
          'Sessiya saqlanmadi',
          'Session was not saved',
          'Сессия не сохранена',
        ),
      );
    }
    active = CustomerApi(data['token'], data['userId']);
    return Map<String, dynamic>.from(data['account']);
  }

  static Future<CustomerApi?> restore() async {
    if (active != null) return active;
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('momiq.api.token');
    final user = prefs.getString('momiq.api.user');
    if (token == null || user == null) return null;
    return active = CustomerApi(token, user);
  }

  bool _noStamps = false;

  /// Short fingerprints of this account's orders and chats. A poll asks for
  /// them first and reloads a list only when its fingerprint has changed.
  /// Null when the server does not offer them.
  Future<Map<String, dynamic>?> stamps() async {
    if (_noStamps) return null;
    try {
      return await request('GET', '/sync');
    } on CustomerApiException catch (e) {
      if (e.status != 404) rethrow;
      _noStamps = true;
      return null;
    }
  }

  static Future<void> clearLocal() async {
    sessionVersion++;
    active = null;
    CustomerPetSession.current.clear();
    ListingStore.instance.resetSession();
    PaintingBinding.instance.imageCache.clear();
    PaintingBinding.instance.imageCache.clearLiveImages();
    final prefs = await SharedPreferences.getInstance();
    for (final key in prefs.getKeys().toList()) {
      if (key.startsWith('momiq.') || key.startsWith('mock.')) {
        if (!await prefs.remove(key)) {
          throw StateError(
            lt(
              'Mahalliy ma’lumotlar tozalanmadi',
              'Local data was not cleared',
              'Локальные данные не очищены',
            ),
          );
        }
      }
    }
    await PhotoStore.instance.clear();
    if (!Platform.environment.containsKey('FLUTTER_TEST')) {
      final directory = await getApplicationSupportDirectory();
      final videos = Directory('${directory.path}/care_videos');
      if (await videos.exists()) await videos.delete(recursive: true);
    }
  }

  static Future<void> logout() async {
    final current = active ?? await restore();
    try {
      if (current != null) await current.request('POST', '/auth/logout', {});
    } catch (_) {
      // Offline logout still clears this device. Server sessions expire normally.
    } finally {
      await clearLocal();
    }
  }

  Future<Map<String, dynamic>> request(
    String method,
    String path, [
    Map<String, dynamic>? body,
  ]) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    try {
      final req = await client
          .openUrl(method, Uri.parse('$baseUrl$path'))
          .timeout(const Duration(seconds: 8));
      req.headers.set(HttpHeaders.acceptHeader, 'application/json');
      // Photos come as references and are fetched apart ([PhotoStore]).
      req.headers.set('X-Momiq-Photos', 'refs');
      if (token.isNotEmpty) {
        req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      }
      if (body != null) {
        req.headers.contentType = ContentType.json;
        final bytes = utf8.encode(
          jsonEncode(PhotoStore.instance.outline(body)),
        );
        req.contentLength = bytes.length;
        req.add(bytes);
      }
      final response = await req.close().timeout(const Duration(seconds: 15));
      final text = await utf8.decoder
          .bind(response)
          .join()
          .timeout(const Duration(seconds: 15));
      final data = Map<String, dynamic>.from(jsonDecode(text));
      if (response.statusCode >= 400) {
        throw CustomerApiException(
          data['error'] ??
              lt('Server xatosi', 'Server error', 'Ошибка сервера'),
          response.statusCode,
        );
      }
      try {
        return await PhotoStore.instance.resolve(data, baseUrl);
      } on CustomerApiException {
        rethrow;
      } catch (_) {
        throw CustomerApiException(
          lt(
            'Rasmlar yuklanmadi. Internetni tekshirib, qayta urinib ko‘ring.',
            'The photos did not load. Check your connection and try again.',
            'Фото не загрузились. Проверьте интернет и попробуйте снова.',
          ),
        );
      }
    } on SocketException {
      throw CustomerApiException(
        lt(
          'Serverga ulanib bo‘lmadi. Internet ulanishini tekshiring.',
          'Could not reach the server. Check your internet connection.',
          'Не удалось подключиться к серверу. Проверьте интернет.',
        ),
      );
    } on HttpException {
      throw CustomerApiException(
        lt(
          'Server bilan aloqa uzildi. Qayta urinib ko‘ring.',
          'The connection to the server was lost. Try again.',
          'Связь с сервером прервалась. Попробуйте ещё раз.',
        ),
      );
    } on TimeoutException {
      throw CustomerApiException(
        lt(
          'Server javob bermadi. Qayta urinib ko‘ring.',
          'The server did not answer. Try again.',
          'Сервер не ответил. Попробуйте ещё раз.',
        ),
      );
    } finally {
      client.close(force: true);
    }
  }
}
