import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/customer_feed_repository.dart';
import '../data/customer_location_service.dart';
import 'customer_widgets.dart';

/// "≈ 2,4 km": distances are straight lines, so they are approximate.
String kmText(num km) {
  final value = km < 10 ? km.toStringAsFixed(1) : km.round().toString();
  return lt(
    '≈ ${value.replaceAll('.', ',')} km',
    '≈ $value km',
    '≈ ${value.replaceAll('.', ',')} км',
  );
}

/// What to tell the user when the position was not found; null when it was.
String? locationProblem(LocationOutcome outcome) => switch (outcome) {
  LocationOutcome.ready => null,
  LocationOutcome.unsupported => lt(
    'Joylashuvni Android yoki iOS qurilmada yoqishingiz mumkin.',
    'Location is available on Android or iOS.',
    'Геолокация доступна на Android или iOS.',
  ),
  LocationOutcome.off => lt(
    'Joylashuv yoqilmadi. Uni yoqsangiz, masofalar ko‘rinadi.',
    'Location was not turned on. Turn it on to see distances.',
    'Геолокация не включена. Включите её, чтобы видеть расстояния.',
  ),
  LocationOutcome.refused || LocationOutcome.blocked => lt(
    'Joylashuv ruxsatisiz ham ilovadan foydalanishingiz mumkin. Ruxsatni keyinroq yoqing.',
    'You can still use the app without location. Allow it later.',
    'Приложением можно пользоваться и без геолокации. Разрешите доступ позже.',
  ),
};

const _askedKey = 'momiq.location.asked';

/// The app offers location by itself once; after that only its cards do.
Future<bool> locationWasOffered() async =>
    (await SharedPreferences.getInstance()).getBool(_askedKey) ?? false;
Future<void> markLocationOffered() async =>
    (await SharedPreferences.getInstance()).setBool(_askedKey, true);

/// Explains why the app wants the position before the system asks for it.
/// True when the user agrees.
Future<bool> showLocationSheet(
  BuildContext context, {
  required String title,
  required String message,
}) async =>
    await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: listingSurface,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.near_me_outlined,
                  color: listingGold,
                  size: 48,
                ),
                const SizedBox(height: 16),
                cText(title, size: 23, bold: true),
                const SizedBox(height: 12),
                cText(message),
                const SizedBox(height: 20),
                cButton(
                  lt(
                    'Joylashuvni yoqish',
                    'Enable location',
                    'Включить геолокацию',
                  ),
                  () => Navigator.pop(context, true),
                  id: 'enableCustomerLocation',
                ),
                TextButton(
                  key: const ValueKey('skipCustomerLocation'),
                  onPressed: () => Navigator.pop(context, false),
                  child: Text(lt('Hozir emas', 'Not now', 'Не сейчас')),
                ),
              ],
            ),
          ),
        ),
      ),
    ) ??
    false;

/// Shown while location is off: what turning it on gives, and the button.
class LocationHintCard extends StatelessWidget {
  const LocationHintCard({
    super.key,
    required this.message,
    required this.onEnable,
    this.busy = false,
  });
  final String message;
  final VoidCallback onEnable;
  final bool busy;
  @override
  Widget build(BuildContext context) => cCard(
    Column(
      key: const ValueKey('locationHint'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(Icons.near_me_outlined, color: listingGold),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: const TextStyle(fontSize: 14, height: 1.35),
              ),
            ),
          ],
        ),
        if (busy)
          const Padding(
            padding: EdgeInsets.only(top: 12),
            child: SkeletonBox(height: 44),
          )
        else
          cButton(
            lt('Joylashuvni yoqish', 'Enable location', 'Включить геолокацию'),
            onEnable,
            secondary: true,
            icon: Icons.my_location_outlined,
            id: 'enableLocationHint',
          ),
      ],
    ),
  );
}

/// Kilometres between two points on the map, in a straight line.
double kmBetween(CustomerCoordinates from, num lat, num lon) =>
    ApiCustomerFeedRepository.km(from, lat, lon);
