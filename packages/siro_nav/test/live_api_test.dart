// وظيفة الملف: اختبار حي اختياري ضد خادم سيرو الفعلي. يُتخطّى بلا مفتاح؛ للتشغيل:
//   SIRO_LIVE_KEY=<key> flutter test test/live_api_test.dart
// يتحقق أن ما يقرؤه siro_nav من الرد الحي كامل: الهندسة، الخطوات، أسهم المسارات، الوقود، البحث والإكمال.
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:siro_nav/siro_nav.dart';

void main() {
  final key = Platform.environment['SIRO_LIVE_KEY'];
  final skip = key == null || key.isEmpty ? 'SIRO_LIVE_KEY not set' : null;
  final config = NavConfig(apiKey: key ?? '');

  test('live route has geometry, steps, lane arrows and fuel', () async {
    final client = RoutingClient(config: config);
    // Arar Street left turn: a road with turn:lanes in OpenStreetMap
    final route = await client.getRoute(
      origin: NavPoint.fromLatLng(31.97, 35.83),
      destination: NavPoint.fromLatLng(31.99, 35.91),
    );
    expect(route.polyline.length, greaterThan(50));
    expect(route.polyline.first.latitude, closeTo(31.97, 0.02));
    expect(route.steps, isNotEmpty);
    expect(route.totalDurationSeconds, greaterThan(60));
    final laned = route.steps.where((s) => s.lanes != null).toList();
    expect(laned, isNotEmpty, reason: 'the Arar Street turn has lane data');
    expect(laned.first.laneHint, isNotEmpty);
    expect(route.details!.fuel!.gasolineLiters, greaterThan(0));
    expect(route.details!.elevation, isNotNull);
  }, skip: skip, timeout: const Timeout(Duration(seconds: 30)));

  test('live bicycle route differs from the car route', () async {
    final o = NavPoint.fromLatLng(31.9539, 35.9106), d = NavPoint.fromLatLng(31.987, 35.871);
    final car = await RoutingClient(config: config).getRoute(origin: o, destination: d);
    final bike = await RoutingClient(
            config: NavConfig(apiKey: key ?? '', vehicleType: NavVehicleType.bicycle))
        .getRoute(origin: o, destination: d);
    expect(bike.totalDurationSeconds, greaterThan(car.totalDurationSeconds * 1.3));
  }, skip: skip, timeout: const Timeout(Duration(seconds: 30)));

  test('live search, autocomplete and reverse return usable places', () async {
    final geo = SiroGeocodingClient(config: config);
    final near = NavPoint.fromLatLng(31.962, 35.921);
    final found = await geo.search('مستشفى الأردن', near: near);
    expect(found, isNotEmpty);
    expect(found.first.latitude, isNot(0));
    final sugg = await geo.autocomplete('كارفور', near: near);
    expect(sugg, isNotEmpty);
    expect(sugg.every((p) => p.latitude != 0 && p.longitude != 0), isTrue,
        reason: 'suggestions carry coordinates so navigation can start');
    final here = await geo.reverse(near);
    expect(here, isNotEmpty);
  }, skip: skip, timeout: const Timeout(Duration(seconds: 30)));
}
