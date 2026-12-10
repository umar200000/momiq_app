import '../../bookings/presentation/booking_request_page.dart';
import '../../../core/widgets/owned_dialogs.dart';
import '../../../core/widgets/accessible_time_picker.dart';
import '../data/customer_api.dart';
import 'customer_session_boundary.dart' show RebuildOnSessionChange;
import 'dart:async';
import '../../chat/presentation/conversation_page.dart';
import 'package:momiq_app/core/widgets/button_progress.dart';
import 'customer_availability.dart';
import 'customer_reviews.dart';
import '../../support/support_page.dart';
import 'customer_home_design.dart';
import 'package:flutter/material.dart';
import '../../listings/data/listing_store.dart' show CareLocation;
import '../../listings/presentation/care_location_preview.dart';
import 'customer_widgets.dart';
import '../../listings/presentation/external_map_picker.dart';

String _dailyRate(int price) {
  final amount = priceText(price);
  return lt(
    '$amount so‘m / hayvon / kun',
    '$amount UZS per pet per day',
    '$amount сум за питомца в день',
  );
}

class SitterCard extends StatelessWidget {
  const SitterCard({
    super.key,
    required this.store,
    required this.sitter,
    this.onReturn,
  });
  final CustomerStore store;
  final CJson sitter;
  final VoidCallback? onReturn;
  @override
  Widget build(BuildContext context) => cCard(
    Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            ClipOval(child: SitterPortrait(index: sitter['photo'], size: 48)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  cText(sitter['name'], bold: true, size: 17, translate: false),
                  const SizedBox(height: 6),
                  cRating(customerReviewSummary(store, sitter)),
                  const SizedBox(height: 6),
                  cText(
                    sitter['distance'] is num
                        ? '≈ ${(sitter['distance'] as num).toStringAsFixed(1)} km'
                        : 'Masofa aniqlanmagan',
                    size: 12,
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: store.favorites.contains(sitter['id'])
                  ? lt(
                      'Saqlanganlardan olib tashlash',
                      'Remove from saved',
                      'Удалить из сохранённого',
                    )
                  : lt('Enagani saqlash', 'Save sitter', 'Сохранить няню'),
              onPressed: store.busy
                  ? null
                  : () => cAction(
                      context,
                      () => store.favorite(sitter['id']),
                      isCurrent: () => store.isCurrentSession,
                    ),
              icon: ButtonProgress(
                loading: store.busy,
                child: Icon(
                  store.favorites.contains(sitter['id'])
                      ? Icons.favorite
                      : Icons.favorite_border,
                  color: listingGold,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        CustomerHomePhotos(sitter: sitter, api: store.api),
        const SizedBox(height: 12),
        cRow(Icons.home_outlined, ct(customerServices[sitter['service']])),
        cRow(
          Icons.pets_outlined,
          (sitter['pets'] as List).map((v) => ct(v as String)).join(' · '),
        ),
        CustomerAvailability(store: store, sitter: sitter),
        if (sitter['testOnly'] == true)
          cText('Test e’lon · MyID tekshiruvi yo‘q', size: 12),
        const SizedBox(height: 12),
        cText(_dailyRate(sitter['price']), size: 18, bold: true),
      ],
    ),
    onTap: () async {
      if (!context.mounted ||
          !store.isCurrentSession ||
          ModalRoute.of(context)?.isCurrent == false) {
        return;
      }
      await cPush(context, SitterDetailPage(store: store, sitter: sitter));
      if (context.mounted &&
          store.isCurrentSession &&
          ModalRoute.of(context)?.isCurrent != false) {
        onReturn?.call();
      }
    },
  );
}

class CustomerSearchPage extends StatefulWidget {
  const CustomerSearchPage({
    super.key,
    required this.store,
    this.service,
    this.favoritesOnly = false,
  });
  final CustomerStore store;
  final int? service;
  final bool favoritesOnly;
  @override
  State<CustomerSearchPage> createState() => _CustomerSearchPageState();
}

class _CustomerSearchPageState extends State<CustomerSearchPage>
    with
        WidgetsBindingObserver,
        OwnedDialogs<CustomerSearchPage>,
        RebuildOnSessionChange<CustomerSearchPage> {
  late final CustomerStore _sourceStore;
  late final int? _sourceService;
  late final bool _sourceFavorites;
  bool _childOpen = false;
  bool get _current =>
      mounted &&
      widget.store.isCurrentSession &&
      identical(widget.store, _sourceStore) &&
      widget.service == _sourceService &&
      widget.favoritesOnly == _sourceFavorites;
  bool get _foreground =>
      _current && ModalRoute.of(context)?.isCurrent != false;

  @override
  void didUpdateWidget(CustomerSearchPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_current) {
      _searchTimer?.cancel();
      dismissOwnedRoutes();
    }
  }

  @override
  void onSessionChanged() {
    _searchTimer?.cancel();
    dismissOwnedRoutes();
    super.onSessionChanged();
  }

  final _search = TextEditingController();
  late int? _service = widget.service;
  DateTime? _startsAt, _endsAt;
  Timer? _searchTimer;
  CJson _filter = {
    'pet': '',
    'min': 0,
    'max': null,
    'distance': null,
    'rating': false,
  };
  @override
  void initState() {
    super.initState();
    _sourceStore = widget.store;
    _sourceService = widget.service;
    _sourceFavorites = widget.favoritesOnly;
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _refresh();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        mounted &&
        ModalRoute.of(context)?.isCurrent == true) {
      _refresh();
    }
  }

