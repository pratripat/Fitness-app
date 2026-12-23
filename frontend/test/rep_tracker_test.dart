import 'package:flutter_test/flutter_test.dart';
import 'package:fittrack_ai/services/pose/rep_tracker.dart';
import 'package:fittrack_ai/services/pose/angle_utils.dart';

/// Builds a frame where the exercise's rep-driver angle is [value] and the
/// other joints are held neutral, so per-exercise counting can be exercised.
FrameAngles _frame(String exercise, double value) {
  final isSquatish = exercise == 'squat' || exercise == 'deadlift';
  return FrameAngles(
    kneeAngle: isSquatish ? value : 178,
    hipAngle: isSquatish ? 178 - (178 - 70) * ((178 - value) / 88) : 178,
    elbowAngle: isSquatish ? 175 : value,
    torsoLean: 35,
    shinLean: 25,
    backAngleFromHorizontal: 60,
    shoulderElevation: 0,
    wristDrift: 0,
  );
}

List<FrameAngles> _cycle(String exercise, double min, double max) {
  final down = [for (var i = 0; i < 20; i++) _frame(exercise, max - (max - min) * i / 19.0)];
  return [...down, ...down.reversed];
}

/// Regression tests for rep counting discovered during real-camera validation
/// (Pass 6): consistent-depth consecutive reps were never counted because the
/// dedupe check compared trough-to-trough within a small tolerance — exactly
/// the case for real, repeatable lifts.
void main() {
  test('3 identical-depth squat cycles count 3 reps', () {
    final tracker = RepTracker(exercise: 'squat');
    for (var rep = 0; rep < 3; rep++) {
      for (final f in _cycle('squat', 90, 178)) {
        tracker.processFrame(f);
      }
    }
    expect(tracker.repCount, 3);
  });

  test('4 identical-depth bench cycles count 4 reps', () {
    final tracker = RepTracker(exercise: 'bench_press');
    for (var rep = 0; rep < 4; rep++) {
      for (final f in _cycle('bench_press', 95, 178)) {
        tracker.processFrame(f);
      }
    }
    expect(tracker.repCount, 4);
  });

  test('identical-depth bicep curl cycles count', () {
    final tracker = RepTracker(exercise: 'bicep_curl');
    for (var rep = 0; rep < 3; rep++) {
      for (final f in _cycle('bicep_curl', 40, 178)) {
        tracker.processFrame(f);
      }
    }
    expect(tracker.repCount, 3);
  });

  test('consistent reps still counted after a mid-set pause at the top', () {
    final tracker = RepTracker(exercise: 'squat');
    for (var rep = 0; rep < 2; rep++) {
      for (final f in _cycle('squat', 90, 178)) {
        tracker.processFrame(f);
      }
      for (var i = 0; i < 10; i++) {
        tracker.processFrame(_frame('squat', 178)); // rest at the top
      }
    }
    expect(tracker.repCount, 2);
  });

  test('a small bottom bounce is not counted as an extra rep', () {
    final tracker = RepTracker(exercise: 'squat');
    // Full descent to the bottom: the rep completes at the trough (90).
    for (final v in [178.0, 130.0, 100.0, 90.0, 92.0]) {
      tracker.processFrame(_frame('squat', v));
    }
    expect(tracker.repCount, 1);
    // Bounce at the bottom without recovering to the top: rise a little and
    // re-drop by less than the minimum rep drop (15 deg), staying below the
    // recovery threshold (trough + 15).
    for (final v in [100.0, 108.0, 96.0, 104.0]) {
      tracker.processFrame(_frame('squat', v));
    }
    expect(tracker.repCount, 1);
  });
}
