import 'dart:math';
import 'landmarks.dart';

class _Pt {
  final double x, y;
  const _Pt(this.x, this.y);

  _Pt operator +(Object o) => o is _Pt ? _Pt(x + o.x, y + o.y) : this;
}

_Pt _pt(double x, double y) => _Pt(x, y);
_Pt _shift(_Pt p, double dx, [double dy = 0]) => _Pt(p.x + dx, p.y + dy);
_Pt _rotate(_Pt v, double rad) => _Pt(v.x * cos(rad) - v.y * sin(rad), v.x * sin(rad) + v.y * cos(rad));

PoseLandmarks3D _lm(_Pt p) => PoseLandmarks3D(x: p.x, y: p.y, z: 0);

/// Generates synthetic landmark sequences for known-good / known-bad reps of
/// each exercise using a simple 2D forward-kinematics skeleton (all z = 0).
/// Used by (a) the Phase 6 accuracy sanity checks and (b) the in-app
/// "simulate" mode so the feedback loop can be demonstrated without a camera.
class SkeletonGen {
  static const double _l1 = 0.50; // torso (hip->shoulder)
  static const double _l2 = 0.40; // thigh
  static const double _l3 = 0.40; // shank
  static const double _l4 = 0.30; // upper arm
  static const double _l5 = 0.30; // forearm

  PoseData _base(double hipX, double hipY) {
    final hip = _pt(hipX, hipY);
    final l = _shift(hip, -0.08);
    final r = _shift(hip, 0.08);
    final knee = hip + _pt(0, _l2);
    final ankle = knee + _pt(0.02, _l3);
    return PoseData({
      kLeftHip: _lm(l),
      kRightHip: _lm(r),
      kLeftKnee: _lm(_shift(knee, -0.06)),
      kRightKnee: _lm(_shift(knee, 0.06)),
      kLeftAnkle: _lm(_shift(ankle, -0.06)),
      kRightAnkle: _lm(_shift(ankle, 0.06)),
      kLeftHeel: _lm(_shift(ankle, -0.06)),
      kRightHeel: _lm(_shift(ankle, 0.06)),
      kLeftFootIndex: _lm(_shift(ankle, 0.06)),
      kRightFootIndex: _lm(_shift(ankle, 0.06)),
    });
  }

  /// Squat: kneeAngleDeg is the angle at the knee (180 = standing straight,
  /// ~90 = parallel). torsoLeanDeg is forward lean of the torso from vertical.
  PoseData squat(double kneeAngleDeg, {double hipX = 0.5, double hipY = 0.45, double torsoLeanDeg = 30}) {
    final hip = _pt(hipX, hipY);
    final shoulder = hip + _pt(sin(torsoLeanDeg * pi / 180) * _l1, -cos(torsoLeanDeg * pi / 180) * _l1);

    final kRad = kneeAngleDeg * pi / 180;
    final thighDir = _rotate(_pt(0, 1), -kRad + pi / 2);
    final knee = hip + _pt(thighDir.x * _l2, thighDir.y * _l2);
    final shinDir = _rotate(thighDir, pi - kRad);
    final ankle = knee + _pt(shinDir.x * _l3, shinDir.y * _l3);

    final elbow = shoulder + _pt(0.06, _l4);
    final wrist = elbow + _pt(0.04, _l5);

    return PoseData({
      kLeftShoulder: _lm(_shift(shoulder, -0.1)),
      kRightShoulder: _lm(_shift(shoulder, 0.1)),
      kLeftHip: _lm(_shift(hip, -0.08)),
      kRightHip: _lm(_shift(hip, 0.08)),
      kLeftKnee: _lm(_shift(knee, -0.06)),
      kRightKnee: _lm(_shift(knee, 0.06)),
      kLeftAnkle: _lm(_shift(ankle, -0.06)),
      kRightAnkle: _lm(_shift(ankle, 0.06)),
      kLeftHeel: _lm(_shift(ankle, -0.05)),
      kRightHeel: _lm(_shift(ankle, -0.05)),
      kLeftFootIndex: _lm(_shift(ankle, 0.05)),
      kRightFootIndex: _lm(_shift(ankle, 0.05)),
      kLeftElbow: _lm(_shift(elbow, -0.05)),
      kRightElbow: _lm(_shift(elbow, 0.05)),
      kLeftWrist: _lm(_shift(wrist, -0.05)),
      kRightWrist: _lm(_shift(wrist, 0.05)),
    });
  }

  /// Upper-body lifts: elbowAngleDeg is the elbow angle (180 = straight).
  /// shoulderLiftDeg raises the arm toward horizontal/overhead.
  /// torsoLeanDeg tilts the trunk forward (row) or back (press arch).
  PoseData arm(
    double elbowAngleDeg, {
    double hipX = 0.5,
    double hipY = 0.45,
    double torsoLeanDeg = 5,
    double shoulderLiftDeg = 0,
  }) {
    final base = _base(hipX, hipY);
    final hip = _pt(hipX, hipY);
    final shoulder = hip + _pt(sin(torsoLeanDeg * pi / 180) * _l1, -cos(torsoLeanDeg * pi / 180) * _l1);

    final liftRad = shoulderLiftDeg * pi / 180;
    final upperArmDir = _rotate(_pt(0, 1), liftRad);
    final elbow = shoulder + _pt(upperArmDir.x * _l4, upperArmDir.y * _l4);

    final eRad = (180 - elbowAngleDeg) * pi / 180;
    final foreDir = _rotate(upperArmDir, -eRad);
    final wrist = elbow + _pt(foreDir.x * _l5, foreDir.y * _l5);

    return PoseData({
      ...base.landmarks,
      kLeftShoulder: _lm(_shift(shoulder, -0.1)),
      kRightShoulder: _lm(_shift(shoulder, 0.1)),
      kLeftElbow: _lm(_shift(elbow, -0.05)),
      kRightElbow: _lm(_shift(elbow, 0.05)),
      kLeftWrist: _lm(_shift(wrist, -0.05)),
      kRightWrist: _lm(_shift(wrist, 0.05)),
    });
  }
}
