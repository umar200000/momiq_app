import '../../customer/presentation/order_contact.dart';
import '../../customer/presentation/location_prompt.dart';
import 'package:momiq_app/core/widgets/photo_bytes.dart';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:momiq_app/core/widgets/button_progress.dart';
import 'package:momiq_app/core/widgets/momiq_scaffold.dart';
import 'package:momiq_app/core/widgets/swipe_to_confirm.dart';

import '../../customer/data/customer_api.dart';
import '../../customer/presentation/booking_steps.dart';
import '../../customer/presentation/cancel_reason_page.dart';
import '../../customer/presentation/order_support.dart';
import '../../customer/presentation/customer_passport_photo.dart';
import '../../customer/presentation/customer_widgets.dart';
import '../data/sitter_work_store.dart';

String sitterBookingStatus(String status) => switch (status) {
  'accepted' => lt('Qabul qilingan', 'Accepted', 'Принят'),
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

/// Tells apart several chats with one client: the service and the pets.
String sitterChatTitle(SitterWorkStore store, String booking) {
  for (final b in store.bookings) {
    if (b['id'] == booking) {
      return '${ct(customerServices[b['service']])} · ${bookingPetNames(b)}';
    }
  }
  return '';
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

/// Accept / reject for a request; for an accepted order, taking the pet and
/// handing it back. Those two are confirmed with photos on the order's page,
/// so a card only leads there.
class SitterOrderActions extends StatefulWidget {
  const SitterOrderActions({
    super.key,
    required this.store,
    required this.booking,
    this.detail = false,
  });
  final SitterWorkStore store;
  final CJson booking;
  final bool detail;
  @override
  State<SitterOrderActions> createState() => _SitterOrderActionsState();
}

class _SitterOrderActionsState extends State<SitterOrderActions> {
  String? _doing;

  /// Declining a request and cancelling an accepted order both need a reason.
  Future<void> _act(String action, {String? reason}) async {
    if (_doing != null) return;
    if (action != 'accept' && reason == null) {
      reason = await cPush<String>(
        context,
        CancelReasonPage(sitter: true, reject: action == 'reject'),
      );
      if (reason == null || !mounted) return;
    }
    setState(() => _doing = action);
    await _run(
      context,
      () => widget.store.act(widget.booking['id'], action, reason: reason),
    );
    if (mounted) setState(() => _doing = null);
  }

  /// Cancelling lives on the support page, which pops with the reason.
  Future<void> _support() async {
    final status = '${widget.booking['status']}';
    final reason = await cPush<String>(
      context,
      OrderSupportPage(
        booking: widget.booking['id'],
        status: status,
        sitter: true,
      ),
    );
    if (reason == null || !mounted) return;
    await _act(status == 'pending' ? 'reject' : 'cancel', reason: reason);
  }

  @override
  Widget build(BuildContext context) {
    final actions = _actions(context);
    if (!widget.detail) return actions;
    return Column(
      children: [
        actions,
        orderSupportButton(
          _doing == null ? _support : null,
          loading: _doing == 'cancel',
        ),
      ],
    );
  }

  Widget _requestNote(String id, IconData icon, String text) => Padding(
    key: ValueKey(id),
    padding: const EdgeInsets.only(top: 6, bottom: 2),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: const Color(0xFFA34C37)),
        const SizedBox(width: 8),
        Expanded(
          child: Text(text, style: const TextStyle(fontSize: 13, height: 1.3)),
        ),
      ],
    ),
  );

  Widget _actions(BuildContext context) {
    final id = widget.booking['id'];
    final fits = widget.booking['fits'] != false;
    final rivals = widget.booking['rivals'] is int
        ? widget.booking['rivals'] as int
        : 0;
    return switch (widget.booking['status']) {
      'pending' => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // The place went to another order, or the day is closed.
          if (!fits)
            _requestNote(
              'requestFull-$id',
              Icons.event_busy,
              lt(
                'Bu sanalarda joyingiz to‘lgan yoki kun yopilgan — bu so‘rovni qabul qilib bo‘lmaydi.',
                'Your places are taken or the day is closed for these dates — this request cannot be accepted.',
                'На эти даты мест нет или день закрыт — эту заявку принять нельзя.',
              ),
            )
          else if (rivals > 0)
            _requestNote(
              'requestRivals-$id',
              Icons.info_outline,
              lt(
                'Bu so‘rov boshqa $rivals ta so‘rov bilan bir xil kunlarga tushgan. Faqat birini qabul qila olasiz — qabul qilsangiz, sig‘maydigan qolganlari avtomatik rad etiladi.',
                'This request is for the same days as $rivals other request(s). Only one can be accepted — accepting it declines the others that no longer fit.',
                'Эта заявка на те же дни, что и другие ($rivals). Принять можно только одну — остальные, которые не поместятся, будут отклонены автоматически.',
              ),
            ),
          Row(
            children: [
              Expanded(
                child: cButton(
                  lt('Rad etish', 'Decline', 'Отклонить'),
                  _doing == null ? () => _act('reject') : null,
                  secondary: true,
                  loading: _doing == 'reject',
                  id: 'rejectOrder-$id',
                ),
              ),
              if (fits) ...[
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
            ],
          ),
        ],
      ),
      'accepted' || 'active' =>
        widget.detail
            ? SitterStepPanel(
                key: ValueKey('step-${widget.booking['status']}'),
                store: widget.store,
                booking: widget.booking,
              )
            : _handoverWaits(widget.booking)
            ? Padding(
                key: ValueKey('handoverDay-$id'),
                padding: const EdgeInsets.only(top: 6),
                child: cRow(Icons.event_outlined, _handoverDay(widget.booking)),
              )
            : cButton(
                _stepTitle(widget.booking),
                () => cPush(
                  context,
                  SitterOrderDetail(store: widget.store, id: id),
                ),
                icon: _stepIcon(widget.booking),
                color: bookingStageColor(widget.booking['status']),
                id: 'openStep-$id',
              ),
      _ => const SizedBox.shrink(),
    };
  }
}

