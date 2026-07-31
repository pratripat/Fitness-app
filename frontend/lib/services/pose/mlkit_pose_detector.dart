import 'dart:typed_data';
import 'dart:ui' show Size;
import 'package:google_mlkit_pose_detection/google_mlkit_pose_detection.dart' as ml;
import 'landmarks.dart';
import 'pose_detector.dart';

const _kLandmarkIndex = {
  ml.PoseLandmarkType.nose: 0,
  ml.PoseLandmarkType.leftEyeInner: 1,
  ml.PoseLandmarkType.leftEye: 2,
  ml.PoseLandmarkType.leftEyeOuter: 3,
  ml.PoseLandmarkType.rightEyeInner: 4,
  ml.PoseLandmarkType.rightEye: 5,
  ml.PoseLandmarkType.rightEyeOuter: 6,
  ml.PoseLandmarkType.leftEar: 7,
  ml.PoseLandmarkType.rightEar: 8,
  ml.PoseLandmarkType.leftMouth: 9,
  ml.PoseLandmarkType.rightMouth: 10,
  ml.PoseLandmarkType.leftShoulder: 11,
  ml.PoseLandmarkType.rightShoulder: 12,
  ml.PoseLandmarkType.leftElbow: 13,
  ml.PoseLandmarkType.rightElbow: 14,
  ml.PoseLandmarkType.leftWrist: 15,
  ml.PoseLandmarkType.rightWrist: 16,
  ml.PoseLandmarkType.leftPinky: 17,
  ml.PoseLandmarkType.rightPinky: 18,
  ml.PoseLandmarkType.leftIndex: 19,
  ml.PoseLandmarkType.rightIndex: 20,
  ml.PoseLandmarkType.leftThumb: 21,
  ml.PoseLandmarkType.rightThumb: 22,
  ml.PoseLandmarkType.leftHip: 23,
  ml.PoseLandmarkType.rightHip: 24,
  ml.PoseLandmarkType.leftKnee: 25,
  ml.PoseLandmarkType.rightKnee: 26,
  ml.PoseLandmarkType.leftAnkle: 27,
  ml.PoseLandmarkType.rightAnkle: 28,
  ml.PoseLandmarkType.leftHeel: 29,
  ml.PoseLandmarkType.rightHeel: 30,
  ml.PoseLandmarkType.leftFootIndex: 31,
  ml.PoseLandmarkType.rightFootIndex: 32,
};

/// Google ML Kit Pose Detection (MediaPipe under the hood). Runs fully
/// on-device. Stream mode for real-time camera frames; accurate model for
/// better landmark stability.
class MlKitPoseDetector implements PoseDetector {
  final ml.PoseDetectorOptions _options = ml.PoseDetectorOptions(
    mode: ml.PoseDetectionMode.stream,
    model: ml.PoseDetectionModel.accurate,
  );

  ml.PoseDetector? _detector;

  ml.PoseDetector get _d => _detector ??= ml.PoseDetector(options: _options);

  @override
  Future<PoseData?> detectFromImage(String path) async {
    final poses = await _d.processImage(ml.InputImage.fromFilePath(path));
    return _firstPose(poses);
  }

  /// [bytes] must be a single NV21 frame (Y plane followed by interleaved
  /// VU pairs), as produced by `cameraImageToNv21`.
  @override
  Future<PoseData?> detectFromCameraBytes({
    required List<int> bytes,
    required int width,
    required int height,
    required bool isNv21,
    required int rotationDegrees,
  }) async {
    final metadata = ml.InputImageMetadata(
      size: Size(width.toDouble(), height.toDouble()),
      rotation: ml.InputImageRotationValue.fromRawValue(rotationDegrees) ?? ml.InputImageRotation.rotation0deg,
      format: ml.InputImageFormat.nv21,
      bytesPerRow: width,
    );
    final inputImage = ml.InputImage.fromBytes(bytes: Uint8List.fromList(bytes), metadata: metadata);
    final poses = await _d.processImage(inputImage);
    return _firstPose(poses);
  }

  @override
  Future<void> close() async {
    await _detector?.close();
    _detector = null;
  }

  PoseData? _firstPose(List<ml.Pose> poses) {
    if (poses.isEmpty) return null;
    final p = poses.first;
    final map = <int, PoseLandmarks3D>{};
    p.landmarks.forEach((type, lm) {
      final idx = _kLandmarkIndex[type];
      if (idx != null) {
        map[idx] = PoseLandmarks3D(x: lm.x, y: lm.y, z: lm.z);
      }
    });
    return PoseData(map);
  }
}
