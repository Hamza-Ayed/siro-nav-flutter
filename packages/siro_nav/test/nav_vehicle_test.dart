import 'package:flutter_test/flutter_test.dart';
import 'package:siro_nav/siro_nav.dart';

void main() {
  test('car is the reference profile and keeps the original GPS distances', () {
    final config = NavConfig(apiKey: 'k');
    expect(config.vehicleType, NavVehicleType.car);
    expect(config.snapToRouteMeters, 20.0);
    expect(config.offRouteThresholdMeters, 55.0);
  });

  test('motorcycle and bicycle take their own GPS distances by default', () {
    final moto = NavConfig(apiKey: 'k', vehicleType: NavVehicleType.motorcycle);
    expect(moto.snapToRouteMeters, 15.0);
    expect(moto.offRouteThresholdMeters, 50.0);

    final bike = NavConfig(apiKey: 'k', vehicleType: NavVehicleType.bicycle);
    expect(bike.snapToRouteMeters, 12.0);
    expect(bike.offRouteThresholdMeters, 40.0);
  });

  test('an explicit distance overrides the vehicle default', () {
    final bike = NavConfig(
      apiKey: 'k',
      vehicleType: NavVehicleType.bicycle,
      snapToRouteMeters: 30,
      offRouteThresholdMeters: 90,
    );
    expect(bike.snapToRouteMeters, 30.0);
    expect(bike.offRouteThresholdMeters, 90.0);
  });

  test('slower vehicles have smaller camera speed scales', () {
    expect(NavVehicleType.car.speedScale, 1.0);
    expect(NavVehicleType.motorcycle.speedScale, lessThan(1.0));
    expect(NavVehicleType.bicycle.speedScale, lessThan(NavVehicleType.motorcycle.speedScale));
  });
}
