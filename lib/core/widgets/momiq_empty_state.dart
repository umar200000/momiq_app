import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../features/onboarding/presentation/widgets/onboarding_shell.dart';
import '../theme/app_colors.dart';

/// Centered illustration, title and hint for a screen that has no content yet.
class MomiqEmptyState extends StatelessWidget {
  const MomiqEmptyState({
    super.key,
    required this.art,
    required this.title,
    required this.message,
  });

  /// File name in assets/svg without the extension, e.g. `empty_orders`.
  final String art;
  final String title, message;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SvgPicture.asset(
          'assets/svg/$art.svg',
          width: 136,
          height: 136,
          excludeFromSemantics: true,
        ),
        const SizedBox(height: 18),
        Text(
          title,
          textAlign: TextAlign.center,
          style: profileText(20, bold: true),
        ),
        const SizedBox(height: 8),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 300),
          child: Text(
            message,
            textAlign: TextAlign.center,
            style: profileText(
              14,
            ).copyWith(color: AppColors.brown, height: 1.45),
          ),
        ),
      ],
    ),
  );
}
