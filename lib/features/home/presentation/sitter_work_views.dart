import 'package:momiq_app/core/widgets/photo_bytes.dart';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:momiq_app/core/widgets/button_progress.dart';
import 'package:momiq_app/core/widgets/momiq_scaffold.dart';

import '../../customer/data/customer_api.dart';
import '../../customer/presentation/customer_passport_photo.dart';
import '../../customer/presentation/customer_widgets.dart';
import '../data/sitter_work_store.dart';

String sitterBookingStatus(String status) => switch (status) {
  'active' => lt('Parvarishda', 'In care', 'На передержке'),
  'completed' => lt('Tugatilgan', 'Completed', 'Завершён'),
  'cancelled' => lt('Bekor qilingan', 'Cancelled', 'Отменён'),
  _ => lt('Yangi so‘rov', 'New request', 'Новая заявка'),
};

String sitterClientName(CJson booking) {
  final c = booking['customer'] as Map? ?? {};
  final name = '${c['first'] ?? ''} ${c['last'] ?? ''}'.trim();
  return name.isEmpty ? lt('Mijoz', 'Client', 'Клиент') : name;
}

/// Service of a listing id such as `<user>.homeVisit`.
String listingService(String listing) {
  final i = [
    'boarding',
    'homeVisit',
    'personal',
  ].indexOf(listing.split('.').last);
  return i < 0 ? '' : ct(customerServices[i]);
}

Future<void> _run(BuildContext context, Future<void> Function() task) async {
  try {
    await task();
  } catch (e) {
    if (context.mounted) {
      cNotice(
        context,
        e is CustomerApiException
            ? e.message
            : lt(
                'Amal bajarilmadi. Qayta urinib ko‘ring.',
                'Action failed. Please retry.',
                'Не удалось выполнить. Повторите.',
              ),
      );
    }
  }
}

Future<bool> _confirm(BuildContext context, String question) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: listingSurface,
        content: Text(question),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(lt('Yo‘q', 'No', 'Нет')),
          ),
          TextButton(
            key: const ValueKey('confirmYes'),
            onPressed: () => Navigator.pop(context, true),
            child: Text(lt('Ha', 'Yes', 'Да')),
          ),
        ],
      ),
    ) ??
    false;

/// Accept / reject for a request, finish for an order in care.
class SitterOrderActions extends StatefulWidget {
  const SitterOrderActions({
    super.key,
    required this.store,
    required this.booking,
  });
  final SitterWorkStore store;
  final CJson booking;
  @override
  State<SitterOrderActions> createState() => _SitterOrderActionsState();
}

class _SitterOrderActionsState extends State<SitterOrderActions> {
  String? _doing;
  Future<void> _act(String action, [String? question]) async {
    if (_doing != null) return;
    if (question != null && !await _confirm(context, question)) return;
    if (!mounted) return;
    setState(() => _doing = action);
    await _run(context, () => widget.store.act(widget.booking['id'], action));
    if (mounted) setState(() => _doing = null);
  }

  @override
  Widget build(BuildContext context) {
    final id = widget.booking['id'];
    return switch (widget.booking['status']) {
      'pending' => Row(
        children: [
          Expanded(
            child: cButton(
              lt('Rad etish', 'Decline', 'Отклонить'),
              _doing == null
                  ? () => _act(
                      'reject',
                      lt(
                        'So‘rovni rad etasizmi?',
                        'Decline this request?',
                        'Отклонить заявку?',
                      ),
                    )
                  : null,
              secondary: true,
              loading: _doing == 'reject',
              id: 'rejectOrder-$id',
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: cButton(
              lt('Qabul qilish', 'Accept', 'Принять'),
              _doing == null ? () => _act('accept') : null,
              loading: _doing == 'accept',
              id: 'acceptOrder-$id',
            ),
          ),
        ],
      ),
      'active' => cButton(
        lt('Parvarishni tugatish', 'Finish care', 'Завершить уход'),
        _doing == null
            ? () => _act(
                'complete',
                lt(
                  'Parvarish tugadimi? Mijoz baho qoldira oladi.',
                  'Is the care finished? The client will be able to rate it.',
                  'Уход завершён? Клиент сможет оставить оценку.',
                ),
              )
            : null,
        loading: _doing == 'complete',
        id: 'completeOrder-$id',
      ),
      _ => const SizedBox.shrink(),
    };
  }
}

class SitterOrderCard extends StatelessWidget {
  const SitterOrderCard({
    super.key,
    required this.store,
    required this.booking,
  });
  final SitterWorkStore store;
  final CJson booking;
  @override
  Widget build(BuildContext context) => cCard(
    Column(
      key: ValueKey('sitterOrder-${booking['id']}'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            CustomerPetArt(pet: CJson.from(booking['pet'] as Map), size: 70),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  cText(bookingPetNames(booking), size: 20, bold: true),
                  cText(
                    sitterBookingStatus(booking['status']),
                    color: listingGold,
                    size: 13,
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right),
          ],
        ),
        cRow(Icons.person_outline, sitterClientName(booking)),
        cRow(Icons.home_outlined, ct(customerServices[booking['service']])),
        cRow(
          Icons.calendar_today_outlined,
          '${shortDate(booking['from'])} — ${shortDate(booking['to'])}',
        ),
        cText('${priceText(bookingTotal(booking))} so‘m', size: 18, bold: true),
        SitterOrderActions(store: store, booking: booking),
      ],
    ),
    onTap: () =>
        cPush(context, SitterOrderDetail(store: store, id: booking['id'])),
  );
}

