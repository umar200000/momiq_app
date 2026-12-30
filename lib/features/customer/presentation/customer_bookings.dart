import 'package:momiq_app/core/widgets/photo_bytes.dart';
import 'package:momiq_app/core/widgets/button_progress.dart';
import 'customer_passport_photo.dart';
import 'package:momiq_app/core/widgets/momiq_scaffold.dart';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'customer_widgets.dart';
import 'booking_steps.dart';
import 'order_support.dart';
import 'order_contact.dart';
import 'order_reminders.dart';
import 'customer_account.dart';
import '../data/customer_api.dart';

String chatClosedText() => lt(
  'Chat enaga buyurtmani qabul qilgach ochiladi.',
  'The chat opens once the sitter accepts the booking.',
  'Чат откроется, когда няня примет заказ.',
);

String bookingStatus(String status) => ct(switch (status) {
  'accepted' => lt('Qabul qilingan', 'Accepted', 'Принят'),
  'active' => 'Parvarishda',
  'completed' => 'Tugatilgan',
  'cancelled' => 'Bekor qilingan',
  _ => 'Kutilmoqda',
});

class CustomerOrders extends StatefulWidget {
  const CustomerOrders({super.key, required this.store});
  final CustomerStore store;
  @override
  State<CustomerOrders> createState() => _CustomerOrdersState();
}

class _CustomerOrdersState extends State<CustomerOrders> {
  int _tab = 0;
  bool matches(CJson b, int tab) => tab == 0
      ? ['accepted', 'active'].contains(b['status'])
      : tab == 1
      ? b['status'] == 'pending'
      : ['completed', 'cancelled'].contains(b['status']);
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.store,
    builder: (context, _) {
      final all = widget.store.list('bookings');
      final selected = all.where((b) => matches(b, _tab));
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              for (var i = 0; i < 3; i++)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    child: ChoiceChip(
                      key: ValueKey('customerOrderTab-$i'),
                      label: Text(
                        '${ct(['Faol', 'Kutilmoqda', 'Tarix'][i])} ${all.where((b) => matches(b, i)).length}',
                        style: const TextStyle(fontSize: 11),
                      ),
                      selected: _tab == i,
                      onSelected: (_) => setState(() => _tab = i),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 18),
          if (selected.isEmpty)
            Center(
              child: MomiqEmptyState(
                key: ValueKey('emptyCustomerOrders-$_tab'),
                art: 'empty_orders',
                title: [
                  lt(
                    'Faol buyurtma yo‘q',
                    'No active bookings',
                    'Нет активных заказов',
                  ),
                  lt(
                    'Kutilayotgan so‘rov yo‘q',
                    'No pending requests',
                    'Нет ожидающих заявок',
                  ),
                  lt('Tarix hozircha bo‘sh', 'No history yet', 'История пуста'),
                ][_tab],
                message: [
                  lt(
                    'Enaga so‘rovingizni qabul qilgach, buyurtma shu yerda ko‘rinadi.',
                    'A booking appears here once the sitter accepts your request.',
                    'Заказ появится здесь, когда няня примет вашу заявку.',
                  ),
                  lt(
                    'Enaga tanlang va birinchi so‘rovingizni yuboring.',
                    'Choose a sitter and send your first request.',
                    'Выберите няню и отправьте первую заявку.',
                  ),
                  lt(
                    'Tugagan va bekor qilingan buyurtmalar shu yerda saqlanadi.',
                    'Completed and cancelled bookings are kept here.',
                    'Здесь хранятся завершённые и отменённые заказы.',
                  ),
                ][_tab],
              ),
            ),
          for (final b in selected)
            cCard(
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      CustomerPetArt(
                        pet: Map<String, dynamic>.from(b['pet']),
                        size: 76,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            cText(bookingPetNames(b), size: 23, bold: true),
                            bookingStatusChip(
                              bookingStatus(b['status']),
                              b['status'],
                            ),
                          ],
                        ),
                      ),
                      const Icon(Icons.chevron_right),
                    ],
                  ),
                  cRow(Icons.person_outline, bookingSitterName(b)),
                  cRow(
                    Icons.calendar_today_outlined,
                    '${shortDate(b['from'])} — ${shortDate(b['to'])}',
                  ),
                  cText(
                    '${priceText(bookingTotal(b))} ${lt('so‘m', 'UZS', 'сум')}',
                    size: 19,
                    bold: true,
                  ),
                  if (b['status'] == 'active')
                    cButton(
                      'Bugungi parvarish',
                      () => cPush(context, CustomerCareReport(booking: b)),
                    ),
                  if (b['status'] == 'completed' && b['review'] == null)
                    cButton(
                      lt('Baho qoldirish', 'Leave a review', 'Оставить отзыв'),
                      () => cPush(
                        context,
                        CustomerReviewPage(store: widget.store, booking: b),
                      ),
                      icon: Icons.star_outline_rounded,
                      id: 'reviewFromCard-${b['id']}',
                    ),
                ],
              ),
              onTap: () => cPush(
                context,
                CustomerBookingDetail(store: widget.store, id: b['id']),
              ),
            ),
        ],
      );
    },
  );
}