  Future<void> _refresh() async {
    if (!_foreground) return;
    try {
      await widget.store.refreshSitters(
        location: widget.store.feedLocation,
        startsAt: _startsAt,
        endsAt: _endsAt,
        filters: {
          if (_service != null)
            'service': ['boarding', 'homeVisit', 'personal'][_service!],
          if (_filter['pet'] != '')
            'pet': _filter['pet'] == 'It' ? 'dog' : 'cat',
          'minPrice': '${_filter['min']}',
          if (_filter['max'] != null) 'maxPrice': '${_filter['max']}',
          'animals': '${_filter['animals'] ?? 1}',
          if (_filter['verified'] == true) 'verified': '1',
          if (_filter['rating'] == true) 'minRating': '4.8',
          if (_filter['distance'] != null && widget.store.feedLocation != null)
            'maxDistance': '${_filter['distance']}',
          if (_search.text.trim().isNotEmpty) 'q': _search.text.trim(),
          if (widget.favoritesOnly) 'favorites': '1',
        },
      );
    } catch (_) {
      // Store owns the retryable error state; no unhandled async failure.
    }
  }

  void _clear() {
    if (!_foreground) return;
    _searchTimer?.cancel();
    setState(() {
      _startsAt = _endsAt = null;
      _search.clear();
      _service = null;
      _filter = {
        'pet': '',
        'min': 0,
        'max': null,
        'distance': null,
        'rating': false,
      };
    });
    _refresh();
  }

  Future<void> _dates() async {
    if (!_foreground || _childOpen || widget.store.feedLoading) return;
    _childOpen = true;
    _searchTimer?.cancel();
    try {
      final result = await showOwnedPage<List<DateTime>>(
        const DiscoveryDatesPage(),
      );
      if (!mounted || !_foreground || result == null) return;
      if (result.length != 2 || !_discoveryRangeValid(result[0], result[1])) {
        cNotice(context, _discoveryRangeError);
        return;
      }
      setState(() {
        _startsAt = result[0];
        _endsAt = result[1];
      });
      await _refresh();
    } finally {
      _childOpen = false;
    }
  }

  @override
  void dispose() {
    _searchTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _search.dispose();
    super.dispose();
  }

