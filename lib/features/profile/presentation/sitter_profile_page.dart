import 'package:momiq_app/core/widgets/momiq_skeleton.dart';
import 'package:momiq_app/core/widgets/button_progress.dart';
import '../../customer/data/customer_api.dart';
import '../../customer/presentation/order_support.dart';
import 'package:momiq_app/core/widgets/momiq_scaffold.dart';
import 'package:momiq_app/core/widgets/momiq_empty_state.dart';
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/localization/app_language.dart';
import '../../listings/presentation/listing_style.dart';
import '../../onboarding/data/profile_photo_source.dart';
import '../../onboarding/presentation/widgets/home_photos_grid.dart';

class SitterProfilePage extends StatefulWidget {
  const SitterProfilePage({
    super.key,
    required this.section,
    required this.firstName,
    required this.lastName,
    this.avatar,
    this.photoSource,
  });
  final ProfilePhotoSource? photoSource;
  final int section;
  final String firstName, lastName;
  final Uint8List? avatar;
  @override
  State<SitterProfilePage> createState() => _SitterProfilePageState();
}

class _SitterProfilePageState extends State<SitterProfilePage> {
  final _form = GlobalKey<FormState>();
  late final _first = TextEditingController(text: widget.firstName);
  late final _last = TextEditingController(text: widget.lastName);
  final _years = TextEditingController();
  final _about = TextEditingController();
  final _message = TextEditingController();
  Uint8List? _photo;
  late final ProfilePhotoSource _photos =
      widget.photoSource ?? ProfilePhotoSource();
  final List<Uint8List> _home = [];
  final _homeKey = GlobalKey();
  // Home photos live on the server; without a session there is no gallery.
  bool _remote = false, _homeError = false, _choosing = false;
  // Signed in: reviews, notification settings and support go through the server.
  bool _online = false;
  List<Map<String, dynamic>> _reviews = const [];
  bool _loading = true,
      _saving = false,
      _picking = false,
      _orders = true,
      _chat = true,
      _care = true;
  List<bool> _days = [true, true, true, true, true, false, false];
  TimeOfDay _start = const TimeOfDay(hour: 9, minute: 0),
      _end = const TimeOfDay(hour: 18, minute: 0);
  String tr(String uz, String en, String ru) => lt(uz, en, ru);
  String get title => [
    tr('Profilni tahrirlash', 'Edit profile', 'Редактировать профиль'),
    tr('Ish jadvali', 'Availability', 'График работы'),
    tr('Mijozlar fikrlari', 'Client reviews', 'Отзывы клиентов'),
    tr('Bildirishnomalar', 'Notifications', 'Уведомления'),
    tr('Yordam', 'Help', 'Помощь'),
    tr('Til', 'Language', 'Язык'),
  ][widget.section];
  @override
  void initState() {
    super.initState();
    _photo = widget.avatar;
    _load();
  }

  Future<void> _load() async {
    try {
      final p = await SharedPreferences.getInstance();
      final api = await CustomerApi.restore();
      if (api != null && widget.section == 0) {
        final response = await api.request('GET', '/me');
        final account = Map<String, dynamic>.from(response['account']);
        final profile = account['profile'];
        final sitter = account['sitterProfile'] as Map? ?? {};
        _first.text = profile['first'];
        _last.text = profile['last'];
        _photo = profile['photo'] == null
            ? null
            : base64Decode(profile['photo']);
        _years.text = '${sitter['years'] ?? ''}';
        _about.text = sitter['about'] ?? '';
        _remote = true;
        _home
          ..clear()
          ..addAll([
            for (final photo in sitter['homePhotos'] as List? ?? [])
              base64Decode(photo as String),
          ]);
        if (mounted) setState(() => _loading = false);
        return;
      }

      _online = api != null;
      if (api != null && widget.section == 2) {
        final response = await api.request('GET', '/sitter/reviews');
        _reviews = [
          for (final r in response['reviews'] as List? ?? [])
            Map<String, dynamic>.from(r as Map),
        ];
      }
      if (api != null && widget.section == 3) {
        final response = await api.request('GET', '/me');
        final n = response['account']['notifications'] as Map? ?? {};
        _orders = n['orders'] != false;
        _chat = n['chat'] != false;
        _care = n['video'] != false;
        if (mounted) setState(() => _loading = false);
        return;
      }

      _years.text = p.getString('mock.profile.years') ?? '';
      _about.text = p.getString('mock.profile.about') ?? '';
      final days = p.getStringList('mock.profile.days');
      if (days?.length == 7) _days = days!.map((v) => v == 'true').toList();
      _orders = p.getBool('mock.notify.orders') ?? true;
      _chat = p.getBool('mock.notify.chat') ?? true;
      _care = p.getBool('mock.notify.care') ?? true;
      final a = p.getInt('mock.profile.start') ?? 540;
      final b = p.getInt('mock.profile.end') ?? 1080;
      _start = TimeOfDay(hour: a ~/ 60, minute: a % 60);
      _end = TimeOfDay(hour: b ~/ 60, minute: b % 60);
    } catch (_) {
      if (mounted) {
        _notice(
          tr(
            'Yuklanmadi. Qayta urinib ko‘ring.',
            'Could not load. Please retry.',
            'Не удалось загрузить. Повторите.',
          ),
        );
      }
    }
    if (mounted) setState(() => _loading = false);
  }

