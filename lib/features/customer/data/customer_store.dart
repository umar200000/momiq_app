import '../../../core/localization/app_language.dart';
import 'dart:async';
import 'customer_api.dart';
import 'customer_feed_repository.dart';
import 'dart:convert';
import 'occupancy.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

typedef CJson = Map<String, dynamic>;
const customerServices = [
  'Enaga uyida qarash',
  'Uyimga kelib qarash',
  'Shaxsiy enaga',
];
final customerSitters = <CJson>[];
CJson customerSitter(String id) => customerSitters.firstWhere(
  (s) => s['id'] == id,
  orElse: () => {
    'id': id,
    'name': lt('Enaga mavjud emas', 'Sitter unavailable', 'Няня недоступна'),
    'unavailable': true,
  },
);
DateTime calendarDate(DateTime v) => DateTime(v.year, v.month, v.day);
int careDays(DateTime from, DateTime to) =>
    DateTime.utc(
      to.year,
      to.month,
      to.day,
    ).difference(DateTime.utc(from.year, from.month, from.day)).inDays +
    1;
String shortDate(String value) {
  final d = DateTime.parse(value);
  return '${d.day}.${d.month.toString().padLeft(2, '0')}.${d.year}';
}

List<String> allowedCustomerPetTypes(CJson sitter) => sitter['service'] == 1
    ? ['It', 'Mushuk', 'Boshqa']
    : (sitter['pets'] as List)
          .where((type) => type == 'It' || type == 'Mushuk')
          .cast<String>()
          .toSet()
          .toList();
String customerPetType(CJson pet) =>
    pet['type'] == 'Boshqa' && '${pet['otherType'] ?? ''}'.trim().isNotEmpty
    ? pet['otherType']
    : pet['type'];
// The built-in types are stored in Uzbek; a custom one is the owner's own text.
String _shownPetType(CJson pet) => switch (customerPetType(pet)) {
  'It' => lt('It', 'Dog', 'Собака'),
  'Mushuk' => lt('Mushuk', 'Cat', 'Кошка'),
  'Boshqa' => lt('Boshqa', 'Other', 'Другое'),
  final type => type,
};
String customerPetName(CJson pet) =>
    '${pet['name'] ?? ''}'.trim().isEmpty ? _shownPetType(pet) : pet['name'];
String customerPetDescription(CJson pet) {
  final age = '${pet['age'] ?? ''}';
  if (age.isEmpty) return _shownPetType(pet);
  return '${_shownPetType(pet)} · ${lt('$age yosh', 'age $age', 'возраст: $age')}';
}

/// Process-memory only: shared across routes/stores, empty on a fresh app launch.
class CustomerPetSession extends ChangeNotifier {
  static final current = CustomerPetSession();
  final List<CJson> _pets = [];
  List<CJson> get pets =>
      _pets.map((p) => Map<String, dynamic>.from(p)).toList();
  void clear() {
    _pets.clear();
    notifyListeners();
  }

  void save(CJson pet) {
    if (!['It', 'Mushuk', 'Boshqa'].contains(pet['type']) ||
        '${pet['photo'] ?? ''}'.isEmpty ||
        (pet['type'] == 'Boshqa' &&
            '${pet['otherType'] ?? ''}'.trim().isEmpty)) {
      throw ArgumentError(
        lt(
          'Rasm va hayvon turini kiriting.',
          'Add a photo and the pet type.',
          'Добавьте фото и вид питомца.',
        ),
      );
    }
    final i = _pets.indexWhere((p) => p['id'] == pet['id']);
    final copy = Map<String, dynamic>.from(pet);
    if (i < 0) {
      _pets.add(copy);
    } else {
      _pets[i] = copy;
    }
    notifyListeners();
  }
}

class CustomerStore extends ChangeNotifier {
  static const storageKey = 'momiq.customer.v1';
  CJson _data = {};
  final int _sessionVersion = CustomerApi.sessionVersion;
  final CustomerFeedRepository feedRepository;
  List<CJson> _sitters = customerSitters
      .map((s) => Map<String, dynamic>.from(s))
      .toList();
  List<CJson> get sitters => List.unmodifiable(_sitters);
  int _feedVersion = 0;
  bool _disposed = false;
  CustomerApi? api;
  Timer? _syncTimer;
  bool _syncing = false;
  int _ticks = 0;
  // What the last poll delivered, to tell a quiet poll from one with news.
  String? _seen, _ordersSeen, _chatSeen;
  // The server's fingerprints of the lists as they were last loaded.
  Object? _chatStamp, _ordersStamp;
  String? syncError;
  bool get remote => api != null;
  String get _cacheKey =>
      api == null ? storageKey : '$storageKey.${api!.userId}';
  Map<String, dynamic> _account(Map<String, dynamic> data) => {
    for (final key in [
      'profile',
      'favorites',
      'addresses',
      'notifications',
      'pets',
      'support',
      'sitterProfile',
    ])
      key: data[key],
    'language': data['language'] ?? 'uz',
  };