  Future<void> _filters() async {
    if (!_foreground || _childOpen) return;
    _childOpen = true;
    _searchTimer?.cancel();
    try {
      final next = await showOwnedPage<CJson>(
        CustomerFilterPage(
          initial: _filter,
          hasLocation: widget.store.feedLocation != null,
        ),
      );
      if (!mounted || !_foreground || next == null) return;
      setState(() => _filter = next);
      await _refresh();
    } finally {
      _childOpen = false;
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.store,
    builder: (context, _) {
      if (!_current) return _expiredDiscoveryPage();
      final results = widget.store.sitters
          .where(
            (s) =>
                (!widget.favoritesOnly ||
                    widget.store.favorites.contains(s['id'])) &&
                (_service == null || s['service'] == _service) &&
                s['name'].toString().toLowerCase().contains(
                  _search.text.trim().toLowerCase(),
                ) &&
                (_filter['pet'] == '' ||
                    (s['pets'] as List).contains(_filter['pet'])) &&
                s['price'] >= _filter['min'] &&
                (_filter['max'] == null || s['price'] <= _filter['max']) &&
                (_filter['distance'] == null ||
                    s['distance'] is! num ||
                    s['distance'] <= _filter['distance']) &&
                (_filter['rating'] != true || s['rating'] >= 4.8),
          )
          .toList();
      return CustomerPage(
        title: widget.favoritesOnly ? 'Saqlangan enagalar' : 'Enagalar',
        actions: [
          IconButton(
            key: const ValueKey('refreshSearch'),
            onPressed: widget.store.feedLoading ? null : _refresh,
            icon: const Icon(Icons.refresh),
            tooltip: lt('Yangilash', 'Refresh', 'Обновить'),
          ),
          IconButton(
            onPressed: _filters,
            icon: const Icon(Icons.tune_rounded),
            tooltip: ct('Filtrlar'),
          ),
        ],
        children: [
          cText('Hudud: Toshkent shahri va Toshkent viloyati', bold: true),
          const SizedBox(height: 6),
          cText(
            widget.store.feedLocation == null
                ? 'Joylashuvsiz Toshkent shahri va viloyati bo‘yicha qidiruv. Masofa hisoblanmaydi.'
                : 'Yaqin enagalar avval. Masofa taxminiy, to‘g‘ri chiziq bo‘yicha; yo‘l uzunligi emas.',
            size: 12,
          ),
          const SizedBox(height: 16),
          if (widget.store.feedLocation != null)
            TextButton(
              key: const ValueKey('searchWithoutLocation'),
              onPressed: () {
                if (!_foreground) return;
                widget.store.feedLocation = null;
                setState(() => _filter['distance'] = null);
                _refresh();
              },
              child: Text(
                ct('Toshkent shahri va viloyatida joylashuvsiz qidirish'),
              ),
            ),
          TextField(
            key: const ValueKey('customerSearch'),
            controller: _search,
            maxLength: 100,
            onChanged: (_) {
              if (!_foreground) return;
              setState(() {});
              _searchTimer?.cancel();
              _searchTimer = Timer(const Duration(milliseconds: 300), () {
                if (mounted) _refresh();
              });
            },
            decoration: InputDecoration(
              hintText: ct('Enaga qidirish'),
              prefixIcon: const Icon(Icons.search),
              filled: true,
              fillColor: listingSurface,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(18),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ChoiceChip(
                label: Text(lt('Barchasi', 'All', 'Все')),
                selected: _service == null,
                onSelected: (_) {
                  if (!_foreground) return;
                  setState(() => _service = null);
                  _refresh();
                },
              ),
              for (var i = 0; i < 3; i++)
                ChoiceChip(
                  label: Text(ct(customerServices[i])),
                  selected: _service == i,
                  onSelected: (_) {
                    if (!_foreground) return;
                    setState(() => _service = i);
                    _refresh();
                  },
                ),
            ],
          ),
          const SizedBox(height: 14),
          OutlinedButton.icon(
            key: const ValueKey('searchDates'),
            onPressed: widget.store.feedLoading ? null : _dates,
            icon: const Icon(Icons.date_range),
            label: Text(
              _startsAt == null
                  ? ct('Kelish va ketish sanasini tanlash')
                  : '${discoveryTime(_startsAt!)} — ${discoveryTime(_endsAt!)}',
            ),
          ),
          if (_startsAt != null)
            cText(
              'Jadval bo‘yicha mos enagalar. Bo‘sh joy va qabul bron vaqtida qayta tekshiriladi. Toshkent vaqti.',
              size: 12,
            ),
          TextButton(
            key: const ValueKey('clearSearchFilters'),
            onPressed: widget.store.feedLoading ? null : _clear,
            child: Text(
              lt(
                'Qidiruv va filtrlarni tozalash',
                'Clear search and filters',
                'Сбросить поиск и фильтры',
              ),
            ),
          ),
          const SizedBox(height: 12),
          if (widget.store.feedLoading)
            const Center(child: CircularProgressIndicator())
          else if (widget.store.feedError != null)
            cCard(
              Column(
                children: [
                  cText(
                    lt(
                      'Enagalar yuklanmadi. Qayta urinib ko‘ring.',
                      'Could not load sitters. Please retry.',
                      'Не удалось загрузить ситтеров. Повторите.',
                    ),
                  ),
                  TextButton(
                    key: const ValueKey('retrySearch'),
                    onPressed: _refresh,
                    child: Text(lt('Qayta urinish', 'Retry', 'Повторить')),
                  ),
                ],
              ),
            )
          else ...[
            if (results.isEmpty)
              cCard(
                cText(
                  widget.favoritesOnly
                      ? lt(
                          'Hozir mos va xizmatga tayyor saqlangan enaga yo‘q.',
                          'No saved sitter is currently eligible and matches your filters.',
                          'Сейчас нет доступных сохранённых ситтеров по вашим фильтрам.',
                        )
                      : 'Hech narsa topilmadi',
                ),
              ),
            for (final sitter in results)
              SitterCard(
                store: widget.store,
                sitter: sitter,
                onReturn: _refresh,
              ),
            CatalogMoreButton(store: widget.store),
          ],
        ],
      );
    },
  );
}

class CatalogMoreButton extends StatelessWidget {
  const CatalogMoreButton({super.key, required this.store});
  final CustomerStore store;
  @override
  Widget build(BuildContext context) {
    if (store.feedNextCursor == null ||
        store.feedLoading ||
        store.feedError != null) {
      return const SizedBox.shrink();
    }
    return Column(
      children: [
        if (store.feedMoreError != null)
          cText('Keyingi sahifa yuklanmadi. Qayta urinib ko‘ring.', size: 13),
        TextButton(
          key: const ValueKey('moreSitters'),
          onPressed: store.feedLoadingMore
              ? null
              : () {
                  if (context.mounted &&
                      store.isCurrentSession &&
                      ModalRoute.of(context)?.isCurrent != false) {
                    store.loadMoreSitters();
                  }
                },
          child: store.feedLoadingMore
              ? const CircularProgressIndicator()
              : Text(ct('Yana enagalarni ko‘rsatish')),
        ),
      ],
    );
  }
}

String discoveryTime(DateTime value) {
  final local = value.toUtc().add(const Duration(hours: 5));
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(local.day)}.${two(local.month)}.${local.year} ${two(local.hour)}:${two(local.minute)}';
}

