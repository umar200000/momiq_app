import '../../../customer/data/customer_location_service.dart';
import '../../../customer/presentation/location_prompt.dart';
import '../../../customer/presentation/customer_widgets.dart' show cNotice;
import '../../../listings/data/listing_store.dart';
import 'package:momiq_app/core/widgets/button_progress.dart';
import '../../../customer/data/customer_api.dart';
import '../../../role_selection/presentation/pages/role_selection_page.dart';
import 'package:momiq_app/core/widgets/momiq_scaffold.dart';
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../profile/presentation/sitter_profile_page.dart';
import '../../../../core/theme/brand_typography.dart';
import '../../../../core/widgets/momiq_logo.dart';
import '../../../listings/presentation/listing_style.dart';
import '../../../listings/presentation/listings_panel.dart';
import '../../../../core/widgets/animal_art.dart';
import 'dart:typed_data';
import '../../data/sitter_work_store.dart';
import '../sitter_work_views.dart';
import '../sitter_home_cards.dart';
import '../sitter_calendar.dart';
import 'package:flutter/material.dart';
import 'package:momiq_app/core/widgets/momiq_empty_state.dart';
import 'package:momiq_app/core/widgets/momiq_skeleton.dart';
import 'package:flutter_svg/flutter_svg.dart';
import '../../../../core/localization/app_language.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../onboarding/presentation/widgets/onboarding_shell.dart';

class SitterHomePage extends StatefulWidget {
  const SitterHomePage({
    super.key,
    this.avatar,
    this.firstName = '',
    this.lastName = '',
    this.careAnimalCount = 0,
    this.locationService,
  });
  final CustomerLocationService? locationService;
  final Uint8List? avatar;
  final String firstName;
  final String lastName;
  final int careAnimalCount;
  @override
  State<SitterHomePage> createState() => _SitterHomePageState();
}

