import 'package:geolocator/geolocator.dart';

import '../../../core/network/app_failure.dart';
import '../domain/location_gateway.dart';
import '../domain/punch_models.dart';

class DeviceLocationGateway implements LocationGateway {
  static const double weakAccuracyM = 25;
  static const int automaticRetries = 2;

  @override
  Future<bool> ensurePermission() async {
    final enabled = await Geolocator.isLocationServiceEnabled();
    if (!enabled) {
      throw const AppFailure(
        FailureKind.validation,
        'location_disabled',
        code: 'location_disabled',
      );
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      throw const AppFailure(
        FailureKind.validation,
        'location_denied',
        code: 'location_denied',
      );
    }
    return permission == LocationPermission.whileInUse ||
        permission == LocationPermission.always;
  }

  @override
  Future<LocationReading> readOnce() async {
    LocationReading? last;
    for (var attempt = 0; attempt <= automaticRetries; attempt++) {
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
        ),
      );
      last = LocationReading(
        lat: position.latitude,
        lng: position.longitude,
        accuracyM: position.accuracy,
        measuredAt: position.timestamp.toUtc(),
      );
      final age = DateTime.now().toUtc().difference(last.measuredAt).inSeconds;
      if (age < 0 || age > 60) {
        continue;
      }
      if (position.accuracy <= weakAccuracyM) {
        return last;
      }
    }
    if (last == null) {
      throw const AppFailure(
        FailureKind.validation,
        'Location reading failed.',
        code: 'gps_failed',
      );
    }
    final age = DateTime.now().toUtc().difference(last.measuredAt).inSeconds;
    if (age < 0 || age > 60) {
      throw const AppFailure(
        FailureKind.validation,
        'location_stale',
        code: 'location_stale',
      );
    }
    throw AppFailure(
      FailureKind.validation,
      'location_weak',
      code: 'location_weak',
    );
  }
}
