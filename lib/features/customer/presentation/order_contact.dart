import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'customer_widgets.dart';

/// Opens the phone's dialer with the number; replaced in widget tests.
@visibleForTesting
Future<bool> Function(Uri uri)? dialOverride;

String _shown(String phone) => phone.startsWith('+') ? phone : '+$phone';

Future<void> _dial(BuildContext context, String phone) async {
  final uri = Uri(scheme: 'tel', path: _shown(phone));
  var opened = false;
  try {
    opened = await (dialOverride ?? launchUrl)(uri);
  } catch (_) {
    opened = false;
  }
  if (!opened && context.mounted) {
    cNotice(
      context,
      lt(
        'Qo‘ng‘iroq ochilmadi. Raqam: ${_shown(phone)}',
        'Could not start the call. Number: ${_shown(phone)}',
        'Не удалось начать звонок. Номер: ${_shown(phone)}',
      ),
    );
  }
}

/// The number of the other side of an order with a button that calls it.
/// The server sends the number only while the order is agreed and under way.
class OrderPhone extends StatelessWidget {
  const OrderPhone({super.key, required this.phone});
  final String phone;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      SelectableText(_shown(phone)),
      cButton(
        lt('Qo‘ng‘iroq qilish', 'Call', 'Позвонить'),
        () => _dial(context, phone),
        secondary: true,
        icon: Icons.call_outlined,
        id: 'callPhone',
      ),
    ],
  );
}

/// On the customer's order: who looks after the pet, and how to call them
/// once the sitter has accepted.
class OrderSitterCard extends StatelessWidget {
  const OrderSitterCard({super.key, required this.booking});
  final CJson booking;
  @override
  Widget build(BuildContext context) {
    final phone = '${booking['sitterPhone'] ?? ''}';
    return cCard(
      Column(
        key: const ValueKey('orderSitter'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          cText(lt('Enaga', 'Sitter', 'Няня'), bold: true, size: 17),
          const SizedBox(height: 6),
          Row(
            children: [
              const Icon(Icons.person_outline, color: listingGold),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  bookingSitterName(booking),
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          if (phone.isNotEmpty) ...[
            const SizedBox(height: 6),
            OrderPhone(phone: phone),
          ],
        ],
      ),
    );
  }
}
