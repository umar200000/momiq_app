import 'package:flutter/material.dart';

import 'customer_bookings.dart';
import 'customer_discovery.dart';
import 'customer_widgets.dart';

DateTime _today() => calendarDate(DateTime.now());

/// A pet in care whose order ends today, or ended without a handover yet.
bool handoverDue(CJson booking) =>
    booking['status'] == 'active' &&
    !calendarDate(DateTime.parse(booking['to'])).isAfter(_today());

/// Whether the last day of the order is already behind.
bool handoverLate(CJson booking) =>
    calendarDate(DateTime.parse(booking['to'])).isBefore(_today());

/// The frame both roles' reminders share: a warm card with a bell, a title
/// and one tappable row per order.
class HandoverReminderCard extends StatelessWidget {
  const HandoverReminderCard({
    super.key,
    required this.title,
    required this.rows,
  });
  final String title;
  final List<Widget> rows;
  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 14),
    padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
    decoration: BoxDecoration(
      color: const Color(0xFFF6E6C4),
      borderRadius: BorderRadius.circular(22),
      border: Border.all(color: listingGold.withValues(alpha: .6)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              padding: const EdgeInsets.all(7),
              decoration: const BoxDecoration(
                color: listingGold,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.notifications_active_outlined,
                color: Colors.white,
                size: 18,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(child: cText(title, bold: true, size: 16)),
          ],
        ),
        const SizedBox(height: 4),
        ...rows,
      ],
    ),
  );
}

/// One order of a reminder: the pet, who it is with or goes back to, and
/// whether it is due today or already late.
class HandoverReminderRow extends StatelessWidget {
  const HandoverReminderRow({
    super.key,
    required this.booking,
    required this.person,
    required this.onTap,
  });
  final CJson booking;
  final String person;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final late = handoverLate(booking);
    return InkWell(
      key: ValueKey('reminder-${booking['id']}'),
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            CustomerPetArt(pet: CJson.from(booking['pet'] as Map), size: 46),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  cText(bookingPetNames(booking), bold: true, size: 15),
                  cText(person, size: 12),
                  cText(
                    late
                        ? lt(
                            'Muddati o‘tgan · ${shortDate(booking['to'])}',
                            'Overdue · ${shortDate(booking['to'])}',
                            'Просрочено · ${shortDate(booking['to'])}',
                          )
                        : lt('Bugun', 'Today', 'Сегодня'),
                    size: 12,
                    bold: true,
                    color: late ? const Color(0xFFA34C37) : stageReturn,
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded),
          ],
        ),
      ),
    );
  }
}

/// On the customer's home: the pets to collect from the sitter today.
class CustomerPickupReminder extends StatelessWidget {
  const CustomerPickupReminder({super.key, required this.store});
  final CustomerStore store;
  @override
  Widget build(BuildContext context) {
    final due = store.list('bookings').where(handoverDue).toList();
    if (due.isEmpty) return const SizedBox.shrink();
    return HandoverReminderCard(
      key: const ValueKey('pickupReminder'),
      title: due.length == 1
          ? lt(
              'Bugun hayvoningizni olib ketasiz',
              'Collect your pet today',
              'Сегодня заберите питомца',
            )
          : lt(
              'Bugun ${due.length} ta buyurtma tugaydi',
              '${due.length} bookings end today',
              'Сегодня заканчиваются заказы: ${due.length}',
            ),
      rows: [
        for (final b in due)
          HandoverReminderRow(
            booking: b,
            person: lt(
              'Enaga: ${b['sitterName'] ?? ''}',
              'Sitter: ${b['sitterName'] ?? ''}',
              'Няня: ${b['sitterName'] ?? ''}',
            ),
            onTap: () => cPush(
              context,
              CustomerBookingDetail(store: store, id: b['id']),
            ),
          ),
      ],
    );
  }
}

/// After a sitter declined or never answered: other sitters offering the same
/// service who have a free place.
class OtherSitters extends StatelessWidget {
  const OtherSitters({super.key, required this.store, required this.booking});
  final CustomerStore store;
  final CJson booking;
  @override
  Widget build(BuildContext context) {
    final owner = '${booking['sitter']}'.split('.').first;
    final others = store.sitters
        .where(
          (s) =>
              s['service'] == booking['service'] &&
              s['sitterId'] != owner &&
              s['id'] != booking['sitter'] &&
              store.availablePlaces(s) > 0,
        )
        .take(3)
        .toList();
    if (others.isEmpty) return const SizedBox.shrink();
    return cCard(
      Column(
        key: const ValueKey('otherSitters'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          cText(
            lt(
              'Boshqa enagalarni ko‘ring',
              'Try another sitter',
              'Посмотрите других нянь',
            ),
            bold: true,
            size: 16,
          ),
          cText(
            lt(
              'Shu xizmatni ko‘rsatadigan, bo‘sh joyi bor enagalar.',
              'Sitters offering this service with a free place.',
              'Няни с этой услугой и свободным местом.',
            ),
            size: 12,
          ),
          for (final s in others)
            InkWell(
              key: ValueKey('otherSitter-${s['id']}'),
              onTap: () =>
                  cPush(context, SitterDetailPage(store: store, sitter: s)),
              borderRadius: BorderRadius.circular(16),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  children: [
                    ClipOval(
                      child: SitterPortrait(index: s['photo'], size: 42),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          cText('${s['name']}', bold: true, size: 15),
                          cText(
                            '${priceText(s['price'])} ${lt('so‘m / kun', 'UZS / day', 'сум / день')}',
                            size: 12,
                          ),
                        ],
                      ),
                    ),
                    const Icon(Icons.chevron_right_rounded),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