const _discoveryRangeError =
    'Kelajakdagi kelish va undan keyingi ketish vaqtini tanlang (365 kungacha).';
bool _discoveryRangeValid(DateTime? start, DateTime? end) =>
    start != null &&
    end != null &&
    start.isAfter(DateTime.now().toUtc()) &&
    end.isAfter(start) &&
    end.difference(start) <= const Duration(days: 365);
Widget _expiredDiscoveryPage([String title = 'Enagalar']) => CustomerPage(
  title: title,
  children: [
    Text(lt('Hisobingizga qayta kiring.', 'Sign in again.', 'Войдите снова.')),
  ],
);

class DiscoveryDatesPage extends StatefulWidget {
  const DiscoveryDatesPage({super.key});
  @override
  State<DiscoveryDatesPage> createState() => _DiscoveryDatesPageState();
}

class _DiscoveryDatesPageState extends State<DiscoveryDatesPage>
    with
        OwnedDialogs<DiscoveryDatesPage>,
        RebuildOnSessionChange<DiscoveryDatesPage> {
  final _session = CustomerApi.sessionVersion;
  bool _picking = false;
  bool get _current => mounted && _session == CustomerApi.sessionVersion;
  bool get _foreground =>
      _current && ModalRoute.of(context)?.isCurrent != false;
  DateTime? start, end;
  @override
  void onSessionChanged() {
    dismissOwnedRoutes();
    super.onSessionChanged();
  }

  Future<void> pick(bool first) async {
    if (!_foreground || _picking) return;
    _picking = true;
    try {
      final now = DateTime.now().toUtc().add(const Duration(hours: 5));
      final old =
          (first ? start : end)?.toUtc().add(const Duration(hours: 5)) ?? now;
      final day = await showOwnedDatePicker(
        initialEntryMode: MediaQuery.textScalerOf(context).scale(16) > 24
            ? DatePickerEntryMode.inputOnly
            : DatePickerEntryMode.calendar,
        initialDate: calendarInitialDate(
          old,
          DateTime(now.year, now.month, now.day),
          DateTime(now.year + 1, now.month, now.day),
        ),
        firstDate: DateTime(now.year, now.month, now.day),
        lastDate: DateTime(now.year + 1, now.month, now.day),
      );
      if (!mounted || !_foreground || day == null) return;
      final time = await showOwnedDialog<TimeOfDay>(
        builder: (context) => MediaQuery.textScalerOf(context).scale(16) > 24
            ? AccessibleTimePicker(
                initialTime: TimeOfDay(hour: old.hour, minute: old.minute),
                helpText: ct('Toshkent vaqti'),
              )
            : Padding(
                padding: EdgeInsets.only(
                  bottom: MediaQuery.viewInsetsOf(context).bottom,
                ),
                child: MediaQuery(
                  data: MediaQuery.of(context).copyWith(
                    alwaysUse24HourFormat: true,
                    viewInsets: EdgeInsets.zero,
                  ),
                  child: SingleChildScrollView(
                    child: TimePickerDialog(
                      initialTime: TimeOfDay(
                        hour: old.hour,
                        minute: old.minute,
                      ),
                      helpText: ct('Toshkent vaqti'),
                    ),
                  ),
                ),
              ),
      );
      if (!mounted || !_foreground || time == null) return;
      final value = DateTime.utc(
        day.year,
        day.month,
        day.day,
        time.hour,
        time.minute,
      ).subtract(const Duration(hours: 5));
      setState(() {
        if (first) {
          start = value;
        } else {
          end = value;
        }
      });
    } finally {
      _picking = false;
    }
  }

  void apply() {
    if (!_foreground) return;
    if (!_discoveryRangeValid(start, end)) {
      cNotice(context, _discoveryRangeError);
      return;
    }
    Navigator.pop(context, [start!, end!]);
  }

  @override
  Widget build(BuildContext context) => !_current
      ? _expiredDiscoveryPage('Kelish va ketish vaqti')
      : CustomerPage(
          title: 'Kelish va ketish vaqti',
          children: [
            cText(
              'Toshkent vaqti. Tunab qolish mumkin; enaganing jadvali faqat kelish va ketish vaqtlariga qo‘llanadi.',
            ),
            for (final first in [true, false])
              ListTile(
                key: ValueKey(first ? 'discoveryStart' : 'discoveryEnd'),
                title: Text(ct(first ? 'Kelish' : 'Ketish')),
                subtitle: Text(
                  (first ? start : end) == null
                      ? ct('Sana va vaqtni tanlang')
                      : discoveryTime((first ? start : end)!),
                ),
                trailing: const Icon(Icons.calendar_month),
                onTap: () => pick(first),
              ),
            FilledButton(
              key: const ValueKey('applyDiscoveryDates'),
              onPressed: apply,
              child: Text(ct('Enagalarni ko‘rsatish')),
            ),
          ],
        );
}

