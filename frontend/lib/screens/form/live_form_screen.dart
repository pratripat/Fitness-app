import 'dart:async';
import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../models/form_session.dart';
import '../../services/form_service.dart';
import '../../services/pose/angle_utils.dart';
import '../../services/pose/frame_converter.dart';
import '../../services/pose/landmarks.dart';
import '../../services/pose/mlkit_pose_detector.dart';
import '../../services/pose/pose_detector.dart';
import '../../services/pose/rep_tracker.dart';
import '../../services/pose/rule_engine.dart';
import '../../services/pose/synthetic_poses.dart';
import '../../services/pose/tts_service.dart';
import 'pose_overlay.dart';

/// Live on-device form correction. Camera frames are processed locally via
/// MLKit/MediaPipe; per-rep angle summaries are sent to the backend only when
/// a rep completes (never raw frames). Every N reps the accumulated summary is
/// sent to the LLM for a coaching line that is spoken with local TTS.
class LiveFormScreen extends StatefulWidget {
  final String exercise;
  const LiveFormScreen({super.key, required this.exercise});

  @override
  State<LiveFormScreen> createState() => _LiveFormScreenState();
}

class _LiveFormScreenState extends State<LiveFormScreen> {
  CameraController? _camera;
  bool _cameraOk = false;
  bool _frontCamera = false;
  bool _simulate = false;
  Timer? _simTimer;
  bool _processing = false;

  late final PoseDetector _detector;
  late final RepTracker _tracker;
  final TtsService _tts = TtsService();
  final List<RepResult> _completedReps = [];
  final SkeletonGen _gen = SkeletonGen();

  int _repCount = 0;
  String _liveFeedback = 'Point camera at your full body';
  String _lastCoaching = '';
  String _debug = '';
  bool _coachingBusy = false;
  int _repsSinceCoaching = 0;
  DateTime _startedAt = DateTime.now();
  final List<PoseLandmarks3D> _lastPose = [];

  @override
  void initState() {
    super.initState();
    _detector = MlKitPoseDetector();
    _tracker = RepTracker(exercise: widget.exercise);
    _startedAt = DateTime.now();
    _tts.init();
    _initCamera();
  }