/// The Bookings tab: new requests, orders in care and history.
class SitterOrdersView extends StatefulWidget {
  const SitterOrdersView({super.key, required this.store});
  final SitterWorkStore store;
  @override
  State<SitterOrdersView> createState() => _SitterOrdersViewState();
}

class _SitterOrdersViewState extends State<SitterOrdersView> {
  int _tab = 0;
  static bool _in(CJson b, int tab) => tab == 0
      ? b['status'] == 'pending'
      : tab == 1
      ? b['status'] == 'active'
      : ['completed', 'cancelled'].contains(b['status']);
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.store,
    builder: (context, _) {
      final all = widget.store.bookings;
      final shown = all.where((b) => _in(b, _tab)).toList();
      final labels = [
        lt('Yangi', 'New', 'Новые'),
        lt('Faol', 'Active', 'Активные'),
        lt('Tarix', 'History', 'История'),
      ];
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              for (var i = 0; i < 3; i++)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    child: ChoiceChip(
                      key: ValueKey('sitterOrderTab-$i'),
                      label: Text(
                        '${labels[i]} ${all.where((b) => _in(b, i)).length}',
                        style: const TextStyle(fontSize: 11),
                      ),
                      selected: _tab == i,
                      onSelected: (_) => setState(() => _tab = i),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 16),
          if (shown.isEmpty)
            MomiqEmptyState(
              key: ValueKey('emptySitterOrders-$_tab'),
              art: 'empty_orders',
              title: [
                lt('Yangi so‘rov yo‘q', 'No new requests', 'Новых заявок нет'),
                lt(
                  'Faol buyurtma yo‘q',
                  'No active bookings',
                  'Нет активных заказов',
                ),
                lt('Tarix hozircha bo‘sh', 'No history yet', 'История пуста'),
              ][_tab],
              message: [
                lt(
                  'Mijoz so‘rov yuborishi bilan u shu yerda ko‘rinadi.',
                  'A request appears here as soon as a client sends it.',
                  'Заявка появится здесь, как только клиент её отправит.',
                ),
                lt(
                  'Qabul qilgan buyurtmalaringiz shu yerda turadi.',
                  'Bookings you accept are kept here.',
                  'Здесь находятся принятые вами заказы.',
                ),
                lt(
                  'Tugagan va bekor qilingan buyurtmalar shu yerda saqlanadi.',
                  'Completed and cancelled bookings are kept here.',
                  'Здесь хранятся завершённые и отменённые заказы.',
                ),
              ][_tab],
            ),
          for (final b in shown)
            SitterOrderCard(store: widget.store, booking: b),
        ],
      );
    },
  );
}

