/// The kind of vehicle the driver navigates with. It sets the marker shape, how
/// early the chase camera zooms out as speed rises, and the GPS distances used
/// to snap the vehicle to the road and to decide it left the route.
enum NavVehicleType {
  /// Four-wheeled vehicle. The reference profile.
  car(speedScale: 1.0, snapToRouteMeters: 20.0, offRouteThresholdMeters: 55.0),

  /// Motorcycle or scooter. Uses narrower lanes, so it snaps a little closer.
  motorcycle(speedScale: 0.9, snapToRouteMeters: 15.0, offRouteThresholdMeters: 50.0),

  /// Bicycle. Slower, so the camera zooms out only at low speed; GPS drifts more
  /// on paths, so the off-route distance is wider to avoid needless reroutes.
  bicycle(speedScale: 0.35, snapToRouteMeters: 12.0, offRouteThresholdMeters: 40.0);

  const NavVehicleType({
    required this.speedScale,
    required this.snapToRouteMeters,
    required this.offRouteThresholdMeters,
  });

  /// Multiplies the camera's speed bands (70 and 20 km/h for a car).
  final double speedScale;

  /// Default for [NavConfig.snapToRouteMeters].
  final double snapToRouteMeters;

  /// Default for [NavConfig.offRouteThresholdMeters].
  final double offRouteThresholdMeters;
}
