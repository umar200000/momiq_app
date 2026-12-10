import 'dart:async';
import 'connection_status_page.dart';
import '../bookings/presentation/bookings_page.dart' show bookingTime;
import 'package:cryptography/cryptography.dart' show Sha256;
import '../media/presentation/private_api_image.dart';
import 'dart:convert';
import 'package:flutter/material.dart';
import '../profile/presentation/profile_export_tile.dart';
import 'package:flutter/foundation.dart' show mapEquals;
import 'package:image_picker/image_picker.dart';
import '../customer/data/customer_api.dart';
import '../listings/presentation/listing_style.dart' show lt;
import '../wallet/data/receipt_image.dart';
import 'support_controller.dart';
import 'support_resolution.dart';
import 'support_data.dart';
import '../customer/presentation/customer_session_boundary.dart';

String supportState(String value) => switch (value) {
  'waiting_user' => lt(
    'Javobingiz kutilmoqda',
    'Waiting for your reply',
    'Ожидается ваш ответ',
  ),
  'resolved' => lt('Yopilgan', 'Resolved', 'Закрыто'),
  _ => lt('Ko‘rib chiqilmoqda', 'Open', 'На рассмотрении'),
};
String supportError() => lt(
  'Yuklash yoki yuborish amalga oshmadi. Qayta urinib ko‘ring.',
  'Could not load or send. Retry.',
  'Не удалось загрузить или отправить. Повторите.',
);

String supportTargetLabel(String kind, [String? purpose]) => purpose == 'appeal'
    ? lt(
        'Qarorni qayta ko‘rib chiqish',
        'Appeal decision',
        'Обжаловать решение',
      )
    : kind == 'booking_video'
    ? lt(
        'Video hisobotga shikoyat',
        'Report video',
        'Пожаловаться на видеоотчёт',
      )
    : kind == 'review'
    ? lt('Sharhga shikoyat', 'Report review', 'Пожаловаться на отзыв')
    : lt(
        'E’lon yoki profilga shikoyat',
        'Report listing or profile',
        'Пожаловаться на объявление или профиль',
      );

class PublicContentReportButton extends StatefulWidget {
  const PublicContentReportButton({
    super.key,
    required this.api,
    required this.target,
    this.publicPhoto,
    this.compact = false,
  });
  final String? publicPhoto;
  final bool compact;
  final CustomerApi? api;
  final Map<String, String> target;
  @override
  State<PublicContentReportButton> createState() =>
      _PublicContentReportButtonState();
}

class _PublicContentReportButtonState extends State<PublicContentReportButton> {
  final session = CustomerApi.sessionVersion;
  bool get live =>
      session == CustomerApi.sessionVersion &&
      widget.api != null &&
      widget.api!.userId.isNotEmpty &&
      (CustomerApi.active == null || identical(CustomerApi.active, widget.api));
  bool opening = false;

  Future<void> open() async {
    if (!live || opening) return;
    final api = widget.api!, source = Map<String, String>.of(widget.target);
    final photo = widget.publicPhoto;
    final target = {...source};
    if (photo != null) {
      setState(() => opening = true);
      try {
        final digest = await Sha256().hash(base64Decode(photo));
        target['sha256'] = digest.bytes
            .map((b) => b.toRadixString(16).padLeft(2, '0'))
            .join();
      } on FormatException {
        if (mounted && live) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text(supportError())));
        }
        return;
      } finally {
        if (mounted) setState(() => opening = false);
      }
    }
    if (!mounted ||
        !live ||
        !identical(api, widget.api) ||
        widget.publicPhoto != photo ||
        !mapEquals(source, widget.target) ||
        !(ModalRoute.of(context)?.isCurrent ?? true)) {
      return;
    }
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => SupportThreadPage(
          api: api,
          target: target,
          bookingId: target['kind'] == 'dispute_decision' ? target['id'] : null,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final label = widget.publicPhoto == null
        ? supportTargetLabel(widget.target['kind']!, widget.target['purpose'])
        : widget.target['media'] == 'portrait'
        ? lt(
            'Profil rasmiga shikoyat',
            'Report profile photo',
            'Пожаловаться на фото профиля',
          )
        : lt(
            'Uy rasmiga shikoyat',
            'Report home photo',
            'Пожаловаться на фото жилья',
          );
    final callback = live && !opening ? open : null;
    return widget.compact
        ? IconButton(
            onPressed: callback,
            tooltip: label,
            icon: const Icon(Icons.flag_outlined),
          )
        : TextButton.icon(
            onPressed: callback,
            icon: const Icon(Icons.flag_outlined),
            label: Text(label),
          );
  }
}

