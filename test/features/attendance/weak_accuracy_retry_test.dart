import 'package:dawam/core/network/app_failure.dart';
import 'package:dawam/features/attendance/data/device_location_gateway.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';

class _FakeGeolocator extends GeolocatorPlatform {
  _FakeGeolocator(this.accuracies);

  final List<double> accuracies;
  int reads = 0;

  @override
  Future<bool> isLocationServiceEnabled() async => true;

  @override
  Future<LocationPermission> checkPermission() async =>
      LocationPermission.whileInUse;

  @override
  Future<LocationPermission> requestPermission() async =>
      LocationPermission.whileInUse;

  @override
  Future<Position> getCurrentPosition({
    LocationSettings? locationSettings,
  }) async {
    final accuracy = accuracies[reads.clamp(0, accuracies.length - 1)];
    reads += 1;
    return Position(
      longitude: 0,
      latitude: 0,
      timestamp: DateTime.utc(2026, 12, 24, 10),
      accuracy: accuracy,
      altitude: 0,
      altitudeAccuracy: 0,
      heading: 0,
      headingAccuracy: 0,
      speed: 0,
      speedAccuracy: 0,
    );
  }
}

void main() {
  late GeolocatorPlatform previous;

  setUp(() {
    previous = GeolocatorPlatform.instance;
  });

  tearDown(() {
    GeolocatorPlatform.instance = previous;
  });

  test(
    'weak accuracy retries twice then accepts a recovered reading',
    () async {
      final fake = _FakeGeolocator([40, 30, 8]);
      GeolocatorPlatform.instance = fake;
      final reading = await DeviceLocationGateway().readOnce();
      expect(fake.reads, 3);
      expect(reading.accuracyM, 8);
    },
  );

  test('persistent weak accuracy retries then rejects', () async {
    final fake = _FakeGeolocator([40, 35, 30]);
    GeolocatorPlatform.instance = fake;
    await expectLater(
      DeviceLocationGateway().readOnce(),
      throwsA(
        isA<AppFailure>().having(
          (error) => error.code,
          'code',
          'location_weak',
        ),
      ),
    );
    expect(fake.reads, 3);
  });
}
