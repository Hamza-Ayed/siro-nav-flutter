import 'dart:math' as math;
import '../models/nav_step.dart';
import '../events/nav_events.dart';

enum InstructionStage {
  none,
  advance, // e.g. 500m - 1km out
  prepare, // e.g. 150m - 300m out
  immediate, // e.g. 0 - 30m out ("انعطف الآن")
}

/// Dynamic speed-based instruction scheduler.
/// Converts turn distance into time-to-maneuver to alert early on highways and accurately in city streets.
class InstructionScheduler {
  /// Two maneuvers closer than this are announced as one sentence.
  static const double chainMaxGapMeters = 100.0;

  /// ...or when the second one arrives within this many seconds of the first.
  static const double chainMaxGapSeconds = 7.0;

  /// Maneuvers worth announcing; "continue" (0) and via points (5) are not.
  static bool _isSpoken(int maneuverType) => maneuverType != 0 && maneuverType != 5;

  int _lastAnnouncedStepIndex = -1;
  InstructionStage _currentStage = InstructionStage.none;
  final Set<int> _chainedSteps = {};

  void reset() {
    _lastAnnouncedStepIndex = -1;
    _currentStage = InstructionStage.none;
    _chainedSteps.clear();
  }

  /// True when [stepIndex] was already spoken as the tail of a chained
  /// announcement, so its own advance/prepare clips must stay silent.
  bool isChained(int stepIndex) => _chainedSteps.contains(stepIndex);

  /// Gap in meters between [step] and [next] when they must be chained.
  static double? chainGap(NavStep step, NavStep? next, double speedKmh) {
    if (next == null || !_isSpoken(step.maneuverType) || !_isSpoken(next.maneuverType)) {
      return null;
    }
    // Arrival/finish is never a tail: it has its own dedicated clip.
    if (next.maneuverType == 4) return null;
    final gap = _haversine(step.lat, step.lng, next.lat, next.lng);
    final speedMps = math.max(5.0, speedKmh * (1000.0 / 3600.0));
    if (gap <= chainMaxGapMeters && gap / speedMps <= chainMaxGapSeconds) {
      return gap;
    }
    return null;
  }

  static double _haversine(double lat1, double lng1, double lat2, double lng2) {
    const r = 6371000.0;
    double rad(double d) => d * math.pi / 180.0;
    final dLat = rad(lat2 - lat1);
    final dLng = rad(lng2 - lng1);
    final a = math.pow(math.sin(dLat / 2), 2) +
        math.cos(rad(lat1)) * math.cos(rad(lat2)) * math.pow(math.sin(dLng / 2), 2);
    return 2 * r * math.asin(math.min(1.0, math.sqrt(a)));
  }

  /// Evaluates distance and speed to the upcoming maneuver and generates [InstructionEvent] if due.
  InstructionEvent? evaluate({
    required NavStep currentStep,
    required double distanceToStepMeters,
    required double speedKmh,
    NavStep? nextStep,
  }) {
    if (_lastAnnouncedStepIndex != currentStep.index) {
      _lastAnnouncedStepIndex = currentStep.index;
      _currentStage = InstructionStage.none;
    }

    final double? gap = chainGap(currentStep, nextStep, speedKmh);
    InstructionEvent build({
      required double dist,
      required int secs,
      required int priority,
      required int ttl,
    }) {
      if (gap != null) _chainedSteps.add(nextStep!.index);
      return InstructionEvent(
        stepIndex: currentStep.index,
        instruction: currentStep.instruction,
        streetName: currentStep.streetName,
        maneuverType: currentStep.maneuverType,
        exitNumber: currentStep.exitNumber,
        distanceMeters: dist,
        timeSeconds: secs,
        priority: priority,
        ttlSeconds: ttl,
        followUpManeuverType: gap == null ? null : nextStep!.maneuverType,
        followUpExitNumber: gap == null ? null : nextStep!.exitNumber,
        followUpGapMeters: gap,
        followUpEnvNext: gap == null ? null : nextStep!.envNext,
        followUpEnvVariant: gap == null ? null : nextStep!.envVariant,
        envNext: currentStep.envNext,
        envVariant: currentStep.envVariant,
        lanes: currentStep.lanes,
        laneHint: currentStep.laneHint,
      );
    }

    // A step already spoken as the tail of a chained announcement stays
    // silent: repeating it would cut off or echo the sentence just played.
    if (isChained(currentStep.index)) return null;

    // Convert speed to meters per second (minimum speed floor 5 m/s or 18 km/h to prevent division by zero)
    final double speedMps = math.max(5.0, speedKmh * (1000.0 / 3600.0));
    final double timeToTurnSeconds = distanceToStepMeters / speedMps;

    // Stage 3: Immediate maneuver (distance <= 30m OR time <= 3 seconds)
    if (distanceToStepMeters <= 30.0 ||
        (distanceToStepMeters < 50.0 && timeToTurnSeconds <= 3.5)) {
      if (_currentStage != InstructionStage.immediate) {
        _currentStage = InstructionStage.immediate;
        return build(
          dist: distanceToStepMeters,
          secs: timeToTurnSeconds.round(),
          priority: 0,
          ttl: 6,
        );
      }
      return null;
    }

    // Stage 2: Preparation stage (time <= 12 seconds OR distance <= 180m on city streets)
    final double prepareDistThreshold = (speedKmh > 70.0) ? 350.0 : 180.0;
    if (distanceToStepMeters <= prepareDistThreshold &&
        timeToTurnSeconds <= 14.0) {
      if (_currentStage == InstructionStage.none ||
          _currentStage == InstructionStage.advance) {
        _currentStage = InstructionStage.prepare;
        return build(
          dist: distanceToStepMeters,
          secs: timeToTurnSeconds.round(),
          priority: 2,
          ttl: 15,
        );
      }
      return null;
    }

    // Stage 1: Advance announcement (time <= 30 seconds OR distance between 500m and 1000m)
    final double advanceDistThreshold = (speedKmh > 80.0) ? 900.0 : 500.0;
    if (distanceToStepMeters <= advanceDistThreshold &&
        timeToTurnSeconds <= 35.0) {
      if (_currentStage == InstructionStage.none) {
        _currentStage = InstructionStage.advance;
        return build(
          dist: distanceToStepMeters,
          secs: timeToTurnSeconds.round(),
          priority: 2,
          ttl: 25,
        );
      }
    }

    return null;
  }
}