Widget _supportSessionExpired() => Scaffold(
  appBar: AppBar(title: Text(lt('Yordam', 'Support', 'Поддержка'))),
  body: Center(
    child: Padding(
      padding: const EdgeInsets.all(20),
      child: Text(
        lt(
          'Sessiya o‘zgardi. Yordam bo‘limini qayta oching.',
          'The session changed. Reopen support.',
          'Сессия изменилась. Откройте поддержку заново.',
        ),
      ),
    ),
  ),
);

class SupportPage extends StatelessWidget {
  const SupportPage({super.key, this.api});
  final CustomerApi? api;
  @override
  Widget build(BuildContext context) => CustomerSessionBoundary(
    api: api,
    expired: _supportSessionExpired(),
    child: _BoundSupportPage(key: ObjectKey(api), api: api),
  );
}

class _BoundSupportPage extends StatefulWidget {
  const _BoundSupportPage({super.key, this.api});
  final CustomerApi? api;
  @override
  State<_BoundSupportPage> createState() => _SupportPageState();
}

class _SupportPageState extends State<_BoundSupportPage> {
  CustomerApi? api;
  final items = <SupportJson>[];
  List<SupportJson> legacy = [];
  final session = CustomerApi.sessionVersion;
  bool busy = false, failed = false, loaded = false;
  String? cursor;
  bool get live => mounted && session == CustomerApi.sessionVersion;
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load({bool more = false}) async {
    if (!live || busy || (more && cursor == null)) return;
    setState(() {
      busy = true;
      failed = false;
    });
    try {
      api ??= widget.api ?? await CustomerApi.restore();
      if (api == null) throw StateError('Sign in');
      if (!live) return;
      final before = more ? cursor : null;
      final response = await api!.request(
        'GET',
        '/support${before != null ? '?before=$before' : ''}',
      );
      if (!live) return;
      final result = supportList(response, before: before);
      if (!live) return;
      setState(() {
        if (!more) {
          items.clear();
          legacy = ((result['legacyItems'] ?? []) as List)
              .map((r) => SupportJson.from(r))
              .toList();
        }
        final ids = items.map((r) => r['id']).toSet();
        items.addAll(
          (result['items'] as List)
              .map((r) => SupportJson.from(r))
              .where((r) => ids.add(r['id'])),
        );
        cursor = result['nextCursor'];
        loaded = true;
      });
    } catch (_) {
      if (live) setState(() => failed = true);
    } finally {
      if (live) setState(() => busy = false);
    }
  }