class SitterOrderDetail extends StatelessWidget {
  const SitterOrderDetail({super.key, required this.store, required this.id});
  final SitterWorkStore store;
  final String id;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, _) {
      final found = store.bookings.where((b) => b['id'] == id);
      if (found.isEmpty) {
        return const CustomerPage(title: 'Buyurtma tafsilotlari', children: []);
      }
      final b = found.first;
      final client = b['customer'] as Map? ?? {};
      final review = b['review'] as Map?;
      return CustomerPage(
        title: 'Buyurtma tafsilotlari',
        children: [
          cText(id, size: 12),
          const SizedBox(height: 8),
          cCard(
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                cText(
                  sitterBookingStatus(b['status']),
                  bold: true,
                  color: listingGold,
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
                if (b['status'] == 'cancelled')
                  cRow(
                    Icons.info_outline,
                    '${b['cancelReason'] ?? sitterBookingStatus('cancelled')}',
                  ),
              ],
            ),
          ),
          cCard(
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                cText(lt('Mijoz', 'Client', 'Клиент'), bold: true, size: 17),
                Row(
                  children: [
                    ClipOval(
                      child: SitterPortrait(index: client['photo'], size: 48),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          cText(sitterClientName(b), bold: true),
                          if ('${client['phone'] ?? ''}'.isNotEmpty)
                            SelectableText('+${client['phone']}'),
                        ],
                      ),
                    ),
                  ],
                ),
                if (store.canChat(b['customerId'], b['sitter']))
                  cButton(
                    lt('Mijozga yozish', 'Message client', 'Написать клиенту'),
                    () => cPush(
                      context,
                      SitterChatPage(
                        store: store,
                        customer: b['customerId'],
                        listing: b['sitter'],
                        name: sitterClientName(b),
                      ),
                    ),
                    secondary: true,
                    icon: Icons.chat_bubble_outline,
                    id: 'messageClient',
                  )
                else if (b['status'] == 'pending')
                  cRow(
                    Icons.lock_clock_outlined,
                    lt(
                      'Chat so‘rovni qabul qilganingizdan keyin ochiladi.',
                      'The chat opens after you accept the request.',
                      'Чат откроется после того, как вы примете заявку.',
                    ),
                  ),
              ],
            ),
          ),
          for (final pet in bookingPets(b))
            cCard(
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      CustomerPetArt(pet: pet, size: 70),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            cText(customerPetName(pet), size: 19, bold: true),
                            cText(customerPetDescription(pet), size: 13),
                          ],
                        ),
                      ),
                    ],
                  ),
                  if ('${pet['notes'] ?? ''}'.isNotEmpty)
                    cRow(Icons.notes_outlined, '${pet['notes']}'),
                  if (b['petPassports']?[pet['id']] != null) ...[
                    const SizedBox(height: 10),
                    cText('Hayvon pasporti', bold: true, size: 13),
                    const SizedBox(height: 8),
                    CustomerPassportPhoto(photo: b['petPassports'][pet['id']]),
                  ],
                ],
              ),
            ),
          cCard(
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                cText(
                  '${priceText(b['price'])} so‘m × ${bookingPets(b).length} hayvon / kun',
                ),
                const SizedBox(height: 8),
                cText(
                  'Jami ${priceText(bookingTotal(b))} so‘m',
                  size: 22,
                  bold: true,
                ),
                cText(
                  lt(
                    'To‘lov ilova orqali olinmaydi — mijoz bilan o‘zingiz kelishasiz.',
                    'The app takes no payment — settle it with the client directly.',
                    'Оплата через приложение не проходит — договоритесь с клиентом.',
                  ),
                  size: 12,
                ),
              ],
            ),
          ),
          if (review != null)
            cCard(
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  cText(
                    lt('Mijoz bahosi', 'Client rating', 'Оценка клиента'),
                    bold: true,
                  ),
                  SitterStars(stars: review['stars'] as int? ?? 0),
                  if ('${review['text'] ?? ''}'.isNotEmpty)
                    cText('${review['text']}'),
                ],
              ),
            ),
          SitterOrderActions(store: store, booking: b),
        ],
      );
    },
  );
}

class SitterStars extends StatelessWidget {
  const SitterStars({super.key, required this.stars});
  final int stars;
  @override
  Widget build(BuildContext context) => Semantics(
    label: '$stars / 5',
    child: Row(
      children: [
        for (var i = 1; i <= 5; i++)
          Icon(
            i <= stars ? Icons.star_rounded : Icons.star_outline_rounded,
            size: 20,
            color: listingGold,
          ),
      ],
    ),
  );
}

String _clock(Object? value) {
  final time = DateTime.tryParse('${value ?? ''}')?.toLocal();
  if (time == null) return '';
  return '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';
}

/// The Chats tab: one row per client and listing.
class SitterChatsView extends StatelessWidget {
  const SitterChatsView({super.key, required this.store});
  final SitterWorkStore store;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, _) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final last in store.threads)
          cCard(
            Row(
              key: ValueKey('sitterThread-${last['customer']}'),
              children: [
                ClipOval(
                  child: SitterPortrait(
                    index: store.customers[last['customer']]?['photo'],
                    size: 52,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      cText(
                        store.customerName(last['customer']),
                        bold: true,
                        size: 16,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        last['id'] == null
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
                      const SizedBox(height: 6),
                      cText(
                        listingService(last['sitter']),
                        size: 11,
                        color: listingGold,
                      ),
                    ],
                  ),
                ),
                cText(_clock(last['time']), size: 10),
              ],
            ),
            onTap: () => cPush(
              context,
              SitterChatPage(
                store: store,
                customer: last['customer'],
                listing: last['sitter'],
                name: store.customerName(last['customer']),
              ),
            ),
          ),
      ],
    ),
  );
}

