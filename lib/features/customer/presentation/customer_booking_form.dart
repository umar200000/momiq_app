import 'dart:convert';
import 'package:image_picker/image_picker.dart';
import '../../onboarding/data/profile_photo_source.dart';
import 'customer_passport_photo.dart';
import 'customer_availability.dart';
import '../../listings/data/listing_store.dart' show CareLocation;
import '../../listings/presentation/care_location_page.dart';
import 'package:flutter/material.dart';
import '../data/customer_api.dart';
import '../data/customer_location_service.dart';
import 'location_prompt.dart';
import 'customer_widgets.dart';
import 'customer_account.dart';
import 'customer_bookings.dart';

class CustomerBookingForm extends StatefulWidget {
  const CustomerBookingForm({
    super.key,
    required this.store,
    required this.sitter,
    this.photoSource,
    this.locationService,
  });
  final CustomerLocationService? locationService;
  final CustomerStore store;
  final CJson sitter;
  final ProfilePhotoSource? photoSource;
  @override
  State<CustomerBookingForm> createState() => _CustomerBookingFormState();
}

class _CustomerBookingFormState extends State<CustomerBookingForm> {
  int _step = 0;
  final Set<String> _petIds = {};
  final Map<String, String> _passports = {};
  late final _photos = widget.photoSource ?? ProfilePhotoSource();
  bool _pickingPhoto = false;
  List<CJson> get pets => widget.store
      .list('pets')
      .where(
        (p) =>
            _petIds.contains(p['id']) &&
            allowedCustomerPetTypes(widget.sitter).contains(p['type']),
      )
      .toList();
  int get available => widget.store.availablePlaces(
    widget.sitter,
    from: _dates?.start,
    to: _dates?.end,
  );
  void _togglePet(String id) {
    if (_petIds.contains(id)) {
      setState(() {
        _petIds.remove(id);
      });
    } else if (pets.length >= available) {
      cNotice(
        context,
        available == 0
            ? (widget.sitter['service'] == 1
                  ? lt(
                      'Enaga boshqa mijozda band.',
                      'The sitter is busy with another client.',
                      'Няня занята у другого клиента.',
                    )
                  : lt(
                      'Enagada bo‘sh joy yo‘q.',
                      'The sitter has no free places.',
                      'У няни нет свободных мест.',
                    ))
            : lt(
                'Ko‘pi bilan $available ta hayvon tanlash mumkin.',
                'You can select up to $available pets.',
                'Можно выбрать не больше $available питомцев.',
              ),
      );
    } else {
      setState(() {
        _petIds.add(id);
      });
    }
  }

  late DateTimeRange? _dates = widget.store.availablePlaces(widget.sitter) == 0
      ? DateTimeRange(
          start: widget.store.firstAvailableDate(widget.sitter),
          end: widget.store.firstAvailableDate(widget.sitter),
        )
      : null;
  CJson? _address;

  /// A personal sitter cares at the customer's home or at their own: the
  /// customer chooses ('customer' or 'sitter').
  String? _place;
  bool get _personal => widget.sitter['service'] == 2;
  bool get _atCustomer =>
      widget.sitter['service'] == 1 || (_personal && _place == 'customer');
  CJson? get _sitterHome => widget.sitter['location'] is Map
      ? CJson.from(widget.sitter['location'] as Map)
      : null;

  /// How far the sitter's home is from the customer, once location is on.
  num? get _sitterDistance {
    final here = widget.store.coordinates, home = _sitterHome;
    if (here != null && home?['lat'] is num && home?['lon'] is num) {
      return kmBetween(here, home!['lat'] as num, home['lon'] as num);
    }
    return widget.sitter['distance'] is num
        ? widget.sitter['distance'] as num
        : null;
  }

