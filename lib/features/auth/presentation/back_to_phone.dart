import 'package:flutter/material.dart';

import '../../role_selection/presentation/pages/role_selection_page.dart';
import 'pages/phone_page.dart';

/// Leaves a registration page for the phone number page of the same role,
/// with the role choice under it. Registration is the only page left when the
/// app reopens on it or an existing account signs in, so a plain pop would
/// have nowhere to go.
void backToPhone(BuildContext context, {required bool customer}) {
  final navigator = Navigator.of(context);
  // Straight after the code the phone page is still underneath, with the
  // number typed into it.
  if (navigator.canPop()) return navigator.pop();
  navigator.pushAndRemoveUntil(
    PageRouteBuilder<void>(
      pageBuilder: (_, _, _) => const RoleSelectionPage(),
      transitionDuration: Duration.zero,
    ),
    (_) => false,
  );
  navigator.push(
    MaterialPageRoute<void>(builder: (_) => PhonePage(customer: customer)),
  );
}

/// Sends the system back gesture of a registration page to [backToPhone].
class BackToPhoneScope extends StatelessWidget {
  const BackToPhoneScope({
    super.key,
    required this.customer,
    required this.child,
  });
  final bool customer;
  final Widget child;
  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) backToPhone(context, customer: customer);
    },
    child: child,
  );
}
