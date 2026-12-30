import 'package:flutter/material.dart';

import '../data/occupancy.dart';
import 'customer_widgets.dart';

String _tryOtherDates() => lt(
  'Bu sanalarda joy yo‘q. Boshqa sanalarni tanlab ko‘ring.',
  'No places on these dates. Try other dates.',
  'На эти даты мест нет. Выберите другие даты.',
);

const _months = [
  ('yanvar', 'Jan', 'января'),
  ('fevral', 'Feb', 'февраля'),
  ('mart', 'Mar', 'марта'),
  ('aprel', 'Apr', 'апреля'),
  ('may', 'May', 'мая'),
  ('iyun', 'Jun', 'июня'),
  ('iyul', 'Jul', 'июля'),
  ('avgust', 'Aug', 'августа'),
  ('sentabr', 'Sep', 'сентября'),
  ('oktabr', 'Oct', 'октября'),
  ('noyabr', 'Nov', 'ноября'),
  ('dekabr', 'Dec', 'декабря'),
];

/// A day without its year, as in "2-yanvar".
String dayMonth(DateTime day) {
  final m = _months[day.month - 1];
  return lt('${day.day}-${m.$1}', '${day.day} ${m.$2}', '${day.day} ${m.$3}');
}

/// "From that day", as in "2-yanvardan".
String fromDay(DateTime day) => _from(day);

String _from(DateTime day) {
  final m = _months[day.month - 1];
  return lt(
    '${day.day}-${m.$1}dan',
    'From ${day.day} ${m.$2}',
    'С ${day.day} ${m.$3}',
  );
}

/// When a full sitter has room again, in one short line; null while there is
/// room. A sitter who serves one client at a time is simply free again.
String? releaseShort(Occupancy load, {bool oneClient = false}) {
  if (!load.full || load.releases.isEmpty) return null;
  final first = load.releases.first;
  if (oneClient) {
    return lt(
      '${_from(first.day)} bo‘sh',
      '${_from(first.day)} free',
      '${_from(first.day)} свободна',
    );
  }
  return lt(
    '${_from(first.day)} ${first.places} ta joy bo‘shaydi',
    '${_from(first.day)}: ${first.places} place${first.places == 1 ? '' : 's'} free up',
    '${_from(first.day)} освободится мест: ${first.places}',
  );
}

/// Every day places come free, with how many are free from then on.
List<String> releaseLines(Occupancy load, {bool oneClient = false}) {
  if (oneClient) return [?releaseShort(load, oneClient: true)];
  var free = load.free;
  final lines = <String>[];
  for (final r in load.releases) {
    free += r.places;
    lines.add(
      lt(
        '${_from(r.day)} — $free ta joy bo‘sh',
        '${_from(r.day)} — $free free',
        '${_from(r.day)} — свободно мест: $free',
      ),
    );
  }
  return lines;
}

/// The days places come free, under a small heading. Shown where a sitter is
/// busy: to the customer choosing, and to the sitter about themself.
class ReleaseDates extends StatelessWidget {
  const ReleaseDates({super.key, required this.load, this.oneClient = false});
  final Occupancy load;
  final bool oneClient;
  @override
  Widget build(BuildContext context) {
    final lines = releaseLines(load, oneClient: oneClient);
    if (lines.isEmpty) return const SizedBox.shrink();
    return Column(
      key: const ValueKey('releaseDates'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        cText(
          lt('Qachon bo‘shaydi', 'When places free up', 'Когда освободится'),
          bold: true,
          size: 13,
        ),
        for (final line in lines)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Row(
              children: [
                const Icon(
                  Icons.event_available_outlined,
                  size: 16,
                  color: listingGold,
                ),
                const SizedBox(width: 8),
                Expanded(child: cText(line, size: 13)),
              ],
            ),
          ),
      ],
    );
  }
}

class CustomerAvailability extends StatelessWidget {
  const CustomerAvailability({
    super.key,
    required this.store,
    required this.sitter,
    this.from,
    this.to,
    this.selected,
    this.detail = false,
  });
  final CustomerStore store;
  final CJson sitter;
  final DateTime? from, to;
  final int? selected;

  /// The sitter's own page lists every release day; a card names the first.
  final bool detail;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, _) {
      final capacity = sitterCapacity(sitter);
      final free = store.availablePlaces(sitter, from: from, to: to);
      final occupied = capacity - free;
      final dated = from != null || to != null;
      final oneClient = sitter['service'] != 0;
      // With no dates chosen, say when the sitter has room again.
      final load = dated ? null : store.occupancy(sitter);
      final soon = load == null
          ? null
          : releaseShort(load, oneClient: oneClient);
      final color = free == 0
          ? const Color(0xFFA34C37)
          : const Color(0xFF557146);
      final release = [
        if (free == 0 && dated) ...[
          const SizedBox(height: 6),
          cText(_tryOtherDates(), size: 13),
        ],
        if (soon != null && !detail) ...[
          const SizedBox(height: 6),
          Row(
            key: const ValueKey('releaseShort'),
            children: [
              const Icon(
                Icons.event_available_outlined,
                size: 16,
                color: listingGold,
              ),
              const SizedBox(width: 6),
              Expanded(child: cText(soon, size: 13, bold: true)),
            ],
          ),
        ],
        if (soon != null && detail) ...[
          const SizedBox(height: 8),
          ReleaseDates(load: load!, oneClient: oneClient),
        ],
      ];
      if (sitter['service'] == 1) {
        return Padding(
          key: ValueKey('availability-${sitter['id']}'),
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              cText(
                free == 0 ? 'Band' : 'Bo‘sh',
                bold: true,
                color: color,
                size: 14,
              ),
              ...release,
            ],
          ),
        );
      }
      return Container(
        key: ValueKey('availability-${sitter['id']}'),
        margin: const EdgeInsets.symmetric(vertical: 12),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: color.withValues(alpha: .08),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            cText(
              free == 0
                  ? 'To‘liq band · bo‘sh joy yo‘q'
                  : lt(
                      'Bo‘sh · $free ta joy mavjud',
                      'Free · $free place${free == 1 ? '' : 's'} available',
                      'Свободно мест: $free',
                    ),
              bold: true,
              color: color,
              size: 14,
            ),
            ...release,
            const SizedBox(height: 8),
            Row(
              children: [
                for (var i = 0; i < capacity; i++)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: Icon(
                      i < occupied ? Icons.pets : Icons.pets_outlined,
                      size: 22,
                      color: i < occupied
                          ? listingGold
                          : color.withValues(alpha: .35),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            cText(
              lt(
                'Jami $capacity ta joy · $occupied ta band · $free ta bo‘sh',
                'Places: $capacity total · $occupied taken · $free free',
                'Мест: $capacity · занято: $occupied · свободно: $free',
              ),
              size: 12,
            ),
            if (sitter['service'] == 2)
              cText('Shaxsiy enaga faqat 1 ta hayvon qabul qiladi.', size: 12),
            if (selected != null)
              cText(
                lt(
                  'Tanlandi: $selected / $free ta',
                  'Selected: $selected / $free',
                  'Выбрано: $selected / $free',
                ),
                bold: true,
                size: 13,
              ),
          ],
        ),
      );
    },
  );
}