  Future<void> open([String? id]) async {
    if (api == null || !live) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => SupportThreadPage(api: api!, id: id),
      ),
    );
    if (live) await load();
  }

  @override
  Widget build(BuildContext context) {
    if (!live) return _supportSessionExpired();
    return Scaffold(
      appBar: AppBar(
        title: Text(lt('Yordam murojaatlari', 'Support requests', 'Обращения')),
        actions: [
          IconButton(
            tooltip: lt('Yangilash', 'Refresh', 'Обновить'),
            onPressed: busy ? null : load,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(
            lt(
              'Momiq yordam xizmati bilan yozishma. Bu yerda xizmat puli to‘lanmaydi.',
              'Private conversation with Momiq support. No service payment here.',
              'Переписка с поддержкой Momiq. Оплата услуги здесь не проводится.',
            ),
          ),
          const SizedBox(height: 12),
          Text(
            lt(
              'Ish vaqti: dushanba–shanba, 09:00–18:00 (Toshkent vaqti). Murojaatlar 3 ish kunida ko‘rib chiqiladi. Kelmaslik nizosi uchun alohida 48 soatlik muddat saqlanadi.',
              'Support hours: Monday–Saturday, 09:00–18:00 (Tashkent time). Requests are reviewed within 3 working days. No-show disputes retain their separate 48-hour review period.',
              'Поддержка: понедельник–суббота, 09:00–18:00 (время Ташкента). Обращения рассматриваются в течение 3 рабочих дней. Для споров о неявке сохраняется отдельный срок 48 часов.',
            ),
          ),
          if (busy) const LinearProgressIndicator(),
          if (failed) Text(supportError()),
          FilledButton(
            key: const ValueKey('newSupport'),
            onPressed: api == null || busy ? null : () => open(),
            child: Text(lt('Yangi murojaat', 'New request', 'Новое обращение')),
          ),
          if (loaded && items.isEmpty)
            Text(
              lt(
                'Murojaatlar hali yo‘q.',
                'No requests yet.',
                'Обращений пока нет.',
              ),
            ),
          if (legacy.isNotEmpty)
            ExpansionTile(
              title: Text(
                lt(
                  'Oldingi murojaatlar arxivi',
                  'Previous request archive',
                  'Архив прежних обращений',
                ),
              ),
              children: [
                for (final item in legacy)
                  ListTile(title: Text('${item['text'] ?? ''}')),
              ],
            ),
          for (final item in items)
            ListTile(
              title: Text(item['subject']),
              subtitle: Text(
                '${supportState(item['status'])} · ${bookingTime(item['updated'])}',
              ),
              onTap: () => open(item['id']),
            ),
          if (cursor != null)
            TextButton(
              onPressed: busy ? null : () => load(more: true),
              child: Text(lt('Yana', 'More', 'Ещё')),
            ),
          if (api != null) ProfileExportTile(key: ObjectKey(api), api: api!),
          if (api != null)
            ListTile(
              leading: const Icon(Icons.info_outline),
              title: Text(
                lt(
                  'Ilova va ulanish',
                  'App and connection',
                  'Приложение и подключение',
                ),
              ),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => ConnectionStatusPage(api: api!),
                ),
              ),
            ),
          ListTile(
            key: const ValueKey('softwareLicenses'),
            leading: const Icon(Icons.description_outlined),
            title: Text(
              lt(
                'Kutubxonalar litsenziyalari',
                'Software licenses',
                'Лицензии библиотек',
              ),
            ),
            onTap: () =>
                showLicensePage(context: context, applicationName: 'Momiq'),
          ),
        ],
      ),
    );
  }
}

class SupportThreadPage extends StatelessWidget {
  const SupportThreadPage({
    super.key,
    required this.api,
    this.id,
    this.bookingId,
    this.controller,
    this.target,
  });
  final CustomerApi api;
  final String? id, bookingId;
  final SupportController? controller;
  final Map<String, String>? target;
  @override
  Widget build(BuildContext context) => CustomerSessionBoundary(
    api: api,
    expired: _supportSessionExpired(),
    child: _BoundSupportThreadPage(
      key: ValueKey((
        api,
        id,
        bookingId,
        controller,
        target?['kind'],
        target?['id'],
        target?['purpose'],
        target?['revision'],
        target?['media'],
        target?['sha256'],
      )),
      api: api,
      id: id,
      bookingId: bookingId,
      controller: controller,
      target: target,
    ),
  );
}