class SitterChatPage extends StatefulWidget {
  const SitterChatPage({
    super.key,
    required this.store,
    required this.customer,
    required this.listing,
    required this.name,
  });
  final SitterWorkStore store;
  final String customer, listing, name;
  @override
  State<SitterChatPage> createState() => _SitterChatPageState();
}

class _SitterChatPageState extends State<SitterChatPage> {
  final _text = TextEditingController();
  final _scroll = ScrollController();
  bool _sending = false;
  int _shown = 0;
  bool get _open => widget.store.canChat(widget.customer, widget.listing);
  bool get _blocked =>
      !_open || widget.store.customers[widget.customer]?['blocked'] == true;

  /// Keeps the newest message in view when one arrives or is sent.
  void _follow(int count) {
    if (count == _shown) return;
    _shown = count;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) _scroll.jumpTo(_scroll.position.maxScrollExtent);
    });
  }

  Future<void> _post({String text = '', String? image}) async {
    setState(() => _sending = true);
    try {
      await widget.store.send(
        widget.customer,
        widget.listing,
        text: text,
        image: image,
      );
      if (!mounted) return;
      if (image == null) _text.clear();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scroll.hasClients) {
          _scroll.jumpTo(_scroll.position.maxScrollExtent);
        }
      });
    } catch (e) {
      if (mounted) {
        cNotice(
          context,
          e is CustomerApiException
              ? e.message
              : lt(
                  'Xabar yuborilmadi.',
                  'Message not sent.',
                  'Сообщение не отправлено.',
                ),
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _attach() async {
    if (_sending) return;
    try {
      final picked = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1000,
        imageQuality: 75,
      );
      if (picked == null || !mounted) return;
      await _post(image: base64Encode(await picked.readAsBytes()));
    } catch (_) {
      if (mounted) {
        cNotice(
          context,
          lt('Rasm yuborilmadi.', 'Photo not sent.', 'Фото не отправлено.'),
        );
      }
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
      final messages = widget.store.thread(widget.customer, widget.listing);
      _follow(messages.length);
      return MomiqScaffold(
        backgroundColor: listingBackground,
        appBar: AppBar(
          backgroundColor: listingBackground,
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              cText(widget.name, bold: true, size: 16),
              cText(
                listingService(widget.listing),
                size: 11,
                color: listingGold,
              ),
            ],
          ),
        ),
        body: SafeArea(
          child: Column(
            children: [
              if (!_open)
                Padding(
                  padding: const EdgeInsets.all(10),
                  child: cText(
                    lt(
                      'Chat buyurtma qabul qilingach ochiladi.',
                      'The chat opens once the booking is accepted.',
                      'Чат откроется после принятия заказа.',
                    ),
                    size: 11,
                  ),
                ),
              Expanded(
                child: RefreshIndicator(
                  color: listingGold,
                  onRefresh: () => widget.store.refresh(orders: true),
                  child: ListView(
                    controller: _scroll,
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(16),
                    children: [
                      if (messages.isEmpty)
                        MomiqEmptyState(
                          art: 'empty_chat',
                          title: lt(
                            'Suhbatni boshlang',
                            'Start the conversation',
                            'Начните разговор',
                          ),
                          message: lt(
                            'Parvarish tafsilotlarini mijoz bilan kelishib oling.',
                            'Agree on the care details with the client.',
                            'Обсудите с клиентом детали ухода.',
                          ),
                        ),
                      for (final m in messages)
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
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (m['image'] != null)
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(12),
                                    child: Image.memory(
                                      photoBytes(m['image']),
                                      width: 220,
                                      errorBuilder: (_, _, _) => const Icon(
                                        Icons.broken_image_outlined,
                                      ),
                                    ),
                                  ),
                                if ('${m['text'] ?? ''}'.isNotEmpty)
                                  cText('${m['text']}'),
                                const SizedBox(height: 5),
                                cText(_clock(m['time']), size: 10),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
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
                      onPressed: _sending || _blocked ? null : _attach,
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
                        key: const ValueKey('sitterChatInput'),
                        controller: _text,
                        enabled: !_blocked,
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
                      key: const ValueKey('sitterChatSend'),
                      onPressed: _sending || _blocked
                          ? null
                          : () {
                              final text = _text.text.trim();
                              if (text.isNotEmpty) _post(text: text);
                            },
                      style: IconButton.styleFrom(backgroundColor: listingGold),
                      icon: ButtonProgress(
                        loading: _sending,
                        child: const Icon(Icons.send_outlined),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}
