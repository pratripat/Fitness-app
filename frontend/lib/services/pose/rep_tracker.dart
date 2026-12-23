import 'dart:math';
import 'angle_utils.dart';
import 'rule_engine.dart';

class RepDeviationAccum {
  final String name;
  double maxDeviationDeg;
  int frames;
  final bool critical;

  RepDeviationAccum(this.name, this.maxDeviationDeg, this.frames, {this.critical = false});

  void add(Deviation d) {
    maxDeviationDeg = max(maxDeviationDeg, d.maxDeviationDeg);
    frames++;
  }

  Map<String, dynamic> toJson() => {'name': name, 'maxDeviationDeg': maxDeviationDeg, 'frames': frames};
}

class RepResult {
  final int repIndex;
  final double? minKneeAngle;
  final double? minHipAngle;
  final double? maxKneeAngle;
  final double? maxElbowAngle;
  final double? minElbowAngle;
  final double? minTorsoLean;
  final double? maxTorsoLean;
  final double? maxBackAngle;
  final double? minBackAngle;
  final List<RepDeviationAccum> deviations;
  final String rating;

  const RepResult({
    required this.repIndex,
    this.minKneeAngle,
    this.minHipAngle,
    this.maxKneeAngle,
    this.maxElbowAngle,
    this.minElbowAngle,
    this.minTorsoLean,
    this.maxTorsoLean,
    this.maxBackAngle,
    this.minBackAngle,
    required this.deviations,
    required this.rating,
  });

  Map<String, dynamic> toBackendJson() => {
        'repIndex': repIndex,
        'minKneeAngle': minKneeAngle,
        'minHipAngle': minHipAngle,
        'maxKneeAngle': maxKneeAngle,
        'maxElbowAngle': maxElbowAngle,
        'minElbowAngle': minElbowAngle,
        'minTorsoLean': minTorsoLean,
        'maxTorsoLean': maxTorsoLean,
        'maxBackAngle': maxBackAngle,
        'minBackAngle': minBackAngle,
        'deviations': deviations.map((d) => d.toJson()).toList(),
        'rating': rating,
      };
}

/// Tracks reps for one exercise from a stream of frame angles. Pure Dart so it
/// is unit-testable without MLKit or Flutter.
///
/// Rep counting uses valley detection on the exercise's driver angle: a rep is
/// counted when the driver stops falling and starts rising again (a trough)
/// after a meaningful drop. This is robust to partial range of motion, which
/// threshold-only counting misses.
class RepTracker {
  final String exercise;
  final RepDriver driver;
  final int repIndexOffset;

  /// Minimum drop (degrees) in the driver angle before a trough counts as a rep.
  static const double _minDrop = 15;
  static const double _minValue = 25; // driver angle is only meaningful above this

  int _repIndex = 0;
  double _prevValue = 0;
  double _peak = -1; // local peak where the current descent began
  double _minVal = 1e9;
  double _lastRepValue = double.infinity;
  bool _inProgress = false;
  bool _recoveredFromLastRep = true;

  double _minKnee = 180, _minHip = 180, _maxKnee = 0;
  double _maxElbow = 0, _minElbow = 180;
  double _minTorso = 180, _maxTorso = 0;
  double _maxBack = 0, _minBack = 180;
  final Map<String, RepDeviationAccum> _devAccums = {};

  int get repCount => _repIndex;

  RepTracker({required this.exercise, this.repIndexOffset = 0}) : driver = RepDriver.forExercise(exercise);