  /// The chat with a sitter opens once they accept an order for that listing.
  static const _chatStatuses = ['accepted', 'active'];

  /// An order's chat is open from the accepted request until the pet is
  /// handed back or the order is cancelled.
  bool chatOpen(String booking) => list(
    'bookings',
  ).any((b) => b['id'] == booking && _chatStatuses.contains(b['status']));

  /// The order of this listing whose chat is open now, if any.
  String? openBooking(String listing) {
    for (final b in list('bookings')) {
      if (b['sitter'] == listing && _chatStatuses.contains(b['status'])) {
        return b['id'] as String;
      }
    }
    return null;
  }

  bool canChat(String listing) => openBooking(listing) != null;

  /// The messages of one order's chat, or of an operator contact.
  List<CJson> thread({String? booking, String? sitter}) => list('messages')
      .where(
        (m) => booking != null
            ? m['booking'] == booking
            : m['booking'] == null && m['sitter'] == sitter,
      )
      .toList();

  /// One order with the photos of both steps; the list carries only their times.
  Future<CJson> bookingDetail(String id) async => CJson.from(
    (await api!.request('GET', '/bookings/$id'))['booking'] as Map,
  );

  /// [orders] also reloads the order list, as a pull-to-refresh does.
  Future<void> refreshRemote({bool orders = false}) async {
    // A pull-to-refresh waits for the poll in flight instead of being dropped.
    while (orders && _syncing && !_disposed) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    if (api == null || busy || _syncing || _disposed) return;
    _syncing = true;
    var changed = true;
    try {
      // An accepted order or a reply shows within one tick: the fingerprints
      // are tiny, and the lists (which carry photos) load only on a change.
      final stamp = await api!.stamps();
      final tick = _ticks++;
      final account = orders || stamp == null || tick % 5 == 0
          ? await api!.request('GET', '/me')
          : null;
      final messages = orders || stamp == null || stamp['chat'] != _chatStamp
          ? await api!.request('GET', '/messages')
          : null;
      final bookings =
          orders ||
              (stamp == null ? tick % 4 == 3 : stamp['orders'] != _ordersStamp)
          ? await api!.request('GET', '/bookings')
          : null;
      if (_disposed || busy) return;
      if (_disposed || _sessionVersion != CustomerApi.sessionVersion) return;
      if (messages != null) _chatStamp = stamp?['chat'];
      if (bookings != null) _ordersStamp = stamp?['orders'];
      // Most polls bring nothing new. Rebuilding every screen for them made
      // photos and the map flicker, so listeners hear only about real changes.
      final seen = account == null ? _seen : jsonEncode(account['account']);
      final chatSeen = messages == null
          ? _chatSeen
          : jsonEncode(messages['messages']);
      final ordersSeen = bookings == null
          ? _ordersSeen
          : jsonEncode(bookings['bookings']);
      if (seen == _seen &&
          chatSeen == _chatSeen &&
          ordersSeen == _ordersSeen &&
          syncError == null) {
        changed = false;
        return;
      }
      _seen = seen;
      _chatSeen = chatSeen;
      _ordersSeen = ordersSeen;
      if (account != null) {
        _data.addAll(Map<String, dynamic>.from(account['account']));
        await CustomerApi.rememberAccount(
          Map<String, dynamic>.from(account['account']),
        );
      }
      if (messages != null) _data['messages'] = messages['messages'];
      if (bookings != null) _data['bookings'] = bookings['bookings'];
      if (AppLanguage.current.value != _data['language']) {
        await AppLanguage.select(_data['language'] ?? 'uz');
      }
      syncError = null;
    } catch (e) {
      changed = syncError != e.toString();
      if (!_disposed) syncError = e.toString();
    } finally {
      _syncing = false;
      if (!_disposed && changed) notifyListeners();
    }
  }

  /// Where the customer is, once they turn location on: sitters are sorted
  /// by how near they are and show the distance.
  CustomerCoordinates? coordinates;
  bool _locating = false;
  bool get locating => _locating;
  set locating(bool value) {
    if (_locating == value || _disposed) return;
    _locating = value;
    notifyListeners();
  }