class _BoundSupportThreadPage extends StatefulWidget {
  const _BoundSupportThreadPage({
    super.key,
    required this.api,
    this.id,
    this.bookingId,
    this.controller,
    this.target,
  });
  final CustomerApi api;
  final String? id, bookingId;
  final SupportController? controller;
  final Map<String, String>? target;
  @override
  State<_BoundSupportThreadPage> createState() => _SupportThreadPageState();
}

class _SupportThreadPageState extends State<_BoundSupportThreadPage> {
  Timer? refreshTimer;
  late final c =
      widget.controller ??
      SupportController(widget.api, widget.id, target: widget.target);
  final message = TextEditingController(), subject = TextEditingController();
  String? image;
  String topic = 'general';
  bool confirmAccountRequest = false;
  bool picking = false;
  bool get live =>
      mounted &&
      c.live &&
      identical(c.api, widget.api) &&
      c.id == widget.id &&
      mapEquals(c.target, widget.target);
  @override
  void initState() {
    super.initState();
    if (widget.bookingId != null) topic = 'booking';
    if (widget.target != null) {
      topic = widget.target!['kind'] == 'dispute_decision'
          ? 'dispute_appeal'
          : 'safety';
      subject.text = supportTargetLabel(
        widget.target!['kind']!,
        widget.target!['purpose'],
      );
    }
    load();
    refreshTimer = Timer.periodic(const Duration(seconds: 15), (_) {
      if (live &&
          widget.id != null &&
          !picking &&
          c.pending == null &&
          (ModalRoute.of(context)?.isCurrent ?? false) &&
          WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
        // Do not restore/replace the text controllers while the user is typing.
        c.load();
      }
    });
  }

  Future<void> load() async {
    if (!live) return;
    await c.load();
    if (!live) return;
    final p = c.pending;
    if (p != null) {
      setState(() {
        message.text = p['text'] ?? '';
        subject.text = p['subject'] ?? '';
        image = p['image'];
        topic = p['topic'] ?? topic;
        confirmAccountRequest = p['confirmAccountRequest'] == true;
      });
    }
  }

  @override
  void dispose() {
    refreshTimer?.cancel();
    message.dispose();
    subject.dispose();
    if (widget.controller == null) c.dispose();
    super.dispose();
  }

