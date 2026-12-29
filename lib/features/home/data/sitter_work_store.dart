import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../customer/data/customer_api.dart';
import '../../customer/data/customer_store.dart' show CJson;

/// Orders and client chats of the signed-in sitter, kept fresh by polling.
class SitterWorkStore extends ChangeNotifier {
  CustomerApi? api;
  List<CJson> bookings = const [], messages = const [];
  Map<String, CJson> customers = const {};
  bool loaded = false;
  String? error;
  Timer? _timer;
  bool _syncing = false, _disposed = false;
  int _ticks = 0;
  final int _session = CustomerApi.sessionVersion;

  bool get _stale => _disposed || _session != CustomerApi.sessionVersion;

  Future<void> load() async {
    api ??= await CustomerApi.restore();
    if (api != null) {
      await refresh(orders: true);
      if (!_disposed) {
        _timer = Timer.periodic(const Duration(seconds: 4), (_) => refresh());
      }
    }
    loaded = true;
    _changed();
  }

  /// Chat is read on every tick; orders carry photos and are read less often.
  Future<void> refresh({bool orders = false}) async {
    if (api == null || _syncing || _disposed) return;
    _syncing = true;
    try {
      final chat = await api!.request('GET', '/sitter/messages');
      final list = orders || ++_ticks % 4 == 0
          ? await api!.request('GET', '/sitter/bookings')
          : null;
      if (_stale) return;
      _chat(chat);
      if (list != null) bookings = _rows(list['bookings']);
      error = null;
    } catch (e) {
      error = '$e';
    } finally {
      _syncing = false;
      _changed();
    }
  }

  /// `accept`, `reject` or `complete`.
  Future<void> act(String id, String action) async {
    final result = await api!.request(
      'POST',
      '/sitter/bookings/$id/$action',
      {},
    );
    if (_stale) return;
    bookings = _rows(result['bookings']);
    _changed();
  }

  Future<void> send(
    String customer,
    String listing, {
    String text = '',
    String? image,
  }) async {
    final result = await api!.request('POST', '/sitter/messages', {
      'customer': customer,
      'sitter': listing,
      'text': text,
      'image': image,
      'requestId': DateTime.now().microsecondsSinceEpoch.toString(),
    });
    if (_stale) return;
    _chat(result);
    _changed();
  }

  List<CJson> thread(String customer, String listing) => messages
      .where((m) => m['customer'] == customer && m['sitter'] == listing)
      .toList();

  /// One entry per client and listing, newest conversation first.
  List<CJson> get threads {
    final last = <String, CJson>{};
    for (final m in messages) {
      last['${m['customer']}|${m['sitter']}'] = m;
    }
    return last.values.toList()
      ..sort((a, b) => '${b['time']}'.compareTo('${a['time']}'));
  }

  String customerName(String id) => '${customers[id]?['name'] ?? 'Mijoz'}';

  void _chat(CJson data) {
    messages = _rows(data['messages']);
    customers = {
      for (final e in (data['customers'] as Map? ?? {}).entries)
        '${e.key}': CJson.from(e.value as Map),
    };
  }

  static List<CJson> _rows(Object? value) => [
    for (final row in value as List? ?? []) CJson.from(row as Map),
  ];

  void _changed() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _disposed = true;
    super.dispose();
  }
}