  Future<void> refreshSitters({CustomerCoordinates? location}) async {
    final version = ++_feedVersion;
    final result = await feedRepository.fetchSitters(
      location: location ?? coordinates,
    );
    if (_disposed || version != _feedVersion) return;
    _sitters = result;
    customerSitters
      ..clear()
      ..addAll(result);
    if (!_disposed) notifyListeners();
  }

  /// Loads the whole gallery and the reviews of one catalog entry.
  Future<void> loadSitter(String id) async {
    final i = _sitters.indexWhere((s) => s['id'] == id);
    if (i < 0 || _sitters[i]['sitterId'] == null) return;
    final result = await CustomerApi('', '').request('GET', '/sitters/$id');
    if (_disposed) return;
    final at = _sitters.indexWhere((s) => s['id'] == id);
    if (at < 0) return;
    final full = CJson.from(result['sitter'] as Map)
      ..['distance'] = _sitters[at]['distance'];
    _sitters = [..._sitters]..[at] = full;
    customerSitters
      ..clear()
      ..addAll(_sitters);
    notifyListeners();
  }

  @override
  void dispose() {
    _syncTimer?.cancel();
    petSession.removeListener(_petsChanged);
    _disposed = true;
    super.dispose();
  }

  bool loaded = false, busy = false;
  final Future<SharedPreferences> Function() preferences;
  final CustomerPetSession petSession;
  void _petsChanged() {
    if (!_disposed) notifyListeners();
  }

  CustomerStore({
    Future<SharedPreferences> Function()? preferences,
    CustomerPetSession? petSession,
    this.feedRepository = const ApiCustomerFeedRepository(),
  }) : preferences = preferences ?? SharedPreferences.getInstance,
       petSession = petSession ?? CustomerPetSession.current {
    this.petSession.addListener(_petsChanged);
  }
  CJson get profile => Map<String, dynamic>.from(_data['profile'] as Map);
  List<CJson> list(String key) =>
      (key == 'pets' && api == null ? petSession.pets : _data[key] as List)
          .map((v) => Map<String, dynamic>.from(v as Map))
          .toList();
  List<String> get favorites => List<String>.from(_data['favorites'] as List);
  CJson get notifications =>
      Map<String, dynamic>.from(_data['notifications'] as Map);
  Future<void> load() async {
    if (loaded) return;
    api ??= await CustomerApi.restore();
    final raw = (await preferences()).getString(_cacheKey);
    _data = raw == null
        ? _emptyAccount()
        : Map<String, dynamic>.from(jsonDecode(raw) as Map);
    final legacyDemo = (_data['bookings'] as List? ?? []).any(
      (b) => b['sample'] == true,
    );
    _data['bookings'] = <CJson>[];
    if (api == null) {
      _data['messages'] = <CJson>[];
      _data['favorites'] = <String>[];
      if (legacyDemo &&
          _data['profile']['first'] == 'Madina' &&
          _data['profile']['last'] == 'Karimova') {
        _data['profile'] = {'first': '', 'last': '', 'photo': null};
      }
    }
    _data['pets'] =
        <CJson>[]; // Never restore pets from an earlier app session.
    if (api != null) {
      final account = await api!.request('GET', '/me');
      final messages = await api!.request('GET', '/messages');
      final bookings = await api!.request('GET', '/bookings');
      if (_disposed || _sessionVersion != CustomerApi.sessionVersion) return;
      _data.addAll(Map<String, dynamic>.from(account['account']));
      await CustomerApi.rememberAccount(
        Map<String, dynamic>.from(account['account']),
      );
      _data['messages'] = messages['messages'];
      _data['bookings'] = bookings['bookings'];
      if (AppLanguage.current.value != _data['language']) {
        await AppLanguage.select(_data['language'] ?? 'uz');
      }
      if (!_disposed) {
        _syncTimer = Timer.periodic(
          const Duration(seconds: 3),
          (_) => refreshRemote(),
        );
      }
    }
    loaded = true;
    if (!_disposed) notifyListeners();
  }

