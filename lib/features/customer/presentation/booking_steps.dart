import 'package:flutter/material.dart';
import 'package:momiq_app/core/widgets/photo_bytes.dart';

import 'customer_widgets.dart';

/// `29.12.2026, 16:35` in the phone's time zone.
String stepTime(Object? value) {
  final t = DateTime.tryParse('${value ?? ''}')?.toLocal();
  if (t == null) return '';
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(t.day)}.${two(t.month)}.${t.year}, ${two(t.hour)}:${two(t.minute)}';
}

String chatEndedText() => lt(
  'Buyurtma tugagan. Yozishmalar faqat o‘qish uchun.',
  'This booking has ended. The chat is read-only.',
  'Заказ завершён. Переписка доступна только для чтения.',
);

/// At the client's home the sitter does not take the pet away, so the two
/// confirmed moments are the start and the end of the care.
bool _visit(CJson booking) => booking['service'] == 1;

String receivedTitle(CJson booking) => _visit(booking)
    ? lt('Parvarish boshlandi', 'Care started', 'Уход начат')
    : lt(
        'Enaga hayvonni qabul qildi',
        'Sitter took the pet',
        'Няня приняла питомца',
      );

String returnedTitle(CJson booking) => _visit(booking)
    ? lt('Parvarish tugadi', 'Care finished', 'Уход завершён')
    : lt(
        'Hayvon egasiga topshirildi',
        'Pet handed back to the owner',
        'Питомец возвращён владельцу',
      );

/// What happened to an order and when, with the photos the sitter took when
/// taking the pet and when handing it back.
class BookingSteps extends StatefulWidget {
  const BookingSteps({super.key, required this.booking, required this.load});
  final CJson booking;

  /// Fetches the order with its photos; the list carries only the times.
  final Future<CJson> Function() load;
  @override
  State<BookingSteps> createState() => _BookingStepsState();
}

class _BookingStepsState extends State<BookingSteps> {
  CJson? _full;
  String? _wanted;
  String get _signature =>
      '${widget.booking['received']?['time']}|${widget.booking['returned']?['time']}';

  @override
  void initState() {
    super.initState();
    _fetch();
  }

  @override
  void didUpdateWidget(BookingSteps oldWidget) {
    super.didUpdateWidget(oldWidget);
    _fetch();
  }

  Future<void> _fetch() async {
    final signature = _signature;
    if (widget.booking['received'] == null || signature == _wanted) return;
    _wanted = signature;
    try {
      final full = await widget.load();
      if (mounted && signature == _wanted) setState(() => _full = full);
    } catch (_) {
      // The times stay visible; pulling to refresh tries the photos again.
      if (signature == _wanted) _wanted = null;
    }
  }

  Widget _photos(String step) {
    final count = widget.booking[step]?['count'] as int? ?? 0;
    final loaded = (_full?[step]?['photos'] as List? ?? const [])
        .whereType<String>()
        .toList();
    return Padding(
      padding: const EdgeInsets.only(top: 8, left: 34),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (var i = 0; i < (loaded.isEmpty ? count : loaded.length); i++)
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: SizedBox(
                width: 84,
                height: 84,
                child: loaded.isEmpty
                    ? const ColoredBox(color: listingBorder)
                    : GestureDetector(
                        key: ValueKey('stepPhoto-$step-$i'),
                        onTap: () => showDialog<void>(
                          context: context,
                          builder: (context) => Dialog(
                            child: InteractiveViewer(
                              child: Image.memory(photoBytes(loaded[i])),
                            ),
                          ),
                        ),
                        child: Image.memory(
                          photoBytes(loaded[i]),
                          fit: BoxFit.cover,
                          gaplessPlayback: true,
                          errorBuilder: (_, _, _) =>
                              const Icon(Icons.broken_image_outlined),
                        ),
                      ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _row(IconData icon, String title, Object? time) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: listingGold, size: 22),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              cText(title, bold: true, size: 14),
              cText(stepTime(time), size: 12),
            ],
          ),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final b = widget.booking;
    final received = b['received'] as Map?, returned = b['returned'] as Map?;
    if (b['accepted'] == null && received == null) {
      return const SizedBox.shrink();
    }
    return cCard(
      Column(
        key: const ValueKey('bookingSteps'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          cText(
            lt('Buyurtma bosqichlari', 'Booking steps', 'Этапы заказа'),
            bold: true,
            size: 17,
          ),
          if (b['accepted'] != null)
            _row(
              Icons.check_circle_outline,
              lt(
                'Enaga so‘rovni qabul qildi',
                'Sitter accepted the request',
                'Няня приняла заявку',
              ),
              b['accepted'],
            ),
          if (received != null) ...[
            _row(Icons.pets_outlined, receivedTitle(b), received['time']),
            _photos('received'),
          ],
          if (returned != null) ...[
            _row(
              Icons.volunteer_activism_outlined,
              returnedTitle(b),
              returned['time'],
            ),
            _photos('returned'),
          ],
        ],
      ),
    );
  }
}
