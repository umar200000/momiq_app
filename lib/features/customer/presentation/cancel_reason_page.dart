import 'package:flutter/material.dart';

import 'customer_widgets.dart';

/// Ready reasons for cancelling an order, for the customer or for the sitter.
List<String> cancelReasons({required bool sitter}) => sitter
    ? [
        lt(
          'Bu sanalarda band bo‘lib qoldim',
          'I am no longer free on these dates',
          'Я занята в эти даты',
        ),
        lt('Sog‘lig‘im yomonlashdi', 'I am unwell', 'Я заболела'),
        lt(
          'Oilaviy sabab chiqib qoldi',
          'A family matter came up',
          'Возникли семейные обстоятельства',
        ),
        lt(
          'Bu turdagi hayvonga qaray olmayman',
          'I cannot care for this kind of pet',
          'Не могу ухаживать за таким питомцем',
        ),
        lt(
          'Uyimda joy qolmadi',
          'I have no room left',
          'У меня не осталось места',
        ),
        lt(
          'Mijoz bilan kelisha olmadik',
          'We could not agree with the client',
          'Не договорились с клиентом',
        ),
        lt(
          'Mijoz aloqaga chiqmayapti',
          'The client does not respond',
          'Клиент не выходит на связь',
        ),
        lt(
          'Hayvon haqidagi ma’lumot yetarli emas',
          'Not enough information about the pet',
          'Недостаточно информации о питомце',
        ),
      ]
    : [
        lt('Rejalarim o‘zgardi', 'My plans changed', 'Мои планы изменились'),
        lt(
          'Safarim bekor bo‘ldi',
          'My trip was cancelled',
          'Моя поездка отменилась',
        ),
        lt(
          'Boshqa enaga topdim',
          'I found another sitter',
          'Я нашёл другую няню',
        ),
        lt(
          'Sanalarni xato tanladim',
          'I picked the wrong dates',
          'Я выбрал не те даты',
        ),
        lt(
          'Hayvonimga yaqinlarim qaraydigan bo‘ldi',
          'Family will look after my pet',
          'За питомцем присмотрят близкие',
        ),
        lt(
          'Hayvonim kasal bo‘lib qoldi',
          'My pet got sick',
          'Мой питомец заболел',
        ),
        lt(
          'Enaga uzoq vaqt javob bermadi',
          'The sitter did not reply for long',
          'Няня долго не отвечала',
        ),
        lt(
          'Narx to‘g‘ri kelmadi',
          'The price does not suit me',
          'Не подошла цена',
        ),
      ];

/// Asks why an order is cancelled: one of the ready reasons or the user's own
/// words. A reason is required; the page pops with it.
class CancelReasonPage extends StatefulWidget {
  const CancelReasonPage({
    super.key,
    required this.sitter,
    this.reject = false,
  });
  final bool sitter;

  /// The sitter declines a new request rather than cancelling an accepted one.
  final bool reject;
  @override
  State<CancelReasonPage> createState() => _CancelReasonPageState();
}

class _CancelReasonPageState extends State<CancelReasonPage> {
  final _own = TextEditingController();
  late final _reasons = cancelReasons(sitter: widget.sitter);

  /// Index of the chosen reason; the one past the list means "another reason".
  int? _picked;
  @override
  void dispose() {
    _own.dispose();
    super.dispose();
  }

  void _confirm() {
    final other = _picked == _reasons.length;
    final reason = _picked == null
        ? ''
        : other
        ? _own.text.trim()
        : _reasons[_picked!];
    if (reason.isEmpty) {
      cNotice(
        context,
        other
            ? lt('Sababni yozing.', 'Write the reason.', 'Напишите причину.')
            : lt(
                'Sababni tanlang yoki o‘zingiz yozing.',
                'Choose a reason or write your own.',
                'Выберите причину или напишите свою.',
              ),
      );
      return;
    }
    Navigator.pop(context, reason);
  }

  Widget _option(int index, String label) {
    final selected = _picked == index;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Semantics(
        button: true,
        selected: selected,
        child: InkWell(
          key: ValueKey('cancelReason-$index'),
          onTap: () => setState(() => _picked = index),
          borderRadius: BorderRadius.circular(16),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
            decoration: BoxDecoration(
              color: selected ? const Color(0xFFF1D28E) : listingSurface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: selected ? listingGold : listingBorder),
            ),
            child: Row(
              children: [
                Icon(
                  selected
                      ? Icons.radio_button_checked
                      : Icons.radio_button_off,
                  color: listingGold,
                  size: 20,
                ),
                const SizedBox(width: 12),
                Expanded(child: cText(label, size: 14)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.reject
        ? lt('So‘rovni rad etish', 'Decline the request', 'Отклонить заявку')
        : lt('Buyurtmani bekor qilish', 'Cancel the booking', 'Отменить заказ');
    return CustomerPage(
      title: title,
      bottom: cButton(title, _confirm, id: 'confirmCancel'),
      children: [
        cText(
          lt('Sababini ko‘rsating', 'Tell us why', 'Укажите причину'),
          size: 20,
          bold: true,
        ),
        const SizedBox(height: 4),
        cText(
          widget.sitter
              ? lt(
                  'Sabab mijozga ko‘rinadi.',
                  'The client will see the reason.',
                  'Причину увидит клиент.',
                )
              : lt(
                  'Sabab enagaga ko‘rinadi.',
                  'The sitter will see the reason.',
                  'Причину увидит няня.',
                ),
          size: 13,
        ),
        const SizedBox(height: 14),
        for (final (i, reason) in _reasons.indexed) _option(i, reason),
        _option(
          _reasons.length,
          lt('Boshqa sabab', 'Another reason', 'Другая причина'),
        ),
        if (_picked == _reasons.length)
          cField(
            _own,
            lt('Sababni yozing', 'Write the reason', 'Напишите причину'),
            lines: 3,
            id: 'cancelReasonText',
          ),
      ],
    );
  }
}
