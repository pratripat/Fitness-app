import 'dart:math';
import 'landmarks.dart';

/// Angle in degrees at vertex [a] formed by segments [a]-[b] and [a]-[c].
/// Returns 0..180.
double angleAt(PoseLandmarks3D a, PoseLandmarks3D b, PoseLandmarks3D c) {
  final abx = b.x - a.x, aby = b.y - a.y, abz = b.z - a.z;
  final acx = c.x - a.x, acy = c.y - a.y, acz = c.z - a.z;
  final dot = abx * acx + aby * acy + abz * acz;
  final mag = sqrt(abx * abx + aby * aby + abz * abz) * sqrt(acx * acx + acy * acy + acz * acz);
  if (mag < 1e-9) return 0;
  final cos = (dot / mag).clamp(-1.0, 1.0);
  return acos(cos) * 180 / pi;
}

double _degFromVertical(PoseLandmarks3D top, PoseLandmarks3D bottom) {
  // Angle between the segment top->bottom and the downward vertical (0,1,0).
  final dx = bottom.x - top.x, dy = bottom.y - top.y, dz = bottom.z - top.z;
  final mag = sqrt(dx * dx + dy * dy + dz * dz);
  if (mag < 1e-9) return 0;
  return acos((dy / mag).clamp(-1.0, 1.0)) * 180 / pi;
}

double _degFromHorizontal(PoseLandmarks3D a, PoseLandmarks3D b) {
  final dx = b.x - a.x, dy = b.y - a.y, dz = b.z - a.z;
  final mag = sqrt(dx * dx + dy * dy + dz * dz);
  if (mag < 1e-9) return 0;
  return acos((dx / mag).clamp(-1.0, 1.0)) * 180 / pi;
}

/// Frame-level angles derived from a pose. These are the inputs to the rule
/// engine and the rep tracker. All angles in degrees.
class FrameAngles {
  /// Knee angle (0=fully flexed, 180=straight). Averaged L/R.
  final double kneeAngle;
  /// Hip angle between torso (shoulder-hip) and thigh (hip-knee).
  final double hipAngle;
  /// Elbow angle (0=fully flexed, 180=locked).
  final double elbowAngle;
  /// Forward lean of the torso from vertical (0=upright).
  final double torsoLean;
  /// Shin angle from vertical (0=vertical shin).
  final double shinLean;
  /// Back angle from horizontal (90=upright torso, lower=torso horizontal).
  final double backAngleFromHorizontal;
  /// Arm elevation from torso (0=arm hanging, ~180=overhead).
  final double shoulderElevation;
  /// Horizontal (screen-x) drift of wrist vs elbow, normalized. Used for
  /// curl/row arm stability checks. Positive = wrist further from body.
  final double wristDrift;

  const FrameAngles({
    required this.kneeAngle,
    required this.hipAngle,
    required this.elbowAngle,
    required this.torsoLean,
    required this.shinLean,
    required this.backAngleFromHorizontal,
    required this.shoulderElevation,
    required this.wristDrift,
  });

  static const zero = FrameAngles(
    kneeAngle: 180,
    hipAngle: 180,
    elbowAngle: 180,
    torsoLean: 0,
    shinLean: 0,
    backAngleFromHorizontal: 90,
    shoulderElevation: 0,
    wristDrift: 0,
  );

  /// Compute all frame angles from a pose using the relevant body landmarks.
  /// Uses the side with both landmarks present, averaging when both exist.
  static FrameAngles fromPose(PoseData p) {
    final ls = p[kLeftShoulder], rs = p[kRightShoulder];
    final lh = p[kLeftHip], rh = p[kRightHip];
    final lk = p[kLeftKnee], rk = p[kRightKnee];
    final la = p[kLeftAnkle], ra = p[kRightAnkle];
    final le = p[kLeftElbow], re = p[kRightElbow];
    final lw = p[kLeftWrist], rw = p[kRightWrist];

    if (ls == null || rs == null || lh == null || rh == null || lk == null || rk == null) {
      return FrameAngles.zero;
    }

    final midShoulder = _mid(ls, rs);
    final midHip = _mid(lh, rh);
    final midKnee = _mid(lk, rk);

    final kneeAngle = (la != null && ra != null) ? angleAt(midKnee, midHip, _mid(la, ra)) : 180.0;
    final hipAngle = angleAt(midHip, midShoulder, midKnee);
    final torsoLean = _degFromVertical(midShoulder, midHip);
    final shinLean = (la != null && ra != null) ? _degFromVertical(midKnee, _mid(la, ra)) : 0.0;
    final backAngleFromHorizontal = _degFromHorizontal(midHip, midShoulder);

    final elbowAngle = _avgElbow(le, re, ls, rs, lw, rw);
    final shoulderElevation = _avgElevation(ls, rs, lw, rw, midShoulder);
    final wristDrift = _avgWristDrift(le, re, lw, rw);

    return FrameAngles(
      kneeAngle: kneeAngle,
      hipAngle: hipAngle,
      elbowAngle: elbowAngle,
      torsoLean: torsoLean,
      shinLean: shinLean,
      backAngleFromHorizontal: backAngleFromHorizontal,
      shoulderElevation: shoulderElevation,
      wristDrift: wristDrift,
    );
  }
}

PoseLandmarks3D _mid(PoseLandmarks3D a, PoseLandmarks3D b) =>
    PoseLandmarks3D(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2, z: (a.z + b.z) / 2);

double _avgElbow(PoseLandmarks3D? le, PoseLandmarks3D? re, PoseLandmarks3D? ls, PoseLandmarks3D? rs, PoseLandmarks3D? lw, PoseLandmarks3D? rw) {
  final vals = <double>[];
  if (le != null && ls != null && lw != null) vals.add(angleAt(le, ls, lw));
  if (re != null && rs != null && rw != null) vals.add(angleAt(re, rs, rw));
  if (vals.isEmpty) return 180;
  return vals.reduce((a, b) => a + b) / vals.length;
}

double _avgElevation(PoseLandmarks3D? ls, PoseLandmarks3D? rs, PoseLandmarks3D? lw, PoseLandmarks3D? rw, PoseLandmarks3D midShoulder) {
  final vals = <double>[];
  if (ls != null && lw != null) vals.add(_degFromVertical(midShoulder, lw));
  if (rs != null && rw != null) vals.add(_degFromVertical(midShoulder, rw));
  if (vals.isEmpty) return 0;
  return vals.reduce((a, b) => a + b) / vals.length;
}

double _avgWristDrift(PoseLandmarks3D? le, PoseLandmarks3D? re, PoseLandmarks3D? lw, PoseLandmarks3D? rw) {
  final vals = <double>[];
  if (le != null && lw != null) vals.add((lw.x - le.x).abs());
  if (re != null && rw != null) vals.add((rw.x - re.x).abs());
  if (vals.isEmpty) return 0;
  return vals.reduce((a, b) => a + b) / vals.length;
}
