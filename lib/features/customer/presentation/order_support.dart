import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/customer_api.dart';
import 'booking_steps.dart';
import 'cancel_reason_page.dart';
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

Future<void> _openSupport(BuildContext context, String telegram) async {
  if (await SupportContact.open(telegram) || !context.mounted) return;
  cNotice(
    context,
    lt(
      'Telegram ochilmadi. @$telegram ga yozing.',
      'Could not open Telegram. Write to @$telegram.',
      'Не удалось открыть Telegram. Напишите @$telegram.',
    ),
  );
}

/// On the help pages: tells the user to write to support on Telegram and
/// opens that chat. Hidden while the operator has no contact set.
class SupportCard extends StatefulWidget {
  const SupportCard({super.key});
  @override
  State<SupportCard> createState() => _SupportCardState();
}

class _SupportCardState extends State<SupportCard> {
  String _telegram = '';
  bool _asking = true;
  @override
  void initState() {
    super.initState();
    SupportContact.load().then((value) {
      if (mounted) {
        setState(() {
          _telegram = value;
          _asking = false;
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_asking) {
      return const SkeletonList(
        key: ValueKey('supportShimmer'),
        count: 1,
        picture: false,
      );
    }
    if (_telegram.isEmpty) return const SizedBox.shrink();
    return cCard(
      Column(
        key: const ValueKey('supportCard'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          cText(
            lt('Yordam kerakmi?', 'Need help?', 'Нужна помощь?'),
            bold: true,
            size: 16,
          ),
          const SizedBox(height: 4),
          cText(
            lt(
              'Supportga Telegram orqali yozing.',
              'Write to support on Telegram.',
              'Напишите в поддержку в Telegram.',
            ),
            size: 13,
          ),
          cButton(
            lt(
              'Support bilan bog‘lanish',
              'Contact support',
              'Связаться с поддержкой',
            ),
            () => _openSupport(context, _telegram),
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

/// The button on an open order that leads to [OrderSupportPage].
Widget orderSupportButton(VoidCallback? onTap, {bool loading = false}) =>
    cButton(
      lt('Support', 'Support', 'Поддержка'),
      onTap,
      secondary: true,
      loading: loading,
      icon: Icons.support_agent_rounded,
      id: 'orderSupport',
    );

/// Help for one open order: how it can be cancelled, and the support chat.
/// Until the sitter has the pet either side cancels here, and the page pops
/// with the reason; after that only support can end the order.
class OrderSupportPage extends StatefulWidget {
  const OrderSupportPage({
    super.key,
    required this.booking,
    required this.status,
    required this.sitter,
  });
  final String booking, status;

  /// Whether the sitter is asking, rather than the customer.
  final bool sitter;
  @override
  State<OrderSupportPage> createState() => _OrderSupportPageState();
}

class _OrderSupportPageState extends State<OrderSupportPage> {
  String _telegram = '';
  @override
  void initState() {
    super.initState();
    SupportContact.load().then((value) {
      if (mounted) setState(() => _telegram = value);
    });
  }

  Future<void> _cancel() async {
    final reason = await cPush<String>(
      context,
      CancelReasonPage(
        sitter: widget.sitter,
        reject: widget.sitter && widget.status == 'pending',
      ),
    );
    if (reason != null && mounted) Navigator.pop(context, reason);
  }

  Widget _section(
    IconData icon,
    Color color,
    String title,
    List<Widget> body,
  ) => cCard(
    Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, color: color),
            const SizedBox(width: 10),
            Expanded(child: cText(title, bold: true, size: 16)),
          ],
        ),
        const SizedBox(height: 6),
        ...body,
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final inCare = widget.status == 'active';
    final reject = widget.sitter && widget.status == 'pending';
    return CustomerPage(
      title: lt('Support', 'Support', 'Поддержка'),
      children: [
        cText(
          lt('Qanday yordam kerak?', 'How can we help?', 'Чем помочь?'),
          size: 22,
          bold: true,
        ),
        const SizedBox(height: 4),
        cText(
          lt(
            'Buyurtma bo‘yicha savolingiz bo‘lsa yoki uni bekor qilmoqchi bo‘lsangiz, shu yerdan hal qiling.',
            'Questions about this booking, or need to cancel it? Sort it out here.',
            'Есть вопрос по заказу или нужно его отменить? Решите это здесь.',
          ),
          size: 13,
        ),
        const SizedBox(height: 10),
        cCard(
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    cText(
                      lt('Buyurtma raqami', 'Booking number', 'Номер заказа'),
                      size: 12,
                    ),
                    SelectableText(widget.booking),
                  ],
                ),
              ),
              IconButton(
                key: const ValueKey('copyBookingId'),
                tooltip: lt('Nusxalash', 'Copy', 'Скопировать'),
                icon: const Icon(Icons.copy_rounded, color: listingGold),
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: widget.booking));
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
        ),
        _section(
          Icons.event_busy_outlined,
          stageReturn,
          inCare
              ? lt(
                  'Muddatidan oldin tugatish',
                  'Ending it early',
                  'Досрочное завершение',
                )
              : lt(
                  'Buyurtmani bekor qilish',
                  'Cancelling the booking',
                  'Отмена заказа',
                ),
          [
            cText(
              inCare
                  ? lt(
                      'Hayvon enagada bo‘lgani uchun buyurtmani o‘zingiz bekor qila olmaysiz. Muddatidan oldin tugatish kerak bo‘lsa, supportga yozing va buyurtma raqamini ayting — support buyurtmani yakunlaydi.',
                      'The pet is with the sitter, so you cannot cancel this booking yourself. To end it early, write to support and give the booking number — support will close it.',
                      'Питомец у няни, поэтому отменить заказ самостоятельно нельзя. Чтобы завершить раньше, напишите в поддержку и назовите номер заказа — поддержка закроет заказ.',
                    )
                  : lt(
                      'Enaga hayvonni qabul qilguncha buyurtmani bekor qilishingiz mumkin. Sababini tanlaysiz yoki o‘zingiz yozasiz — u ${widget.sitter ? 'mijozga' : 'enagaga'} ko‘rinadi. Hayvon qabul qilingach, buyurtmani faqat support yakunlaydi.',
                      'You can cancel until the sitter takes the pet. You pick a reason or write your own — the ${widget.sitter ? 'client' : 'sitter'} will see it. After the pet is taken, only support can end the booking.',
                      'Отменить заказ можно, пока няня не приняла питомца. Вы выбираете причину или пишете свою — её увидит ${widget.sitter ? 'клиент' : 'няня'}. После приёма питомца заказ завершает только поддержка.',
                    ),
              size: 13,
            ),
            if (!inCare)
              cButton(
                reject
                    ? lt(
                        'So‘rovni rad etish',
                        'Decline the request',
                        'Отклонить заявку',
                      )
                    : lt(
                        'Buyurtmani bekor qilish',
                        'Cancel the booking',
                        'Отменить заказ',
                      ),
                _cancel,
                color: stageReturn,
                id: 'cancelFromSupport',
              ),
          ],
        ),
        if (_telegram.isNotEmpty)
          _section(
            Icons.support_agent_rounded,
            listingGold,
            lt('Supportga yozish', 'Write to support', 'Написать в поддержку'),
            [
              cText(
                lt(
                  'Boshqa savol yoki muammo bo‘lsa, Telegram orqali yozing. Buyurtma raqamini ham yuboring.',
                  'For any other question or problem, write on Telegram. Send the booking number too.',
                  'По любому другому вопросу напишите в Telegram. Отправьте и номер заказа.',
                ),
                size: 13,
              ),
              cButton(
                lt(
                  'Supportga yozish',
                  'Write to support',
                  'Написать в поддержку',
                ),
                () => _openSupport(context, _telegram),
                icon: Icons.send_rounded,
                id: 'contactSupport',
              ),
              Center(child: cText('Telegram · @$_telegram', size: 11)),
            ],
          ),
      ],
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
  'expired' => lt(
    'Enaga javob bermadi',
    'The sitter did not answer',
    'Няня не ответила',
  ),
  'full' => lt('Enaga band bo‘ldi', 'The sitter got booked', 'Няня занята'),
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
            booking['cancelledBy'] == 'full'
                ? lt(
                    'Enaga bu sanalarga boshqa buyurtmani qabul qildi yoki shu kunlarni yopdi, shuning uchun so‘rov avtomatik bekor qilindi.',
                    'The sitter took another order for these days or closed them, so the request was cancelled automatically.',
                    'Няня приняла другой заказ на эти даты или закрыла их, поэтому заявка отменена автоматически.',
                  )
                : booking['cancelledBy'] == 'expired'
                ? lt(
                    'Enaga so‘rovga o‘z vaqtida javob bermadi, shuning uchun u avtomatik bekor qilindi.',
                    'The sitter did not answer in time, so the request was cancelled automatically.',
                    'Няня не ответила вовремя, поэтому заявка отменена автоматически.',
                  )
                : '${(cancelled ? booking['cancelReason'] : closed?['note']) ?? ''}',
            size: 14,
          ),
        ],
      ),
    );
  }
}
