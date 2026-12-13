# 0.2.2 (2026-12-14)

* Ships `siro_map` 1.3.0: the map design now comes from the Siro server, and the package carries only a basic map
  for a first start without a connection.

# 0.2.1 (2026-12-04)

* **Fix:** lane arrows (`lanes`, `lane_hint`) and tunnel/bridge prompts (`env_next`, `env_variant`) never reached
  the UI from the live server: `RoutingClient.parseRoute` built each `NavStep` by hand and dropped them.
* **Fix:** `NavVehicleType.bicycle` now asks the server for a bike route (`profile=bike`); every request used to be
  routed as a car.
* **Fix:** rerouting after a wrong turn keeps the stops not reached yet (it used to drive straight to the
  destination), and sends the driver's heading and speed so the new route does not start behind the car.
* `getRoute` takes optional `headingDegrees` and `speedKmh`.
* Search suggestions (`autocomplete`) now carry coordinates from the server, so navigation can start from one.
* `test/live_api_test.dart`: opt-in live check (`SIRO_LIVE_KEY=... flutter test test/live_api_test.dart`).

# 0.2.0

- Close maneuvers (<= 100 m and <= 7 s apart) are announced as one sentence ("then ..." clips) instead of cutting each other off.
- Tunnel and bridge guidance (`env_next` from the server): "keep left and enter the tunnel", with distance clips.
- Country wording: "كوبري" instead of "جسر" in Egypt and Saudi Arabia (`env_variant`).
- 38 new clips per voice (Salma and Ahmed).

# 0.1.0

- Initial release of Siro Nav SDK for Flutter.
- Turn-by-turn navigation widget (`SiroNavView`).
- Native Arabic voice guidance engine.
- Turn/maneuver detection and off-route rerouting.
- Simulated route navigation for testing and demos.
- Background location resilience and telemetry.
