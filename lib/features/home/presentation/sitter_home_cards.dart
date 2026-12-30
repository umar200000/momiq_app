import 'package:flutter/material.dart';

import '../../customer/data/occupancy.dart';
import '../../customer/presentation/customer_availability.dart';
import '../../customer/presentation/customer_widgets.dart';
import '../../customer/presentation/order_reminders.dart';
import '../../listings/data/listing_store.dart';
import '../data/sitter_work_store.dart';
import 'sitter_work_views.dart';

/// On the sitter's home: the pets to hand back to their owners today. Several
/// on one day are listed together.
class SitterHandoverReminder extends StatelessWidget {
  const SitterHandoverReminder({super.key, required this.store});
  final SitterWorkStore store;
  @override
  Widget build(BuildContext context) {
    final due = store.bookings.where(handoverDue).toList()
      ..sort((a, b) => '${a['to']}'.compareTo('${b['to']}'));
    if (due.isEmpty) return const SizedBox.shrink();
    return HandoverReminderCard(
      key: const ValueKey('handoverReminder'),
      title: due.length == 1
          ? lt(
              'Bugun hayvonni egasiga topshirasiz',
              'Hand the pet back today',
              'Сегодня верните питомца хозяину',
            )
          : lt(
              'Bugun ${due.length} ta hayvonni topshirasiz',
              '${due.length} pets to hand back today',
              'Сегодня нужно вернуть питомцев: ${due.length}',
            ),
      rows: [
        for (final b in due)
          HandoverReminderRow(
            booking: b,
            person: lt(
              'Egasi: ${store.customerName(b['customerId'] ?? '')}',
              'Owner: ${store.customerName(b['customerId'] ?? '')}',
              'Хозяин: ${store.customerName(b['customerId'] ?? '')}',
            ),
            onTap: () =>
                cPush(context, SitterOrderDetail(store: store, id: b['id'])),
          ),
      ],
    );
  }
}

/// How full the sitter is by their own agreed orders, per service, with the
/// days places come free. Hidden while nothing is agreed.
class SitterPlacesCard extends StatefulWidget {
  const SitterPlacesCard({super.key, required this.store, this.listings});
  final SitterWorkStore store;
  final ListingStore? listings;
  @override
  State<SitterPlacesCard> createState() => _SitterPlacesCardState();
}

class _SitterPlacesCardState extends State<SitterPlacesCard> {
  SitterWorkStore get store => widget.store;
  late final ListingStore _listings = widget.listings ?? ListingStore.instance;
  @override
  void initState() {
    super.initState();
    // The number of places comes from the sitter's own listing.
    _listings.addListener(_changed);
    _listings.load().catchError((_) {});
  }

  @override
  void dispose() {
    _listings.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  /// The sitter's load for one service: 0 boarding, 1 visits, 2 personal.
  Occupancy load(int service) {
    final held = store.bookings.where(
      (b) =>
          b['service'] == service &&
          ['accepted', 'active'].contains(b['status']) &&
          // A pet not handed back still takes its place; other orders end
          // with their last day.
          (b['status'] == 'active' ||
              !calendarDate(
                DateTime.parse(b['to']),
              ).isBefore(calendarDate(DateTime.now()))),
    );
    final today = calendarDate(DateTime.now());
    final pets = held.fold<int>(0, (n, b) => n + bookingPets(b).length);
    final own = _listings[ServiceType.boarding];
    return occupancyOf(
      // Without the listing at hand, the places in use are the least it has.
      capacity: service == 0 ? (own?.capacity ?? pets).clamp(pets, 3) : 1,
      oneClient: service != 0,
      held: held.map((b) {
        final last = calendarDate(DateTime.parse(b['to']));
        return <String, dynamic>{
          'to': (last.isBefore(today) ? today : last).toIso8601String(),
          'pets': bookingPets(b).length,
        };
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (var service = 0; service < 3; service++) {
      final l = load(service);
      if (l.occupied == 0) continue;
      rows.add(
        Padding(
          key: ValueKey('places-$service'),
          padding: const EdgeInsets.only(top: 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              cText(ct(customerServices[service]), bold: true, size: 14),
              cText(
                service == 0
                    ? lt(
                        '${l.capacity} ta joydan ${l.occupied} tasi band'
                            '${l.full ? ' · to‘liq band' : ' · ${l.free} ta bo‘sh'}',
                        '${l.occupied} of ${l.capacity} places taken'
                            '${l.full ? ' · full' : ' · ${l.free} free'}',
                        'Занято мест: ${l.occupied} из ${l.capacity}'
                            '${l.full ? ' · мест нет' : ' · свободно: ${l.free}'}',
                      )
                    : lt('Band', 'Busy', 'Занята'),
                size: 13,
                bold: true,
                color: l.full
                    ? const Color(0xFFA34C37)
                    : const Color(0xFF557146),
              ),
              const SizedBox(height: 6),
              ReleaseDates(load: l, oneClient: service != 0),
            ],
          ),
        ),
      );
    }
    if (rows.isEmpty) return const SizedBox.shrink();
    return cCard(
      Column(
        key: const ValueKey('sitterPlaces'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.event_seat_outlined, color: listingGold),
              const SizedBox(width: 10),
              Expanded(
                child: cText(
                  lt('Joylaringiz', 'Your places', 'Ваши места'),
                  bold: true,
                  size: 16,
                ),
              ),
            ],
          ),
          ...rows,
        ],
      ),
    );
  }
}