class CustomerFilterPage extends StatefulWidget {
  const CustomerFilterPage({
    super.key,
    required this.initial,
    this.hasLocation = false,
  });
  final CJson initial;
  final bool hasLocation;
  @override
  State<CustomerFilterPage> createState() => _CustomerFilterPageState();
}

class _CustomerFilterPageState extends State<CustomerFilterPage>
    with RebuildOnSessionChange<CustomerFilterPage> {
  final _session = CustomerApi.sessionVersion;
  late final _sourceInitial = widget.initial;
  late final _sourceLocation = widget.hasLocation;
  bool get _current =>
      mounted &&
      _session == CustomerApi.sessionVersion &&
      identical(widget.initial, _sourceInitial) &&
      widget.hasLocation == _sourceLocation;
  bool get _foreground =>
      _current && ModalRoute.of(context)?.isCurrent != false;
  void _change(VoidCallback change) {
    if (_foreground) setState(change);
  }

  late final _min = TextEditingController(text: '${widget.initial['min']}');
  late final _max = TextEditingController(
    text: '${widget.initial['max'] ?? ''}',
  );
  late String _pet = widget.initial['pet'];
  late double? _distance = (widget.initial['distance'] as num?)?.toDouble();
  late bool _rating = widget.initial['rating'];
  late int _animals = widget.initial['animals'] ?? 1;
  late bool _verified = widget.initial['verified'] == true;
  @override
  void dispose() {
    _min.dispose();
    _max.dispose();
    super.dispose();
  }

  void _apply() {
    if (!_foreground) return;
    final min = int.tryParse(_min.text), max = int.tryParse(_max.text);
    if (min == null ||
        (_max.text.trim().isNotEmpty && max == null) ||
        min < 0 ||
        min > 999999999 ||
        (max != null && (max < min || max > 999999999))) {
      cNotice(context, 'Narx oralig‘ini to‘g‘ri kiriting.');
      return;
    }
    Navigator.pop(context, {
      'pet': _pet,
      'min': min,
      'max': max,
      'distance': widget.hasLocation ? _distance : null,
      'rating': _rating,
      'animals': _animals,
      'verified': _verified,
    });
  }

  @override
  Widget build(BuildContext context) => !_current
      ? _expiredDiscoveryPage('Filtrlar')
      : CustomerPage(
          title: 'Filtrlar',
          bottom: cButton('Natijalarni ko‘rsatish', _apply),
          children: [
            cText('Hayvon turi', bold: true),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              children: [
                for (final p in ['', 'It', 'Mushuk'])
                  ChoiceChip(
                    label: Text(
                      p.isEmpty ? lt('Barchasi', 'All', 'Все') : ct(p),
                    ),
                    selected: _pet == p,
                    onSelected: (_) => _change(() => _pet = p),
                  ),
              ],
            ),
            const SizedBox(height: 24),
            DropdownButtonFormField<int>(
              key: const ValueKey('filterAnimals'),
              initialValue: _animals,
              decoration: InputDecoration(labelText: ct('Hayvonlar soni')),
              items: [
                for (var i = 1; i <= 30; i++)
                  DropdownMenuItem(value: i, child: Text('$i')),
              ],
              onChanged: (value) => _change(() => _animals = value ?? 1),
            ),
            const SizedBox(height: 16),
            SwitchListTile(
              key: const ValueKey('filterVerified'),
              title: Text(ct('Faqat MyID orqali tekshirilgan enagalar')),
              subtitle: Text(ct('TEST tasdiq shaxs tekshiruvi hisoblanmaydi.')),
              value: _verified,
              onChanged: (value) => _change(() => _verified = value),
            ),
            const SizedBox(height: 24),
            cField(_min, 'Minimal narx (so‘m)', number: true),
            cField(_max, 'Maksimal narx (so‘m)', number: true),
            cText(
              lt(
                'Maksimal narx bo‘sh bo‘lsa cheklanmaydi.',
                'Leave maximum price blank for no limit.',
                'Пустой максимум — без ограничения.',
              ),
              size: 12,
            ),
            const SizedBox(height: 24),
            cText(
              _distance == null
                  ? lt(
                      'Masofa cheklanmagan',
                      'Any distance',
                      'Любое расстояние',
                    )
                  : lt(
                      'Masofa: ${_distance!.round()} km',
                      'Distance: ${_distance!.round()} km',
                      'Расстояние: ${_distance!.round()} км',
                    ),
              bold: true,
            ),
            cText(
              widget.hasLocation
                  ? 'Bu faqat qidiruv filtri. Toshkent shahri va viloyatida enaga xizmat radiusi cheklanmagan. Masofasi noma’lum e’lonlar yashirilmaydi.'
                  : 'Masofa filtri uchun bosh sahifada joylashuvni yoqing. Shahar va viloyat bo‘yicha qidiruv ochiq.',
              size: 12,
            ),
            Slider(
              key: const ValueKey('filterDistance'),
              value: _distance ?? 50,
              min: 1,
              max: 50,
              divisions: 49,
              activeColor: listingGold,
              onChanged: widget.hasLocation
                  ? (v) => _change(() => _distance = v)
                  : null,
            ),
            cCard(
              SwitchListTile(
                title: cText('Reyting 4.8 va yuqori'),
                value: _rating,
                onChanged: (v) => _change(() => _rating = v),
              ),
            ),
            cButton(
              'Tozalash',
              () => _change(() {
                _pet = '';
                _min.text = '0';
                _max.text = '';
                _distance = null;
                _rating = false;
                _animals = 1;
                _verified = false;
              }),
              secondary: true,
            ),
          ],
        );
}