  Future<void> pick() async {
    if (!live || picking || c.busy || c.pending != null) return;
    setState(() => picking = true);
    try {
      final file = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 2400,
        maxHeight: 2400,
        requestFullMetadata: false,
      );
      if (file != null) {
        if (await file.length() > 3 * 1024 * 1024) {
          throw const FormatException('size');
        }
        final bytes = await file.readAsBytes();
        await validateReceiptImage(bytes);
        if (live) setState(() => image = base64Encode(bytes));
      }
    } catch (_) {
      if (mounted && live) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              lt(
                'Rasm ochilmadi. PNG/JPEG/WebP, 3 MB gacha.',
                'Could not open image. PNG/JPEG/WebP, up to 3 MB.',
                'Не удалось открыть фото. PNG/JPEG/WebP, до 3 МБ.',
              ),
            ),
          ),
        );
      }
    } finally {
      if (live) setState(() => picking = false);
    }
  }

  Future<void> send() async {
    if (!live || picking) return;
    if (c.pending == null &&
        ((message.text.trim().isEmpty && (image == null || c.target != null)) ||
            (widget.id == null && subject.text.trim().isEmpty))) {
      return;
    }
    final sent = await c.send(
      message.text,
      image,
      subject: subject.text,
      topic: topic,
      confirmAccountRequest: confirmAccountRequest,
      bookingId: widget.bookingId,
    );
    if (!mounted || !live || !sent) return;
    if (widget.id == null) {
      final id = c.data!['ticket']['id'] as String;
      // Keep the caller awaiting this route until the created conversation is
      // closed. Replacing it completes the list's refresh before later replies.
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => SupportThreadPage(api: widget.api, id: id),
        ),
      );
      if (mounted && live && (ModalRoute.of(context)?.isCurrent ?? false)) {
        Navigator.pop(context);
      }
    } else {
      setState(() {
        message.clear();
        image = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: c,
    builder: (context, _) {
      if (!live) return _supportSessionExpired();
      final ticket = c.data?['ticket'];
      final video = c.data?['videoReport'];
      final dispute = c.data?['disputeAppeal'];
      final target =
          c.pending?['target'] ??
          c.data?['target'] ??
          c.target ??
          (dispute != null
              ? {
                  'kind': 'dispute_decision',
                  'purpose': 'appeal',
                  'id': dispute['bookingId'],
                }
              : video == null
              ? null
              : {'kind': 'booking_video', 'id': video['id']});
      final enabled =
          c.live &&
          !c.busy &&
          !picking &&
          c.pending == null &&
          c.error == null &&
          c.data != null;
      return Scaffold(
        appBar: AppBar(
          title: Text(
            ticket?['subject'] ??
                lt('Yangi murojaat', 'New request', 'Новое обращение'),
          ),
          actions: [
            IconButton(
              tooltip: lt('Yangilash', 'Refresh', 'Обновить'),
              onPressed: c.busy ? null : load,
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            if (c.busy) const LinearProgressIndicator(),
            if (c.invalidDraft)
              Text(
                lt(
                  'Saqlangan xabarni o‘qib bo‘lmadi. U yuborilmadi va o‘chirilmadi. Qayta urinishingiz yoki qoralamani tozalab yangi xabar yozishingiz mumkin.',
                  'The saved message could not be read. It was not sent or deleted. Retry, or clear the draft to write a new message.',
                  'Не удалось прочитать сохранённое сообщение. Оно не отправлено и не удалено. Повторите попытку или очистите черновик и напишите новое сообщение.',
                ),
              )
            else if (c.error != null)
              Text(supportError()),
            if (ticket != null) Text(supportState(ticket['status'])),
            if (c.data?['deletionReview']?['state'] ==
                'waiting_for_obligations')
              Text(
                lt(
                  'So‘rovingiz qabul qilindi. Faol bron yoki ochiq nizo yakunlanishi kutilmoqda. Qayta murojaat qilishingiz shart emas.',
                  'Your request was received. It will stay open until your booking or dispute ends. You do not need to submit it again.',
                  'Запрос принят. Он останется открытым до завершения заказа или спора. Повторно подавать его не нужно.',
                ),
              ),
            if (c.data?['deletionReview']?['state'] == 'awaiting_verification')
              Text(
                lt(
                  'Faol bron yoki ochiq nizo yo‘q. So‘rovingiz tekshiruv navbatida.',
                  'There is no active booking or open dispute. Your request is awaiting verification.',
                  'Активных заказов и открытых споров нет. Запрос ожидает проверки.',
                ),
              ),
            if (target != null) ...[
              Text(
                '${supportTargetLabel(target['kind'], target['purpose'])} · #${target['id']}',
                key: const ValueKey('supportTarget'),
              ),
              if (target['media'] != null ||
                  target['snapshot']?['media'] != null)
                Text(
                  lt(
                    'Shikoyat tanlangan ommaviy rasmga bog‘langan.',
                    'This report refers to the selected public photo.',
                    'Обращение связано с выбранным публичным фото.',
                  ),
                ),
              Text(
                target['kind'] == 'dispute_decision'
                    ? lt(
                        'Qaysi qarorga nega rozi emasligingizni yozing. Administrator javob beradi. Buyurtma holati va komissiya bu murojaat orqali o‘zgarmaydi.',
                        'Explain why you disagree with the decision. An administrator will reply. The booking status and commission remain as recorded.',
                        'Объясните, почему вы не согласны с решением. Ответит администратор. Статус заказа и комиссия сохраняются.',
                      )
                    : target['kind'] == 'booking_video'
                    ? lt(
                        'Sababini yozing. Murojaat shu videoga bog‘lanadi. Videoning saqlash muddati avvalgi tartibda davom etadi.',
                        'Describe the issue. The report identifies this video. Its usual retention period applies.',
                        'Опишите причину. Обращение будет связано с этим видео. Срок хранения видео остаётся прежним.',
                      )
                    : target['purpose'] == 'appeal'
                    ? lt(
                        'Qarorga nega rozi emasligingizni yozing. Administrator qayta ko‘rib chiqadi. Murojaat yuborish e’lon yoki sharhni avtomatik tiklamaydi.',
                        'Explain why you disagree. An administrator will review the decision. Submitting an appeal does not automatically restore the listing or review.',
                        'Объясните, почему вы не согласны. Администратор пересмотрит решение. Обращение не восстанавливает объявление или отзыв автоматически.',
                      )
                    : lt(
                        'Sababini yozing. Yordam xizmati ko‘rib chiqadi; shikoyatning o‘zi kontentni yashirmaydi. Rasmdagi muammo bo‘lsa, rasmni ham biriktiring.',
                        'Describe the reason. Support will review it; submitting a report does not hide content. Attach an image if the issue concerns a photo.',
                        'Опишите причину. Поддержка рассмотрит обращение; жалоба не скрывает контент автоматически. Если проблема в фото, приложите изображение.',
                      ),
              ),
            ],
            if (widget.id == null) ...[
              TextField(
                key: const ValueKey('supportSubject'),
                controller: subject,
                enabled: enabled,
                maxLength: 120,
                decoration: InputDecoration(
                  labelText: lt('Mavzu', 'Subject', 'Тема'),
                ),
              ),
              if (target?['kind'] != 'booking_video' &&
                  target?['kind'] != 'dispute_decision')
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  isDense: false,
                  itemHeight: null,
                  initialValue: topic,
                  items: [
                    for (final entry in <String, String>{
                      'general': lt('Umumiy', 'General', 'Общее'),
                      'payment': lt(
                        'Balans / chek',
                        'Balance / receipt',
                        'Баланс / чек',
                      ),
                      'account': lt('Hisob', 'Account', 'Аккаунт'),
                      if (widget.bookingId == null && c.target == null)
                        'account_deletion': lt(
                          'Hisobni o‘chirish so‘rovi',
                          'Request account deletion',
                          'Запрос на удаление аккаунта',
                        ),
                      'safety': lt('Xavfsizlik', 'Safety', 'Безопасность'),
                      if (widget.bookingId != null || topic == 'booking')
                        'booking': lt('Buyurtma', 'Booking', 'Заказ'),
                    }.entries)
                      DropdownMenuItem(
                        value: entry.key,
                        child: Text(entry.value),
                      ),
                  ],
                  onChanged: enabled
                      ? (v) => setState(() {
                          topic = v!;
                          confirmAccountRequest = false;
                          if (topic == 'account_deletion' &&
                              subject.text.trim().isEmpty) {
                            subject.text = lt(
                              'Hisobni o‘chirish so‘rovi',
                              'Request account deletion',
                              'Запрос на удаление аккаунта',
                            );
                          }
                        })
                      : null,
                ),
            ],
            if (widget.id == null && topic == 'account_deletion') ...[
              Text(
                lt(
                  'Faol bron yoki ochiq nizo bo‘lsa ham so‘rov qabul qilinadi. Ular yakunlangach o‘chirish jarayoni shu so‘rov bilan davom etadi. Hisob o‘chirilganda enaga balansida qolgan pul qaytarilmaydi.',
                  'You may request deletion during a booking or dispute. Deletion can proceed on this request once they end. Any unused sitter balance is non-refundable.',
                  'Запрос можно подать во время заказа или спора. После их завершения удаление продолжится по этому же запросу. Остаток на балансе няни не возвращается.',
                ),
              ),
              CheckboxListTile(
                key: const ValueKey('confirmAccountRequest'),
                value: confirmAccountRequest,
                onChanged: enabled
                    ? (v) => setState(() => confirmAccountRequest = v == true)
                    : null,
                title: Text(
                  lt(
                    'Hisobimni o‘chirish bo‘yicha murojaat yuborishni tasdiqlayman.',
                    'I confirm that I want to request account deletion.',
                    'Подтверждаю отправку запроса на удаление моего аккаунта.',
                  ),
                ),
              ),
            ],
            if ((c.pending?['bookingId'] ??
                    widget.bookingId ??
                    ticket?['bookingId']) !=
                null)
              Text(
                '#${c.pending?['bookingId'] ?? widget.bookingId ?? ticket?['bookingId']}',
              ),
            if (c.data?['nextCursor'] != null)
              TextButton(
                onPressed: c.busy ? null : () => c.load(more: true),
                child: Text(
                  lt(
                    'Oldingi xabarlar',
                    'Earlier messages',
                    'Предыдущие сообщения',
                  ),
                ),
              ),
            for (final m in c.data?['items'] ?? [])
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        m['authorRole'] == 'support'
                            ? lt(
                                'Momiq yordam xizmati',
                                'Momiq support',
                                'Поддержка Momiq',
                              )
                            : lt('Siz', 'You', 'Вы'),
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      Text(m['text']),
                      Text(bookingTime(m['created'])),
                      if (m['resolution'] != null)
                        SupportResolution(value: m['resolution']),
                      if (m['hasImage'] == true)
                        SupportImage(
                          api: widget.api,
                          path:
                              '/support/${ticket['id']}/messages/${m['id']}/image',
                        ),
                    ],
                  ),
                ),
              ),
            TextField(
              key: const ValueKey('supportMessage'),
              controller: message,
              enabled: enabled,
              maxLength: 4000,
              minLines: 3,
              maxLines: 6,
              decoration: InputDecoration(
                labelText: target == null
                    ? lt('Xabar', 'Message', 'Сообщение')
                    : lt('Shikoyat sababi', 'Report reason', 'Причина жалобы'),
              ),
            ),
            if (image != null)
              Image.memory(
                base64Decode(image!),
                height: 140,
                errorBuilder: (_, _, _) => Text(supportError()),
              ),
            TextButton.icon(
              onPressed: enabled ? pick : null,
              icon: const Icon(Icons.image),
              label: Text(
                lt('Rasm biriktirish', 'Attach image', 'Прикрепить фото'),
              ),
            ),
            if (image != null)
              TextButton(
                onPressed: enabled ? () => setState(() => image = null) : null,
                child: Text(
                  lt('Rasmni olib tashlash', 'Remove image', 'Убрать фото'),
                ),
              ),
            FilledButton(
              key: const ValueKey('sendSupport'),
              onPressed:
                  c.live &&
                      !c.busy &&
                      !picking &&
                      (enabled || c.pending != null) &&
                      (widget.id != null ||
                          topic != 'account_deletion' ||
                          confirmAccountRequest)
                  ? send
                  : null,
              child: Text(
                c.pending != null
                    ? lt(
                        'Ayni xabarni qayta yuborish',
                        'Retry same message',
                        'Повторить то же сообщение',
                      )
                    : lt('Yuborish', 'Send', 'Отправить'),
              ),
            ),
            if (c.pending != null || c.invalidDraft)
              TextButton(
                onPressed: c.busy ? null : c.discard,
                child: Text(
                  lt(
                    'Qayta yuborish qoralamasini tozalash',
                    'Clear retry draft',
                    'Очистить черновик повтора',
                  ),
                ),
              ),
          ],
        ),
      );
    },
  );
}

class SupportImage extends StatelessWidget {
  const SupportImage({super.key, required this.api, required this.path});
  final CustomerApi api;
  final String path;
  @override
  Widget build(BuildContext context) => PrivateApiImage(
    api: api,
    path: path,
    height: 200,
    label: lt('Rasmni ochish', 'Open image', 'Открыть фото'),
  );
}
