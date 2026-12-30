import 'package:flutter/material.dart';

import '../localization/app_language.dart';
import 'momiq_shimmer.dart';

const _tone = Color(0xFFE3D7C7);

/// One grey block of a skeleton.
class SkeletonBox extends StatelessWidget {
  const SkeletonBox({
    super.key,
    this.height = 14,
    this.width,
    this.radius = 10,
  });
  final double height;
  final double? width;
  final double radius;
  @override
  Widget build(BuildContext context) => Container(
    height: height,
    width: width,
    decoration: BoxDecoration(
      color: _tone,
      borderRadius: BorderRadius.circular(radius),
    ),
  );
}

/// Shimmers its blocks and tells screen readers that data is on its way.
class MomiqSkeleton extends StatelessWidget {
  const MomiqSkeleton({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => Semantics(
    label: lt('Ma’lumotlar yuklanmoqda', 'Loading', 'Данные загружаются'),
    liveRegion: true,
    child: MomiqShimmer(child: child),
  );
}

Widget _card(Widget child) => Container(
  width: double.infinity,
  margin: const EdgeInsets.only(bottom: 12),
  padding: const EdgeInsets.all(16),
  decoration: BoxDecoration(
    color: const Color(0xFFFAF6F0),
    borderRadius: BorderRadius.circular(22),
  ),
  child: child,
);

/// The shape of a list still loading: cards with a picture and a few lines,
/// as an order, a chat or a listing looks.
class SkeletonList extends StatelessWidget {
  const SkeletonList({super.key, this.count = 3, this.picture = true});
  final int count;
  final bool picture;
  @override
  Widget build(BuildContext context) => MomiqSkeleton(
    child: Column(
      children: [
        for (var i = 0; i < count; i++)
          _card(
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (picture) ...[
                  const SkeletonBox(height: 52, width: 52, radius: 16),
                  const SizedBox(width: 12),
                ],
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SkeletonBox(height: 16, width: 150),
                      SizedBox(height: 10),
                      SkeletonBox(height: 12),
                      SizedBox(height: 8),
                      SkeletonBox(height: 12, width: 110),
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
    ),
  );
}

/// The shape of a profile form still loading: a portrait and its fields.
class SkeletonForm extends StatelessWidget {
  const SkeletonForm({super.key});
  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    physics: const NeverScrollableScrollPhysics(),
    padding: const EdgeInsets.all(20),
    child: MomiqSkeleton(
      child: Column(
        children: [
          const SkeletonBox(height: 96, width: 96, radius: 48),
          const SizedBox(height: 24),
          for (var i = 0; i < 5; i++) ...[
            const Align(
              alignment: Alignment.centerLeft,
              child: SkeletonBox(height: 12, width: 120),
            ),
            const SizedBox(height: 8),
            const SkeletonBox(height: 52, radius: 16),
            const SizedBox(height: 18),
          ],
        ],
      ),
    ),
  );
}

/// The shape of a photo gallery still loading.
class SkeletonGallery extends StatelessWidget {
  const SkeletonGallery({super.key});
  @override
  Widget build(BuildContext context) => MomiqSkeleton(
    child: Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SkeletonBox(height: 16, width: 130),
          const SizedBox(height: 12),
          Row(
            children: [
              for (var i = 0; i < 3; i++)
                const Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(right: 8),
                    child: AspectRatio(
                      aspectRatio: 1,
                      child: SkeletonBox(height: 0, radius: 16),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    ),
  );
}
