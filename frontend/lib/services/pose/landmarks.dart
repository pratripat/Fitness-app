import 'dart:math';

/// MediaPipe Pose landmark indices (standard 33-landmark model).
/// Coordinates are normalized to [0,1] in x/y, z is relative depth.
class PoseLandmarks3D {
  final double x, y, z;

  const PoseLandmarks3D({required this.x, required this.y, required this.z});

  factory PoseLandmarks3D.fromMap(Map<String, dynamic> m) => PoseLandmarks3D(
        x: (m['x'] as num?)?.toDouble() ?? 0,
        y: (m['y'] as num?)?.toDouble() ?? 0,
        z: (m['z'] as num?)?.toDouble() ?? 0,
      );

  Map<String, dynamic> toMap() => {'x': x, 'y': y, 'z': z};

  double distanceTo(PoseLandmarks3D o) {
    final dx = x - o.x, dy = y - o.y, dz = z - o.z;
    return sqrt(dx * dx + dy * dy + dz * dz);
  }
}

/// A full pose: 33 landmarks keyed by standard MediaPipe indices.
class PoseData {
  final Map<int, PoseLandmarks3D> landmarks;
  const PoseData(this.landmarks);

  bool get isEmpty => landmarks.isEmpty;

  PoseLandmarks3D? operator [](int index) => landmarks[index];
}

// Landmark index constants (mirrors MediaPipe PoseLandmark enum).
const int kNose = 0;
const int kLeftEyeInner = 1, kLeftEye = 2, kLeftEyeOuter = 3;
const int kRightEyeInner = 4, kRightEye = 5, kRightEyeOuter = 6;
const int kLeftEar = 7, kRightEar = 8;
const int kMouthLeft = 9, kMouthRight = 10;
const int kLeftShoulder = 11, kRightShoulder = 12;
const int kLeftElbow = 13, kRightElbow = 14;
const int kLeftWrist = 15, kRightWrist = 16;
const int kLeftPinky = 17, kRightPinky = 18;
const int kLeftIndex = 19, kRightIndex = 20;
const int kLeftThumb = 21, kRightThumb = 22;
const int kLeftHip = 23, kRightHip = 24;
const int kLeftKnee = 25, kRightKnee = 26;
const int kLeftAnkle = 27, kRightAnkle = 28;
const int kLeftHeel = 29, kRightHeel = 30;
const int kLeftFootIndex = 31, kRightFootIndex = 32;