class CustomerBookingDetail extends StatelessWidget {
  const CustomerBookingDetail({
    super.key,
    required this.store,
    required this.id,
  });
  final CustomerStore store;
  final String id;

  /// Cancelling lives on the support page, which pops with the reason.
  Future<void> _support(BuildContext context, String status) async {
    final reason = await cPush<String>(
      context,
      OrderSupportPage(booking: id, status: status, sitter: false),
    );
    if (reason != null && context.mounted) {
      await cAction(context, () => store.cancel(id, reason));
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, _) {
      final b = store.list('bookings').firstWhere((b) => b['id'] == id);
      final sitter = customerSitter(b['sitter']);
      return CustomerPage(
        title: 'Buyurtma tafsilotlari',
        children: [
          cText(id, size: 12),
          const SizedBox(height: 8),
          cCard(
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                bookingStatusChip(bookingStatus(b['status']), b['status']),
                const SizedBox(height: 12),
                Row(
                  children: [
                    CustomerPetArt(
                      pet: Map<String, dynamic>.from(b['pet']),
                      size: 78,
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          cText(bookingPetNames(b), size: 22, bold: true),
                          cText(bookingSitterName(b), size: 13),
                        ],
                      ),
                    ),
                  ],
                ),
                cRow(Icons.home_outlined, ct(customerServices[b['service']])),
                cRow(
                  Icons.calendar_month_outlined,
                  '${shortDate(b['from'])} — ${shortDate(b['to'])}',
                ),
                if (b['address'] is Map)
                  cRow(
                    Icons.location_on_outlined,
                    '${b['address']['address'] ?? ''}',
                  ),
              ],
            ),
          ),
          if (['active', 'completed'].contains(b['status']))
            cCard(
              cRow(Icons.checklist_outlined, 'Bugungi parvarish'),
              onTap: () => cPush(context, CustomerCareReport(booking: b)),
            ),
          OrderSitterCard(booking: b),
          BookingSteps(booking: b, load: () => store.bookingDetail(id)),
          OrderClosureNote(booking: b),
          // The sitter declined or never answered: offer someone else.
          if (b['status'] == 'cancelled' &&
              ['sitter', 'expired', 'full'].contains(b['cancelledBy']))
            OtherSitters(store: store, booking: b),
          if (store.chatOpen(id) || store.thread(booking: id).isNotEmpty)
            cButton(
              // An ended chat stays with its order, to be read.
              store.chatOpen(id)
                  ? 'Enaga bilan yozishish'
                  : lt(
                      'Yozishmalarni ko‘rish',
                      'View the chat',
                      'Посмотреть переписку',
                    ),
              () => cPush(
                context,
                CustomerChatPage(
                  store: store,
                  booking: id,
                  sitter: {
                    ...sitter,
                    'id': b['sitter'],
                    'name': bookingSitterName(b),
                  },
                ),
              ),
              secondary: !store.chatOpen(id),
              icon: store.chatOpen(id)
                  ? Icons.chat_bubble_outline
                  : Icons.forum_outlined,
              id: 'chatFromBooking',
            )
          else if (b['status'] == 'pending')
            cCard(cRow(Icons.lock_clock_outlined, chatClosedText())),
          for (final pet in bookingPets(b))
            if (b['petPassports']?[pet['id']] != null)
              cCard(
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    cText(
                      lt(
                        '${customerPetName(pet)} · Hayvon pasporti',
                        '${customerPetName(pet)} · Pet passport',
                        '${customerPetName(pet)} · Паспорт питомца',
                      ),
                      bold: true,
                    ),
                    const SizedBox(height: 12),
                    CustomerPassportPhoto(photo: b['petPassports'][pet['id']]),
                  ],
                ),
              ),
          cCard(
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                cText(
                  lt(
                    '${priceText(b['price'])} so‘m × ${bookingPets(b).length} hayvon / kun',
                    '${priceText(b['price'])} UZS × ${bookingPets(b).length} pets / day',
                    '${priceText(b['price'])} сум × ${bookingPets(b).length} пит. / день',
                  ),
                ),
                const SizedBox(height: 8),
                cText(
                  lt(
                    'Jami ${priceText(bookingTotal(b))} so‘m',
                    'Total ${priceText(bookingTotal(b))} UZS',
                    'Итого ${priceText(bookingTotal(b))} сум',
                  ),
                  size: 23,
                  bold: true,
                ),
              ],
            ),
          ),
          // A review is given once; after that it is shown, not edited.
          if (b['status'] == 'completed' && b['review'] is Map)
            cCard(
              Column(
                key: const ValueKey('myReview'),
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  cText(
                    lt('Sizning bahoyingiz', 'Your rating', 'Ваша оценка'),
                    bold: true,
                  ),
                  const SizedBox(height: 4),
                  Semantics(
                    label: '${b['review']['stars']} / 5',
                    child: Row(
                      children: [
                        for (var i = 1; i <= 5; i++)
                          Icon(
                            i <= ((b['review']['stars'] as num?) ?? 0)
                                ? Icons.star_rounded
                                : Icons.star_outline_rounded,
                            size: 22,
                            color: listingGold,
                          ),
                      ],
                    ),
                  ),
                  if ('${b['review']['text'] ?? ''}'.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      '${b['review']['text']}',
                      style: const TextStyle(fontSize: 14, height: 1.35),
                    ),
                  ],
                ],
              ),
            ),
          if (b['status'] == 'completed' && b['review'] == null)
            cButton(
              'Baho va fikr',
              () =>
                  cPush(context, CustomerReviewPage(store: store, booking: b)),
              id: 'reviewFromDetail',
            ),
          if (['pending', 'accepted', 'active'].contains(b['status']))
            orderSupportButton(
              store.busy ? null : () => _support(context, b['status']),
            ),
          cButton(
            'Yordam',
            () => cPush(context, CustomerHelpPage(store: store)),
            secondary: true,
          ),
        ],
      );
    },
  );
}

