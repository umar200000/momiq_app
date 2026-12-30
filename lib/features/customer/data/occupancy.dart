/// How full a sitter is, counting every agreed order that has not ended:
/// pets in care now and those agreed for later days alike. A sitter with
/// three places, two pets at home and a third arriving next week is full.
class Occupancy {
  const Occupancy(this.capacity, this.occupied, this.releases);
  final int capacity, occupied;

  /// The days places come free, earliest first: the day after an order ends,
  /// with how many places it gives back.
  final List<({DateTime day, int places})> releases;
  int get free => capacity - occupied;
  bool get full => free <= 0;
}

DateTime _date(Object? value) {
  final d = DateTime.parse('$value');
  return DateTime(d.year, d.month, d.day);
}

/// [held] are the agreed orders, each with its last day `to` and its `pets`.
/// Home visits and personal care ([oneClient]) serve one client at a time, so
/// any order takes the sitter whole until the last one ends.
Occupancy occupancyOf({
  required int capacity,
  required Iterable<Map<String, dynamic>> held,
  bool oneClient = false,
  int base = 0,
}) {
  final orders = held.toList()
    ..sort((a, b) => _date(a['to']).compareTo(_date(b['to'])));
  // [base] are places taken with no known end, as some catalog data states.
  if (orders.isEmpty) {
    return Occupancy(capacity, base.clamp(0, capacity), const []);
  }
  DateTime after(Map<String, dynamic> order) {
    final last = _date(order['to']);
    return DateTime(last.year, last.month, last.day + 1);
  }

  if (oneClient) {
    return Occupancy(capacity, capacity, [
      (day: after(orders.last), places: capacity),
    ]);
  }
  final releases = <({DateTime day, int places})>[];
  var occupied = base;
  for (final order in orders) {
    final pets = order['pets'] is int ? order['pets'] as int : 1;
    occupied += pets;
    final day = after(order);
    if (releases.isNotEmpty && releases.last.day == day) {
      releases.last = (day: day, places: releases.last.places + pets);
    } else {
      releases.add((day: day, places: pets));
    }
  }
  // More agreed than there are places can only come from old data.
  return Occupancy(capacity, occupied.clamp(0, capacity), releases);
}
