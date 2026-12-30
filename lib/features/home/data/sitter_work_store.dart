import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../../core/localization/app_language.dart';
import '../../customer/data/customer_api.dart';
import '../../customer/data/customer_feed_repository.dart'
    show CustomerCoordinates;
import '../../customer/data/customer_store.dart' show CJson;

/// Orders and client chats of the signed-in sitter, kept fresh by polling.
class SitterWorkStore extends ChangeNotifier {
  CustomerApi? api;
  List<CJson> bookings = const [], messages = const [];
  Map<String, CJson> customers = const {};
  bool loaded = false;
  String? error;

  /// Where the sitter is now, when they have turned location on. It stays on
  /// the phone: only distances to clients' homes are worked out from it.
  CustomerCoordinates? coordinates;
  void locate(CustomerCoordinates? point) {
    coordinates = point;
    if (!_disposed) notifyListeners();
  }

  /// The days the sitter has closed, as yyyy-mm-dd: no order runs through them.
  Set<String> daysOff = const {};
  String? _offSeen;

  Future<CJson?> _readDaysOff() async {
    try {
      return await api!.request('GET', '/sitter/days-off');
    } catch (_) {
      return null;
    }
  }

  /// Replaces the days off. Requests that run into a closed day are declined
  /// by the server, so the orders are read again.
  Future<void> setDaysOff(Set<String> days) async {
    final result = await api!.request('PUT', '/sitter/days-off', {
      'days': days.toList()..sort(),
    });
    if (_stale) return;
    daysOff = {for (final d in result['days'] as List) '$d'};
    _offSeen = jsonEncode(result);
    _changed();
    await refresh(orders: true);
  }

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
      // Days off change only by the sitter's own hand: read with a full reload.
      final off = orders ? await _readDaysOff() : null;
      if (_stale) return;
      if (chat != null) _chatStamp = stamp?['sitterChat'];
      if (list != null) _ordersStamp = stamp?['sitterOrders'];
      // A poll with nothing new must not rebuild the screens: that made
      // photos flicker.
      final seen = chat == null ? _seen : jsonEncode(chat);
      final ordersSeen = list == null ? _ordersSeen : jsonEncode(list);
      final offSeen = off == null ? _offSeen : jsonEncode(off);
      if (seen == _seen &&
          ordersSeen == _ordersSeen &&
          offSeen == _offSeen &&
          error == null) {
        changed = false;
        return;
      }
      _seen = seen;
      _ordersSeen = ordersSeen;
      _offSeen = offSeen;
      if (off != null) daysOff = {for (final d in off['days'] as List) '$d'};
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

  /// `accept` a request; `reject` it or `cancel` an accepted order, both with
  /// a [reason]; `receive` the pet or `handover` it back, each confirmed with
  /// [photos] of the pet.
  Future<void> act(
    String id,
    String action, {
    List<String>? photos,
    String? reason,
  }) async {
    final result = await api!.request('POST', '/sitter/bookings/$id/$action', {
      'photos': ?photos,
      'reason': ?reason,
    });
    if (_stale) return;
    bookings = _rows(result['bookings']);
    _changed();
  }

  /// One order with the photos of both steps; the list carries only their times.
  Future<CJson> detail(String id) async => CJson.from(
    (await api!.request('GET', '/sitter/bookings/$id'))['booking'] as Map,
  );

  /// Writes into the chat of one order.
  Future<void> send(String booking, {String text = '', String? image}) async {
    final result = await api!.request('POST', '/sitter/messages', {
      'booking': booking,
      'text': text,
      'image': image,
      'requestId': DateTime.now().microsecondsSinceEpoch.toString(),
    });
    if (_stale) return;
    _chat(result);
    _changed();
  }

  /// The messages of one order's chat.
  List<CJson> thread(String booking) =>
      messages.where((m) => m['booking'] == booking).toList();

  /// An order's chat is open from the accepted request until the pet is
  /// handed back or the order is cancelled.
  bool canChat(String booking) => bookings.any(
    (b) => b['id'] == booking && ['accepted', 'active'].contains(b['status']),
  );

  /// The open chats, newest first: the last message of each order, or a
  /// placeholder while nobody has written yet. Ended chats stay with their
  /// order in the history.
  List<CJson> get threads {
    final result = <CJson>[];
    for (final b in bookings) {
      if (!['accepted', 'active'].contains(b['status'])) continue;
      final own = thread(b['id']);
      result.add({
        if (own.isEmpty) ...{'time': b['updated'], 'text': '', 'mine': false},
        if (own.isNotEmpty) ...own.last,
        'booking': b['id'],
        'customer': b['customerId'],
        'sitter': b['sitter'],
      });
    }
    return result..sort((a, b) => '${b['time']}'.compareTo('${a['time']}'));
  }

  String customerName(String id) {
    final known = customers[id]?['name'];
    if (known != null) return '$known';
    for (final b in bookings) {
      final c = b['customer'] as Map? ?? {};
      final name = '${c['first'] ?? ''} ${c['last'] ?? ''}'.trim();
      if (b['customerId'] == id && name.isNotEmpty) return name;
    }
    return lt('Mijoz', 'Client', 'Клиент');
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