/// Offers the review of a finished order over whatever screen is open. The
/// customer may close it and rate later from the order itself.
Future<void> showReviewSheet(
  BuildContext context,
  CustomerStore store,
  CJson booking,
) => showModalBottomSheet<void>(
  context: context,
  useRootNavigator: true,
  isScrollControlled: true,
  useSafeArea: true,
  backgroundColor: Colors.transparent,
  builder: (context) => FractionallySizedBox(
    heightFactor: .92,
    child: ClipRRect(
      key: const ValueKey('reviewSheet'),
      borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      child: CustomerReviewPage(store: store, booking: booking, sheet: true),
    ),
  ),
);

class CustomerReviewPage extends StatefulWidget {
  const CustomerReviewPage({
    super.key,
    required this.store,
    required this.booking,
    this.sheet = false,
  });
  final CustomerStore store;
  final CJson booking;

  /// Shown over another screen: the back arrow closes it.
  final bool sheet;
  @override
  State<CustomerReviewPage> createState() => _CustomerReviewPageState();
}

/// Ready phrases for a review, by the number of stars: praise for a high
/// rating, what the sitter should improve for a low one.
List<String> reviewSuggestions(int stars) => switch (stars) {
  5 => [
    lt(
      'Hayvonimga juda mehribon bo‘ldi',
      'Very kind to my pet',
      'Очень заботливо отнеслась к питомцу',
    ),
    lt(
      'Har kuni rasm va xabar yubordi',
      'Sent photos and updates every day',
      'Каждый день присылала фото и новости',
    ),
    lt(
      'Uyi toza va xavfsiz',
      'The home is clean and safe',
      'Дома чисто и безопасно',
    ),
    lt(
      'Vaqtida qabul qilib, vaqtida topshirdi',
      'On time at pick-up and return',
      'Приняла и вернула вовремя',
    ),
    lt(
      'Hayvonim xursand va sog‘lom qaytdi',
      'My pet came back happy and healthy',
      'Питомец вернулся довольным и здоровым',
    ),
    lt(
      'Albatta yana murojaat qilaman',
      'I will definitely book again',
      'Обязательно обращусь снова',
    ),
  ],
  4 => [
    lt('Parvarish yaxshi o‘tdi', 'The care went well', 'Уход прошёл хорошо'),
    lt(
      'Enaga e’tiborli va xushmuomala',
      'The sitter is attentive and polite',
      'Няня внимательная и вежливая',
    ),
    lt(
      'Hayvonim sog‘lom qaytdi',
      'My pet came back healthy',
      'Питомец вернулся здоровым',
    ),
    lt(
      'Xabarlarga biroz kech javob berdi',
      'Replied to messages a little late',
      'Отвечала на сообщения с небольшой задержкой',
    ),
    lt(
      'Rasmlarni ko‘proq yuborsa yaxshi bo‘lardi',
      'More photos would be nice',
      'Хотелось бы больше фото',
    ),
    lt('Uy sharoiti yaxshi', 'Good home conditions', 'Хорошие условия дома'),
  ],
  3 => [
    lt('Parvarish o‘rtacha bo‘ldi', 'The care was average', 'Уход был средним'),
    lt(
      'Kam xabar va rasm yubordi',
      'Few messages and photos',
      'Мало сообщений и фото',
    ),
    lt(
      'Kelishilgan vaqtga kechikdi',
      'Was late for the agreed time',
      'Опоздала к оговорённому времени',
    ),
    lt(
      'Uy sharoiti yaxshiroq bo‘lishi mumkin edi',
      'The home could be better',
      'Условия дома могли быть лучше',
    ),
    lt(
      'Ko‘rsatmalarimga to‘liq amal qilmadi',
      'Did not fully follow my instructions',
      'Не полностью следовала моим указаниям',
    ),
    lt(
      'Muloqot yaxshilansa yaxshi bo‘lardi',
      'Communication could improve',
      'Общение стоит улучшить',
    ),
  ],
  2 => [
    lt(
      'Hayvonimga yetarli e’tibor berilmadi',
      'My pet did not get enough attention',
      'Питомцу уделили мало внимания',
    ),
    lt(
      'Xabarlarga javob bermadi',
      'Did not reply to messages',
      'Не отвечала на сообщения',
    ),
    lt('Ancha kechikdi', 'Was very late', 'Сильно опоздала'),
    lt('Uy toza emas edi', 'The home was not clean', 'Дома было не убрано'),
    lt(
      'Ko‘rsatmalarimga amal qilmadi',
      'Did not follow my instructions',
      'Не следовала моим указаниям',
    ),
    lt(
      'Hayvonim stressda qaytdi',
      'My pet came back stressed',
      'Питомец вернулся в стрессе',
    ),
  ],
  _ => [
    lt(
      'Hayvonim yomon ahvolda qaytdi',
      'My pet came back in a bad state',
      'Питомец вернулся в плохом состоянии',
    ),
    lt(
      'Enaga qo‘pol muomala qildi',
      'The sitter was rude',
      'Няня вела себя грубо',
    ),
    lt(
      'Umuman aloqaga chiqmadi',
      'Could not be reached at all',
      'Вообще не выходила на связь',
    ),
    lt(
      'Uy sharoiti xavfli edi',
      'The home was unsafe',
      'Условия дома были небезопасны',
    ),
    lt('Kelishuvni buzdi', 'Broke the agreement', 'Нарушила договорённость'),
    lt('Tavsiya qilmayman', 'I do not recommend', 'Не рекомендую'),
  ],
};