bool _visit(CJson booking) => booking['service'] == 1;

/// The pet is in care and its last day has not come: it cannot be handed
/// back yet, only through support.
bool _handoverWaits(CJson booking) =>
    booking['status'] == 'active' &&
    calendarDate(
      DateTime.parse(booking['to']),
    ).isAfter(calendarDate(DateTime.now()));

String _handoverDay(CJson booking) => lt(
  'Topshirish kuni: ${shortDate(booking['to'])}',
  'Handover day: ${shortDate(booking['to'])}',
  'День возврата: ${shortDate(booking['to'])}',
);

/// An arrow into the home for taking the pet, out of it for handing it back.
IconData _stepIcon(CJson booking) => booking['status'] == 'accepted'
    ? Icons.login_rounded
    : Icons.logout_rounded;

String _stepTitle(CJson booking) => booking['status'] == 'accepted'
    ? _visit(booking)
          ? lt('Parvarishni boshlash', 'Start the care', 'Начать уход')
          : lt('Hayvonni qabul qilish', 'Take the pet', 'Принять питомца')
    : _visit(booking)
    ? lt('Parvarishni tugatish', 'Finish the care', 'Завершить уход')
    : lt('Hayvonni topshirish', 'Hand the pet back', 'Вернуть питомца');

/// The sitter photographs the pet and swipes to confirm taking it, and later
/// handing it back. Both moments are stored with their time and photos.
class SitterStepPanel extends StatefulWidget {
  const SitterStepPanel({
    super.key,
    required this.store,
    required this.booking,
  });
  final SitterWorkStore store;
  final CJson booking;
  static const maxPhotos = 5;

  /// Replaces the camera and the gallery in widget tests.
  @visibleForTesting
  static Future<String?> Function(ImageSource source)? pickOverride;
  @override
  State<SitterStepPanel> createState() => _SitterStepPanelState();
}

