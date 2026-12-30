import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../customer/data/customer_api.dart';
import '../../customer/presentation/customer_widgets.dart';
import '../../listings/data/listing_store.dart';
import '../data/sitter_work_store.dart';
import 'sitter_work_views.dart';

/// How taken one day is.
enum DayLoad { free, partial, full, off }

/// What happens at the sitter's on one day.
class SitterDay {
  const SitterDay({
    required this.load,
    required this.pets,
    required this.capacity,
    required this.orders,
    required this.requests,
    required this.arrivals,
    required this.departures,
  });
  final DayLoad load;

  /// Pets in care on the day and the places there are for them (boarding).
  final int pets, capacity;

  /// Agreed orders running through the day, and requests still unanswered.
  final List<CJson> orders, requests;

  /// Pets arriving and leaving on the day.
  final int arrivals, departures;
}

DateTime _date(Object? value) => calendarDate(DateTime.parse('$value'));
String dayKey(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// The sitter's day from their orders. A day is full when a visit or personal
/// order runs through it (one client at a time) or the boarding places are
/// all taken; the last day of an order still counts.
SitterDay sitterDay(
  Iterable<CJson> bookings,
  Set<String> daysOff,
  DateTime day, {
  int? boardingCapacity,
  DateTime? now,
}) {
  final today = calendarDate(now ?? DateTime.now());
  bool covers(CJson b) {
    var last = _date(b['to']);
    // A pet not handed back is still there today.
    if (b['status'] == 'active' && last.isBefore(today)) last = today;
    return !day.isBefore(_date(b['from'])) && !day.isAfter(last);
  }

  final orders = [
    for (final b in bookings)
      if (['accepted', 'active'].contains(b['status']) && covers(b)) b,
  ];
  final requests = [
    for (final b in bookings)
      if (b['status'] == 'pending' && covers(b)) b,
  ];
  final pets = orders
      .where((b) => b['service'] == 0)
      .fold<int>(0, (n, b) => n + bookingPets(b).length);
  // Without the listing at hand, the places in use are the least it has.
  final capacity = (boardingCapacity ?? pets).clamp(pets, 3);
  final oneClient = orders.any((b) => b['service'] != 0);
  final load = daysOff.contains(dayKey(day))
      ? DayLoad.off
      : oneClient || (pets > 0 && pets >= capacity)
      ? DayLoad.full
      : pets > 0
      ? DayLoad.partial
      : DayLoad.free;
  return SitterDay(
    load: load,
    pets: pets,
    capacity: capacity,
    orders: orders,
    requests: requests,
    arrivals: orders.where((b) => _date(b['from']) == day).length,
    departures: orders.where((b) => _date(b['to']) == day).length,
  );
}

const _free = Color(0xFFFCF9F5);
const _partial = Color(0xFFF1DDB4);
const _full = AppColors.brown;
const _off = Color(0xFFD9D2C8);
const _request = Color(0xFFA34C37);

List<String> _weekdays() => lt(
  'Du Se Ch Pa Ju Sh Ya',
  'Mo Tu We Th Fr Sa Su',
  'Пн Вт Ср Чт Пт Сб Вс',
).split(' ');
String _monthName(DateTime m) =>
    '${lt('Yanvar Fevral Mart Aprel May Iyun Iyul Avgust Sentabr Oktabr Noyabr Dekabr', 'January February March April May June July August September October November December', 'Январь Февраль Март Апрель Май Июнь Июль Август Сентябрь Октябрь Ноябрь Декабрь').split(' ')[m.month - 1]} ${m.year}';
String _dayTitle(DateTime d) =>
    '${d.day} ${_monthName(d).split(' ').first.toLowerCase()}';

/// On the sitter's home: a month of their days — free, partly taken, full or
/// off — with requests waiting for an answer and the days pets come and go.
/// A day opens its orders and lets the sitter close or reopen it.
class SitterCalendarCard extends StatefulWidget {
  const SitterCalendarCard({
    super.key,
    required this.store,
    this.listings,
    this.now,
  });
  final SitterWorkStore store;
  final ListingStore? listings;
  final DateTime? now;
  @override
  State<SitterCalendarCard> createState() => _SitterCalendarCardState();
}

class _SitterCalendarCardState extends State<SitterCalendarCard> {
  late final ListingStore _listings = widget.listings ?? ListingStore.instance;
  late final DateTime _today = calendarDate(widget.now ?? DateTime.now());
  late DateTime _month = DateTime(_today.year, _today.month);
  @override
  void initState() {
    super.initState();
    // The number of places comes from the sitter's own listing.
    _listings.addListener(_changed);
    _listings.load().catchError((_) {});
  }

  @override
  void dispose() {
    _listings.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  SitterDay _day(DateTime day) => sitterDay(
    widget.store.bookings,
    widget.store.daysOff,
    day,
    boardingCapacity: _listings[ServiceType.boarding]?.capacity,
    now: _today,
  );

  void _open(DateTime day) => showModalBottomSheet<void>(
    context: context,
    backgroundColor: listingSurface,
    isScrollControlled: true,
    builder: (_) => ListenableBuilder(
      listenable: widget.store,
      builder: (sheet, _) => _DaySheet(
        store: widget.store,
        day: day,
        info: _day(day),
        past: day.isBefore(_today),
        open: (id) {
          Navigator.pop(sheet);
          cPush(context, SitterOrderDetail(store: widget.store, id: id));
        },
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final first = DateTime(_month.year, _month.month);
    final count = DateTime(_month.year, _month.month + 1, 0).day;
    final lead = first.weekday - 1;
    return cCard(
      Column(
        key: const ValueKey('sitterCalendar'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          cText(lt('Kalendar', 'Calendar', 'Календарь'), bold: true, size: 18),
          Row(
            children: [
              IconButton(
                key: const ValueKey('calendarPrev'),
                visualDensity: VisualDensity.compact,
                // Nothing to plan in the months gone by.
                onPressed: _month.isAfter(DateTime(_today.year, _today.month))
                    ? () => setState(
                        () => _month = DateTime(_month.year, _month.month - 1),
                      )
                    : null,
                icon: const Icon(Icons.chevron_left),
              ),
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    _monthName(_month),
                    key: const ValueKey('calendarMonth'),
                    maxLines: 1,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
              IconButton(
                key: const ValueKey('calendarNext'),
                visualDensity: VisualDensity.compact,
                onPressed:
                    _month.isBefore(DateTime(_today.year, _today.month + 2))
                    ? () => setState(
                        () => _month = DateTime(_month.year, _month.month + 1),
                      )
                    : null,
                icon: const Icon(Icons.chevron_right),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              for (final name in _weekdays())
                Expanded(
                  child: Center(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        name,
                        maxLines: 1,
                        style: const TextStyle(
                          fontSize: 12,
                          color: Color(0xFF9C8B78),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          for (var row = 0; row * 7 < lead + count; row++)
            Row(
              children: [
                for (var column = 0; column < 7; column++)
                  Expanded(child: _cell(row * 7 + column - lead + 1, count)),
              ],
            ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 12,
            runSpacing: 6,
            children: [
              _legend(_free, lt('Bo‘sh', 'Free', 'Свободно'), border: true),
              _legend(
                _partial,
                lt('Qisman band', 'Partly taken', 'Частично занято'),
              ),
              _legend(_full, lt('Band', 'Full', 'Занято')),
              _legend(_off, lt('Dam olish', 'Day off', 'Выходной')),
              _legend(
                _request,
                lt('So‘rov bor', 'Request waiting', 'Есть заявка'),
                dot: true,
              ),
            ],
          ),
          const SizedBox(height: 6),
          cText(
            lt(
              'Kunni bosing: buyurtmalarni ko‘rasiz yoki uni dam olish kuni qilasiz.',
              'Tap a day to see its orders or to take it off.',
              'Нажмите на день: увидите заказы или сделаете его выходным.',
            ),
            size: 12,
          ),
        ],
      ),
    );
  }

  Widget _legend(
    Color color,
    String label, {
    bool border = false,
    bool dot = false,
  }) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: dot ? 8 : 14,
        height: dot ? 8 : 14,
        decoration: BoxDecoration(
          color: color,
          shape: dot ? BoxShape.circle : BoxShape.rectangle,
          borderRadius: dot ? null : BorderRadius.circular(4),
          border: border ? Border.all(color: const Color(0xFFE3D7C7)) : null,
        ),
      ),
      const SizedBox(width: 5),
      Text(label, style: const TextStyle(fontSize: 12)),
    ],
  );

  Widget _cell(int number, int count) {
    if (number < 1 || number > count) return const SizedBox(height: 46);
    final day = DateTime(_month.year, _month.month, number);
    final info = _day(day);
    final past = day.isBefore(_today);
    final color = switch (info.load) {
      DayLoad.free => _free,
      DayLoad.partial => _partial,
      DayLoad.full => _full,
      DayLoad.off => _off,
    };
    final ink = info.load == DayLoad.full ? Colors.white : AppColors.chocolate;
    return Padding(
      padding: const EdgeInsets.all(2),
      child: Opacity(
        opacity: past ? .45 : 1,
        child: Material(
          color: color,
          borderRadius: BorderRadius.circular(10),
          child: InkWell(
            key: ValueKey('day-${dayKey(day)}'),
            borderRadius: BorderRadius.circular(10),
            onTap: () => _open(day),
            child: Container(
              height: 42,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: day == _today ? listingGold : const Color(0xFFE9DFD2),
                  width: day == _today ? 2 : 1,
                ),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      '$number',
                      maxLines: 1,
                      style: TextStyle(
                        fontSize: 14,
                        height: 1.2,
                        fontWeight: FontWeight.w700,
                        color: ink,
                        decoration: info.load == DayLoad.off
                            ? TextDecoration.lineThrough
                            : null,
                      ),
                    ),
                  ),
                  SizedBox(
                    height: 10,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        // A pet arrives / a pet leaves / a request waits.
                        if (info.arrivals > 0)
                          Icon(Icons.south_west, size: 9, color: ink),
                        if (info.departures > 0)
                          Icon(Icons.north_east, size: 9, color: ink),
                        if (info.requests.isNotEmpty)
                          Container(
                            width: 6,
                            height: 6,
                            margin: const EdgeInsets.only(left: 2),
                            decoration: BoxDecoration(
                              color: _request,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: Colors.white,
                                width: .6,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DaySheet extends StatefulWidget {
  const _DaySheet({
    required this.store,
    required this.day,
    required this.info,
    required this.past,
    required this.open,
  });
  final SitterWorkStore store;
  final DateTime day;
  final SitterDay info;
  final bool past;
  final void Function(String id) open;
  @override
  State<_DaySheet> createState() => _DaySheetState();
}

class _DaySheetState extends State<_DaySheet> {
  bool _saving = false;
  Future<void> _toggle() async {
    if (_saving) return;
    setState(() => _saving = true);
    final key = dayKey(widget.day);
    final days = {...widget.store.daysOff};
    days.contains(key) ? days.remove(key) : days.add(key);
    try {
      await widget.store.setDaysOff(days);
    } catch (e) {
      if (mounted) {
        cNotice(
          context,
          e is CustomerApiException
              ? e.message
              : lt(
                  'Saqlanmadi. Qayta urinib ko‘ring.',
                  'Not saved. Please retry.',
                  'Не сохранено. Повторите.',
                ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final info = widget.info;
    final off = info.load == DayLoad.off;
    final state = switch (info.load) {
      DayLoad.off => lt(
        'Dam olish kuni — bu kunga buyurtma berib bo‘lmaydi',
        'Day off — no orders can be made for it',
        'Выходной — на этот день нельзя оформить заказ',
      ),
      DayLoad.free => lt('Bo‘sh', 'Free', 'Свободно'),
      _ =>
        info.orders.any((b) => b['service'] != 0)
            ? lt('Band', 'Full', 'Занято')
            : lt(
                '${info.pets} / ${info.capacity} joy band',
                '${info.pets} of ${info.capacity} places taken',
                'Занято мест: ${info.pets} из ${info.capacity}',
              ),
    };
    Widget row(CJson b) => cCard(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: cText(bookingPetNames(b), bold: true)),
              bookingStatusChip(sitterBookingStatus(b['status']), b['status']),
            ],
          ),
          cRow(Icons.person_outline, sitterClientName(b)),
          cRow(
            Icons.calendar_today_outlined,
            '${shortDate(b['from'])} — ${shortDate(b['to'])}',
          ),
        ],
      ),
      onTap: () => widget.open(b['id']),
    );
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * .85,
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            key: const ValueKey('daySheet'),
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              cText(_dayTitle(widget.day), size: 22, bold: true),
              const SizedBox(height: 4),
              Text(state, key: const ValueKey('dayState')),
              const SizedBox(height: 12),
              if (info.orders.isNotEmpty)
                cText(
                  lt('Buyurtmalar', 'Orders', 'Заказы'),
                  bold: true,
                  size: 15,
                ),
              for (final b in info.orders) row(b),
              if (info.requests.isNotEmpty)
                cText(
                  lt(
                    'Javob kutayotgan so‘rovlar',
                    'Requests waiting for your answer',
                    'Заявки, ожидающие ответа',
                  ),
                  bold: true,
                  size: 15,
                ),
              for (final b in info.requests) row(b),
              if (info.orders.isEmpty && info.requests.isEmpty && !off)
                cText(
                  lt(
                    'Bu kunda buyurtma yo‘q.',
                    'No orders on this day.',
                    'В этот день заказов нет.',
                  ),
                  size: 13,
                ),
              // A day with an agreed order cannot be closed; the past neither.
              if (!widget.past && (off || info.orders.isEmpty)) ...[
                if (!off && info.requests.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: cText(
                      lt(
                        'Kun yopilsa, unga tushgan ${info.requests.length} ta so‘rov rad etiladi.',
                        'Closing the day declines the ${info.requests.length} request(s) on it.',
                        'Если закрыть день, заявки на него (${info.requests.length}) будут отклонены.',
                      ),
                      size: 13,
                    ),
                  ),
                cButton(
                  off
                      ? lt(
                          'Dam olish kunini bekor qilish',
                          'Reopen the day',
                          'Открыть день',
                        )
                      : lt(
                          'Dam olish kuni qilish',
                          'Take the day off',
                          'Сделать выходным',
                        ),
                  _saving ? null : _toggle,
                  secondary: !off,
                  loading: _saving,
                  icon: off ? Icons.event_available : Icons.event_busy,
                  id: 'toggleDayOff',
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