class _CustomerReviewPageState extends State<CustomerReviewPage> {
  // Nothing is chosen for the customer: the stars start empty.
  int _stars = 0;
  late final _text = TextEditingController(
    text: widget.booking['review']?['text'] ?? '',
  );
  bool _saving = false;
  Future<void> _save() async {
    if (_saving) return;
    if (_stars == 0) {
      cNotice(
        context,
        lt(
          'Avval yulduzchalar bilan baho qo‘ying.',
          'Choose a star rating first.',
          'Сначала поставьте оценку звёздами.',
        ),
      );
      return;
    }
    setState(() => _saving = true);
    try {
      await widget.store.review(
        widget.booking['id'],
        _stars,
        _text.text.trim(),
      );
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        cNotice(
          context,
          e is CustomerApiException
              ? e.message
              : lt(
                  'Fikr saqlanmadi.',
                  'The review was not saved.',
                  'Отзыв не сохранён.',
                ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  List<String> get _sentences => _text.text
      .split('.')
      .map((part) => part.trim())
      .where((part) => part.isNotEmpty)
      .toList();

  /// A tap writes the phrase into the review; a second tap takes it out.
  void _toggle(String phrase) {
    final parts = _sentences;
    parts.contains(phrase) ? parts.remove(phrase) : parts.add(phrase);
    final text = parts.isEmpty ? '' : '${parts.join('. ')}.';
    setState(
      () => _text.value = TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: text.length),
      ),
    );
  }

  /// Phrases picked for another rating no longer fit, so they leave the text.
  void _rate(int stars) {
    if (stars == _stars) return;
    final old = _stars == 0 ? const <String>[] : reviewSuggestions(_stars);
    final kept = _sentences.where((part) => !old.contains(part)).toList();
    setState(() {
      _stars = stars;
      _text.text = kept.isEmpty ? '' : '${kept.join('. ')}.';
    });
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CustomerPage(
    title: 'Baho va fikr',
    onBack: widget.sheet ? () => Navigator.pop(context) : null,
    bottom: cButton(
      'Fikrni yuborish',
      _saving ? null : _save,
      loading: _saving,
      id: 'sendReview',
    ),
    children: [
      cCard(cRow(Icons.person_outline, bookingSitterName(widget.booking))),
      cText(
        lt(
          'Parvarish qanday o‘tdi?',
          'How did the care go?',
          'Как прошёл уход?',
        ),
        size: 23,
        bold: true,
      ),
      const SizedBox(height: 20),
      Row(
        children: [
          for (var i = 1; i <= 5; i++)
            Expanded(
              child: IconButton(
                key: ValueKey('reviewStar-$i'),
                tooltip: '$i',
                onPressed: () => _rate(i),
                icon: Icon(
                  i <= _stars ? Icons.star_rounded : Icons.star_outline_rounded,
                  color: listingGold,
                  size: 36,
                ),
              ),
            ),
        ],
      ),
      const SizedBox(height: 18),
      // The ready phrases follow the rating, so they wait for it.
      if (_stars > 0) ...[
        cText(
          _stars >= 4
              ? lt(
                  'Sizga nima yoqdi?',
                  'What did you like?',
                  'Что вам понравилось?',
                )
              : lt(
                  'Enaga nimani yaxshilashi kerak?',
                  'What should the sitter improve?',
                  'Что няне стоит улучшить?',
                ),
          bold: true,
          size: 15,
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (i, phrase) in reviewSuggestions(_stars).indexed)
              FilterChip(
                key: ValueKey('reviewPhrase-$i'),
                label: Text(phrase, style: const TextStyle(fontSize: 12)),
                selected: _sentences.contains(phrase),
                onSelected: (_) => _toggle(phrase),
                showCheckmark: false,
                backgroundColor: listingSurface,
                selectedColor: const Color(0xFFF1D28E),
                side: const BorderSide(color: listingBorder),
              ),
          ],
        ),
        const SizedBox(height: 18),
      ],
      cField(
        _text,
        lt(
          'Fikringiz (ixtiyoriy)',
          'Your review (optional)',
          'Ваш отзыв (необязательно)',
        ),
        lines: 5,
        id: 'reviewText',
      ),
    ],
  );
}

class CustomerCareReport extends StatefulWidget {
  const CustomerCareReport({super.key, required this.booking});
  final CJson booking;
  @override
  State<CustomerCareReport> createState() => _CustomerCareReportState();
}

class _CustomerCareReportState extends State<CustomerCareReport> {
  late DateTime _date;
  int _petIndex = 0;
  DateTime get first => calendarDate(DateTime.parse(widget.booking['from']));
  DateTime get last => calendarDate(DateTime.parse(widget.booking['to']));
  @override
  void initState() {
    super.initState();
    final now = calendarDate(DateTime.now());
    _date = now.isBefore(first)
        ? first
        : now.isAfter(last)
        ? last
        : now;
  }