class _SitterStepPanelState extends State<SitterStepPanel> {
  final _photos = <String>[];
  bool _busy = false;
  bool get _receive => widget.booking['status'] == 'accepted';

  /// The pet cannot be taken before the first day of the order.
  bool get _early {
    final start = DateTime.tryParse('${widget.booking['from']}');
    return _receive &&
        start != null &&
        calendarDate(start).isAfter(calendarDate(DateTime.now()));
  }

  Future<void> _add(ImageSource source) async {
    if (_busy || _photos.length >= SitterStepPanel.maxPhotos) return;
    try {
      final override = SitterStepPanel.pickOverride;
      String? photo;
      if (override != null) {
        photo = await override(source);
      } else {
        final picked = await ImagePicker().pickImage(
          source: source,
          maxWidth: 1280,
          imageQuality: 75,
        );
        photo = picked == null
            ? null
            : base64Encode(await picked.readAsBytes());
      }
      if (photo != null && mounted) setState(() => _photos.add(photo!));
    } catch (_) {
      if (mounted) {
        cNotice(
          context,
          lt(
            'Rasm olinmadi. Kamera ruxsatini tekshiring.',
            'Could not take the photo. Check the camera permission.',
            'Не удалось сделать фото. Проверьте доступ к камере.',
          ),
        );
      }
    }
  }

  Future<void> _submit() async {
    setState(() => _busy = true);
    await _run(
      context,
      () => widget.store.act(
        widget.booking['id'],
        _receive ? 'receive' : 'handover',
        photos: List.of(_photos),
      ),
    );
    if (mounted) setState(() => _busy = false);
  }

