import 'package:flutter_test/flutter_test.dart';
import 'package:fittrack_ai/services/pose/angle_utils.dart';
import 'package:fittrack_ai/services/pose/landmarks.dart';
import 'package:fittrack_ai/services/pose/rep_tracker.dart';
import 'package:fittrack_ai/services/pose/rule_engine.dart';
import 'package:fittrack_ai/services/pose/synthetic_poses.dart';

void main() {
  final gen = SkeletonGen();

  group('angle_utils', () {
    test('angleAt returns ~180 for straight joint', () {
      final a = PoseLandmarks3D(x: 0, y: 1, z: 0);
      final b = PoseLandmarks3D(x: 0, y: 0, z: 0);
      final c = PoseLandmarks3D(x: 0, y: -1, z: 0);
      expect(angleAt(b, a, c), closeTo(180, 0.5));
    });

    test('angleAt returns ~90 for right angle', () {
      final a = PoseLandmarks3D(x: 0, y: 1, z: 0);
      final b = PoseLandmarks3D(x: 0, y: 0, z: 0);
      final c = PoseLandmarks3D(x: 1, y: 0, z: 0);
      expect(angleAt(b, a, c), closeTo(90, 0.5));
    });

    test('synthetic standing squat pose yields near-straight knee', () {
      final pose = gen.squat(178, torsoLeanDeg: 5);
      final f = FrameAngles.fromPose(pose);
      expect(f.kneeAngle, closeTo(178, 3));
    });

    test('synthetic deep squat yields ~90 degree knee', () {
      final pose = gen.squat(90, torsoLeanDeg: 35);
      final f = FrameAngles.fromPose(pose);
      expect(f.kneeAngle, closeTo(90, 4));
      expect(f.torsoLean, closeTo(35, 4));
    });
  });

  group('rule engine', () {
    test('deep squat has no not_deep_enough deviation', () {
      final f = FrameAngles(
        kneeAngle: 90,
        hipAngle: 70,
        elbowAngle: 175,
        torsoLean: 35,
        shinLean: 25,
        backAngleFromHorizontal: 55,
        shoulderElevation: 0,
        wristDrift: 0,
      );
      expect(FormRuleEngine.check('squat', f).any((d) => d.name == 'not_deep_enough'), isFalse);
      expect(FormRuleEngine.repEndCheck('squat', const RepMetrics(minKneeAngle: 90)).any((d) => d.name == 'not_deep_enough'), isFalse);
    });

    test('shallow squat flagged not_deep_enough at rep end', () {
      expect(FormRuleEngine.repEndCheck('squat', const RepMetrics(minKneeAngle: 130)).any((d) => d.name == 'not_deep_enough'), isTrue);
    });

    test('forward-torso squat flagged torso_lean_forward', () {
      final f = FrameAngles(
        kneeAngle: 95,
        hipAngle: 60,
        elbowAngle: 175,
        torsoLean: 60,
        shinLean: 30,
        backAngleFromHorizontal: 30,
        shoulderElevation: 0,
        wristDrift: 0,
      );
      expect(FormRuleEngine.check('squat', f).any((d) => d.name == 'torso_lean_forward'), isTrue);
    });

    test('deadlift horizontal back + straight knees = lower_back_rounding', () {
      final f = FrameAngles(
        kneeAngle: 165,
        hipAngle: 40,
        elbowAngle: 175,
        torsoLean: 75,
        shinLean: 10,
        backAngleFromHorizontal: 15,
        shoulderElevation: 0,
        wristDrift: 0,
      );
      expect(FormRuleEngine.check('deadlift', f).any((d) => d.name == 'lower_back_rounding'), isTrue);
    });

    test('bench press partial ROM flagged at rep end', () {
      expect(FormRuleEngine.repEndCheck('bench_press', const RepMetrics(minElbowAngle: 130)).any((d) => d.name == 'partial_range_of_motion'), isTrue);
    });

    test('overhead press incomplete lockout flagged at rep end', () {
      expect(FormRuleEngine.repEndCheck('overhead_press', const RepMetrics(maxElbowAngle: 150)).any((d) => d.name == 'incomplete_lockout'), isTrue);
    });

    test('bicep curl swinging flagged', () {
      final f = FrameAngles(
        kneeAngle: 180,
        hipAngle: 160,
        elbowAngle: 30,
        torsoLean: 5,
        shinLean: 0,
        backAngleFromHorizontal: 90,
        shoulderElevation: 10,
        wristDrift: 0.2,
      );
      expect(FormRuleEngine.check('bicep_curl', f).any((d) => d.name == 'swinging'), isTrue);
    });
  });

  group('rep tracker', () {
    List<FrameAngles> squatCycle(double kneeMin, double torsoLean, {int steps = 20}) {
      final frames = <FrameAngles>[];
      for (var i = 0; i < steps; i++) {
        final t = i / (steps - 1);
        final knee = 178 - (178 - kneeMin) * t;
        frames.add(FrameAngles(
          kneeAngle: knee,
          hipAngle: 178 - (178 - 70) * t,
          elbowAngle: 175,
          torsoLean: 5 + (torsoLean - 5) * t,
          shinLean: 5 + 25 * t,
          backAngleFromHorizontal: 90 - 35 * t,
          shoulderElevation: 0,
          wristDrift: 0,
        ));
      }
      return frames;
    }

    test('counts a rep when knee descends and returns', () {
      final tracker = RepTracker(exercise: 'squat');
      final down = squatCycle(90, 35);
      final up = down.reversed.toList();
      for (final f in [...down, ...up]) {
        tracker.processFrame(f);
      }
      expect(tracker.repCount, 1);
    });

    test('good squat rep rated good', () {
      final tracker = RepTracker(exercise: 'squat');
      RepResult? result;
      final down = squatCycle(90, 35);
      final up = down.reversed.toList();
      for (final f in [...down, ...up]) {
        final r = tracker.processFrame(f);
        if (r != null) result = r;
      }
      expect(result, isNotNull);
      expect(result!.rating, 'good');
    });

    test('shallow squat rep rated bad with not_deep_enough', () {
      final tracker = RepTracker(exercise: 'squat');
      RepResult? result;
      final down = squatCycle(130, 35);
      final up = down.reversed.toList();
      for (final f in [...down, ...up]) {
        final r = tracker.processFrame(f);
        if (r != null) result = r;
      }
      expect(result, isNotNull);
      expect(result!.rating, 'bad');
      expect(result.deviations.map((d) => d.name), contains('not_deep_enough'));
    });

    test('end-to-end via synthetic landmarks produces a rep summary', () {
      final gen2 = SkeletonGen();
      final tracker = RepTracker(exercise: 'squat');
      for (var phase = 0; phase < 2; phase++) {
        for (var i = 0; i < 20; i++) {
          final t = i / 19.0;
          final knee = phase == 0 ? 178 - 88 * t : 90 + 88 * t;
          final pose = gen2.squat(knee, torsoLeanDeg: 35);
          final angles = FrameAngles.fromPose(pose);
          tracker.processFrame(angles);
        }
      }
      expect(tracker.repCount, 1);
      tracker.finish();
    });
  });
}