  @override
  Widget build(BuildContext context) {
    final b = widget.booking;
    final pets = bookingPets(b);
    final selectedPet = pets[_petIndex];
    final ins = bookingPetCare(b, selectedPet);
    final meals = List<String>.from(ins['meals'] ?? const <String>[]);
    final rows = <(IconData, String, String, bool)>[
      for (var i = 0; i < meals.length; i++)
        (
          Icons.restaurant_outlined,
          lt('${i + 1}-ovqat', 'Meal ${i + 1}', 'Кормление ${i + 1}'),
          meals[i],
          false,
        ),
      if (ins['medicine'] == true)
        (Icons.medication_outlined, 'Dori berish', ins['medicineTime'], false),
      if (ins['walk'] == true)
        (Icons.pets_outlined, 'Sayr', ins['walkTime'], false),
    ];
    final complete = rows.where((r) => r.$4).length;
    return CustomerPage(
      title: 'Bugungi parvarish',
      children: [
        if (pets.length > 1)
          Wrap(
            spacing: 8,
            children: [
              for (var i = 0; i < pets.length; i++)
                ChoiceChip(
                  label: Text(customerPetName(pets[i])),
                  selected: _petIndex == i,
                  onSelected: (_) => setState(() => _petIndex = i),
                ),
            ],
          ),
        Row(
          children: [
            IconButton(
              onPressed: _date.isAfter(first)
                  ? () => setState(
                      () => _date = _date.subtract(const Duration(days: 1)),
                    )
                  : null,
              icon: const Icon(Icons.chevron_left),
            ),
            Expanded(
              child: Center(
                child: cText(shortDate(_date.toIso8601String()), bold: true),
              ),
            ),
            IconButton(
              onPressed: _date.isBefore(last)
                  ? () => setState(
                      () => _date = _date.add(const Duration(days: 1)),
                    )
                  : null,
              icon: const Icon(Icons.chevron_right),
            ),
          ],
        ),
        cCard(
          Row(
            children: [
              CustomerPetArt(pet: selectedPet),
              const SizedBox(width: 16),
              cText(customerPetName(selectedPet), bold: true, size: 22),
            ],
          ),
        ),
        cCard(
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              cText(
                lt(
                  '$complete / ${rows.length + 2} bajarildi',
                  '$complete / ${rows.length + 2} done',
                  'Выполнено $complete / ${rows.length + 2}',
                ),
                bold: true,
              ),
              const SizedBox(height: 12),
              LinearProgressIndicator(
                value: complete / (rows.length + 2),
                color: listingGold,
                backgroundColor: listingBorder,
              ),
            ],
          ),
        ),
        for (final r in rows)
          cCard(
            Row(
              children: [
                Icon(
                  r.$4 ? Icons.check_circle_outline : Icons.schedule_outlined,
                  color: r.$4 ? const Color(0xFF567547) : listingGold,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      cText(r.$2, bold: true),
                      cText(
                        r.$4
                            ? lt('Bajarildi', 'Done', 'Выполнено')
                            : 'Kutilmoqda',
                        size: 12,
                      ),
                    ],
                  ),
                ),
                cText(r.$3, size: 13),
              ],
            ),
          ),
        cText('Video hisobotlar', bold: true, size: 22),
        const SizedBox(height: 14),
        for (final morning in [true, false])
          cCard(
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                cRow(
                  morning ? Icons.wb_sunny_outlined : Icons.nightlight_outlined,
                  morning
                      ? lt('Ertalabki video', 'Morning video', 'Утреннее видео')
                      : lt('Kechki video', 'Evening video', 'Вечернее видео'),
                ),
                cText(morning ? '06:00–12:00' : '18:00–00:00', size: 13),
                const SizedBox(height: 14),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: listingBackground,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Column(
                    children: [
                      const Icon(
                        Icons.videocam_outlined,
                        size: 38,
                        color: listingGold,
                      ),
                      const SizedBox(height: 8),
                      cText(
                        lt(
                          'Hali yuborilmagan',
                          'Not sent yet',
                          'Ещё не отправлено',
                        ),
                        size: 13,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        cText(
          lt(
            'Hisobotlar xizmati hali ulanmagan.',
            'Reports are not connected yet.',
            'Отчёты пока не подключены.',
          ),
          size: 12,
        ),
      ],
    );
  }
}

class CustomerChatList extends StatefulWidget {
  const CustomerChatList({super.key, required this.store});
  final CustomerStore store;
  @override
  State<CustomerChatList> createState() => _CustomerChatListState();
}

class _CustomerChatListState extends State<CustomerChatList> {
  String _query = '';
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.store,
    builder: (context, _) {
      final all = widget.store.list('messages');
      // One row per order whose chat is open, plus operator contacts. An ended
      // chat stays with its order in the history.
      final threads = <CJson>[
        for (final b in widget.store.list('bookings'))
          if (widget.store.chatOpen(b['id']))
            {
              'booking': b['id'],
              'about': bookingPetNames(b),
              'sitter': {
                ...customerSitter(b['sitter']),
                'id': b['sitter'],
                'name': bookingSitterName(b),
                'service': b['service'],
              },
              'messages': widget.store.thread(booking: b['id']),
              'time': b['updated'],
            },
        for (final id in {
          for (final m in all)
            if (m['booking'] == null && !'${m['sitter']}'.contains('.'))
              '${m['sitter']}',
        })
          {
            'sitter': customerSitter(id),
            'messages': widget.store.thread(sitter: id),
          },
      ];
      DateTime lastTime(CJson t) {
        final own = t['messages'] as List<CJson>;
        return DateTime.tryParse(
              '${own.isEmpty ? t['time'] : own.last['time']}',
            ) ??
            DateTime(2000);
      }

      threads.sort((a, b) => lastTime(b).compareTo(lastTime(a)));
      final ids = threads;
      final visible = threads
          .where(
            (t) => '${t['sitter']['name']}'.toLowerCase().contains(
              _query.toLowerCase(),
            ),
          )
          .toList();
      if (ids.isEmpty) {
        return Center(
          child: MomiqEmptyState(
            key: const ValueKey('emptyCustomerChats'),
            art: 'empty_chat',
            title: lt('Hali suhbat yo‘q', 'No chats yet', 'Чатов пока нет'),
            message: lt(
              'Enaga buyurtmangizni qabul qilgach, u bilan shu yerda yozishasiz.',
              'Once a sitter accepts your booking, you can chat with them here.',
              'Когда няня примет ваш заказ, вы сможете переписываться здесь.',
            ),
          ),
        );
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          cText(
            lt(
              'Enagalar bilan suhbatlaringiz',
              'Your chats with sitters',
              'Ваши чаты с нянями',
            ),
            size: 14,
          ),
          const SizedBox(height: 16),
          TextField(
            key: const ValueKey('customerChatSearch'),
            onChanged: (value) => setState(() => _query = value.trim()),
            decoration: InputDecoration(
              hintText: lt(
                'Suhbatlarni qidirish',
                'Search chats',
                'Поиск по чатам',
              ),
              prefixIcon: const Icon(Icons.search_rounded, color: listingGold),
              filled: true,
              fillColor: listingSurface,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(22),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          const SizedBox(height: 22),
          cText(
            lt(
              'Suhbatlar · ${visible.length}',
              'Chats · ${visible.length}',
              'Чаты · ${visible.length}',
            ),
            bold: true,
            size: 17,
          ),
          const SizedBox(height: 12),
          if (visible.isEmpty)
            cCard(
              Column(
                children: [
                  const Icon(
                    Icons.search_off_rounded,
                    size: 42,
                    color: listingGold,
                  ),
                  const SizedBox(height: 12),
                  cText(
                    lt('Suhbat topilmadi', 'No chats found', 'Чаты не найдены'),
                    bold: true,
                  ),
                  cText(
                    lt(
                      'Enaganing ismi bilan qidirib ko‘ring.',
                      'Try searching by the sitter’s name.',
                      'Попробуйте поискать по имени няни.',
                    ),
                    size: 13,
                  ),
                ],
              ),
            ),
          for (final thread in visible)
            Builder(
              builder: (context) {
                final sitter = CJson.from(thread['sitter'] as Map);
                final messages = thread['messages'] as List<CJson>;
                final last = messages.isEmpty ? null : messages.last;
                return cCard(
                  Row(
                    key: ValueKey(
                      'customerThread-${thread['booking'] ?? sitter['id']}',
                    ),
                    children: [
                      ClipOval(
                        child: SitterPortrait(index: sitter['photo'], size: 54),
                      ),
                      const SizedBox(width: 13),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              sitter['name'],
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF4B2C1C),
                                fontSize: 16,
                              ),
                            ),
                            const SizedBox(height: 5),
                            Text(
                              last == null
                                  ? lt(
                                      'Suhbatni boshlash',
                                      'Start the chat',
                                      'Начать чат',
                                    )
                                  : '${last['mine'] == true ? lt('Siz: ', 'You: ', 'Вы: ') : ''}${last['image'] != null ? lt('Rasm', 'Photo', 'Фото') : last['text']}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Color(0xFF8C7965),
                                fontSize: 13,
                              ),
                            ),
                            const SizedBox(height: 7),
                            cText(
                              [
                                ct(_chatService(sitter)),
                                if (thread['about'] != null) thread['about'],
                              ].join(' · '),
                              size: 11,
                              color: listingGold,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Column(
                        children: [
                          if (last != null)
                            cText(_chatTime(last['time']), size: 10),
                          const SizedBox(height: 8),
                          const Icon(
                            Icons.chevron_right_rounded,
                            size: 20,
                            color: listingGold,
                          ),
                        ],
                      ),
                    ],
                  ),
                  onTap: () => cPush(
                    context,
                    CustomerChatPage(
                      store: widget.store,
                      sitter: sitter,
                      booking: thread['booking'] as String?,
                    ),
                  ),
                );
              },
            ),
        ],
      );
    },
  );
}

