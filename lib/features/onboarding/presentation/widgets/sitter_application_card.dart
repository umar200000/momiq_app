import 'package:flutter/material.dart';
import '../../../customer/data/customer_api.dart';
import '../../../listings/presentation/listing_style.dart';
import '../pages/sitter_registration_page.dart';
import 'onboarding_shell.dart';

/// This is the admin's profile decision, never a MyID verification badge.
class SitterApplicationCard extends StatefulWidget {
  const SitterApplicationCard({
    super.key,
    required this.application,
    required this.onRefresh,
  });
  final Map<String, dynamic> application;
  final Future<void> Function() onRefresh;
  @override
  State<SitterApplicationCard> createState() => _SitterApplicationCardState();
}

class _SitterApplicationCardState extends State<SitterApplicationCard> {
  bool _busy = false;
  String? _error;

  Future<void> _resubmit() async {
    if (_busy) return;
    final api = CustomerApi.active;
    final version = CustomerApi.sessionVersion;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (api == null) throw StateError('Missing session');
      final result = await api
          .request('POST', '/me/sitter-application/resubmit', {
            'revision': widget.application['revision'],
            'profileHash': widget.application['profileHash'],
          });
      if (!mounted ||
          version != CustomerApi.sessionVersion ||
          !identical(api, CustomerApi.active)) {
        return;
      }
      if (result['status'] != 'pending' ||
          result['revision'] != widget.application['revision'] + 1) {
        throw StateError('Invalid application receipt');
      }
      await widget.onRefresh();
    } catch (error) {
      if (mounted &&
          version == CustomerApi.sessionVersion &&
          identical(api, CustomerApi.active)) {
        setState(
          () => _error = error is CustomerApiException
              ? error.message
              : lt(
                  'Arizani yuborib bo‘lmadi. Holatni yangilang.',
                  'Could not submit. Refresh the status.',
                  'Не удалось отправить. Обновите статус.',
                ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final status = widget.application['status'];
    final reason = widget.application['reason'] as String? ?? '';
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              status == 'rejected'
                  ? lt(
                      'Enaga arizasi rad etildi',
                      'Sitter application declined',
                      'Заявка няни отклонена',
                    )
                  : status == 'draft'
                  ? lt(
                      'Enaga profilini to‘ldiring',
                      'Complete your sitter profile',
                      'Заполните профиль няни',
                    )
                  : lt(
                      'Admin tasdig‘i kutilmoqda',
                      'Awaiting admin approval',
                      'Ожидается одобрение администратора',
                    ),
              style: profileText(19, bold: true),
            ),
            const SizedBox(height: 8),
            Text(
              lt(
                'Admin ma’lumotlaringiz va rasmlaringizni tekshirib tasdiqlamaguncha e’lon yarata olmaysiz.',
                'You can create listings after an admin reviews and approves your profile and photos.',
                'Создание объявлений откроется после проверки и одобрения данных и фотографий администратором.',
              ),
            ),
            if (reason.isNotEmpty) ...[const SizedBox(height: 8), Text(reason)],
            if (_error != null) Text(_error!),
            TextButton(
              onPressed: _busy ? null : widget.onRefresh,
              child: Text(
                lt('Holatni yangilash', 'Refresh status', 'Обновить статус'),
              ),
            ),
            TextButton(
              onPressed: _busy
                  ? null
                  : () async {
                      await Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const SitterRegistrationPage(),
                        ),
                      );
                      if (mounted) await widget.onRefresh();
                    },
              child: Text(
                lt(
                  'Ma’lumotlarni ko‘rish / to‘ldirish',
                  'Review / complete profile',
                  'Просмотреть / дополнить данные',
                ),
              ),
            ),
            if (status == 'rejected')
              FilledButton(
                onPressed: _busy ? null : _resubmit,
                child: Text(
                  lt(
                    'Qayta tekshiruvga yuborish',
                    'Resubmit for review',
                    'Отправить на повторную проверку',
                  ),
                ),
              ),
            if (_busy) const LinearProgressIndicator(),
          ],
        ),
      ),
    );
  }
}