  Widget _tile(String id, IconData icon, String label, ImageSource source) =>
      Semantics(
        button: true,
        label: label,
        child: InkWell(
          key: ValueKey(id),
          onTap: () => _add(source),
          borderRadius: BorderRadius.circular(14),
          child: Container(
            width: 76,
            height: 76,
            decoration: BoxDecoration(
              color: listingSurface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: listingGold),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, color: listingGold),
                const SizedBox(height: 4),
                cText(label, size: 10),
              ],
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final visit = _visit(widget.booking);
    if (_handoverWaits(widget.booking)) {
      return cCard(
        Column(
          key: const ValueKey('handoverWaits'),
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            cText(_handoverDay(widget.booking), bold: true, size: 17),
            const SizedBox(height: 4),
            cText(
              lt(
                'Hayvonni shu kuni rasmga olib topshirasiz. Muddatidan oldin topshirish kerak bo‘lsa, supportga yozing.',
                'On that day you photograph the pet and hand it back. To end earlier, write to support.',
                'В этот день вы сфотографируете питомца и вернёте его. Чтобы завершить раньше, напишите в поддержку.',
              ),
              size: 13,
            ),
          ],
        ),
      );
    }
    final missing = lt(
      'Avval hayvonni rasmga oling.',
      'Take a photo of the pet first.',
      'Сначала сфотографируйте питомца.',
    );
    return cCard(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: bookingStageColor(widget.booking['status']),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  _stepIcon(widget.booking),
                  color: Colors.white,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: cText(
                  _stepTitle(widget.booking),
                  bold: true,
                  size: 17,
                  color: bookingStageColor(widget.booking['status']),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          cText(
            lt(
              'Hayvonni rasmga oling, so‘ng tugmani chapdan o‘ngga suring. Rasm va vaqt saqlanadi.',
              'Photograph the pet, then swipe the button from left to right. The photo and the time are saved.',
              'Сфотографируйте питомца и проведите кнопку слева направо. Фото и время сохранятся.',
            ),
            size: 13,
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (var i = 0; i < _photos.length; i++)
                Stack(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: Image.memory(
                        photoBytes(_photos[i]),
                        key: ValueKey('stepShot-$i'),
                        width: 76,
                        height: 76,
                        fit: BoxFit.cover,
                        gaplessPlayback: true,
                        errorBuilder: (_, _, _) => const SizedBox(
                          width: 76,
                          height: 76,
                          child: Icon(Icons.image_outlined),
                        ),
                      ),
                    ),
                    Positioned(
                      top: 2,
                      right: 2,
                      child: GestureDetector(
                        key: ValueKey('stepShotRemove-$i'),
                        onTap: _busy
                            ? null
                            : () => setState(() => _photos.removeAt(i)),
                        child: const CircleAvatar(
                          radius: 11,
                          backgroundColor: Colors.black54,
                          child: Icon(
                            Icons.close,
                            size: 14,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              if (_photos.length < SitterStepPanel.maxPhotos) ...[
                _tile(
                  'stepCamera',
                  Icons.photo_camera_outlined,
                  lt('Kamera', 'Camera', 'Камера'),
                  ImageSource.camera,
                ),
                _tile(
                  'stepGallery',
                  Icons.photo_library_outlined,
                  lt('Galereya', 'Gallery', 'Галерея'),
                  ImageSource.gallery,
                ),
              ],
            ],
          ),
          const SizedBox(height: 6),
          cText(
            lt(
              '${_photos.length} / ${SitterStepPanel.maxPhotos} ta rasm',
              '${_photos.length} / ${SitterStepPanel.maxPhotos} photos',
              '${_photos.length} / ${SitterStepPanel.maxPhotos} фото',
            ),
            size: 11,
          ),
          if (_early)
            cRow(
              Icons.event_outlined,
              lt(
                'Buyurtma ${shortDate(widget.booking['from'])} kuni boshlanadi. Shu kundan tasdiqlay olasiz.',
                'The booking starts on ${shortDate(widget.booking['from'])}. You can confirm from that day.',
                'Заказ начинается ${shortDate(widget.booking['from'])}. Подтвердить можно с этого дня.',
              ),
            ),
          const SizedBox(height: 10),
          SwipeToConfirm(
            key: const ValueKey('stepSwipe'),
            color: bookingStageColor(widget.booking['status']),
            label: _receive
                ? visit
                      ? lt('Boshladim', 'I have started', 'Я начал(а)')
                      : lt('Qabul qildim', 'I took the pet', 'Питомец у меня')
                : visit
                ? lt('Tugatdim', 'I have finished', 'Я закончил(а)')
                : lt('Topshirdim', 'I handed it back', 'Питомец возвращён'),
            enabled: _photos.isNotEmpty && !_early,
            onConfirmed: _submit,
            onDisabledTap: _early ? null : () => cNotice(context, missing),
          ),
        ],
      ),
    );
  }
}

/// How far the client's home is, for care that happens there; null otherwise.
/// A visiting sitter's trips are counted from their own home (the server does
/// it). A personal sitter may be anywhere, so the distance is from where they
/// are now when location is on, and from their home when it is not.
num? sitterTripKm(SitterWorkStore store, CJson b) {
  final atClient = b['place'] == 'customer' || b['service'] == 1;
  if (!atClient) return null;
  final home = b['address'], here = store.coordinates;
  if (b['service'] == 2 &&
      here != null &&
      home is Map &&
      home['lat'] is num &&
      home['lon'] is num) {
    return kmBetween(here, home['lat'] as num, home['lon'] as num);
  }
  return b['distance'] is num ? b['distance'] as num : null;
}

/// Where the care takes place and, at the client's home, how far that is.
List<Widget> sitterPlaceRows(SitterWorkStore store, CJson b) {
  final km = sitterTripKm(store, b);
  return [
    if (b['service'] == 2)
      cRow(
        Icons.place_outlined,
        b['place'] == 'customer'
            ? lt('Mijozning uyida', 'At the client’s home', 'Дома у клиента')
            : lt('Sizning uyingizda', 'At your home', 'У вас дома'),
      ),
    if (km != null)
      cRow(
        Icons.near_me_outlined,
        lt(
          'Mijoz uyigacha ${kmText(km)}',
          '${kmText(km)} to the client’s home',
          'До дома клиента ${kmText(km)}',
        ),
      ),
  ];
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
                  bookingStatusChip(
                    sitterBookingStatus(booking['status']),
                    booking['status'],
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right),
          ],
        ),
        cRow(Icons.person_outline, sitterClientName(booking)),
        cRow(Icons.home_outlined, ct(customerServices[booking['service']])),
        ...sitterPlaceRows(store, booking),
        cRow(
          Icons.calendar_today_outlined,
          '${shortDate(booking['from'])} — ${shortDate(booking['to'])}',
        ),
        cText(
          lt(
            '${priceText(bookingTotal(booking))} so‘m',
            '${priceText(bookingTotal(booking))} UZS',
            '${priceText(bookingTotal(booking))} сум',
          ),
          size: 18,
          bold: true,
        ),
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
      ? ['accepted', 'active'].contains(b['status'])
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
                bookingStatusChip(
                  sitterBookingStatus(b['status']),
                  b['status'],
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
                ...sitterPlaceRows(store, b),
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
                        children: [cText(sitterClientName(b), bold: true)],
                      ),
                    ),
                  ],
                ),
                // The number comes only while the order is under way.
                if ('${client['phone'] ?? ''}'.isNotEmpty)
                  OrderPhone(phone: '${client['phone']}'),
                if (store.canChat(id))
                  cButton(
                    lt('Mijozga yozish', 'Message client', 'Написать клиенту'),
                    () => cPush(
                      context,
                      SitterChatPage(
                        store: store,
                        booking: id,
                        name: sitterClientName(b),
                      ),
                    ),
                    secondary: true,
                    icon: Icons.chat_bubble_outline,
                    id: 'messageClient',
                  )
                else if (store.thread(id).isNotEmpty)
                  // The chat ended with the order; it stays here to be read.
                  cButton(
                    lt(
                      'Yozishmalarni ko‘rish',
                      'View the chat',
                      'Посмотреть переписку',
                    ),
                    () => cPush(
                      context,
                      SitterChatPage(
                        store: store,
                        booking: id,
                        name: sitterClientName(b),
                      ),
                    ),
                    secondary: true,
                    icon: Icons.forum_outlined,
                    id: 'viewChat',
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
          BookingSteps(booking: b, load: () => store.detail(id)),
          OrderClosureNote(booking: b),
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
                    cText(
                      lt('Hayvon pasporti', 'Pet passport', 'Паспорт питомца'),
                      bold: true,
                      size: 13,
                    ),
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
          SitterOrderActions(store: store, booking: b, detail: true),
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

/// The Chats tab: one row per order whose chat is open.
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
              key: ValueKey('sitterThread-${last['booking']}'),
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
                        sitterChatTitle(store, last['booking']),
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
                booking: last['booking'],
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
    required this.booking,
    required this.name,
  });
  final SitterWorkStore store;

  /// The order this chat belongs to.
  final String booking;
  final String name;
  @override
  State<SitterChatPage> createState() => _SitterChatPageState();
}

class _SitterChatPageState extends State<SitterChatPage> {
  final _text = TextEditingController();
  final _scroll = ScrollController();
  bool _sending = false;
  int _shown = 0;
  bool get _open => widget.store.canChat(widget.booking);
  CJson? get _order {
    for (final b in widget.store.bookings) {
      if (b['id'] == widget.booking) return b;
    }
    return null;
  }

  bool get _blocked =>
      !_open ||
      widget.store.customers[_order?['customerId']]?['blocked'] == true;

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
      await widget.store.send(widget.booking, text: text, image: image);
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
      final messages = widget.store.thread(widget.booking);
      final ended = !_open && _order?['status'] != 'pending';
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
                sitterChatTitle(widget.store, widget.booking),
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
                  key: const ValueKey('sitterChatClosed'),
                  child: cText(
                    ended
                        ? chatEndedText()
                        : lt(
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
                      if (messages.isEmpty && !ended)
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
              // An ended chat is read-only: there is nothing to type into.
              if (!ended)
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
                        style: IconButton.styleFrom(
                          backgroundColor: listingGold,
                        ),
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