  bool _locating = false;
  Future<void> _enableLocation() async {
    if (_locating) return;
    setState(() => _locating = true);
    try {
      final answer = await (widget.locationService ?? CustomerLocationService())
          .ask();
      if (!mounted) return;
      final problem = locationProblem(answer.outcome);
      if (problem != null) {
        cNotice(context, problem);
        return;
      }
      widget.store.coordinates = answer.point;
      // The catalog re-sorts by the new position in the background.
      widget.store.refreshSitters().catchError((_) {});
    } catch (_) {
      if (mounted) {
        cNotice(
          context,
          lt(
            'Joylashuv aniqlanmadi. Qayta urinib ko‘ring.',
            'Could not find your location. Retry.',
            'Не удалось определить местоположение. Повторите.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  bool _saving = false;
  int get days => _dates == null ? 0 : careDays(_dates!.start, _dates!.end);
  Future<void> _pickPassport(String petId) async {
    if (_pickingPhoto) return;
    setState(() => _pickingPhoto = true);
    try {
      final source = await showModalBottomSheet<ImageSource>(
        context: context,
        backgroundColor: listingSurface,
        builder: (context) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                key: const ValueKey('passport-camera'),
                leading: const Icon(Icons.camera_alt_outlined),
                title: Text(lt('Kamera', 'Camera', 'Камера')),
                onTap: () => Navigator.pop(context, ImageSource.camera),
              ),
              ListTile(
                key: const ValueKey('passport-gallery'),
                leading: const Icon(Icons.photo_library_outlined),
                title: Text(lt('Galereya', 'Gallery', 'Галерея')),
                onTap: () => Navigator.pop(context, ImageSource.gallery),
              ),
            ],
          ),
        ),
      );
      if (source == null) return;
      final bytes = await _photos.pickProfile(source: source);
      if (bytes != null && mounted) {
        setState(() => _passports[petId] = base64Encode(bytes));
      }
    } catch (_) {
      if (mounted) {
        cNotice(
          context,
          lt(
            'Rasm olinmadi. Qayta urinib ko‘ring.',
            'Could not get the photo. Please try again.',
            'Не удалось получить фото. Повторите попытку.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _pickingPhoto = false);
    }
  }

  Future<void> _datesPick() async {
    final now = calendarDate(DateTime.now());
    final v = await showDateRangePicker(
      context: context,
      firstDate: widget.store.firstAvailableDate(widget.sitter),
      // Orders are taken for the coming month; days the sitter is full or
      // off cannot be chosen.
      lastDate: DateTime(
        now.year,
        now.month,
        now.day + CustomerStore.bookingHorizonDays,
      ),
      selectableDayPredicate: (day, start, end) =>
          widget.store.availablePlaces(widget.sitter, from: day) > 0,
      // A range chosen earlier may have been taken since.
      initialDateRange:
          _dates != null &&
              [_dates!.start, _dates!.end].every(
                (d) =>
                    !d.isBefore(now) &&
                    !d.isAfter(
                      DateTime(
                        now.year,
                        now.month,
                        now.day + CustomerStore.bookingHorizonDays,
                      ),
                    ) &&
                    widget.store.availablePlaces(widget.sitter, from: d) > 0,
              )
          ? _dates
          : null,
      helpText: ct('Parvarish sanalari'),
      builder: (context, child) => Theme(
        data: Theme.of(context).copyWith(
          datePickerTheme: DatePickerThemeData(
            rangePickerHeaderHeadlineStyle: TextStyle(
              fontFamily: 'Quicksand',
              fontSize: MediaQuery.sizeOf(context).width <= 360 ? 16 : 20,
            ),
          ),
        ),
        child: child!,
      ),
    );
    if (v != null && mounted) setState(() => _dates = v);
  }

  Future<void> _next() async {
    if (_saving) return;
    if (pets.length > available || available == 0) {
      cNotice(
        context,
        widget.sitter['service'] == 1
            ? lt(
                'Enaga band yoki 3 tadan ortiq hayvon tanlangan. Sanalar va hayvonlar sonini tekshiring.',
                'The sitter is busy or more than 3 pets are selected. Check the dates and number of pets.',
                'Няня занята или выбрано больше 3 питомцев. Проверьте даты и количество питомцев.',
              )
            : lt(
                'Bo‘sh joy: $available ta. Hayvonlar sonini yoki sanalarni o‘zgartiring.',
                'Free places: $available. Change the number of pets or the dates.',
                'Свободных мест: $available. Измените количество питомцев или даты.',
              ),
      );
      if (_step > 1) setState(() => _step = 1);
      return;
    }
    if (_step == 0 && pets.isEmpty) {
      cNotice(
        context,
        lt('Hayvonni tanlang.', 'Choose a pet.', 'Выберите питомца.'),
      );
      return;
    }
    if (_step == 1 && _dates != null && _personal && _place == null) {
      cNotice(
        context,
        lt(
          'Enaga qayerda qarashini tanlang.',
          'Choose where the sitter should care.',
          'Выберите, где няня будет ухаживать.',
        ),
      );
      return;
    }
    if (_step == 1 && (_dates == null || (_atCustomer && _address == null))) {
      cNotice(
        context,
        lt(
          'Sanalar va manzilni tanlang.',
          'Choose the dates and address.',
          'Выберите даты и адрес.',
        ),
      );
      return;
    }
    if (_step < 3) {
      setState(() => _step++);
      return;
    }
    setState(() => _saving = true);
    try {
      final id = await widget.store.book(
        sitterId: widget.sitter['id'],
        petIds: pets.map((p) => p['id'] as String).toList(),
        petPassports: {
          for (final p in pets)
            if (_passports.containsKey(p['id']))
              p['id'] as String: _passports[p['id']]!,
        },
        from: _dates!.start,
        to: _dates!.end,
        // Care at the sitter's place uses the address of their listing.
        address: _atCustomer ? _address! : _sitterHome ?? {},
        place: _personal ? _place : null,
      );
      if (mounted) {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(
            builder: (_) => CustomerBookingSuccess(store: widget.store, id: id),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        cNotice(
          context,
          e is CustomerApiException
              ? e.message
              : e is StateError
              ? e.message
              : lt(
                  'So‘rov yuborilmadi. Qayta urinib ko‘ring.',
                  'The request was not sent. Please try again.',
                  'Заявка не отправлена. Повторите попытку.',
                ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.store,
    builder: (context, _) => PopScope(
      canPop: _step == 0,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && !_saving) {
          setState(() {
            _step--;
          });
        }
      },
      child: CustomerPage(
        title: [
          'Hayvonni tanlang',
          'Parvarish sanalari',
          lt('Hayvon pasporti', 'Pet passport', 'Паспорт питомца'),
          'Buyurtmani tekshiring',
        ][_step],
        bottom: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            cButton(
              _step == 3 ? 'So‘rov yuborish' : 'Davom etish',
              _saving || _pickingPhoto ? null : _next,
              id: 'bookingNext',
              loading: _saving,
            ),
          ],
        ),
        children: [
          cText('${_step + 1} / 4', color: listingGold, bold: true),
          const SizedBox(height: 8),
          LinearProgressIndicator(
            value: (_step + 1) / 4,
            color: listingGold,
            backgroundColor: listingBorder,
          ),
          const SizedBox(height: 20),
          if (_step == 0 || _step == 1 || _step == 3)
            CustomerAvailability(
              store: widget.store,
              sitter: widget.sitter,
              from: _dates?.start,
              to: _dates?.end,
              selected: pets.length,
            ),
          if (_step == 0) ...[
            if (_dates != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: cText(
                  lt(
                    'Buyurtma boshlanishi: ${shortDate(_dates!.start.toIso8601String())}',
                    'Booking starts: ${shortDate(_dates!.start.toIso8601String())}',
                    'Начало заказа: ${shortDate(_dates!.start.toIso8601String())}',
                  ),
                  bold: true,
                ),
              ),
            if (_dates != null)
              cButton(
                lt('Sanalarni o‘zgartirish', 'Change dates', 'Изменить даты'),
                _datesPick,
                secondary: true,
              ),
            cText(
              widget.sitter['service'] == 2
                  ? lt(
                      'Faqat bitta hayvonni tanlang.',
                      'Select only one pet.',
                      'Выберите только одного питомца.',
                    )
                  : widget.sitter['service'] == 1
                  ? lt(
                      'Uyingizga chaqirish uchun 3 tagacha hayvon tanlang. Narx har bir hayvon uchun hisoblanadi.',
                      'For a home visit, select up to 3 pets. The price is per pet.',
                      'Для визита на дом выберите до 3 питомцев. Цена указана за каждого.',
                    )
                  : lt(
                      'Bo‘sh joylar sonigacha hayvon tanlang. Narx har bir hayvon uchun hisoblanadi.',
                      'Select as many pets as there are free places. The price is per pet.',
                      'Выберите питомцев по числу свободных мест. Цена указана за каждого.',
                    ),
              size: 13,
            ),
            const SizedBox(height: 12),
            if (!widget.store
                .list('pets')
                .any(
                  (p) => allowedCustomerPetTypes(
                    widget.sitter,
                  ).contains(p['type']),
                ))
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: cText(
                  lt(
                    'Hozircha hayvon yo‘q. Hayvon qo‘shing.',
                    'No pets yet. Add a pet.',
                    'Пока нет животных. Добавьте питомца.',
                  ),
                ),
              ),
            cCard(
              cRow(
                Icons.home_outlined,
                '${ct(customerServices[widget.sitter['service']])}\n${widget.sitter['name']}',
              ),
            ),
            for (final p
                in widget.store
                    .list('pets')
                    .where(
                      (p) => allowedCustomerPetTypes(
                        widget.sitter,
                      ).contains(p['type']),
                    ))
              cCard(
                Row(
                  children: [
                    CustomerPetArt(pet: p, size: 74),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          cText(customerPetName(p), size: 20, bold: true),
                          cText(customerPetDescription(p), size: 13),
                        ],
                      ),
                    ),
                    IconButton(
                      key: ValueKey('editBookingPet-${p['id']}'),
                      tooltip: ct('Tahrirlash'),
                      icon: const Icon(Icons.edit_outlined),
                      onPressed: () => cPush(
                        context,
                        CustomerPetForm(
                          store: widget.store,
                          pet: p,
                          allowedTypes: allowedCustomerPetTypes(widget.sitter),
                        ),
                      ),
                    ),
                    Icon(
                      _petIds.contains(p['id'])
                          ? Icons.check_box_outlined
                          : Icons.check_box_outline_blank,
                      color: listingGold,
                    ),
                  ],
                ),
                onTap: () => _togglePet(p['id']),
              ),
            cButton(
              'Hayvon qo‘shish',
              () async {
                final id = await cPush<String>(
                  context,
                  CustomerPetForm(
                    store: widget.store,
                    allowedTypes: allowedCustomerPetTypes(widget.sitter),
                  ),
                );
                if (mounted && id != null) _togglePet(id);
              },
              secondary: true,
              icon: Icons.add,
            ),
          ],
          if (_step == 1) ...[
            cCard(
              Column(
                children: [
                  const Icon(
                    Icons.calendar_month_outlined,
                    size: 54,
                    color: listingGold,
                  ),
                  const SizedBox(height: 16),
                  cText(
                    _dates == null
                        ? lt(
                            'Boshlanish va tugash kunini tanlang',
                            'Choose the start and end dates',
                            'Выберите даты начала и окончания',
                          )
                        : '${shortDate(_dates!.start.toIso8601String())} — ${shortDate(_dates!.end.toIso8601String())}',
                    bold: true,
                  ),
                  cButton(
                    lt('Sanalarni tanlash', 'Choose dates', 'Выбрать даты'),
                    _datesPick,
                    id: 'pickBookingDates',
                  ),
                  if (_dates != null)
                    cText(
                      lt(
                        'Jami $days kun',
                        'Total days: $days',
                        'Всего дней: $days',
                      ),
                      bold: true,
                    ),
                ],
              ),
            ),
            if (_personal)
              cCard(
                Column(
                  key: const ValueKey('carePlace'),
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    cText(
                      lt(
                        'Enaga hayvoningizga qayerda qarasin?',
                        'Where should the sitter care for your pet?',
                        'Где няне ухаживать за питомцем?',
                      ),
                      bold: true,
                    ),
                    const SizedBox(height: 8),
                    for (final (value, icon, label) in [
                      (
                        'customer',
                        Icons.home_outlined,
                        lt('Mening uyimda', 'At my home', 'У меня дома'),
                      ),
                      (
                        'sitter',
                        Icons.pets_outlined,
                        lt(
                          'Enaganing uyida',
                          'At the sitter’s home',
                          'Дома у няни',
                        ),
                      ),
                    ])
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Material(
                          color: _place == value
                              ? listingGold.withValues(alpha: .16)
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(16),
                          child: InkWell(
                            key: ValueKey('place-$value'),
                            borderRadius: BorderRadius.circular(16),
                            onTap: () => setState(() => _place = value),
                            child: Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: _place == value
                                      ? listingGold
                                      : const Color(0xFFE3D7C7),
                                  width: _place == value ? 2 : 1,
                                ),
                              ),
                              child: Row(
                                children: [
                                  Icon(icon, color: listingGold),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Text(
                                      label,
                                      style: const TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                  if (_place == value)
                                    const Icon(
                                      Icons.check_circle,
                                      color: listingGold,
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            // The pet stays at the sitter's: where that is and how far.
            if (_personal && _place == 'sitter')
              cCard(
                Column(
                  key: const ValueKey('sitterHome'),
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    cRow(
                      Icons.location_on_outlined,
                      '${_sitterHome?['address'] ?? lt('Enaganing uyi', 'The sitter’s home', 'Дом няни')}',
                    ),
                    if (_sitterDistance != null)
                      cRow(
                        Icons.near_me_outlined,
                        lt(
                          'Sizdan ${kmText(_sitterDistance!)}',
                          '${kmText(_sitterDistance!)} from you',
                          '${kmText(_sitterDistance!)} от вас',
                        ),
                      ),
                  ],
                ),
              ),
            if (_personal && _place == 'sitter' && _sitterDistance == null)
              LocationHintCard(
                busy: _locating,
                onEnable: _enableLocation,
                message: lt(
                  'Joylashuvni yoqsangiz, enaganing uyi sizdan necha km uzoqligi ko‘rinadi.',
                  'Turn location on to see how many km away the sitter’s home is.',
                  'Включите геолокацию, чтобы увидеть, в скольких км дом няни.',
                ),
              ),
            if (_atCustomer)
              cCard(
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // The sitter travels to this address, wherever the
                    // customer happens to be while booking.
                    Padding(
                      key: const ValueKey('homeAddressNote'),
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(
                            Icons.info_outline,
                            size: 20,
                            color: listingGold,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              lt(
                                'Hozir turgan joyingizni emas, uyingiz manzilini kiriting — enaga aynan shu manzilga keladi.',
                                'Enter your home address, not where you are now — the sitter comes to this address.',
                                'Укажите адрес дома, а не место, где вы сейчас, — няня приедет именно по этому адресу.',
                              ),
                              style: const TextStyle(
                                fontSize: 13,
                                height: 1.35,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    cRow(
                      Icons.location_on_outlined,
                      _address?['address'] ??
                          lt(
                            'Mijozning uy manzili',
                            'Client’s home address',
                            'Домашний адрес клиента',
                          ),
                    ),
                    cButton(
                      lt(
                        'Manzilni tanlang',
                        'Choose address',
                        'Выберите адрес',
                      ),
                      () async {
                        final value = await pickCareLocation(
                          context,
                          _address == null
                              ? null
                              : CareLocation.fromJson(_address!),
                        );
                        if (value != null && mounted) {
                          setState(() => _address = value.toJson());
                        }
                      },
                      secondary: true,
                    ),
                  ],
                ),
              ),
          ],
          if (_step == 2) ...[
            cText(
              lt(
                'Pasport rasmi ixtiyoriy. Rasm qo‘shmasdan ham davom etishingiz mumkin.',
                'The passport photo is optional. You can continue without it.',
                'Фото паспорта необязательно. Можно продолжить без него.',
              ),
              size: 14,
            ),
            const SizedBox(height: 16),
            for (final p in pets)
              cCard(
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        CustomerPetArt(pet: p),
                        const SizedBox(width: 14),
                        Expanded(
                          child: cText(
                            customerPetName(p),
                            size: 20,
                            bold: true,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    cText(
                      lt(
                        'Hayvon pasporti (ixtiyoriy)',
                        'Pet passport (optional)',
                        'Паспорт питомца (необязательно)',
                      ),
                      bold: true,
                    ),
                    if (_passports[p['id']] != null) ...[
                      const SizedBox(height: 12),
                      CustomerPassportPhoto(photo: _passports[p['id']]!),
                    ],
                    cButton(
                      _passports[p['id']] == null
                          ? lt(
                              'Pasport rasmini qo‘shish',
                              'Add passport photo',
                              'Добавить фото паспорта',
                            )
                          : 'Rasmni almashtirish',
                      _pickingPhoto ? null : () => _pickPassport(p['id']),
                      secondary: true,
                      icon: Icons.add_a_photo_outlined,
                      id: "passport-${p['id']}",
                    ),
                    if (_passports[p['id']] != null)
                      TextButton(
                        onPressed: _pickingPhoto
                            ? null
                            : () => setState(() => _passports.remove(p['id'])),
                        child: Text(
                          lt(
                            'Rasmni olib tashlash',
                            'Remove photo',
                            'Удалить фото',
                          ),
                        ),
                      ),
                  ],
                ),
              ),
          ],
          if (_step == 3) ...[
            cCard(
              Row(
                children: [
                  SitterPortrait(index: widget.sitter['photo']),
                  const SizedBox(width: 12),
                  Expanded(
                    child: cText(widget.sitter['name'], size: 20, bold: true),
                  ),
                ],
              ),
            ),
            for (final selectedPet in pets)
              cCard(
                Row(
                  children: [
                    CustomerPetArt(pet: selectedPet),
                    const SizedBox(width: 12),
                    Expanded(
                      child: cText(
                        customerPetName(selectedPet),
                        size: 20,
                        bold: true,
                      ),
                    ),
                  ],
                ),
              ),
            cCard(
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  cRow(
                    Icons.home_outlined,
                    ct(customerServices[widget.sitter['service']]),
                  ),
                  cRow(
                    Icons.calendar_month_outlined,
                    '${shortDate(_dates!.start.toIso8601String())} — ${shortDate(_dates!.end.toIso8601String())}',
                  ),
                  cRow(
                    Icons.location_on_outlined,
                    '${(_atCustomer ? _address : _sitterHome)?['address'] ?? ''}',
                  ),
                  cRow(
                    Icons.videocam_outlined,
                    lt(
                      'Enaga har kuni 2 ta video yuborishi shart: ertalab 06:00–12:00 va kechqurun 18:00–00:00.',
                      'The sitter must send 2 videos a day: morning 06:00–12:00 and evening 18:00–00:00.',
                      'Няня обязана присылать 2 видео в день: утром 06:00–12:00 и вечером 18:00–00:00.',
                    ),
                  ),
                  const Divider(),
                  cText(
                    lt(
                      '${priceText(widget.sitter['price'])} so‘m × ${pets.length} hayvon × $days kun',
                      '${priceText(widget.sitter['price'])} UZS × ${pets.length} pets × $days days',
                      '${priceText(widget.sitter['price'])} сум × ${pets.length} пит. × $days дн.',
                    ),
                  ),
                  const SizedBox(height: 10),
                  cText(
                    lt(
                      'Jami ${priceText(widget.sitter['price'] * pets.length * days)} so‘m',
                      'Total ${priceText(widget.sitter['price'] * pets.length * days)} UZS',
                      'Итого ${priceText(widget.sitter['price'] * pets.length * days)} сум',
                    ),
                    size: 23,
                    bold: true,
                  ),
                ],
              ),
            ),
            cText(
              lt(
                'So‘rov enaga tasdiqlaganidan keyin qabul qilinadi.',
                'The request is accepted once the sitter confirms it.',
                'Заявка принимается после подтверждения няней.',
              ),
              size: 13,
            ),
            cText(
              lt(
                'Buyurtma berish xizmati hali ulanmagan.',
                'Booking is not connected yet.',
                'Оформление заказов пока не подключено.',
              ),
              size: 12,
            ),
          ],
        ],
      ),
    ),
  );
}

class CustomerBookingSuccess extends StatelessWidget {
  const CustomerBookingSuccess({
    super.key,
    required this.store,
    required this.id,
  });
  final CustomerStore store;
  final String id;
  @override
  Widget build(BuildContext context) => CustomerPage(
    title: 'So‘rov yuborildi',
    children: [
      const SizedBox(height: 24),
      Image.asset('assets/images/service_cat.png', height: 160),
      const Icon(Icons.check_circle_outline, color: listingGold, size: 64),
      const SizedBox(height: 18),
      Center(
        child: cText(
          lt(
            'So‘rovingiz yuborildi',
            'Your request has been sent',
            'Ваша заявка отправлена',
          ),
          size: 24,
          bold: true,
        ),
      ),
      const SizedBox(height: 10),
      Center(
        child: cText(
          lt(
            'Enaga javobini kuting.',
            'Wait for the sitter’s reply.',
            'Дождитесь ответа няни.',
          ),
        ),
      ),
      const SizedBox(height: 24),
      cCard(
        cRow(
          Icons.schedule,
          lt('Kutilmoqda · $id', 'Pending · $id', 'Ожидается · $id'),
        ),
      ),
      cButton(
        lt('Buyurtmani ko‘rish', 'View booking', 'Посмотреть заказ'),
        () => Navigator.of(context).pushReplacement(
          MaterialPageRoute(
            builder: (_) => CustomerBookingDetail(store: store, id: id),
          ),
        ),
      ),
      cButton(
        lt('Bosh sahifaga', 'Back to home', 'На главную'),
        () => Navigator.of(context).popUntil((route) => route.isFirst),
        secondary: true,
      ),
    ],
  );
}