  Future<void> _initCamera() async {
    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty) throw Exception('no cameras');
      // Prefer the back camera: pose metrics (torso/shin lean, back rounding)
      // need a side view of the body, which the selfie camera cannot provide.
      final cam = cameras.firstWhere((c) => c.lensDirection == CameraLensDirection.back, orElse: () => cameras.first);
      _frontCamera = cam.lensDirection == CameraLensDirection.front;
      _camera = CameraController(cam, ResolutionPreset.low, enableAudio: false);
      await _camera!.initialize();
      await _camera!.startImageStream(_onFrame);
      if (mounted) {
        setState(() => _cameraOk = true);
        _liveFeedback = 'Ready — stand so your full body is visible';
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _cameraOk = false;
          _liveFeedback = 'Camera unavailable: $e. Use simulate mode below.';
        });
      }
    }
  }

  Future<void> _onFrame(CameraImage image) async {
    if (_processing || _simulate) return;
    _processing = true;
    try {
      final nv21 = cameraImageToNv21(image);
      if (nv21 == null) return;
      final pose = await _detector.detectFromCameraBytes(
        bytes: nv21.bytes,
        width: nv21.width,
        height: nv21.height,
        isNv21: true,
        rotationDegrees: _rotationDegrees(),
      );
      _processPose(pose);
    } catch (e) {
      // individual frame errors are ignored for the live loop
    } finally {
      _processing = false;
    }
  }

  /// Clockwise rotation (degrees) that makes the camera frame upright for
  /// ML Kit, from the sensor orientation and the device's current rotation.
  /// Without this the landmark coordinates (and the "from vertical/
  /// horizontal" posture metrics) are in the rotated sensor frame.
  int _rotationDegrees() {
    final cam = _camera;
    if (cam == null || !cam.value.isInitialized) return 0;
    var deviceDeg = 0;
    switch (cam.value.deviceOrientation) {
      case DeviceOrientation.portraitUp:
        deviceDeg = 0;
        break;
      case DeviceOrientation.landscapeLeft:
        deviceDeg = 90;
        break;
      case DeviceOrientation.portraitDown:
        deviceDeg = 180;
        break;
      case DeviceOrientation.landscapeRight:
        deviceDeg = 270;
        break;
    }
    final sensor = cam.description.sensorOrientation;
    final isFront = cam.description.lensDirection == CameraLensDirection.front;
    return isFront ? (sensor + deviceDeg) % 360 : (sensor - deviceDeg + 360) % 360;
  }

  void _processPose(PoseData? pose) {
    if (pose == null || pose.isEmpty) {
      return;
    }
    final angles = FrameAngles.fromPose(pose);
    _lastPose.clear();
    _lastPose.addAll(pose.landmarks.values);
    final devs = FormRuleEngine.check(widget.exercise, angles);

    final completed = _tracker.processFrame(angles, deviations: devs);
    if (completed != null) {
      _completedReps.add(completed);
      _repCount = _tracker.repCount;
      _repsSinceCoaching++;
      _onRepCompleted(completed);
    }

    final worst = devs.isNotEmpty ? devs.first.name : null;
    if (mounted) {
      setState(() {
        _liveFeedback = worst != null
            ? '${_titleCase(widget.exercise)}: ${_titleCase(worst.replaceAll('_', ' '))}'
            : 'Rep ${_repCount + 1} — keep it clean';
        _debug = 'knee=${angles.kneeAngle.round()} hip=${angles.hipAngle.round()} '
            'torso=${angles.torsoLean.round()} elbow=${angles.elbowAngle.round()} devs=${devs.length}';
      });
      // Immediate voice cue for the most severe deviation (rate-limited).
      if (worst != null) {
        final cue = _cueFor(worst);
        _tts.speak(cue, cooldownMs: 6000);
      }
    }
  }

  String _cueFor(String devName) {
    switch (devName) {
      case 'not_deep_enough':
        return 'Go deeper';
      case 'knees_too_far_forward':
        return 'Push your hips back, keep knees over toes';
      case 'torso_lean_forward':
        return 'Chest up';
      case 'lower_back_rounding':
        return 'Lift your chest, brace your core';
      case 'partial_range_of_motion':
      case 'incomplete_lockout':
      case 'incomplete_flexion':
      case 'short_range_curl':
        return 'Full range of motion';
      case 'swinging':
      case 'elbow_flare':
        return 'Keep your elbows tight';
      default:
        return _titleCase(devName.replaceAll('_', ' '));
    }
  }

  Future<void> _onRepCompleted(RepResult r) async {
    // Every 3 reps (or at session end) request an LLM coaching summary.
    if (_repsSinceCoaching >= 3) {
      _repsSinceCoaching = 0;
      await _requestCoaching();
    }
  }

  Future<void> _requestCoaching() async {
    if (_coachingBusy) return;
    _coachingBusy = true;
    final formService = context.read<FormService>();
    try {
      final sessionId = await _ensureServerSession();
      final line = await formService.coachingLine(sessionId);
      if (mounted) setState(() => _lastCoaching = line);
      await _tts.speak('Coach says: $line', cooldownMs: 4000);
    } catch (e) {
      if (mounted) setState(() => _lastCoaching = 'Coaching unavailable: $e');
    } finally {
      _coachingBusy = false;
    }
  }

  String? _serverSessionId;

  Future<String> _ensureServerSession() async {
    if (_serverSessionId != null) return _serverSessionId!;
    final draft = FormSessionDraft(
      exerciseType: widget.exercise,
      durationSec: DateTime.now().difference(_startedAt).inSeconds,
      repCount: _repCount,
      repSummaries: _completedReps.map(_toSummary).toList(),
      date: DateTime.now(),
    );
    final session = await context.read<FormService>().create(draft);
    _serverSessionId = session.id;
    return session.id;
  }

  Future<void> _saveAndClose() async {
    final formService = context.read<FormService>();
    _simTimer?.cancel();
    await _camera?.stopImageStream();
    await _camera?.dispose();
    await _detector.close();
    await _tts.stop();

    final partial = _tracker.finish();
    if (partial != null) {
      _completedReps.add(partial);
      _repCount = _tracker.repCount;
    }

    if (_completedReps.isNotEmpty) {
      try {
        final draft = FormSessionDraft(
          exerciseType: widget.exercise,
          durationSec: DateTime.now().difference(_startedAt).inSeconds,
          repCount: _repCount,
          repSummaries: _completedReps.map(_toSummary).toList(),
          date: DateTime.now(),
          llmCoachingNotes: _lastCoaching,
        );
        await formService.create(draft);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Form session saved')));
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Save failed: $e')));
        }
      }
    }
    if (mounted) Navigator.pop(context);
  }

  RepSummary _toSummary(RepResult r) {
    final devNames = r.deviations.map((d) => RepDeviation(name: d.name, maxDeviationDeg: d.maxDeviationDeg, frames: d.frames)).toList();
    return RepSummary(
      repIndex: r.repIndex,
      minHipAngle: r.minHipAngle,
      maxKneeAngle: r.maxKneeAngle,
      minKneeAngle: r.minKneeAngle,
      maxElbowAngle: r.maxElbowAngle,
      minTorsoLean: r.minTorsoLean,
      maxBackAngle: r.maxBackAngle,
      deviations: devNames,
      rating: r.rating,
    );
  }

  void _toggleSimulate() {
    setState(() => _simulate = !_simulate);
    if (_simulate) {
      _liveFeedback = 'SIMULATING ${widget.exercise.toUpperCase()} — synthetic landmarks, no camera';
      _simTimer = Timer.periodic(const Duration(milliseconds: 120), _simTick);
    } else {
      _simTimer?.cancel();
    }
  }

  int _simPhase = 0;

  void _simTick(_) {
    // Alternate a good rep then a bad rep so both rule paths are exercised.
    final good = _simPhase < 60;
    _simPhase = (_simPhase + 1) % 120;
    final t = (_simPhase % 60) / 60.0; // 0->1 descent, 1->0 ascent
    PoseData pose;
    if (widget.exercise == 'squat' || widget.exercise == 'deadlift') {
      final knee = good ? (180 - t * 90) : (180 - t * 45); // bad: shallow
      final torso = good ? 30.0 : 65.0;
      pose = _gen.squat(knee, torsoLeanDeg: torso);
    } else {
      final elbow = good ? (180 - t * 120) : (180 - t * 50); // bad: short range
      pose = _gen.arm(elbow, torsoLeanDeg: widget.exercise == 'barbell_row' ? 45 : 5);
    }
    _processPose(pose);
  }

  @override
  Widget build(BuildContext context) {
    final overlay = PoseOverlay(landmarks: _lastPose, mirrored: _frontCamera);
    return Scaffold(
      appBar: AppBar(title: Text(_titleCase(widget.exercise))),
      body: Column(
        children: [
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (_cameraOk && !_simulate)
                  CameraPreview(
                    _camera!,
                    child: overlay, // same AspectRatio box as the preview => aligned
                  )
                else
                  Container(color: Colors.black, child: Center(child: Text('Camera preview unavailable', style: TextStyle(color: Colors.white54)))),
                if (_simulate) Container(color: Colors.black26),
                if (_simulate) overlay,
                Positioned(
                  left: 8,
                  bottom: 8,
                  child: Text(_debug, style: const TextStyle(color: Colors.white, fontSize: 11, backgroundColor: Colors.black54)),
                ),
              ],
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                children: [
                  Text(_liveFeedback, style: Theme.of(context).textTheme.titleMedium, textAlign: TextAlign.center),
                  const SizedBox(height: 4),
                  Text('Reps: $_repCount', style: Theme.of(context).textTheme.titleLarge),
                  if (_lastCoaching.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Text('Coach: "$_lastCoaching"', style: const TextStyle(fontStyle: FontStyle.italic)),
                    ),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          icon: Icon(_simulate ? Icons.stop_circle : Icons.smart_toy),
                          label: Text(_simulate ? 'Stop simulate' : 'Simulate'),
                          onPressed: _toggleSimulate,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: FilledButton.icon(
                          icon: const Icon(Icons.check),
                          label: const Text('Finish & save'),
                          onPressed: _saveAndClose,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _simTimer?.cancel();
    _camera?.dispose();
    _detector.close();
    _tts.stop();
    super.dispose();
  }

  String _titleCase(String s) => s.split('_').map((w) => w.isEmpty ? w : w[0].toUpperCase() + w.substring(1)).join(' ');
}