String _chatService(CJson sitter) {
  final service = sitter['service'];
  return service is int && service >= 0 && service < customerServices.length
      ? customerServices[service]
      : lt(
          'Enaga profili mavjud emas',
          'Sitter profile is unavailable',
          'Профиль няни недоступен',
        );
}

String _chatTime(String? value) {
  final time = DateTime.tryParse(value ?? '')?.toLocal();
  if (time == null) return '';
  return '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';
}

class CustomerChatPage extends StatefulWidget {
  const CustomerChatPage({
    super.key,
    required this.store,
    required this.sitter,
    this.booking,
  });
  final CustomerStore store;
  final CJson sitter;

  /// The order this chat belongs to; null for an operator contact.
  final String? booking;
  @override
  State<CustomerChatPage> createState() => _CustomerChatPageState();
}

class _CustomerChatPageState extends State<CustomerChatPage> {
  final _text = TextEditingController();
  final _scroll = ScrollController();
  bool _sending = false;
  int _shown = 0;
  bool get _open => widget.booking == null
      ? !'${widget.sitter['id']}'.contains('.')
      : widget.store.chatOpen(widget.booking!);

  /// The order is finished or cancelled: its chat can only be read.
  bool get _ended =>
      widget.booking != null &&
      !_open &&
      widget.store
          .list('bookings')
          .any((b) => b['id'] == widget.booking && b['status'] != 'pending');
  List<CJson> get _messages => widget.store.thread(
    booking: widget.booking,
    sitter: widget.sitter['id'] as String?,
  );

