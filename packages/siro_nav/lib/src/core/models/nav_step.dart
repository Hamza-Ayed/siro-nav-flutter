/// One lane at the approach to a maneuver (server `lanes`, left to right as
/// drawn by OpenStreetMap `turn:lanes`). [valid] marks lanes that lead to the
/// maneuver; [indications] are the painted arrows (left, through, right, ...).
class NavLane {
  final List<String> indications;
  final bool valid;

  const NavLane({required this.indications, required this.valid});

  static List<NavLane>? listFromJson(dynamic raw) {
    if (raw is! List || raw.isEmpty) return null;
    final out = <NavLane>[];
    for (final l in raw) {
      if (l is! Map) continue;
      final ind = l['indications'];
      out.add(NavLane(
        indications: ind is List ? ind.map((e) => e.toString()).toList() : const ['none'],
        valid: l['valid'] == true,
      ));
    }
    return out.isEmpty ? null : out;
  }
}

/// Single turn-by-turn navigation maneuver step along a route.
class NavStep {
  final int index;
  final String instruction;
  final String streetName;
  final int maneuverType; // GraphHopper / OSRM sign conventions
  final int? exitNumber; // Roundabout exit number (1, 2, 3...)
  final double distanceMeters;
  final double durationSeconds;
  final double lat;
  final double lng;
  final List<int> coordinateInterval; // [startIndex, endIndex] in polyline

  /// Steepest grade on this step, in percent (negative = downhill).
  final double? slopePercent;

  /// Steep-road warning the server attached to this step, if any.
  final String? slopeWarning;

  /// `tunnel` or `bridge` when this maneuver leads into one (server `env_next`).
  final String? envNext;

  /// `kobri` when the bridge is called "كوبري" in this country (Egypt, Saudi Arabia).
  final String? envVariant;

  /// Lane guidance before this maneuver, when the road has `turn:lanes`.
  final List<NavLane>? lanes;

  /// Short spoken-style hint for [lanes] ("استخدم المسارين الأيسرين").
  final String? laneHint;

  const NavStep({
    required this.index,
    required this.instruction,
    this.streetName = '',
    required this.maneuverType,
    this.exitNumber,
    required this.distanceMeters,
    required this.durationSeconds,
    required this.lat,
    required this.lng,
    this.coordinateInterval = const [0, 0],
    this.slopePercent,
    this.slopeWarning,
    this.envNext,
    this.envVariant,
    this.lanes,
    this.laneHint,
  });

  factory NavStep.fromJson(Map<String, dynamic> json, int idx) {
    final interval = json['interval'];
    final intervalList = (interval is List && interval.length >= 2)
        ? [interval[0] as int, interval[1] as int]
        : const [0, 0];

    return NavStep(
      index: idx,
      instruction: json['text']?.toString() ?? '',
      streetName: json['street_name']?.toString() ?? '',
      maneuverType: (json['sign'] as num?)?.toInt() ??
          (json['modifier'] as num?)?.toInt() ??
          0,
      exitNumber: (json['exit_number'] as num?)?.toInt(),
      distanceMeters: (json['distance'] as num?)?.toDouble() ?? 0.0,
      durationSeconds: ((json['time'] as num?)?.toDouble() ?? 0.0) / 1000.0,
      lat: (json['lat'] as num?)?.toDouble() ?? 0.0,
      lng: (json['lng'] as num?)?.toDouble() ?? 0.0,
      coordinateInterval: intervalList,
      envNext: json['env_next']?.toString(),
      envVariant: json['env_variant']?.toString(),
      lanes: NavLane.listFromJson(json['lanes']),
      laneHint: json['lane_hint']?.toString(),
    );
  }
}