class SitterDetailPage extends StatelessWidget {
  const SitterDetailPage({
    super.key,
    required this.store,
    required this.sitter,
  });
  final CustomerStore store;
  final CJson sitter;
  bool _live(BuildContext context) =>
      context.mounted &&
      store.isCurrentSession &&
      ModalRoute.of(context)?.isCurrent != false;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([store, CustomerApi.sessionChanges]),
    builder: (context, _) => !store.isCurrentSession
        ? _expiredDiscoveryPage('Enaga profili')
        : CustomerPage(
            title: 'Enaga profili',
            actions: [
              IconButton(
                tooltip: store.favorites.contains(sitter['id'])
                    ? lt(
                        'Saqlanganlardan olib tashlash',
                        'Remove from saved',
                        'Удалить из сохранённого',
                      )
                    : lt('Enagani saqlash', 'Save sitter', 'Сохранить няню'),
                onPressed: store.busy
                    ? null
                    : () => cAction(
                        context,
                        () => store.favorite(sitter['id']),
                        isCurrent: () => store.isCurrentSession,
                      ),
                icon: ButtonProgress(
                  loading: store.busy,
                  child: Icon(
                    store.favorites.contains(sitter['id'])
                        ? Icons.favorite
                        : Icons.favorite_border,
                    color: listingGold,
                  ),
                ),
              ),
            ],
            bottom: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                cText(_dailyRate(sitter['price']), bold: true, size: 18),
                const SizedBox(height: 8),
                cButton(
                  sitter['bookingEnabled'] == true && store.api != null
                      ? 'So‘rov yuborish'
                      : 'Buyurtma berish hali ochilmagan',
                  sitter['bookingEnabled'] == true && store.api != null
                      ? () {
                          if (_live(context)) {
                            cPush(
                              context,
                              BookingRequestPage(store: store, sitter: sitter),
                            );
                          }
                        }
                      : null,
                  id: 'bookSitter',
                ),
                TextButton.icon(
                  key: const ValueKey('contactSitter'),
                  onPressed: () {
                    if (_live(context)) {
                      openConversation(context, sitter['id'], api: store.api);
                    }
                  },
                  icon: const Icon(Icons.chat_bubble_outline),
                  label: Text(
                    lt(
                      'Enaga bilan yozishish',
                      'Message sitter',
                      'Написать няне',
                    ),
                  ),
                ),
              ],
            ),
            children: [
              cCard(
                Row(
                  children: [
                    SitterPortrait(index: sitter['photo'], size: 95),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          cText(
                            sitter['name'],
                            size: 20,
                            bold: true,
                            translate: false,
                          ),
                          const SizedBox(height: 8),
                          cRating(customerReviewSummary(store, sitter)),
                          const SizedBox(height: 8),
                          cText(
                            sitter['years'] == null
                                ? lt(
                                    'Tajriba ko‘rsatilmagan',
                                    'Experience not specified',
                                    'Стаж не указан',
                                  )
                                : lt(
                                    '${sitter['years']} yillik tajriba',
                                    'Experience in years: ${sitter['years']}',
                                    'Стаж в годах: ${sitter['years']}',
                                  ),
                            size: 13,
                          ),
                          if (sitter['testOnly'] == true)
                            cText(
                              'Test e’lon · MyID tekshiruvi yo‘q',
                              size: 12,
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              cCard(
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    cText('Men haqimda', bold: true, size: 19),
                    const SizedBox(height: 8),
                    cText(
                      sitter['about'] ?? ct('Ma’lumot kiritilmagan'),
                      translate: false,
                    ),
                    const SizedBox(height: 16),
                    cRow(
                      Icons.home_outlined,
                      ct(customerServices[sitter['service']]),
                    ),
                    cRow(
                      Icons.pets_outlined,
                      (sitter['pets'] as List)
                          .map((pet) => ct(pet as String))
                          .join(' · '),
                    ),
                    CustomerAvailability(store: store, sitter: sitter),
                  ],
                ),
              ),
              if (sitter['service'] != 1) ...[
                CustomerHomePhotos(sitter: sitter, api: store.api),
                const SizedBox(height: 16),
                if (sitter['location'] is Map)
                  CareLocationPreview(
                    location: CareLocation.fromJson(
                      CJson.from(sitter['location']),
                    ),
                    onTap: () {
                      if (_live(context)) {
                        showExternalMapPicker(
                          context,
                          CareLocation.fromJson(CJson.from(sitter['location'])),
                        );
                      }
                    },
                  ),
                const SizedBox(height: 16),
              ],
              CustomerReviewsSection(store: store, sitter: sitter),
              if (store.remote && sitter['photo'] is String)
                PublicContentReportButton(
                  api: store.api,
                  target: {
                    'kind': 'listing',
                    'id': sitter['id'],
                    'media': 'portrait',
                  },
                  publicPhoto: sitter['photo'],
                ),
              if (store.remote)
                PublicContentReportButton(
                  api: store.api,
                  target: {'kind': 'listing', 'id': sitter['id']},
                ),
            ],
          ),
  );
}
