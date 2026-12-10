import 'package:flutter/material.dart';
import '../../../core/widgets/owned_dialogs.dart';
import '../../customer/data/customer_api.dart';
import 'session_destination.dart' show SessionRecoveryPage;
import '../../listings/presentation/listing_style.dart' show lt;
import '../../role_selection/presentation/pages/role_selection_page.dart';

/// Exit an incomplete registration, including after a cold start without a
/// previous phone route. Never sign out a replacement session.
class RegistrationExitAction extends StatefulWidget {
  const RegistrationExitAction({
    super.key,
    this.enabled = true,
    this.onBusyChanged,
  });
  final bool enabled;
  final ValueChanged<bool>? onBusyChanged;
  @override
  State<RegistrationExitAction> createState() => _RegistrationExitActionState();
}

class _RegistrationExitActionState extends State<RegistrationExitAction>
    with OwnedDialogs<RegistrationExitAction> {
  final _api = CustomerApi.active;
  final _version = CustomerApi.sessionVersion;
  bool _busy = false;
  bool get _ownsSession =>
      identical(_api, CustomerApi.active) &&
      _version == CustomerApi.sessionVersion;

  Future<void> _exit() async {
    if (_busy ||
        !widget.enabled ||
        !_ownsSession ||
        ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    setState(() => _busy = true);
    widget.onBusyChanged?.call(true);
    final navigator = Navigator.of(context);
    final route = ModalRoute.of(context);
    try {
      final confirmed = await showOwnedDialog<bool>(
        builder: (context) => AlertDialog(
          scrollable: true,
          title: Text(
            lt(
              'Boshqa raqam bilan kirish?',
              'Sign in with another number?',
              'Войти с другим номером?',
            ),
          ),
          content: Text(
            lt(
              'Saqlanmagan forma va shu qurilmadagi qoralamalar o‘chadi. Serverdagi hisob, buyurtmalar va balans saqlanadi.',
              'The unsaved form and drafts on this device will be cleared. Your server account, bookings and balance remain.',
              'Несохранённая форма и черновики на этом устройстве будут удалены. Аккаунт, заказы и баланс на сервере сохранятся.',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(lt('Qolish', 'Stay', 'Остаться')),
            ),
            TextButton(
              key: const ValueKey('confirmRegistrationExit'),
              onPressed: () => Navigator.pop(context, true),
              child: Text(lt('Chiqish', 'Sign out', 'Выйти')),
            ),
          ],
        ),
      );
      if (confirmed != true ||
          !mounted ||
          !_ownsSession ||
          ModalRoute.of(context)?.isCurrent != true) {
        return;
      }
      await CustomerApi.logout();
      // Session invalidation can remove this action from the form before local
      // cleanup finishes. Navigation still belongs to its original route.
      if (!navigator.mounted ||
          CustomerApi.active != null ||
          CustomerApi.sessionVersion != _version + 1 ||
          route?.isCurrent != true) {
        return;
      }
      navigator.pushAndRemoveUntil(
        MaterialPageRoute<void>(builder: (_) => const RoleSelectionPage()),
        (_) => false,
      );
    } catch (_) {
      // clearLocal invalidates the session before platform storage completes.
      // The form may already have removed this action; never leave a dead form
      // or reopen login while private local cleanup is still incomplete.
      if (navigator.mounted &&
          route?.isCurrent == true &&
          CustomerApi.active == null &&
          CustomerApi.sessionVersion == _version + 1) {
        navigator.pushAndRemoveUntil(
          MaterialPageRoute<void>(
            builder: (_) => const SessionRecoveryPage(
              environmentMismatch: false,
              signOutIncomplete: true,
            ),
          ),
          (_) => false,
        );
      } else if (mounted && ModalRoute.of(context)?.isCurrent == true) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              lt(
                'Chiqish tugamadi. Ilovani qayta ochib, qayta urining.',
                'Sign-out did not finish. Reopen the app and retry.',
                'Выход не завершён. Откройте приложение заново и повторите.',
              ),
            ),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
        widget.onBusyChanged?.call(false);
      }
    }
  }

  @override
  Widget build(BuildContext context) => IconButton(
    key: const ValueKey('exitRegistration'),
    tooltip: lt(
      'Boshqa raqam bilan kirish',
      'Use another number',
      'Войти с другим номером',
    ),
    onPressed: widget.enabled && !_busy && _ownsSession ? _exit : null,
    icon: const Icon(Icons.logout),
  );
}
