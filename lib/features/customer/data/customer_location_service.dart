import 'dart:io';
import 'package:geolocator/geolocator.dart';
import '../../listings/data/current_position.dart';
import 'customer_feed_repository.dart';

enum CustomerLocationStatus {
  unsupported,
  disabled,
  denied,
  deniedForever,
  ready,
}

/// How asking for the position ended.
enum LocationOutcome { ready, unsupported, refused, blocked, off }

class LocationAnswer {
  const LocationAnswer(this.outcome, [this.point]);
  final LocationOutcome outcome;
  final CustomerCoordinates? point;
}

class CustomerLocationService {
  /// Asks for the position without leaving the app: the system's permission
  /// dialog, then its dialog that turns the phone's location on.
  Future<LocationAnswer> ask() async {
    var state = await status();
    if (state == CustomerLocationStatus.unsupported) {
      return const LocationAnswer(LocationOutcome.unsupported);
    }
    if (state == CustomerLocationStatus.disabled) {
      // The permission comes first: without it the phone does not offer to
      // turn location on.
      await requestPermission();
      if (!await turnOn()) return const LocationAnswer(LocationOutcome.off);
      state = await status();
    }
    if (state == CustomerLocationStatus.denied) {
      await requestPermission();
      state = await status();
    }
    if (state == CustomerLocationStatus.deniedForever) {
      return const LocationAnswer(LocationOutcome.blocked);
    }
    if (state != CustomerLocationStatus.ready) {
      return const LocationAnswer(LocationOutcome.refused);
    }
    return LocationAnswer(LocationOutcome.ready, await locate());
  }

  /// The position when location is already allowed and on; asks nothing.
  Future<CustomerCoordinates?> current() async {
    try {
      if (await status() != CustomerLocationStatus.ready) return null;
      return await locate();
    } catch (_) {
      return null;
    }
  }

  /// Reading the position while location is off makes Android show its
  /// "turn on location" dialog over the app. True when location is on after.
  Future<bool> turnOn() async {
    try {
      await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.low,
          timeLimit: Duration(seconds: 40),
        ),
      );
    } catch (_) {
      // Declined, or no fix yet: what matters is whether location is on.
    }
    try {
      return await Geolocator.isLocationServiceEnabled();
    } catch (_) {
      return false;
    }
  }

  Future<CustomerLocationStatus> status() async {
    if (!Platform.isAndroid && !Platform.isIOS) {
      return CustomerLocationStatus.unsupported;
    }
    if (!await Geolocator.isLocationServiceEnabled()) {
      return CustomerLocationStatus.disabled;
    }
    return switch (await Geolocator.checkPermission()) {
      LocationPermission.always ||
      LocationPermission.whileInUse => CustomerLocationStatus.ready,
      LocationPermission.deniedForever => CustomerLocationStatus.deniedForever,
      _ => CustomerLocationStatus.denied,
    };
  }

  Future<void> requestPermission() async {
    await Geolocator.requestPermission();
  }

  Future<void> openLocationSettings() async {
    await Geolocator.openLocationSettings();
  }

  Future<void> openAppSettings() async {
    await Geolocator.openAppSettings();
  }

  Future<CustomerCoordinates> locate() async {
    final p = await resolveCurrentPosition();
    return CustomerCoordinates(p.latitude, p.longitude);
  }
}
