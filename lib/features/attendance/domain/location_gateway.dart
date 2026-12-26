import 'punch_models.dart';

abstract class LocationGateway {
  Future<bool> ensurePermission();
  Future<LocationReading> readOnce();
}
