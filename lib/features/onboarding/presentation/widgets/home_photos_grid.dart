import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../../../core/localization/app_language.dart';
import '../../../../core/theme/app_colors.dart';
import 'onboarding_shell.dart';

const minHomePhotos = 3;
const maxHomePhotos = 9;

/// Home photo gallery shared by sitter registration and profile editing.
class HomePhotosGrid extends StatelessWidget {
  const HomePhotosGrid({
    super.key,
    required this.photos,
    required this.picking,
    required this.onAdd,
    required this.onRemove,
    this.enabled = true,
  });
  final List<Uint8List> photos;
  final bool picking, enabled;
  final VoidCallback onAdd;
  final ValueChanged<int> onRemove;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      GridView.builder(
        shrinkWrap: true,
        padding: EdgeInsets.zero,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: math.max(
          minHomePhotos,
          math.min(maxHomePhotos, photos.length + 1),
        ),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 3,
          crossAxisSpacing: 8,
          mainAxisSpacing: 8,
        ),
        itemBuilder: (context, index) => index < photos.length
            ? Stack(
                fit: StackFit.expand,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: Image.memory(
                      photos[index],
                      fit: BoxFit.cover,
                      gaplessPlayback: true,
                      errorBuilder: (_, _, _) => const ColoredBox(
                        color: formSurface,
                        child: Icon(
                          Icons.broken_image_outlined,
                          color: AppColors.brown,
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    top: 0,
                    right: 0,
                    child: IconButton.filled(
                      key: ValueKey('removeHome-$index'),
                      tooltip: context.tr('Rasmni olib tashlash'),
                      style: IconButton.styleFrom(
                        backgroundColor: AppColors.chocolate.withValues(
                          alpha: .75,
                        ),
                        minimumSize: const Size(40, 40),
                      ),
                      onPressed: enabled ? () => onRemove(index) : null,
                      icon: const Icon(
                        Icons.close_rounded,
                        size: 18,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ],
              )
            : Material(
                color: formSurface,
                borderRadius: BorderRadius.circular(14),
                child: InkWell(
                  key: ValueKey('homeUpload-$index'),
                  borderRadius: BorderRadius.circular(14),
                  onTap: picking || !enabled ? null : onAdd,
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: formBorder),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(
                          Icons.add_photo_alternate_outlined,
                          color: AppColors.brown,
                          size: 30,
                        ),
                        const SizedBox(height: 8),
                        Text('${index + 1}', style: profileText(13)),
                      ],
                    ),
                  ),
                ),
              ),
      ),
      const SizedBox(height: 8),
      Row(
        children: [
          Text(
            context
                .tr('photoTotal')
                .replaceAll('{count}', photos.length.toString()),
            key: const ValueKey('photoCount'),
            style: profileText(13),
          ),
          const Spacer(),
          if (picking)
            const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: AppColors.gold,
              ),
            ),
        ],
      ),
    ],
  );
}