  /// Keeps the newest message in view when one arrives or is sent.
  void _follow(int count) {
    if (count == _shown) return;
    _shown = count;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) _scroll.jumpTo(_scroll.position.maxScrollExtent);
    });
  }

  Future<void> _send() async {
    if (_sending || !_open || _text.text.trim().isEmpty) {
      return;
    }
    final message = _text.text;
    setState(() => _sending = true);
    try {
      await widget.store.send(
        widget.booking == null ? widget.sitter['id'] as String? : null,
        message,
        booking: widget.booking,
      );
      if (mounted) {
        _text.clear();
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (_scroll.hasClients) {
            _scroll.animateTo(
              _scroll.position.maxScrollExtent,
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeOut,
            );
          }
        });
      }
    } catch (e) {
      if (mounted) {
        cNotice(
          context,
          e is CustomerApiException
              ? e.message
              : lt(
                  'Xabar saqlanmadi.',
                  'The message was not saved.',
                  'Сообщение не сохранено.',
                ),
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _attach() async {
    if (_sending) return;
    setState(() => _sending = true);
    try {
      final picked = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1000,
        imageQuality: 75,
      );
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      await widget.store.saveItem('messages', {
        'id': DateTime.now().microsecondsSinceEpoch.toString(),
        if (widget.booking == null) 'sitter': widget.sitter['id'],
        'booking': ?widget.booking,
        'mine': true,
        'text': '',
        'image': base64Encode(bytes),
        'time': DateTime.now().toIso8601String(),
      });
    } catch (_) {
      if (mounted) {
        cNotice(
          context,
          lt(
            'Rasm yuborilmadi.',
            'The photo was not sent.',
            'Фото не отправлено.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  void dispose() {
    _text.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.store,
    builder: (context, _) {
      _follow(_messages.length);
      return _page(context);
    },
  );

  Widget _page(BuildContext context) => MomiqScaffold(
    backgroundColor: listingBackground,
    appBar: AppBar(
      backgroundColor: listingBackground,
      title: Row(
        children: [
          SitterPortrait(index: widget.sitter['photo'], size: 36),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                cText(widget.sitter['name'], bold: true, size: 16),
                cText(
                  _chatService(widget.sitter),
                  size: 11,
                  color: listingGold,
                ),
              ],
            ),
          ),
        ],
      ),
    ),
    body: SafeArea(
      child: Column(
        children: [
          if (widget.store.syncError != null)
            MaterialBanner(
              content: Text(widget.store.syncError!),
              actions: [
                TextButton(
                  onPressed: widget.store.refreshRemote,
                  child: Text(lt('Qayta urinish', 'Retry', 'Повторить')),
                ),
              ],
            ),
          Padding(
            padding: const EdgeInsets.all(10),
            key: const ValueKey('customerChatState'),
            child: cText(
              _open
                  ? lt(
                      'Enaga bilan suhbat',
                      'Chat with the sitter',
                      'Чат с няней',
                    )
                  : _ended
                  ? chatEndedText()
                  : chatClosedText(),
              size: 11,
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              color: listingGold,
              onRefresh: () => widget.store.refreshRemote(orders: true),
              child: ListView(
                controller: _scroll,
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(16),
                children: [
                  if (_messages.isEmpty && !_ended)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 40),
                      child: cCard(
                        Column(
                          children: [
                            Image.asset(
                              'assets/images/service_cat.png',
                              height: 100,
                            ),
                            const SizedBox(height: 16),
                            cText(
                              lt(
                                'Suhbatni boshlang',
                                'Start the chat',
                                'Начните чат',
                              ),
                              size: 22,
                              bold: true,
                            ),
                            const SizedBox(height: 8),
                            cText(
                              lt(
                                'Hayvoningiz va parvarish tafsilotlarini enaga bilan kelishib oling.',
                                'Agree on your pet and the care details with the sitter.',
                                'Обсудите с няней питомца и детали ухода.',
                              ),
                              size: 14,
                            ),
                          ],
                        ),
                      ),
                    ),
                  for (final m in _messages)
                    Align(
                      alignment: m['mine'] == true
                          ? Alignment.centerRight
                          : Alignment.centerLeft,
                      child: Container(
                        constraints: BoxConstraints(
                          maxWidth: MediaQuery.sizeOf(context).width * .78,
                        ),
                        margin: const EdgeInsets.only(bottom: 12),
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: m['mine'] == true
                              ? const Color(0xFFF1D28E)
                              : listingSurface,
                          borderRadius: BorderRadius.only(
                            topLeft: const Radius.circular(20),
                            topRight: const Radius.circular(20),
                            bottomLeft: Radius.circular(
                              m['mine'] == true ? 20 : 5,
                            ),
                            bottomRight: Radius.circular(
                              m['mine'] == true ? 5 : 20,
                            ),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (m['image'] != null)
                              GestureDetector(
                                onTap: () => showDialog<void>(
                                  context: context,
                                  builder: (context) => Dialog(
                                    child: InteractiveViewer(
                                      child: Image.memory(
                                        photoBytes(m['image']),
                                      ),
                                    ),
                                  ),
                                ),
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(12),
                                  child: Image.memory(
                                    photoBytes(m['image']),
                                    width: 220,
                                  ),
                                ),
                              ),
                            if (m['text'] != '') cText(m['text']),
                            const SizedBox(height: 5),
                            cText(_chatTime(m['time']), size: 10),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          // An ended chat is read-only: there is nothing to type into.
          if (!_ended)
            Container(
              margin: const EdgeInsets.fromLTRB(12, 6, 12, 10),
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: listingSurface,
                borderRadius: BorderRadius.circular(28),
                border: Border.all(color: listingBorder),
              ),
              child: Row(
                children: [
                  IconButton(
                    onPressed: _sending || !_open ? null : _attach,
                    tooltip: lt(
                      'Rasm yuborish',
                      'Send photo',
                      'Отправить фото',
                    ),
                    icon: const Icon(
                      Icons.add_photo_alternate_outlined,
                      color: listingGold,
                    ),
                  ),
                  Expanded(
                    child: TextField(
                      key: const ValueKey('customerChatInput'),
                      controller: _text,
                      enabled: _open,
                      minLines: 1,
                      maxLines: 4,
                      decoration: InputDecoration(
                        hintText: lt(
                          'Xabar yozing...',
                          'Write a message...',
                          'Напишите сообщение...',
                        ),
                        border: InputBorder.none,
                      ),
                    ),
                  ),
                  IconButton.filled(
                    onPressed: _sending || !_open ? null : _send,
                    style: IconButton.styleFrom(backgroundColor: listingGold),
                    icon: ButtonProgress(
                      loading: _sending,
                      child: const Icon(Icons.send_outlined),
                    ),
                    key: const ValueKey('customerChatSend'),
                  ),
                ],
              ),
            ),
        ],
      ),
    ),
  );
}