  void _notice(String value) => ScaffoldMessenger.of(
    context,
  ).showSnackBar(SnackBar(content: Text(value)));
  Future<void> _save() async {
    if (_saving || !(_form.currentState?.validate() ?? true)) return;
    if (widget.section == 0 &&
        _remote &&
        (_home.length < minHomePhotos || _home.length > maxHomePhotos)) {
      setState(() => _homeError = true);
      _notice(
        tr(
          'Kamida 3 ta uy rasmini yuklang.',
          'Add at least 3 home photos.',
          'Добавьте минимум 3 фото дома.',
        ),
      );
      final target = _homeKey.currentContext;
      if (target != null) {
        await Scrollable.ensureVisible(
          target,
          duration: const Duration(milliseconds: 250),
        );
      }
      return;
    }
    if (widget.section == 1 &&
        _days.any((v) => v) &&
        _start.hour * 60 + _start.minute >= _end.hour * 60 + _end.minute) {
      _notice(
        tr(
          'Tugash vaqti boshlanishdan keyin bo‘lsin.',
          'End time must be after start time.',
          'Время окончания должно быть позже начала.',
        ),
      );
      return;
    }
    if (widget.section == 4 && _online) {
      await _sendSupport();
      return;
    }
    if (widget.section == 4) {
      _notice(
        tr(
          'Murojaatlar xizmati hali ulanmagan.',
          'Support is not connected yet.',
          'Служба поддержки пока не подключена.',
        ),
      );
      return;
    }
    setState(() => _saving = true);
    try {
      final p = await SharedPreferences.getInstance();
      final results = <bool>[];
      if (widget.section == 0) {
        final api = await CustomerApi.restore();
        if (api != null) {
          final response = await api.request('GET', '/me');
          final account = Map<String, dynamic>.from(response['account']);
          account['profile'] = {
            'first': _first.text.trim(),
            'last': _last.text.trim(),
            'photo': _photo == null ? null : base64Encode(_photo!),
          };
          account['sitterProfile'] = {
            ...?account['sitterProfile'] as Map?,
            'years': int.tryParse(_years.text),
            'about': _about.text.trim(),
            if (_remote) 'homePhotos': _home.map(base64Encode).toList(),
          };
          final saved = await api.request('PUT', '/me', account);
          await CustomerApi.rememberAccount(
            Map<String, dynamic>.from(saved['account']),
          );
        }

        results.add(
          await p.setString('mock.profile.first', _first.text.trim()),
        );
        results.add(await p.setString('mock.profile.last', _last.text.trim()));
        results.add(
          await p.setString('mock.profile.years', _years.text.trim()),
        );
        results.add(
          await p.setString('mock.profile.about', _about.text.trim()),
        );
        if (_photo != null) {
          results.add(
            await p.setString('mock.profile.avatar', base64Encode(_photo!)),
          );
        }
      } else if (widget.section == 1) {
        results.add(
          await p.setStringList(
            'mock.profile.days',
            _days.map((v) => '$v').toList(),
          ),
        );
        results.add(
          await p.setInt(
            'mock.profile.start',
            _start.hour * 60 + _start.minute,
          ),
        );
        results.add(
          await p.setInt('mock.profile.end', _end.hour * 60 + _end.minute),
        );
      } else if (widget.section == 3) {
        final api = await CustomerApi.restore();
        if (api != null) {
          final response = await api.request('GET', '/me');
          final account = Map<String, dynamic>.from(response['account']);
          account['notifications'] = {
            'orders': _orders,
            'chat': _chat,
            'video': _care,
          };
          final saved = await api.request('PUT', '/me', account);
          await CustomerApi.rememberAccount(
            Map<String, dynamic>.from(saved['account']),
          );
        }
        results.add(await p.setBool('mock.notify.orders', _orders));
        results.add(await p.setBool('mock.notify.chat', _chat));
        results.add(await p.setBool('mock.notify.care', _care));
      }
      if (results.any((ok) => !ok)) throw StateError('Save failed');
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (_) {
      if (mounted) {
        _notice(
          tr(
            'Saqlanmadi. Qayta urinib ko‘ring.',
            'Could not save. Retry.',
            'Не удалось сохранить. Повторите.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _sendSupport() async {
    final message = _message.text.trim();
    if (message.isEmpty) {
      _notice(
        tr(
          'Murojaatingizni yozing.',
          'Write your request.',
          'Напишите обращение.',
        ),
      );
      return;
    }
    setState(() => _saving = true);
    try {
      final api = (await CustomerApi.restore())!;
      final response = await api.request('GET', '/me');
      final account = Map<String, dynamic>.from(response['account']);
      account['support'] = [
        ...account['support'] as List? ?? [],
        {
          'id': DateTime.now().microsecondsSinceEpoch.toString(),
          'text': message,
        },
      ];
      await api.request('PUT', '/me', account);
      if (!mounted) return;
      _message.clear();
      _notice(
        tr(
          'Murojaatingiz adminga yuborildi.',
          'Your request was sent to the admin.',
          'Обращение отправлено администратору.',
        ),
      );
    } catch (_) {
      if (mounted) {
        _notice(
          tr(
            'Yuborilmadi. Qayta urinib ko‘ring.',
            'Not sent. Please retry.',
            'Не отправлено. Повторите.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<ImageSource?> _chooseSource() => showModalBottomSheet<ImageSource>(
    context: context,
    backgroundColor: listingSurface,
    showDragHandle: true,
    builder: (sheetContext) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            key: const ValueKey('photoCamera'),
            leading: const Icon(Icons.camera_alt_outlined),
            title: Text(tr('Kamera', 'Camera', 'Камера')),
            onTap: () => Navigator.pop(sheetContext, ImageSource.camera),
          ),
          ListTile(
            key: const ValueKey('photoGallery'),
            leading: const Icon(Icons.photo_library_outlined),
            title: Text(tr('Galereya', 'Gallery', 'Галерея')),
            onTap: () => Navigator.pop(sheetContext, ImageSource.gallery),
          ),
          const SizedBox(height: 12),
        ],
      ),
    ),
  );

  Future<void> _pickHome() async {
    if (_picking || _choosing || _home.length >= maxHomePhotos) return;
    _choosing = true;
    FocusScope.of(context).unfocus();
    try {
      final source = await _chooseSource();
      if (source == null || !mounted) return;
      // The progress mark appears only once the picker itself is open.
      setState(() => _picking = true);
      final images = await _photos.pickHome(
        maxHomePhotos - _home.length,
        source: source,
      );
      if (!mounted) return;
      final fitting = images.where((image) => image.length <= 3 * 1024 * 1024);
      if (fitting.length < images.length) {
        _notice(
          tr(
            'Rasm 3 MB dan kichik bo‘lishi kerak.',
            'The photo must be smaller than 3 MB.',
            'Фото должно быть меньше 3 МБ.',
          ),
        );
      }
      setState(() {
        _home.addAll(fitting.take(maxHomePhotos - _home.length));
        if (_home.length >= minHomePhotos) _homeError = false;
      });
    } catch (_) {
      if (mounted) {
        _notice(
          tr(
            'Rasm ochilmadi.',
            'Could not open photo.',
            'Не удалось открыть фото.',
          ),
        );
      }
    } finally {
      _choosing = false;
      if (mounted) setState(() => _picking = false);
    }
  }

  Future<void> _pickPhoto() async {
    if (_picking || _choosing) return;
    _picking = true;
    FocusScope.of(context).unfocus();
    try {
      final source = await _chooseSource();
      if (source == null) return;
      final image = await ImagePicker().pickImage(
        source: source,
        maxWidth: 800,
        maxHeight: 800,
        imageQuality: 80,
        requestFullMetadata: false,
      );
      if (image == null) return;
      final bytes = await image.readAsBytes();
      if (!mounted) return;
      if (bytes.length > 3 * 1024 * 1024) {
        _notice(
          tr(
            'Rasm 3 MB dan kichik bo‘lishi kerak.',
            'The photo must be smaller than 3 MB.',
            'Фото должно быть меньше 3 МБ.',
          ),
        );
        return;
      }
      setState(() => _photo = bytes);
    } catch (_) {
      if (mounted) {
        _notice(
          tr(
            'Rasm ochilmadi.',
            'Could not open photo.',
            'Не удалось открыть фото.',
          ),
        );
      }
    } finally {
      _picking = false;
    }
  }

  Widget field(
    TextEditingController controller,
    String label,
    String key, {
    int lines = 1,
    bool number = false,
    bool required = true,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: TextFormField(
      key: ValueKey(key),
      controller: controller,
      maxLines: lines,
      keyboardType: number ? TextInputType.number : TextInputType.text,
      decoration: InputDecoration(
        labelText: label,
        filled: true,
        fillColor: listingSurface,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
      ),
      validator: (value) {
        if (value == null || value.trim().isEmpty) {
          return required
              ? tr('To‘ldiring', 'Required', 'Обязательное поле')
              : null;
        }
        if (number &&
            (int.tryParse(value) == null ||
                int.parse(value) < 0 ||
                int.parse(value) > 80)) {
          return tr(
            '0–80 oralig‘ida kiriting',
            'Enter 0–80',
            'Введите от 0 до 80',
          );
        }
        return null;
      },
    ),
  );
  Widget tile(Widget child) => Card(
    color: listingSurface,
    margin: const EdgeInsets.only(bottom: 12),
    child: child,
  );
  @override
  void dispose() {
    for (final c in [_first, _last, _years, _about, _message]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<String>(
    valueListenable: AppLanguage.current,
    builder: (context, language, _) => MomiqScaffold(
      backgroundColor: listingBackground,
      appBar: AppBar(backgroundColor: listingBackground, title: Text(title)),
      body: _loading
          ? const SkeletonForm(key: ValueKey('profileShimmer'))
          : SafeArea(
              child: Form(
                key: _form,
                child: ListView(
                  padding: const EdgeInsets.all(20),
                  children: [
                    if (widget.section == 0) ...[
                      Center(
                        child: InkWell(
                          onTap: _saving ? null : _pickPhoto,
                          child: Column(
                            children: [
                              CircleAvatar(
                                radius: 46,
                                backgroundColor: listingSurface,
                                backgroundImage: _photo == null
                                    ? null
                                    : MemoryImage(_photo!),
                                child: _photo == null
                                    ? const Icon(Icons.person_outline, size: 42)
                                    : null,
                              ),
                              TextButton.icon(
                                onPressed: _saving ? null : _pickPhoto,
                                icon: const Icon(Icons.photo_camera_outlined),
                                label: Text(
                                  tr(
                                    'Rasmni almashtirish',
                                    'Change photo',
                                    'Изменить фото',
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 20),
                      field(
                        _first,
                        tr('Ism', 'First name', 'Имя'),
                        'profileFirst',
                      ),
                      field(
                        _last,
                        tr('Familiya', 'Last name', 'Фамилия'),
                        'profileLast',
                      ),
                      field(
                        _years,
                        tr(
                          'Tajriba yili',
                          'Years of experience',
                          'Стаж в годах',
                        ),
                        'profileYears',
                        number: true,
                        required: false,
                      ),
                      field(
                        _about,
                        tr(
                          'Tajriba haqida',
                          'About your experience',
                          'Об опыте',
                        ),
                        'profileAbout',
                        lines: 4,
                        required: false,
                      ),
                      if (_remote) ...[
                        const SizedBox(height: 8),
                        Text(
                          tr('Uy rasmlari', 'Home photos', 'Фото дома'),
                          key: _homeKey,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          tr(
                            'Kamida 3 ta, ko‘pi bilan 9 ta.',
                            'At least 3, up to 9 photos.',
                            'От 3 до 9 фотографий.',
                          ),
                          style: TextStyle(
                            fontSize: 13,
                            color: _homeError ? Colors.red.shade700 : null,
                          ),
                        ),
                        const SizedBox(height: 10),
                        HomePhotosGrid(
                          photos: _home,
                          picking: _picking,
                          enabled: !_saving,
                          onAdd: _pickHome,
                          onRemove: (index) =>
                              setState(() => _home.removeAt(index)),
                        ),
                      ],
                    ],
                    if (widget.section == 1) ...[
                      Text(
                        tr(
                          'Qaysi kunlari ishlaysiz?',
                          'Which days do you work?',
                          'В какие дни вы работаете?',
                        ),
                      ),
                      const SizedBox(height: 12),
                      for (var i = 0; i < 7; i++)
                        tile(
                          SwitchListTile(
                            key: ValueKey('workDay-$i'),
                            title: Text(
                              [
                                tr('Dushanba', 'Monday', 'Понедельник'),
                                tr('Seshanba', 'Tuesday', 'Вторник'),
                                tr('Chorshanba', 'Wednesday', 'Среда'),
                                tr('Payshanba', 'Thursday', 'Четверг'),
                                tr('Juma', 'Friday', 'Пятница'),
                                tr('Shanba', 'Saturday', 'Суббота'),
                                tr('Yakshanba', 'Sunday', 'Воскресенье'),
                              ][i],
                            ),
                            value: _days[i],
                            onChanged: _saving
                                ? null
                                : (v) => setState(() => _days[i] = v),
                          ),
                        ),
                      for (final start in [true, false])
                        tile(
                          ListTile(
                            title: Text(
                              start
                                  ? tr('Boshlanish', 'Start', 'Начало')
                                  : tr('Tugash', 'End', 'Окончание'),
                            ),
                            trailing: Text(
                              (start ? _start : _end).format(context),
                            ),
                            onTap: _saving
                                ? null
                                : () async {
                                    final value = await showTimePicker(
                                      context: context,
                                      initialTime: start ? _start : _end,
                                    );
                                    if (value != null && mounted) {
                                      setState(() {
                                        if (start) {
                                          _start = value;
                                        } else {
                                          _end = value;
                                        }
                                      });
                                    }
                                  },
                          ),
                        ),
                    ],
                    if (widget.section == 2 && _reviews.isEmpty)
                      Center(
                        child: MomiqEmptyState(
                          key: const ValueKey('emptyReviews'),
                          art: 'empty_reviews',
                          title: tr(
                            'Hali sharh yo‘q',
                            'No reviews yet',
                            'Отзывов пока нет',
                          ),
                          message: tr(
                            'Buyurtma tugagach, mijozlar qoldirgan baho va fikrlar shu yerda ko‘rinadi.',
                            'Ratings and reviews from clients appear here after a booking is completed.',
                            'Оценки и отзывы клиентов появятся здесь после завершения заказа.',
                          ),
                        ),
                      ),
                    if (widget.section == 2)
                      for (final review in _reviews)
                        tile(
                          Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${review['author'] ?? ''}'.trim().isEmpty
                                      ? tr('Mijoz', 'Client', 'Клиент')
                                      : '${review['author']}',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Row(
                                  children: [
                                    for (var i = 1; i <= 5; i++)
                                      Icon(
                                        i <= (review['stars'] as int? ?? 0)
                                            ? Icons.star_rounded
                                            : Icons.star_outline_rounded,
                                        size: 20,
                                        color: listingGold,
                                      ),
                                  ],
                                ),
                                if ('${review['text'] ?? ''}'.isNotEmpty) ...[
                                  const SizedBox(height: 8),
                                  Text('${review['text']}'),
                                ],
                              ],
                            ),
                          ),
                        ),
                    if (widget.section == 3) ...[
                      tile(
                        SwitchListTile(
                          key: const ValueKey('notifyOrders'),
                          title: Text(
                            tr(
                              'Yangi buyurtmalar',
                              'New bookings',
                              'Новые заказы',
                            ),
                          ),
                          value: _orders,
                          onChanged: _saving
                              ? null
                              : (v) => setState(() => _orders = v),
                        ),
                      ),
                      tile(
                        SwitchListTile(
                          title: Text(
                            tr(
                              'Chat xabarlari',
                              'Chat messages',
                              'Сообщения чата',
                            ),
                          ),
                          value: _chat,
                          onChanged: _saving
                              ? null
                              : (v) => setState(() => _chat = v),
                        ),
                      ),
                      tile(
                        SwitchListTile(
                          title: Text(
                            tr(
                              'Parvarish eslatmalari',
                              'Care reminders',
                              'Напоминания об уходе',
                            ),
                          ),
                          value: _care,
                          onChanged: _saving
                              ? null
                              : (v) => setState(() => _care = v),
                        ),
                      ),
                      Text(
                        tr(
                          'Push xabarlar hali ulanmagan.',
                          'Push notifications are not connected yet.',
                          'Push-уведомления пока не подключены.',
                        ),
                      ),
                    ],
                    if (widget.section == 4) ...[
                      tile(
                        ExpansionTile(
                          title: Text(
                            tr(
                              'E’lon qanday yaratiladi?',
                              'How do I create a listing?',
                              'Как создать объявление?',
                            ),
                          ),
                          children: [
                            Padding(
                              padding: const EdgeInsets.all(16),
                              child: Text(
                                tr(
                                  'E’lon berish bo‘limida xizmatni tanlang va majburiy maydonlarni to‘ldiring.',
                                  'Choose a service in Listings and fill in the required fields.',
                                  'Выберите услугу в объявлениях и заполните обязательные поля.',
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      tile(
                        ExpansionTile(
                          title: Text(
                            tr(
                              'Parvarish vazifalari qayerda?',
                              'Where are care tasks?',
                              'Где задачи по уходу?',
                            ),
                          ),
                          children: [
                            Padding(
                              padding: const EdgeInsets.all(16),
                              child: Text(
                                tr(
                                  'Bosh sahifada Bugungi parvarish kartasini bosing.',
                                  'Tap Today’s care on the home page.',
                                  'Нажмите «Уход сегодня» на главной.',
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SupportCard(),
                      field(
                        _message,
                        tr('Murojaatingiz', 'Your request', 'Ваше обращение'),
                        'supportMessage',
                        lines: 4,
                      ),
                    ],
                    if (widget.section == 5) ...[
                      for (final item in [
                        ('uz', 'O‘zbekcha'),
                        ('ru', 'Русский'),
                        ('en', 'English'),
                      ])
                        tile(
                          ListTile(
                            key: ValueKey('language-${item.$1}'),
                            title: Text(item.$2),
                            trailing: Icon(
                              language == item.$1
                                  ? Icons.radio_button_checked
                                  : Icons.radio_button_off,
                              color: listingGold,
                            ),
                            onTap: () async {
                              await AppLanguage.select(item.$1);
                            },
                          ),
                        ),
                    ],
                    if ([0, 1, 3, 4].contains(widget.section)) ...[
                      const SizedBox(height: 16),
                      FilledButton(
                        key: const ValueKey('saveProfileSection'),
                        onPressed: _saving ? null : _save,
                        style: FilledButton.styleFrom(
                          backgroundColor: listingGold,
                          minimumSize: const Size(0, 50),
                        ),
                        child: ButtonProgress(
                          loading: _saving,
                          child: Text(
                            _saving
                                ? tr('Saqlanmoqda…', 'Saving…', 'Сохранение…')
                                : tr('Saqlash', 'Save', 'Сохранить'),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
    ),
  );
}