  Future<void> update(void Function(CJson next) change) async {
    if (_disposed || _sessionVersion != CustomerApi.sessionVersion) {
      throw StateError(
        lt('Sessiya tugagan', 'Your session has ended', 'Сессия завершена'),
      );
    }
    if (busy) {
      throw StateError(
        lt(
          'Saqlanmoqda. Biroz kuting.',
          'Saving. Please wait a moment.',
          'Идёт сохранение. Подождите немного.',
        ),
      );
    }
    busy = true;
    if (!_disposed) notifyListeners();
    try {
      final next = Map<String, dynamic>.from(
        jsonDecode(jsonEncode(_data)) as Map,
      );
      change(next);
      if (api == null) next['pets'] = <CJson>[];
      if (api != null &&
          jsonEncode(_account(next)) != jsonEncode(_account(_data))) {
        final saved = await api!.request('PUT', '/me', _account(next));
        next.addAll(Map<String, dynamic>.from(saved['account']));
      }
      if (_disposed || _sessionVersion != CustomerApi.sessionVersion) {
        throw StateError(
          lt('Sessiya tugagan', 'Your session has ended', 'Сессия завершена'),
        );
      }
      if (api != null) await CustomerApi.rememberAccount(_account(next));
      if (!await (await preferences()).setString(_cacheKey, jsonEncode(next))) {
        throw StateError(lt('Saqlanmadi', 'Not saved', 'Не сохранено'));
      }
      _data = next;
    } finally {
      busy = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<void> favorite(String id) => update((d) {
    final items = d['favorites'] as List;
    items.contains(id) ? items.remove(id) : items.add(id);
  });
  Future<void> saveItem(String key, CJson value) async {
    if (['messages', 'support'].contains(key) && api == null) {
      throw StateError(
        lt(
          'Xabar yuborish uchun hisobingizga kiring.',
          'Sign in to send a message.',
          'Войдите в аккаунт, чтобы отправить сообщение.',
        ),
      );
    }
    if (key == 'messages' && api != null) {
      final result = await api!.request('POST', '/messages', {
        'sitter': ?value['sitter'],
        'booking': ?value['booking'],
        'text': value['text'] ?? '',
        'image': value['image'],
        'requestId': value['id'],
      });
      _data['messages'] = result['messages'];
      if (!_disposed) notifyListeners();
      return;
    }
    if (key == 'pets' && api == null) {
      petSession.save(value);
      return;
    }
    await update((d) {
      final items = d[key] as List;
      final i = items.indexWhere((v) => v['id'] == value['id']);
      if (i < 0) {
        items.add(value);
      } else {
        items[i] = value;
      }
    });
  }

  /// The agreed orders that hold a place at this sitter's. The server lists
  /// every client's; offline only our own are known.
  List<CJson> _held(CJson sitter) {
    final busy = sitter['busy'];
    return busy is List
        ? busy.map((b) => CJson.from(b as Map)).toList()
        : list('bookings')
              .where(
                (b) =>
                    b['sitter'] == sitter['id'] &&
                    b['sample'] != true &&
                    ['accepted', 'active'].contains(b['status']),
              )
              .map(
                (b) => <String, dynamic>{
                  'from': b['from'],
                  'to': b['to'],
                  'pets': bookingPets(b).length,
                },
              )
              .toList();
  }

  /// How full the sitter is with no dates in mind: every agreed order counts,
  /// those starting later too, with the days places come free.
  Occupancy occupancy(CJson sitter) => occupancyOf(
    capacity: sitterCapacity(sitter),
    held: _held(sitter),
    oneClient: sitter['service'] != 0,
    base: sitter['occupied'] as int? ?? 0,
  );

  /// Free places on the given days; with no days, the sitter's free places
  /// counting every agreed order ([occupancy]).
  int availablePlaces(CJson sitter, {DateTime? from, DateTime? to}) {
    if (from == null && to == null) return occupancy(sitter).free;
    final capacity = sitterCapacity(sitter);
    final start = calendarDate(from ?? DateTime.now());
    final end = calendarDate(to ?? from ?? DateTime.now());
    final orders = _held(sitter);
    var peak = 0;
    for (
      var day = start;
      !day.isAfter(end);
      day = DateTime(day.year, day.month, day.day + 1)
    ) {
      var occupied = sitter['occupied'] as int? ?? 0;
      // A day the sitter has closed is taken whole.
      if (closedDays(sitter).contains(dayKey(day))) occupied += capacity;
      for (final b in orders) {
        if (!day.isBefore(calendarDate(DateTime.parse(b['from']))) &&
            !day.isAfter(calendarDate(DateTime.parse(b['to'])))) {
          occupied += b['pets'] is int
              ? b['pets'] as int
              : bookingPets(b).length;
        }
      }
      if (occupied > peak) peak = occupied;
    }
    // Visits and personal care serve one client at a time.
    if (sitter['service'] == 1) return peak > 0 ? 0 : 3;
    if (sitter['service'] == 2) return peak > 0 ? 0 : 1;
    return (capacity - peak).clamp(0, capacity);
  }

  /// The days the sitter takes off, as yyyy-mm-dd.
  static Set<String> closedDays(CJson sitter) => {
    if (sitter['closed'] is List)
      for (final d in sitter['closed'] as List) '$d',
  };
  static String dayKey(DateTime d) => _day(d);

  /// Orders are taken for the coming month only.
  static const bookingHorizonDays = 30;

  // Earliest selectable date; does not promise availability.
  DateTime firstAvailableDate(CJson sitter, {DateTime? after}) {
    final start = calendarDate(after ?? DateTime.now());
    for (var i = 0; i <= bookingHorizonDays; i++) {
      final day = DateTime(start.year, start.month, start.day + i);
      if (availablePlaces(sitter, from: day) > 0) return day;
    }
    return start;
  }

  Future<String> book({
    required String sitterId,
    String? petId,
    List<String>? petIds,
    Map<String, CJson>? petInstructions,
    required DateTime from,
    required DateTime to,
    CJson instructions = const {},
    Map<String, String> petPassports = const {},
    required CJson address,
    String? place,
  }) async {
    final result = await _order('/bookings', {
      'sitter': sitterId,
      // A personal sitter: at the customer's home or at the sitter's.
      'place': ?place,
      'petIds': petIds ?? [?petId],
      'from': _day(from),
      'to': _day(to),
      'address': address,
      'petPassports': petPassports,
      'petInstructions': ?petInstructions,
      'requestId': DateTime.now().microsecondsSinceEpoch.toString(),
    });
    return result['id'] as String;
  }

  Future<void> cancel(String id, String reason) =>
      _order('/bookings/$id/cancel', {'reason': reason});

  Future<void> review(String id, int stars, String text) =>
      _order('/bookings/$id/review', {'stars': stars, 'text': text});

  static String _day(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  /// Every order change answers with the customer's whole order list.
  Future<CJson> _order(String path, CJson body) async {
    if (api == null) {
      throw StateError(
        lt(
          'Buyurtma berish uchun hisobingizga kiring.',
          'Sign in to make a booking.',
          'Войдите в аккаунт, чтобы оформить заказ.',
        ),
      );
    }
    final result = await api!.request('POST', path, body);
    if (_disposed) return result;
    _data['bookings'] = result['bookings'];
    notifyListeners();
    // Free places in the catalog changed with this order.
    unawaited(refreshSitters().catchError((_) {}));
    return result;
  }

  /// Writes to an order's chat, or to an operator contact when [booking] is null.
  Future<void> send(String? sitter, String text, {String? booking}) async {
    if (text.trim().isEmpty) return;
    await saveItem('messages', {
      'id': DateTime.now().microsecondsSinceEpoch.toString(),
      'sitter': ?sitter,
      'booking': ?booking,
      'mine': true,
      'text': text.trim(),
      'time': DateTime.now().toIso8601String(),
    });
  }

  CJson _emptyAccount() => {
    'profile': {'first': '', 'last': '', 'photo': null},
    'pets': <CJson>[],
    'favorites': <String>[],
    'addresses': <CJson>[],
    'bookings': <CJson>[],
    'messages': <CJson>[],
    'support': <CJson>[],
    'notifications': {'orders': true, 'chat': true, 'video': true},
    'language': 'uz',
  };
}

// Older single-pet orders remain readable.
List<CJson> bookingPets(CJson booking) =>
    (booking['pets'] as List? ?? [booking['pet']])
        .map((p) => CJson.from(p))
        .toList();
String bookingSitterName(CJson booking) =>
    '${booking['sitterName'] ?? customerSitter(booking['sitter'])['name']}';
String bookingPetNames(CJson booking) =>
    bookingPets(booking).map(customerPetName).join(', ');
CJson bookingPetCare(CJson booking, CJson pet) => CJson.from(
  booking['petInstructions']?[pet['id']] ?? booking['instructions'],
);
int bookingTotal(CJson booking) =>
    (booking['price'] as num).toInt() *
    bookingPets(booking).length *
    careDays(DateTime.parse(booking['from']), DateTime.parse(booking['to']));

int sitterCapacity(CJson sitter) => sitter['service'] == 2
    ? 1
    : sitter['service'] == 1
    ? 3
    : (sitter['capacity'] as int? ?? 1).clamp(1, 3);
