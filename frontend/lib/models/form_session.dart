class RepDeviation {
  final String name;
  final double maxDeviationDeg;
  final int frames;

  const RepDeviation({required this.name, required this.maxDeviationDeg, required this.frames});

  factory RepDeviation.fromJson(Map<String, dynamic> json) => RepDeviation(
        name: json['name'] as String? ?? '',
        maxDeviationDeg: (json['maxDeviationDeg'] as num?)?.toDouble() ?? 0,
        frames: (json['frames'] as num?)?.toInt() ?? 0,
      );

  Map<String, dynamic> toJson() => {'name': name, 'maxDeviationDeg': maxDeviationDeg, 'frames': frames};
}

class RepSummary {
  final int repIndex;
  final double? minHipAngle;
  final double? maxKneeAngle;
  final double? maxHipFlexion;
  final double? maxKneeFlexion;
  final double? minKneeAngle;
  final double? maxElbowAngle;
  final double? minTorsoLean;
  final double? maxBackAngle;
  final List<RepDeviation> deviations;
  final String rating;

  const RepSummary({
    required this.repIndex,
    this.minHipAngle,
    this.maxKneeAngle,
    this.maxHipFlexion,
    this.maxKneeFlexion,
    this.minKneeAngle,
    this.maxElbowAngle,
    this.minTorsoLean,
    this.maxBackAngle,
    this.deviations = const [],
    this.rating = '',
  });

  factory RepSummary.fromJson(Map<String, dynamic> json) => RepSummary(
        repIndex: (json['repIndex'] as num?)?.toInt() ?? 0,
        minHipAngle: (json['minHipAngle'] as num?)?.toDouble(),
        maxKneeAngle: (json['maxKneeAngle'] as num?)?.toDouble(),
        maxHipFlexion: (json['maxHipFlexion'] as num?)?.toDouble(),
        maxKneeFlexion: (json['maxKneeFlexion'] as num?)?.toDouble(),
        minKneeAngle: (json['minKneeAngle'] as num?)?.toDouble(),
        maxElbowAngle: (json['maxElbowAngle'] as num?)?.toDouble(),
        minTorsoLean: (json['minTorsoLean'] as num?)?.toDouble(),
        maxBackAngle: (json['maxBackAngle'] as num?)?.toDouble(),
        deviations: (json['deviations'] as List?)?.map((e) => RepDeviation.fromJson(e as Map<String, dynamic>)).toList() ?? [],
        rating: json['rating'] as String? ?? '',
      );

  Map<String, dynamic> toJson() => {
        'repIndex': repIndex,
        'minHipAngle': minHipAngle,
        'maxKneeAngle': maxKneeAngle,
        'maxHipFlexion': maxHipFlexion,
        'maxKneeFlexion': maxKneeFlexion,
        'minKneeAngle': minKneeAngle,
        'maxElbowAngle': maxElbowAngle,
        'minTorsoLean': minTorsoLean,
        'maxBackAngle': maxBackAngle,
        'deviations': deviations.map((d) => d.toJson()).toList(),
        'rating': rating,
      };
}

class FormSession {
  final String id;
  final String exerciseType;
  final DateTime? date;
  final int durationSec;
  final int repCount;
  final List<RepSummary> repSummaries;
  final String llmCoachingNotes;

  const FormSession({
    required this.id,
    required this.exerciseType,
    this.date,
    this.durationSec = 0,
    this.repCount = 0,
    this.repSummaries = const [],
    this.llmCoachingNotes = '',
  });

  factory FormSession.fromJson(Map<String, dynamic> json) => FormSession(
        id: json['id'] as String,
        exerciseType: json['exerciseType'] as String? ?? '',
        date: DateTime.tryParse(json['date'] as String? ?? ''),
        durationSec: (json['durationSec'] as num?)?.toInt() ?? 0,
        repCount: (json['repCount'] as num?)?.toInt() ?? 0,
        repSummaries: (json['repSummaries'] as List?)?.map((e) => RepSummary.fromJson(e as Map<String, dynamic>)).toList() ?? [],
        llmCoachingNotes: json['llmCoachingNotes'] as String? ?? '',
      );
}
