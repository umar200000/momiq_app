import 'dart:async';
import 'dart:convert';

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
  // What the last poll delivered, to tell a quiet poll from one with news.
  String? _seen, _ordersSeen;
  // The server's fingerprints of the lists as they were last loaded.
  Object? _chatStamp, _ordersStamp;
  final int _session = CustomerApi.sessionVersion;

  bool get _stale => _disposed || _session != CustomerApi.sessionVersion;

  Future<void> load() async {
    await refresh(orders: true);
    if (!_disposed) {
      _timer ??= Timer.periodic(const Duration(seconds: 3), (_) => refresh());
    }
    loaded = true;
    _changed();
  }

  /// Chat is read on every tick; orders carry photos and are read less often.
  Future<void> refresh({bool orders = false}) async {
    // A pull-to-refresh waits for the poll in flight instead of being dropped.
    while (orders && _syncing && !_disposed) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    if (_syncing || _disposed) return;
    _syncing = true;
    var changed = true;
    try {
      // The session may not have been readable yet when the page opened.
      api ??= await CustomerApi.restore();
      if (api == null) {
        changed = false;
        return;
      }
      // A new order or message shows within one tick: the fingerprints are
      // tiny, and the lists (which carry photos) load only when they change.
      final stamp = await api!.stamps();
      final chat = orders || stamp == null || stamp['sitterChat'] != _chatStamp
          ? await api!.request('GET', '/sitter/messages')
          : null;
      final list =
          orders ||
              (stamp == null
                  ? ++_ticks % 4 == 0
                  : stamp['sitterOrders'] != _ordersStamp)
          ? await api!.request('GET', '/sitter/bookings')
          : null;
      if (_stale) return;
      if (chat != null) _chatStamp = stamp?['sitterChat'];
      if (list != null) _ordersStamp = stamp?['sitterOrders'];
      // A poll with nothing new must not rebuild the screens: that made
      // photos flicker.
      final seen = chat == null ? _seen : jsonEncode(chat);
      final ordersSeen = list == null ? _ordersSeen : jsonEncode(list);
      if (seen == _seen && ordersSeen == _ordersSeen && error == null) {
        changed = false;
        return;
      }
      _seen = seen;
      _ordersSeen = ordersSeen;
      if (chat != null) _chat(chat);
      if (list != null) bookings = _rows(list['bookings']);
      error = null;
    } catch (e) {
      changed = error != '$e';
      error = '$e';
    } finally {
      _syncing = false;
      if (changed) _changed();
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

  /// The chat with a client opens once their order for this listing is accepted.
  bool canChat(String customer, String listing) => bookings.any(
    (b) =>
        b['customerId'] == customer &&
        b['sitter'] == listing &&
        ['active', 'completed'].contains(b['status']),
  );

  /// One entry per client and listing, newest conversation first. An accepted
  /// order without messages is listed too, so the sitter can write first.
  List<CJson> get threads {
    final last = <String, CJson>{};
    for (final b in bookings) {
      if (['active', 'completed'].contains(b['status'])) {
        last['${b['customerId']}|${b['sitter']}'] = {
          'customer': b['customerId'],
          'sitter': b['sitter'],
          'time': b['updated'],
          'text': '',
          'mine': false,
        };
      }
    }
    for (final m in messages) {
      last['${m['customer']}|${m['sitter']}'] = m;
    }
    return last.values.toList()
      ..sort((a, b) => '${b['time']}'.compareTo('${a['time']}'));
  }

  String customerName(String id) {
    final known = customers[id]?['name'];
    if (known != null) return '$known';
    for (final b in bookings) {
      final c = b['customer'] as Map? ?? {};
      final name = '${c['first'] ?? ''} ${c['last'] ?? ''}'.trim();
      if (b['customerId'] == id && name.isNotEmpty) return name;
    }
    return 'Mijoz';
  }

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
