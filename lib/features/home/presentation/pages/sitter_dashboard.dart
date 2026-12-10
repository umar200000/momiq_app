import 'package:flutter/material.dart';
import '../../../customer/data/customer_api.dart';
import '../../../bookings/presentation/bookings_page.dart';
import '../../../listings/presentation/listing_style.dart' show lt;
import '../../../../core/localization/app_language.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/animal_art.dart';

class SitterDashboard extends StatefulWidget {
  const SitterDashboard({
    super.key,
    this.api,
    required this.onOrders,
    required this.onListings,
    required this.onWallet,
    required this.onProfile,
  });
  final CustomerApi? api;
  final VoidCallback onOrders, onListings;
  final Future<void> Function() onWallet, onProfile;
  @override
  State<SitterDashboard> createState() => _SitterDashboardState();
}

class _SitterDashboardState extends State<SitterDashboard>
    with WidgetsBindingObserver {
  Map<String, dynamic>? _data;
  String? _error;
  bool _loading = true;
  int _generation = 0;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _reload();
  }

  @override
  void dispose() {
    _generation++;
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant SitterDashboard old) {
    super.didUpdateWidget(old);
    if (old.api != widget.api) {
      _data = null;
      _reload();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _reload();
  }

  Future<void> _reload() async {
    final generation = ++_generation, session = CustomerApi.sessionVersion;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final api = widget.api;
      if (api == null) throw StateError('No session');
      final result = await api.request('GET', '/me/dashboard');
      if (mounted &&
          generation == _generation &&
          session == CustomerApi.sessionVersion) {
        setState(() => _data = result);
      }
    } catch (_) {
      if (mounted &&
          generation == _generation &&
          session == CustomerApi.sessionVersion) {
        setState(
          () => _error = lt(
            'Ma’lumot yangilanmadi. Qayta urinib ko‘ring.',
            'Could not refresh. Please retry.',
            'Не удалось обновить. Повторите.',
          ),
        );
      }
    } finally {
      if (mounted &&
          generation == _generation &&
          session == CustomerApi.sessionVersion) {
        setState(() => _loading = false);
      }
    }
  }

  Widget _card(List<Widget> children) => Card(
    margin: const EdgeInsets.only(bottom: 20),
    elevation: 0,
    color: const Color(0xFFFFF8EF),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
    child: Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: children,
      ),
    ),
  );
  Widget _heading(String title, IconData icon) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Row(
      children: [
        Icon(icon, size: 22, color: AppColors.brown),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            title,
            style: const TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: AppColors.chocolate,
            ),
          ),
        ),
      ],
    ),
  );
  Widget _note(String value) => Text(
    value,
    style: const TextStyle(fontSize: 13, height: 1.55, color: AppColors.brown),
  );
  String _state(String value) => switch (value) {
    'draft' => lt('Qoralama', 'Draft', 'Черновик'),
    'pending' => lt('Ko‘rib chiqilmoqda', 'Under review', 'На проверке'),
    'approved' => lt('Tasdiqlangan', 'Approved', 'Одобрено'),
    'rejected' => lt('Rad etilgan', 'Rejected', 'Отклонено'),
    'suspended' => lt('To‘xtatilgan', 'Paused', 'Приостановлено'),
    'archived' => lt('Arxivlangan', 'Archived', 'В архиве'),
    _ => value,
  };
  Future<void> _open(Map<String, dynamic> booking) async {
    final api = widget.api;
    if (api == null) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => BookingDetailPage(api: api, id: booking['id']),
      ),
    );
    if (mounted) await _reload();
  }

  Widget _bookings(String title, Map<String, dynamic> section) => _card([
    _heading(title, Icons.event_note_outlined),
    if ((section['items'] as List).isEmpty)
      Text(
        lt(
          'Bu ro‘yxatda buyurtma yo‘q.',
          'No bookings in this list.',
          'В этом списке нет заказов.',
        ),
      ),
    for (final raw in section['items'] as List)
      Builder(
        builder: (context) {
          final b = Map<String, dynamic>.from(raw);
          return ListTile(
            contentPadding: EdgeInsets.zero,
            key: ValueKey('dashboardBooking-${b['id']}'),
            title: Text(
              '${b['peerName']} · ${bookingServiceLabel(b['service'])}',
            ),
            subtitle: Text(
              '${bookingTime(b['startsAt'])} — ${bookingStateLabel(b['status'])}\n${(b['petNames'] as List).join(', ')}${b['overdue'] == true ? '\n${lt('Kelishilgan muddat o‘tgan. Yakun yoki yordam kerak.', 'Agreed end passed. Complete or contact support.', 'Согласованный срок истёк. Завершите или обратитесь за помощью.')}' : ''}',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _open(b),
          );
        },
      ),
    if (section['hasMore'] == true)
      TextButton(
        onPressed: widget.onOrders,
        child: Text(lt('Barcha buyurtmalar', 'All bookings', 'Все заказы')),
      ),
  ]);
  @override
  Widget build(BuildContext context) {
    context.dependOnInheritedWidgetOfExactType<AppLanguage>();
    final data = _data;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                lt('Ish holati', 'Work overview', 'Обзор работы'),
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
            IconButton(
              key: const ValueKey('refreshDashboard'),
              tooltip: lt('Yangilash', 'Refresh', 'Обновить'),
              onPressed: _loading ? null : _reload,
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        if (_loading) const LinearProgressIndicator(),
        if (_error != null)
          _card([
            Text(_error!, key: const ValueKey('dashboardError')),
            if (data != null)
              Text(
                lt(
                  'Quyida oxirgi olingan ma’lumot ko‘rsatilgan.',
                  'The last loaded data is shown below.',
                  'Ниже показаны последние загруженные данные.',
                ),
              ),
          ]),
        if (data != null) ...[
          const SizedBox(height: 8),
          if (data['pendingCount'] == 0 &&
              data['activePetCount'] == 0 &&
              data['activeBookingCount'] == 0 &&
              data['disputedCount'] == 0 &&
              (data['today']['items'] as List).isEmpty &&
              (data['upcoming']['items'] as List).isEmpty)
            _card([
              const Center(child: AnimalArt(index: 1, size: 96)),
              const SizedBox(height: 16),
              Center(
                child: Text(
                  lt(
                    'Hozircha buyurtma yo‘q',
                    'No bookings yet',
                    'Заказов пока нет',
                  ),
                  key: const ValueKey('dashboardEmpty'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 21,
                    fontWeight: FontWeight.w700,
                    color: AppColors.chocolate,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Center(
                child: _note(
                  lt(
                    'Yangi buyurtma kelganda shu yerda ko‘rinadi.',
                    'New bookings will appear here.',
                    'Новые заказы появятся здесь.',
                  ),
                ),
              ),
            ]),
          if ((data['pendingCount'] as num) > 0 ||
              (data['activePetCount'] as num) > 0 ||
              (data['disputedCount'] as num) > 0)
            _card([
              _heading(
                lt('E’tiboringiz kerak', 'At a glance', 'Обратите внимание'),
                Icons.notifications_active_outlined,
              ),
              if ((data['pendingCount'] as num) > 0)
                Text(
                  '${lt('Yangi so‘rovlar', 'New requests', 'Новые запросы')}: ${data['pendingCount']}',
                  key: const ValueKey('dashboardPending'),
                ),
              if ((data['activePetCount'] as num) > 0)
                Padding(
                  padding: const EdgeInsets.only(top: 12, bottom: 12),
                  child: Text(
                    '${lt('Faol parvarishdagi hayvonlar', 'Pets in active care', 'Питомцы на передержке')}: ${data['activePetCount']}',
                  ),
                ),
              if ((data['disputedCount'] as num) > 0)
                Text(
                  '${lt('Nizo ko‘rilmoqda', 'Under review', 'Спор рассматривается')}: ${data['disputedCount']}',
                ),
              TextButton(
                onPressed: widget.onOrders,
                child: Text(
                  lt('Buyurtmalarni ochish', 'Open bookings', 'Открыть заказы'),
                ),
              ),
            ]),
          if ((data['today']['items'] as List).isNotEmpty)
            _bookings(
              lt('Bugungi buyurtmalar', 'Today’s bookings', 'Заказы сегодня'),
              Map<String, dynamic>.from(data['today']),
            ),
          if ((data['upcoming']['items'] as List).isNotEmpty)
            _bookings(
              lt('Yaqin buyurtmalar', 'Upcoming bookings', 'Ближайшие заказы'),
              Map<String, dynamic>.from(data['upcoming']),
            ),
          _card([
            _heading(
              lt('Momiq balansi', 'Momiq balance', 'Баланс Momiq'),
              Icons.account_balance_wallet_outlined,
            ),
            Text(
              bookingMoney(data['balanceMinor']),
              style: const TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.w700,
                color: AppColors.chocolate,
              ),
            ),
            const SizedBox(height: 10),
            if (data['balanceEligible'] != true)
              _note(
                lt(
                  'Yangi mijozlar uchun kamida 15 000 so‘m kerak; mavjud buyurtmalar davom etadi.',
                  'Balance is below 15,000 UZS. Top up to receive new clients; existing bookings continue.',
                  'Баланс ниже 15 000 сум. Пополните для новых клиентов; текущие заказы продолжаются.',
                ),
              ),
            const SizedBox(height: 16),
            OutlinedButton(
              onPressed: () async {
                await widget.onWallet();
                if (mounted) await _reload();
              },
              child: Text(
                lt('Balansni ochish', 'Open balance', 'Открыть баланс'),
              ),
            ),
          ]),
          _card([
            _heading(
              lt('E’lonlaringiz', 'Your services', 'Ваши объявления'),
              Icons.storefront_outlined,
            ),
            if (data['profilePresent'] != true)
              Text(
                lt(
                  'Enaga profilini to‘ldiring.',
                  'Complete your sitter profile.',
                  'Заполните профиль няни.',
                ),
              ),
            if ((data['listings'] as List).isEmpty)
              Text(
                lt(
                  'Hali xizmat e’loni yo‘q.',
                  'No service posted yet.',
                  'Объявлений пока нет.',
                ),
              ),
            for (final item in data['listings'] as List) ...[
              const SizedBox(height: 12),
              Text(
                bookingServiceLabel(item['service']),
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: AppColors.yellow.withValues(alpha: .45),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  _state(item['status']),
                  style: const TextStyle(fontSize: 12),
                ),
              ),
              if ((item['reason'] as String).isNotEmpty &&
                  item['testOnly'] != true)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: _note(item['reason']),
                ),
              if ((item['missing'] as List).isNotEmpty)
                Text(
                  '${lt('Profilning to‘ldirilmagan maydonlari', 'Incomplete profile fields', 'Незаполненные поля профиля')}: ${(item['missing'] as List).length}',
                ),
            ],
            const SizedBox(height: 12),
            TextButton.icon(
              onPressed: widget.onListings,
              icon: const Icon(Icons.arrow_forward_rounded, size: 18),
              label: Text(
                lt('E’lonlarni ochish', 'Open services', 'Открыть объявления'),
              ),
            ),
            const Divider(height: 24),
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              shape: const Border(),
              collapsedShape: const Border(),
              expandedCrossAxisAlignment: CrossAxisAlignment.start,
              title: Text(
                lt('Profil tafsilotlari', 'Profile details', 'Данные профиля'),
                style: const TextStyle(fontSize: 14),
              ),
              children: [
                _note(
                  lt(
                    'Shaxs tekshiruvi yakunlanmagan. TEST tasdiq shaxs tekshiruvi emas.',
                    'Identity verification is incomplete. TEST approval is not identity verification.',
                    'Проверка личности не завершена. Одобрение TEST не является проверкой личности.',
                  ),
                ),
                TextButton(
                  onPressed: () async {
                    await widget.onProfile();
                    if (mounted) await _reload();
                  },
                  child: Text(
                    lt(
                      'Profilni tahrirlash',
                      'Edit profile',
                      'Редактировать профиль',
                    ),
                  ),
                ),
              ],
            ),
          ]),
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: _note(
              '${lt('Yangilangan', 'Updated', 'Обновлено')}: ${bookingTime(data['asOf'])}',
            ),
          ),
        ],
      ],
    );
  }
}
