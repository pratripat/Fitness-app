import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../services/pose/landmarks.dart';

/// Stick-figure + joint overlay of the detected pose, drawn in the same
/// coordinate box as the camera preview (so it tracks the body).
///
/// [mirrored] flips the drawing horizontally; set it for the front camera,
/// whose preview is selfie-mirrored, so the skeleton stays on the body.
class PoseOverlay extends StatelessWidget {
  final List<PoseLandmarks3D> landmarks;
  final bool mirrored;
  const PoseOverlay({super.key, this.landmarks = const [], this.mirrored = false});

  static const _bones = [
    // face -> shoulders
    (kNose, kLeftEar),
    (kNose, kRightEar),
    (kLeftEar, kLeftShoulder),
    (kRightEar, kRightShoulder),
    (kLeftShoulder, kRightShoulder),
    // arms
    (kLeftShoulder, kLeftElbow),
    (kLeftElbow, kLeftWrist),
    (kRightShoulder, kRightElbow),
    (kRightElbow, kRightWrist),
    // shoulders -> hips
    (kLeftShoulder, kLeftHip),
    (kRightShoulder, kRightHip),
    (kLeftHip, kRightHip),
    // legs
    (kLeftHip, kLeftKnee),
    (kRightHip, kRightKnee),
    (kLeftKnee, kLeftAnkle),
    (kRightKnee, kRightAnkle),
    (kLeftAnkle, kLeftHeel),
    (kRightAnkle, kRightHeel),
    (kLeftHeel, kLeftFootIndex),
    (kRightHeel, kRightFootIndex),
  ];

  @override
  Widget build(BuildContext context) {
    if (landmarks.isEmpty) return const SizedBox.shrink();
    final map = <int, PoseLandmarks3D>{};
    for (var i = 0; i < landmarks.length; i++) {
      map[i] = landmarks[i];
    }
    return IgnorePointer(
      child: CustomPaint(painter: _PosePainter(map, mirrored: mirrored)),
    );
  }
}

class _PosePainter extends CustomPainter {
  final Map<int, PoseLandmarks3D> lms;
  final bool mirrored;
  _PosePainter(this.lms, {required this.mirrored});

  Offset _at(int idx, Size size) {
    final l = lms[idx];
    if (l == null) return Offset.zero;
    final x = mirrored ? size.width - l.x * size.width : l.x * size.width;
    return Offset(x, l.y * size.height);
  }

  bool _has(int idx) => lms[idx] != null;

  @override
  void paint(Canvas canvas, Size size) {
    final boneGlow = Paint()
      ..color = const Color(0x334CD964)
      ..strokeWidth = 13
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    final bone = Paint()
      ..color = const Color(0xFF4CD964)
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    final jointEdge = Paint()
      ..color = const Color(0xFF111111)
      ..strokeWidth = 1.5
      ..style = PaintingStyle.stroke;
    final joint = Paint()
      ..color = const Color(0xFFFFD740)
      ..style = PaintingStyle.fill;
    final bodyFill = Paint()..color = const Color(0x264CE08A);

    // Translucent torso + leg silhouette so it reads as a body, not just bars.
    if (_has(kLeftShoulder) && _has(kRightShoulder) && _has(kLeftHip) && _has(kRightHip)) {
      final p = Path()
        ..moveTo(_at(kLeftShoulder, size).dx, _at(kLeftShoulder, size).dy)
        ..lineTo(_at(kRightShoulder, size).dx, _at(kRightShoulder, size).dy)
        ..lineTo(_at(kRightHip, size).dx, _at(kRightHip, size).dy)
        ..lineTo(_at(kLeftHip, size).dx, _at(kLeftHip, size).dy)
        ..close();
      canvas.drawPath(p, bodyFill);
    }
    for (final (h, k, a) in const [
      (kLeftHip, kLeftKnee, kLeftAnkle),
      (kRightHip, kRightKnee, kRightAnkle),
    ]) {
      if (!(_has(h) && _has(k) && _has(a))) continue;
      final p = Path()
        ..moveTo(_at(h, size).dx, _at(h, size).dy)
        ..lineTo(_at(k, size).dx, _at(k, size).dy)
        ..lineTo(_at(a, size).dx, _at(a, size).dy)
        ..close();
      canvas.drawPath(p, bodyFill);
    }

    // Head: circle centered near the nose, sized from ear-to-ear width.
    if (_has(kLeftEar) && _has(kRightEar) && _has(kNose)) {
      final radius = math.max((_at(kLeftEar, size).dx - _at(kRightEar, size).dx).abs(), 14.0) * 0.9;
      final center = _at(kNose, size).translate(0, 4);
      canvas.drawCircle(center, radius, bodyFill);
      canvas.drawCircle(center, radius, jointEdge);
    }

    for (final (a, b) in PoseOverlay._bones) {
      if (!_has(a) || !_has(b)) continue;
      final oa = _at(a, size), ob = _at(b, size);
      canvas.drawLine(oa, ob, boneGlow);
      canvas.drawLine(oa, ob, bone);
    }

    for (final entry in lms.entries) {
      final o = _at(entry.key, size);
      final r = _radius(entry.key);
      canvas.drawCircle(o, r, jointEdge);
      canvas.drawCircle(o, r, joint);
    }
  }

  double _radius(int idx) {
    if (idx == kNose || idx == kLeftEye || idx == kRightEye) return 5;
    if (idx == kLeftWrist || idx == kRightWrist ||
        idx == kLeftAnkle || idx == kRightAnkle) {
      return 6;
    }
    return 8;
  }

  @override
  bool shouldRepaint(covariant _PosePainter old) =>
      old.lms != lms || old.mirrored != mirrored;
}