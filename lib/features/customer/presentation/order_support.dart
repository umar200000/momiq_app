import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/customer_api.dart';
import 'booking_steps.dart';
import 'customer_widgets.dart';

/// The support Telegram username, set by the operator in the admin panel.
class SupportContact {
  static String? _telegram;

  /// Opens the chat; replaced in widget tests.
  @visibleForTesting
  static Future<bool> Function(Uri uri)? openOverride;

  @visibleForTesting
  static void debugSet(String? telegram) => _telegram = telegram;

  /// Empty when the operator switched the contact off or it cannot be read.
  static Future<String> load() async {
    if (!CustomerApi.enabled) return _telegram ?? '';
    try {
      final result = await CustomerApi('', '').request('GET', '/support');
      _telegram = '${result['telegram'] ?? ''}';
    } catch (_) {
      // Keep what was read earlier; a missing contact only hides the button.
    }
    return _telegram ?? '';
  }

  static Future<bool> open(String telegram) async {
    final uri = Uri.parse('https://t.me/$telegram');
    try {
      return await (openOverride?.call(uri) ??
          launchUrl(uri, mode: LaunchMode.externalApplication));
    } catch (_) {
      return false;
    }
  }
}

/// Tells the user to write to support on Telegram, and opens that chat. With
/// [booking] it is about ending an order whose pet is already with the sitter:
/// only the operator can do that, and asks for the order number.
class SupportCard extends StatefulWidget {
  const SupportCard({super.key, this.booking});
  final String? booking;
  @override
  State<SupportCard> createState() => _SupportCardState();
}

class _SupportCardState extends State<SupportCard> {
  String _telegram = '';
  @override
  void initState() {
    super.initState();
    SupportContact.load().then((value) {
      if (mounted) setState(() => _telegram = value);
    });
  }

  Future<void> _open() async {
    if (await SupportContact.open(_telegram) || !mounted) return;
    cNotice(
      context,
      lt(
        'Telegram ochilmadi. @$_telegram ga yozing.',
        'Could not open Telegram. Write to @$_telegram.',
        'Не удалось открыть Telegram. Напишите @$_telegram.',
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_telegram.isEmpty) return const SizedBox.shrink();
    final id = widget.booking;
    return cCard(
      Column(
        key: const ValueKey('supportCard'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          cText(
            id == null
                ? lt('Yordam kerakmi?', 'Need help?', 'Нужна помощь?')
                : lt(
                    'Muddatidan oldin tugatish kerakmi?',
                    'Need to end it early?',
                    'Нужно завершить раньше?',
                  ),
            bold: true,
            size: 16,
          ),
          const SizedBox(height: 4),
          cText(
            id == null
                ? lt(
                    'Supportga Telegram orqali yozing.',
                    'Write to support on Telegram.',
                    'Напишите в поддержку в Telegram.',
                  )
                : lt(
                    'Hayvon enagada bo‘lgani uchun buyurtmani faqat support yakunlay oladi. Supportga yozing va buyurtma raqamini ayting.',
                    'The pet is with the sitter, so only support can end this booking. Write to support and give the booking number.',
                    'Питомец у няни, поэтому завершить заказ может только поддержка. Напишите в поддержку и назовите номер заказа.',
                  ),
            size: 13,
          ),
          if (id != null)
            Row(
              children: [
                Expanded(child: SelectableText(id)),
                IconButton(
                  key: const ValueKey('copyBookingId'),
                  tooltip: lt('Nusxalash', 'Copy', 'Скопировать'),
                  icon: const Icon(Icons.copy_rounded, color: listingGold),
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: id));
                    if (context.mounted) {
                      cNotice(
                        context,
                        lt(
                          'Buyurtma raqami nusxalandi.',
                          'Booking number copied.',
                          'Номер заказа скопирован.',
                        ),
                      );
                    }
                  },
                ),
              ],
            ),
          cButton(
            lt(
              'Support bilan bog‘lanish',
              'Contact support',
              'Связаться с поддержкой',
            ),
            _open,
            secondary: true,
            icon: Icons.support_agent_rounded,
            id: 'contactSupport',
          ),
          Center(child: cText('Telegram · @$_telegram', size: 11)),
        ],
      ),
    );
  }
}

String _canceller(Object? who) => switch (who) {
  'sitter' => lt(
    'Enaga bekor qildi',
    'Cancelled by the sitter',
    'Отменила няня',
  ),
  'admin' => lt(
    'Admin bekor qildi',
    'Cancelled by support',
    'Отменила поддержка',
  ),
  _ => lt('Mijoz bekor qildi', 'Cancelled by the client', 'Отменил клиент'),
};

/// Why an order ended outside the usual handover: who cancelled it and the
/// reason, or the operator's note when support ended it early.
class OrderClosureNote extends StatelessWidget {
  const OrderClosureNote({super.key, required this.booking});
  final CJson booking;
  @override
  Widget build(BuildContext context) {
    final closed = booking['adminClosed'] as Map?;
    final cancelled = booking['status'] == 'cancelled';
    if (!cancelled && closed == null) return const SizedBox.shrink();
    return cCard(
      Column(
        key: const ValueKey('orderClosureNote'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          cText(
            cancelled
                ? _canceller(booking['cancelledBy'])
                : lt(
                    'Support buyurtmani muddatidan oldin yakunladi',
                    'Support ended this booking early',
                    'Поддержка завершила заказ досрочно',
                  ),
            bold: true,
          ),
          if (closed != null) cText(stepTime(closed['time']), size: 12),
          const SizedBox(height: 6),
          cText(
            '${(cancelled ? booking['cancelReason'] : closed?['note']) ?? ''}',
            size: 14,
          ),
        ],
      ),
    );
  }
}
