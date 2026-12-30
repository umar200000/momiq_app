import 'customer_store.dart' show CJson;
import 'dart:math';
import 'customer_api.dart';

class CustomerCoordinates {
  const CustomerCoordinates(this.latitude, this.longitude);
  final double latitude, longitude;
}

abstract class CustomerFeedRepository {
  Future<List<CJson>> fetchSitters({CustomerCoordinates? location});
}

class ApiCustomerFeedRepository implements CustomerFeedRepository {
  const ApiCustomerFeedRepository();
  @override
  Future<List<CJson>> fetchSitters({CustomerCoordinates? location}) async {
    final result = await CustomerApi('', '').request('GET', '/sitters');
    final sitters = (result['sitters'] as List)
        .map((s) => CJson.from(s))
        // Cards need a service and pet types; skip records that have neither.
        .where((s) => s['service'] is int && s['pets'] is List)
        .toList();
    if (location == null) return sitters;
    for (final s in sitters) {
      // A visiting sitter publishes only a rounded point, not the address.
      final place = s['location'] ?? s['near'];
      if (s['distance'] is! num &&
          place is Map &&
          place['lat'] is num &&
          place['lon'] is num) {
        s['distance'] = km(location, place['lat'], place['lon']);
      }
    }
    double rank(CJson s) =>
        s['distance'] is num ? (s['distance'] as num).toDouble() : 1e9;
    return sitters..sort((a, b) => rank(a).compareTo(rank(b)));
  }

  static double km(CustomerCoordinates from, num lat, num lon) {
    double rad(num v) => v * pi / 180;
    final a =
        pow(sin(rad(lat - from.latitude) / 2), 2) +
        cos(rad(from.latitude)) *
            cos(rad(lat)) *
            pow(sin(rad(lon - from.longitude) / 2), 2);
    return 12742 * asin(min(1, sqrt(a)));
  }
}