class _SitterHomePageState extends State<SitterHomePage>
    with WidgetsBindingObserver {
  late String _firstName = widget.firstName;
  late String _lastName = widget.lastName;
  Uint8List? _profileAvatar;
  final _work = SitterWorkStore();
  void _workChanged() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    _profileAvatar = widget.avatar;
    _loadProfile();
    _work.addListener(_workChanged);
    _work.load().catchError((_) {});
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _offerLocation());
  }

  late final CustomerLocationService _location =
      widget.locationService ?? CustomerLocationService();

  /// On opening: the position is read if location is already on; otherwise
  /// the app offers once to turn it on, inside the app.
  Future<void> _offerLocation() async {
    try {
      final status = await _location.status();
      if (!mounted || status == CustomerLocationStatus.unsupported) return;
      if (status == CustomerLocationStatus.ready) {
        _work.locate(await _location.current());
        return;
      }
      if (await locationWasOffered() || !mounted) return;
      await markLocationOffered();
      if (!mounted) return;
      final agreed = await showLocationSheet(
        context,
        title: lt(
          'Joylashuvni yoqing',
          'Turn location on',
          'Включите геолокацию',
        ),
        message: lt(
          'Mijoz sizni uyiga chaqirganda, uning uyi sizdan necha km uzoqligini ko‘rasiz. Joylashuvingiz telefonda qoladi va mijozlarga ko‘rsatilmaydi.',
          'When a client asks you to their home, you see how many km away it is. Your position stays on the phone and is not shown to clients.',
          'Когда клиент зовёт вас к себе, вы увидите, в скольких км его дом. Ваше местоположение остаётся в телефоне и не показывается клиентам.',
        ),
      );
      if (!agreed || !mounted) return;
      final answer = await _location.ask();
      if (!mounted) return;
      final problem = locationProblem(answer.outcome);
      if (problem != null) {
        cNotice(context, problem);
        return;
      }
      _work.locate(answer.point);
    } catch (_) {
      // Orders work without it: distances are then counted from the listing.
    }
  }

  /// Polling pauses while the app is in the background; catch up on return.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _work.refresh(orders: true);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _work.removeListener(_workChanged);
    _work.dispose();
    super.dispose();
  }

  List<Map<String, dynamic>> _orders(String status) =>
      _work.bookings.where((b) => b['status'] == status).toList();
  bool get _quiet => _open.isEmpty;

  /// The first answer from the server is still on its way.
  bool get _starting =>
      !_work.loaded && _work.bookings.isEmpty && _work.error == null;

  /// Requests to answer, then accepted orders and pets in care.
  List<Map<String, dynamic>> get _open => [
    ..._orders('pending'),
    ..._orders('accepted'),
    ..._orders('active'),
  ];

  Future<void> _loadProfile() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    final photo = prefs.getString('mock.profile.avatar');
    Uint8List? bytes;
    try {
      if (photo != null) bytes = base64Decode(photo);
    } catch (_) {
      bytes = null;
    }
    setState(() {
      _firstName = prefs.getString('mock.profile.first') ?? widget.firstName;
      _lastName = prefs.getString('mock.profile.last') ?? widget.lastName;
      _profileAvatar = bytes ?? widget.avatar;
    });
  }

  Future<void> _openProfileSection(int section) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => SitterProfilePage(
          section: section,
          firstName: _firstName,
          lastName: _lastName,
          avatar: _profileAvatar,
        ),
      ),
    );
    if (mounted) await _loadProfile();
  }

  bool _loggingOut = false;
  Future<void> _logout() async {
    if (_loggingOut) return;
    setState(() => _loggingOut = true);
    try {
      await CustomerApi.logout();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              t(
                'Ma’lumotlarni tozalab bo‘lmadi. Qayta urinib ko‘ring.',
                'Could not clear your data. Please retry.',
                'Не удалось очистить данные. Повторите.',
              ),
            ),
          ),
        );
      }
      return;
    } finally {
      if (mounted) setState(() => _loggingOut = false);
    }
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute<void>(builder: (_) => const RoleSelectionPage()),
      (_) => false,
    );
  }

  int _tab = 0;
  String t(String uz, String en, String ru) =>
      switch (AppLanguage.current.value) {
        'en' => en,
        'ru' => ru,
        _ => uz,
      };
  String get fullName => '$_firstName $_lastName';
  Widget text(
    String value, {
    double size = 15,
    bool bold = false,
    Color? color,
  }) => Text(
    value,
    style: profileText(size, bold: bold).copyWith(color: color),
    softWrap: true,
  );
  Widget title(String value) => Padding(
    padding: const EdgeInsets.only(top: 24, bottom: 12),
    child: text(value, size: 20, bold: true),
  );
  Widget card(Widget child, {Color color = formSurface}) => Container(
    width: double.infinity,
    margin: const EdgeInsets.only(bottom: 12),
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(22),
      boxShadow: [
        BoxShadow(
          color: AppColors.chocolate.withValues(alpha: .035),
          blurRadius: 18,
          offset: const Offset(0, 6),
        ),
      ],
    ),
    child: child,
  );
  Widget pill(String value, {Color color = AppColors.yellow}) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(10),
    ),
    child: text(value, size: 12, bold: true),
  );
  Widget avatar({double radius = 25}) => CircleAvatar(
    radius: radius,
    backgroundColor: AppColors.yellow,
    backgroundImage: _profileAvatar == null
        ? null
        : MemoryImage(_profileAvatar!),
    child: _profileAvatar == null
        ? const Icon(Icons.person_outline_rounded, color: AppColors.brown)
        : null,
  );
  Widget line(IconData icon, String value) => Padding(
    padding: const EdgeInsets.only(top: 10),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 19, color: AppColors.brown),
        const SizedBox(width: 9),
        Expanded(child: text(value, size: 13, color: AppColors.brown)),
      ],
    ),
  );
  Widget stat(String value, String label, IconData icon) => card(
    Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: AppColors.brown, size: 22),
        const SizedBox(height: 12),
        text(value, size: 23, bold: true),
        const SizedBox(height: 4),
        text(label, size: 12),
      ],
    ),
  );
  Widget pair(Widget left, Widget right) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(child: left),
      const SizedBox(width: 12),
      Expanded(child: right),
    ],
  );

  Widget petArt({double size = 110, bool cat = false}) =>
      AnimalArt(index: cat ? 0 : 1, size: size);
  Widget banner(
    String heading,
    String subtitle, {
    bool cat = false,
    bool petPair = false,
  }) => Container(
    margin: const EdgeInsets.only(bottom: 18),
    padding: const EdgeInsets.fromLTRB(20, 20, 8, 18),
    decoration: BoxDecoration(
      gradient: const LinearGradient(
        colors: [Color(0xFFF6DDA4), Color(0xFFEFC77B)],
      ),
      borderRadius: BorderRadius.circular(28),
    ),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              text(heading, size: 24, bold: true),
              const SizedBox(height: 10),
              text(subtitle, size: 13, color: AppColors.brown),
            ],
          ),
        ),
        petPair
            ? Image.asset(
                'assets/images/home_pet_pair.png',
                width: 120,
                height: 130,
                fit: BoxFit.contain,
              )
            : petArt(size: 110, cat: cat),
      ],
    ),
  );

  Widget roundedViewport(Widget child) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 12),
    child: ClipRRect(
      key: const ValueKey('roundedHomeViewport'),
      borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      child: child,
    ),
  );

  Widget roundedNavigation(Widget child) => ClipRRect(
    key: const ValueKey('roundedHomeNavigation'),
    borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
    child: child,
  );
  List<Widget> overview() => [
    banner(
      t('Xush kelibsiz', 'Welcome', 'Добро пожаловать'),
      t(
        'Mehrli parvarish, baxtli hayvonlar',
        'Loving care, happy pets',
        'Забота с любовью, счастливые питомцы',
      ),
    ),
    // Pets to hand back today come first, then how full the sitter is.
    SitterHandoverReminder(store: _work),
    SitterPlacesCard(store: _work),
    // Which days are free, taken or off; shimmer until the orders are in.
    if (_starting)
      const SkeletonBox(key: ValueKey('calendarShimmer'), height: 320)
    else
      SitterCalendarCard(store: _work),
    if (_starting)
      const SkeletonList(key: ValueKey('sitterHomeShimmer'))
    else if (!_quiet) ...[
      pair(
        stat(
          '${_orders('pending').length}',
          t('Yangi so‘rovlar', 'New requests', 'Новые заявки'),
          Icons.mark_email_unread_outlined,
        ),
        stat(
          '${_orders('accepted').length + _orders('active').length}',
          t('Faol buyurtmalar', 'Active bookings', 'Активные заказы'),
          Icons.pets_outlined,
        ),
      ),
      for (final booking in _open)
        SitterOrderCard(store: _work, booking: booking),
    ] else
      MomiqEmptyState(
        key: const ValueKey('emptyHome'),
        art: 'empty_home',
        title: t(
          'Bugun hammasi tinch',
          'All quiet today',
          'Сегодня всё спокойно',
        ),
        message: t(
          'Yangi buyurtmalar va bugungi ishlaringiz shu yerda ko‘rinadi.',
          'New bookings and today’s tasks will show up here.',
          'Новые заказы и дела на сегодня появятся здесь.',
        ),
      ),
    const SizedBox.shrink(),
  ];
  List<Widget> orders() => [
    if (_starting)
      const SkeletonList(key: ValueKey('sitterOrdersShimmer'), count: 4)
    else if (_work.bookings.isNotEmpty)
      SitterOrdersView(store: _work)
    else
      MomiqEmptyState(
        key: const ValueKey('emptyOrders'),
        art: 'empty_orders',
        title: t(
          'Hali buyurtmalar yo‘q',
          'No bookings yet',
          'Заказов пока нет',
        ),
        message: t(
          'Mijozlar buyurtma berganda, ular shu yerda jamlanadi.',
          'When clients book you, their orders will be collected here.',
          'Когда клиенты оформят заказ, он появится здесь.',
        ),
      ),
  ];
  List<Widget> chats() => [
    if (_starting)
      const SkeletonList(key: ValueKey('sitterChatsShimmer'), count: 4)
    else if (_work.threads.isNotEmpty)
      SitterChatsView(store: _work)
    else
      MomiqEmptyState(
        key: const ValueKey('emptyChats'),
        art: 'empty_chat',
        title: t('Hali suhbatlar yo‘q', 'No chats yet', 'Переписок пока нет'),
        message: t(
          'Mijozlar bilan yozishmalaringiz shu yerda paydo bo‘ladi.',
          'Your conversations with clients will appear here.',
          'Здесь появятся ваши переписки с клиентами.',
        ),
      ),
  ];
  List<Widget> profile() => [
    ListTile(
      key: const ValueKey('sitterLogout'),
      leading: ButtonProgress(
        loading: _loggingOut,
        child: const Icon(Icons.logout),
      ),
      title: Text(t('Chiqish', 'Log out', 'Выйти')),
      onTap: _loggingOut ? null : _logout,
    ),
    banner(
      t('Momiq oilasidasiz', 'Part of Momiq', 'Вы в семье Momiq'),
      t(
        'Mehr ulashadigan insonlar uchun.',
        'For people who love to care.',
        'Для тех, кто любит заботиться.',
      ),
      cat: true,
    ),
    card(
      Row(
        key: const ValueKey('sitterProfileCard'),
        children: [
          Container(
            padding: const EdgeInsets.all(3),
            decoration: const BoxDecoration(
              color: AppColors.yellow,
              shape: BoxShape.circle,
            ),
            child: avatar(radius: 28),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  fullName,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: profileText(18, bold: true),
                ),
                const SizedBox(height: 6),
                pill(t('Enaga', 'Pet sitter', 'Няня')),
              ],
            ),
          ),
        ],
      ),
    ),
    // Each entry keeps its SitterProfilePage section number.
    for (final entry in [
      (
        0,
        (
          Icons.manage_accounts_outlined,
          t('Profilni tahrirlash', 'Edit profile', 'Редактировать профиль'),
        ),
      ),
      (
        2,
        (
          Icons.star_outline_rounded,
          t('Mijozlar fikrlari', 'Client reviews', 'Отзывы клиентов'),
        ),
      ),
      (
        3,
        (
          Icons.notifications_none_rounded,
          t('Bildirishnomalar', 'Notifications', 'Уведомления'),
        ),
      ),
      (4, (Icons.help_outline_rounded, t('Yordam', 'Help', 'Помощь'))),
      (5, (Icons.language_rounded, t('Til', 'Language', 'Язык'))),
    ])
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Material(
          color: formSurface,
          borderRadius: BorderRadius.circular(22),
          clipBehavior: Clip.antiAlias,
          child: ListTile(
            key: ValueKey('profileSection-${entry.$1}'),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 8,
            ),
            leading: Icon(entry.$2.$1, color: AppColors.brown),
            title: text(entry.$2.$2),
            trailing: const Icon(
              Icons.chevron_right_rounded,
              color: AppColors.brown,
            ),
            onTap: () => _openProfileSection(entry.$1),
          ),
        ),
      ),
  ];
  @override
  Widget build(BuildContext context) {
    context.dependOnInheritedWidgetOfExactType<AppLanguage>();
    final labels = [
      t('Bosh sahifa', 'Home', 'Главная'),
      t('Buyurtmalar', 'Bookings', 'Заказы'),
      t('E’lon berish', 'Post a service', 'Объявление'),
      t('Chatlar', 'Chats', 'Чаты'),
      t('Profil', 'Profile', 'Профиль'),
    ];
    const icons = ['home', 'orders', 'listings', 'chat', 'profile'];
    return MomiqScaffold(
      showPetVisitors: true,
      extendBody: true,
      backgroundColor: _tab == 2 ? listingBackground : AppColors.cream,
      body: Stack(
        children: [
          SafeArea(
            bottom: false,
            child: Column(
              children: [
                if (_tab == 2)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 12, 24, 10),
                    child: SizedBox(
                      width: double.infinity,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text('Momiq', style: momiqWordmark(35)),
                              const SizedBox(width: 7),
                              const MomiqLogo(size: 26),
                            ],
                          ),
                          Text(
                            t(
                              'Mehrli parvarish, baxtli hayvonlar',
                              'Loving care, happy pets',
                              'Забота с любовью, счастливые питомцы',
                            ),
                            style: profileText(10),
                          ),
                        ],
                      ),
                    ),
                  )
                else
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
                    child: Row(
                      children: [
                        avatar(),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              text(
                                _tab == 0
                                    ? t(
                                        'Salom, $_firstName!',
                                        'Hello, $_firstName!',
                                        'Здравствуйте, $_firstName!',
                                      )
                                    : labels[_tab],
                                size: 23,
                                bold: true,
                              ),
                              const SizedBox(height: 3),
                              text(fullName, size: 13, color: AppColors.brown),
                            ],
                          ),
                        ),
                        const Icon(
                          Icons.notifications_none_rounded,
                          color: AppColors.brown,
                          size: 27,
                        ),
                      ],
                    ),
                  ),

                if (_work.error != null && _tab != 2 && _tab != 4)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                    child: Row(
                      key: const ValueKey('sitterSyncError'),
                      children: [
                        const Icon(
                          Icons.wifi_off_rounded,
                          size: 18,
                          color: AppColors.brown,
                        ),
                        const SizedBox(width: 8),
                        Expanded(child: text(_work.error!, size: 12)),
                        TextButton(
                          onPressed: () => _work.refresh(orders: true),
                          child: Text(t('Qayta urinish', 'Retry', 'Повторить')),
                        ),
                      ],
                    ),
                  ),
                Expanded(
                  child: roundedViewport(
                    LayoutBuilder(
                      builder: (context, viewport) {
                        final bottom =
                            112 + MediaQuery.viewPaddingOf(context).bottom;
                        // Empty tabs fill the visible area so their message
                        // sits in the middle instead of under the header.
                        final empty =
                            (_tab == 0 && _quiet) ||
                            (_tab == 1 && _work.bookings.isEmpty) ||
                            (_tab == 3 && _work.threads.isEmpty);
                        return RefreshIndicator(
                          color: AppColors.brown,
                          // Every tab but the profile reloads on pull-down.
                          notificationPredicate: (notification) =>
                              _tab != 4 && notification.depth == 0,
                          onRefresh: () => _tab == 2
                              ? ListingStore.instance.reload().catchError(
                                  (_) {},
                                )
                              : _work.refresh(orders: true),
                          child: SingleChildScrollView(
                            key: ValueKey('homeTab-$_tab'),
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: EdgeInsets.fromLTRB(8, 8, 8, bottom),
                            child: Align(
                              alignment: Alignment.topCenter,
                              child: ConstrainedBox(
                                constraints: BoxConstraints(
                                  maxWidth: 560,
                                  minHeight: empty
                                      ? (viewport.maxHeight - 8 - bottom).clamp(
                                          0,
                                          double.infinity,
                                        )
                                      : 0,
                                ),
                                child: Column(
                                  crossAxisAlignment:
                                      empty || (_tab != 2 && _tab != 4)
                                      ? CrossAxisAlignment.stretch
                                      : CrossAxisAlignment.start,
                                  mainAxisAlignment: !empty
                                      ? MainAxisAlignment.start
                                      : _tab == 0
                                      ? MainAxisAlignment.spaceBetween
                                      : MainAxisAlignment.center,
                                  children: switch (_tab) {
                                    0 => overview(),
                                    1 => orders(),
                                    2 => [const ListingsPanel()],
                                    3 => chats(),
                                    _ => profile(),
                                  },
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: roundedNavigation(
        NavigationBar(
          elevation: 0,
          backgroundColor: formSurface,
          indicatorColor: AppColors.yellow,
          selectedIndex: _tab,
          onDestinationSelected: (value) => setState(() {
            _tab = value;
          }),
          labelTextStyle: WidgetStatePropertyAll(profileText(10, bold: true)),
          destinations: List.generate(
            5,
            (index) => NavigationDestination(
              key: ValueKey('homeNav-$index'),
              // New requests are counted on the orders tab until answered.
              icon: Badge(
                key: index == 1 ? const ValueKey('newOrdersBadge') : null,
                isLabelVisible: index == 1 && _orders('pending').isNotEmpty,
                label: Text('${_orders('pending').length}'),
                child: SvgPicture.asset(
                  'assets/svg/nav_${icons[index]}.svg',
                  width: 27,
                  height: 27,
                  excludeFromSemantics: true,
                ),
              ),
              selectedIcon: SvgPicture.asset(
                'assets/svg/nav_${icons[index]}.svg',
                width: 29,
                height: 29,
                colorFilter: const ColorFilter.mode(
                  AppColors.chocolate,
                  BlendMode.srcIn,
                ),
                excludeFromSemantics: true,
              ),
              label: labels[index],
            ),
          ),
        ),
      ),
    );
  }
}
