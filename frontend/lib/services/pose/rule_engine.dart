import 'angle_utils.dart';

/// Names of supported exercises. These mirror the backend's SUPPORTED_EXERCISES.
const kExercises = [
  'squat',
  'deadlift',
  'bench_press',
  'overhead_press',
  'barbell_row',
  'bicep_curl',
];

class Deviation {
  final String name;
  final double maxDeviationDeg;
  Deviation(this.name, this.maxDeviationDeg);

  Map<String, dynamic> toJson() => {'name': name, 'maxDeviationDeg': maxDeviationDeg, 'frames': 1};
}

/// Rule-based form check. Evaluates one frame of angle data against hardcoded
/// good/bad thresholds for the given exercise. Returns the list of deviations
/// present in this frame.
///
/// NOTE: only *posture* deviations are computed per-frame. Range-of-motion
/// deviations (depth, lockout, range) are phase-aware and are derived from the
/// rep's min/max metrics at rep end — see `RepTracker.finishRep`.
///
/// All thresholds are documented approximations; they are intentionally simple
/// so they are auditable and testable.
class FormRuleEngine {
  static List<Deviation> check(String exercise, FrameAngles f) {
    switch (exercise) {
      case 'squat':
        return _checkSquat(f);
      case 'deadlift':
        return _checkDeadlift(f);
      case 'bench_press':
        return _checkBench(f);
      case 'overhead_press':
        return _checkOverheadPress(f);
      case 'barbell_row':
        return _checkRow(f);
      case 'bicep_curl':
        return _checkCurl(f);
      default:
        return [];
    }
  }

  static List<Deviation> _checkSquat(FrameAngles f) {
    final d = <Deviation>[];
    // Knees tracking too far forward: shin leans too far from vertical.
    if (f.shinLean > 50) d.add(Deviation('knees_too_far_forward', f.shinLean - 50));
    // Torso collapsing forward: forward lean from vertical > ~55deg.
    if (f.torsoLean > 55) d.add(Deviation('torso_lean_forward', f.torsoLean - 55));
    return d;
  }

  static List<Deviation> _checkDeadlift(FrameAngles f) {
    final d = <Deviation>[];
    // Lower back rounding: torso horizontal while knees are nearly locked.
    if (f.backAngleFromHorizontal < 25 && f.kneeAngle > 140) {
      d.add(Deviation('lower_back_rounding', 25 - f.backAngleFromHorizontal));
    }
    // Hips rising too fast: torso lean from vertical too high early in lift.
    if (f.torsoLean > 70 && f.kneeAngle < 150) d.add(Deviation('hips_rise_fast', f.torsoLean - 70));
    return d;
  }

  static List<Deviation> _checkBench(FrameAngles f) {
    final d = <Deviation>[];
    // Wrist drifting: forearm not vertical under load.
    if (f.wristDrift > 0.15) d.add(Deviation('wrist_drift', f.wristDrift * 100));
    return d;
  }

  static List<Deviation> _checkOverheadPress(FrameAngles f) {
    final d = <Deviation>[];
    // Excessive back arch: torso leaning back from vertical.
    if (f.torsoLean > 15) d.add(Deviation('back_arch', f.torsoLean - 15));
    return d;
  }

  static List<Deviation> _checkRow(FrameAngles f) {
    final d = <Deviation>[];
    // Torso drifting upright during the row.
    if (f.backAngleFromHorizontal > 75) d.add(Deviation('torso_drift_upright', f.backAngleFromHorizontal - 75));
    return d;
  }

  static List<Deviation> _checkCurl(FrameAngles f) {
    final d = <Deviation>[];
    // Swinging: upper arm moving (elbow drifts from the torso side).
    if (f.wristDrift > 0.12) d.add(Deviation('swinging', f.wristDrift * 100));
    // Elbow flares forward: elbow away from torso (approximated by shoulder elevation).
    if (f.shoulderElevation > 25) d.add(Deviation('elbow_flare', f.shoulderElevation - 25));
    return d;
  }

  /// Range-of-motion deviations derived from the rep's min/max metrics.
  /// Only meaningful once a rep has completed.
  static List<Deviation> repEndCheck(String exercise, RepMetrics m) {
    final d = <Deviation>[];
    switch (exercise) {
      case 'squat':
        if ((m.minKneeAngle ?? 180) > 115) d.add(Deviation('not_deep_enough', (m.minKneeAngle ?? 180) - 115));
        break;
      case 'bench_press':
        if ((m.minElbowAngle ?? 180) > 120) d.add(Deviation('partial_range_of_motion', (m.minElbowAngle ?? 180) - 120));
        break;
      case 'overhead_press':
        if ((m.maxElbowAngle ?? 0) < 165) d.add(Deviation('incomplete_lockout', 165 - (m.maxElbowAngle ?? 0)));
        break;
      case 'barbell_row':
        if ((m.minElbowAngle ?? 180) > 100) d.add(Deviation('short_range_curl', (m.minElbowAngle ?? 180) - 100));
        break;
      case 'bicep_curl':
        if ((m.minElbowAngle ?? 180) > 60) d.add(Deviation('incomplete_flexion', (m.minElbowAngle ?? 180) - 60));
        break;
    }
    return d;
  }
}

/// Min/max metrics accumulated over one rep.
class RepMetrics {
  final double? minKneeAngle;
  final double? minHipAngle;
  final double? maxKneeAngle;
  final double? maxElbowAngle;
  final double? minElbowAngle;
  final double? minTorsoLean;
  final double? maxTorsoLean;
  final double? maxBackAngle;
  final double? minBackAngle;

  const RepMetrics({
    this.minKneeAngle,
    this.minHipAngle,
    this.maxKneeAngle,
    this.maxElbowAngle,
    this.minElbowAngle,
    this.minTorsoLean,
    this.maxTorsoLean,
    this.maxBackAngle,
    this.minBackAngle,
  });
}

/// Which angle drives rep counting for each exercise.
class RepDriver {
  final String name; // angle metric used
  final double bottomThreshold; // angle below which we consider "down" complete
  final double topThreshold; // angle above which we consider "up" complete

  const RepDriver(this.name, this.bottomThreshold, this.topThreshold);

  static RepDriver forExercise(String exercise) {
    switch (exercise) {
      case 'squat':
        return const RepDriver('kneeAngle', 120, 165);
      case 'deadlift':
        return const RepDriver('kneeAngle', 120, 165);
      case 'bench_press':
        return const RepDriver('elbowAngle', 95, 165);
      case 'overhead_press':
        return const RepDriver('elbowAngle', 95, 170);
      case 'barbell_row':
        return const RepDriver('elbowAngle', 90, 160);
      case 'bicep_curl':
        return const RepDriver('elbowAngle', 40, 160);
      default:
        return const RepDriver('elbowAngle', 90, 160);
    }
  }

  double valueOf(FrameAngles f) {
    switch (name) {
      case 'kneeAngle':
        return f.kneeAngle;
      case 'elbowAngle':
        return f.elbowAngle;
      default:
        return f.elbowAngle;
    }
  }
}
