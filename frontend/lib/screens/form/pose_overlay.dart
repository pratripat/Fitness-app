import 'package:flutter/material.dart';
import '../../services/pose/landmarks.dart';

/// Minimal stick-figure overlay of the detected pose for visual feedback.
class PoseOverlay extends StatelessWidget {
  final List<PoseLandmarks3D> landmarks;
  const PoseOverlay({super.key, this.landmarks = const []});

  static const _bones = [
    // head/face spine
    (kLeftShoulder, kRightShoulder),
    (kLeftShoulder, kLeftElbow),
    (kLeftElbow, kLeftWrist),
    (kRightShoulder, kRightElbow),
    (kRightElbow, kRightWrist),
    (kLeftShoulder, kLeftHip),
    (kRightShoulder, kRightHip),
    (kLeftHip, kRightHip),
    (kLeftHip, kLeftKnee),
    (kRightHip, kRightKnee),
    (kLeftKnee, kLeftAnkle),
    (kRightKnee, kRightAnkle),
    (kLeftAnkle, kLeftFootIndex),
    (kRightAnkle, kRightFootIndex),
  ];

  @override
  Widget build(BuildContext context) {
    if (landmarks.isEmpty) return const SizedBox.shrink();
    final map = <int, PoseLandmarks3D>{};
    for (var i = 0; i < landmarks.length; i++) {
      map[i] = landmarks[i];
    }
    return CustomPaint(painter: _PosePainter(map));
  }
}

class _PosePainter extends CustomPainter {
  final Map<int, PoseLandmarks3D> lms;
  _PosePainter(this.lms);

  @override
  void paint(Canvas canvas, Size size) {
    final joint = Paint()
      ..color = const Color(0xFFFF5252)
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round;
    final bone = Paint()
      ..color = const Color(0xFF4CAF50)
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;

    Offset to(Offset o) => Offset(o.dx * size.width, o.dy * size.height);

    for (final (a, b) in PoseOverlay._bones) {
      final pa = lms[a], pb = lms[b];
      if (pa == null || pb == null) continue;
      canvas.drawLine(to(Offset(pa.x, pa.y)), to(Offset(pb.x, pb.y)), bone);
    }
    for (final l in lms.values) {
      canvas.drawCircle(to(Offset(l.x, l.y)), 5, joint);
    }
  }

  @override
  bool shouldRepaint(covariant _PosePainter old) => old.lms != lms;
}