  /// Feed one frame; returns a completed [RepResult] if a rep just ended,
  /// otherwise null.
  RepResult? processFrame(FrameAngles f, {List<Deviation>? deviations}) {
    final devs = deviations ?? FormRuleEngine.check(exercise, f);
    _accumulateFrame(f, devs);

    final v = driver.valueOf(f);
    if (_prevValue == 0) _prevValue = v;

    final derivative = v - _prevValue;

    if (derivative > 0 && _falling) {
      // Local trough detected (descent followed by ascent).
      final drop = _peak - _minVal;
      final enoughRange = drop >= _minDrop && _minVal > _minValue;
      // A trough is a fresh rep only if the driver has recovered well above the
      // last counted trough since then. Otherwise consistent-depth consecutive
      // reps (the normal case on a real camera) would never count.
      final freshRep = _lastRepValue == double.infinity || _recoveredFromLastRep;
      _falling = false;
      if (enoughRange && freshRep) {
        _lastRepValue = _minVal;
        _recoveredFromLastRep = false;
        _peak = v;
        _minVal = v;
        _prevValue = v;
        return _finishRep();
      }
    }

    if (derivative < 0) {
      _inProgress = true;
      if (!_falling) {
        _falling = true;
        _peak = _prevValue;
        _minVal = v; // start this descent's min from its own first frame
      }
      _minVal = min(_minVal, v);
    }

    // Rising well above the last counted trough marks the end of the previous
    // rep's recovery, so a later descent is a fresh rep, not a bottom bounce.
    if (v > _lastRepValue + _minDrop) {
      _recoveredFromLastRep = true;
    }

    _prevValue = v;
    return null;
  }

  bool _falling = false;

  /// Force-finish the current partial rep (used at end of session).
  RepResult? finish() {
    if (!_inProgress || _prevValue == 0) return null;
    _inProgress = false;
    _falling = false;
    _prevValue = 0;
    return _finishRep();
  }

  void _accumulateFrame(FrameAngles f, List<Deviation> devs) {
    _minKnee = min(_minKnee, f.kneeAngle);
    _maxKnee = max(_maxKnee, f.kneeAngle);
    _minHip = min(_minHip, f.hipAngle);
    _maxElbow = max(_maxElbow, f.elbowAngle);
    _minElbow = min(_minElbow, f.elbowAngle);
    _minTorso = min(_minTorso, f.torsoLean);
    _maxTorso = max(_maxTorso, f.torsoLean);
    _maxBack = max(_maxBack, f.backAngleFromHorizontal);
    _minBack = min(_minBack, f.backAngleFromHorizontal);
    for (final d in devs) {
      final acc = _devAccums.putIfAbsent(d.name, () => RepDeviationAccum(d.name, 0, 0));
      acc.add(d);
    }
  }

  RepResult _finishRep() {
    final metrics = RepMetrics(
      minKneeAngle: _minKnee,
      minHipAngle: _minHip,
      maxKneeAngle: _maxKnee,
      maxElbowAngle: _maxElbow,
      minElbowAngle: _minElbow,
      minTorsoLean: _minTorso,
      maxTorsoLean: _maxTorso,
      maxBackAngle: _maxBack,
      minBackAngle: _minBack,
    );

    // Add phase-aware range-of-motion deviations computed from rep metrics.
    for (final d in FormRuleEngine.repEndCheck(exercise, metrics)) {
      final acc = _devAccums.putIfAbsent(
        d.name,
        () => RepDeviationAccum(d.name, 0, 0, critical: true),
      );
      acc.maxDeviationDeg = max(acc.maxDeviationDeg, d.maxDeviationDeg);
      acc.frames += 6; // ROM deviations span the rep; count toward rating.
    }

    final accums = _devAccums.values.toList();
    final bad = accums.where((d) => d.frames >= 6).toList();
    final rating = _computeRating(bad);
    final result = RepResult(
      repIndex: _repIndex,
      minKneeAngle: metrics.minKneeAngle,
      minHipAngle: metrics.minHipAngle,
      maxKneeAngle: metrics.maxKneeAngle,
      maxElbowAngle: metrics.maxElbowAngle,
      minElbowAngle: metrics.minElbowAngle,
      minTorsoLean: metrics.minTorsoLean,
      maxTorsoLean: metrics.maxTorsoLean,
      maxBackAngle: metrics.maxBackAngle,
      minBackAngle: metrics.minBackAngle,
      deviations: accums.where((d) => d.frames > 0).toList(),
      rating: rating,
    );
    _repIndex++;
    _reset();
    return result;
  }

  String _computeRating(List<RepDeviationAccum> bad) {
    if (bad.any((d) => d.critical)) return 'bad';
    if (bad.isEmpty) return 'good';
    if (bad.length >= 2) return 'bad';
    return 'warning';
  }

  void _reset() {
    _minKnee = 180;
    _minHip = 180;
    _maxKnee = 0;
    _maxElbow = 0;
    _minElbow = 180;
    _minTorso = 180;
    _maxTorso = 0;
    _maxBack = 0;
    _minBack = 180;
    _devAccums.clear();
  }
}
