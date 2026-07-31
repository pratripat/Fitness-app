import 'landmarks.dart';

/// Abstraction over the on-device pose detector so the app is not coupled to a
/// specific engine and unit tests can substitute a fake. Landmarks are computed
/// entirely on-device; nothing per-frame is ever sent to the network.
abstract class PoseDetector {
  /// Detect a single pose from a still image file path.
  Future<PoseData?> detectFromImage(String path);

  /// Detect a pose from a raw camera frame. The frame bytes come from the
  /// `camera` plugin; implementation must run locally at frame rate.
  Future<PoseData?> detectFromCameraBytes({
    required List<int> bytes,
    required int width,
    required int height,
    required bool isNv21,
    required int rotationDegrees,
  });

  Future<void> close();
}
