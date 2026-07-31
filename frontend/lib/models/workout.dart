class SetEntry {
  double weight;
  int reps;
  int restSeconds;
  double? rpe;

  SetEntry({this.weight = 0, this.reps = 0, this.restSeconds = 60, this.rpe});

  factory SetEntry.fromJson(Map<String, dynamic> json) => SetEntry(
        weight: (json['weight'] as num?)?.toDouble() ?? 0,
        reps: (json['reps'] as num?)?.toInt() ?? 0,
        restSeconds: (json['restSeconds'] as num?)?.toInt() ?? 60,
        rpe: (json['rpe'] as num?)?.toDouble(),
      );

  Map<String, dynamic> toJson() => {'weight': weight, 'reps': reps, 'restSeconds': restSeconds, 'rpe': rpe};

  SetEntry copy() => SetEntry(weight: weight, reps: reps, restSeconds: restSeconds, rpe: rpe);
}

class ExerciseEntry {
  String name;
  String category;
  String notes;
  List<SetEntry> sets;

  ExerciseEntry({required this.name, this.category = '', this.notes = '', List<SetEntry>? sets}) : sets = sets ?? [];

  factory ExerciseEntry.fromJson(Map<String, dynamic> json) => ExerciseEntry(
        name: json['name'] as String? ?? '',
        category: json['category'] as String? ?? '',
        notes: json['notes'] as String? ?? '',
        sets: (json['sets'] as List?)?.map((e) => SetEntry.fromJson(e as Map<String, dynamic>)).toList() ?? [],
      );

  Map<String, dynamic> toJson() => {'name': name, 'category': category, 'notes': notes, 'sets': sets.map((s) => s.toJson()).toList()};

  int get totalVolume => sets.fold(0, (a, s) => a + (s.weight * s.reps).round());
}

class WorkoutSession {
  final String id;
  final DateTime? date;
  final String notes;
  final List<ExerciseEntry> exercises;
  final String? linkedFormSession;

  const WorkoutSession({
    required this.id,
    this.date,
    this.notes = '',
    this.exercises = const [],
    this.linkedFormSession,
  });

  factory WorkoutSession.fromJson(Map<String, dynamic> json) => WorkoutSession(
        id: json['id'] as String,
        date: DateTime.tryParse(json['date'] as String? ?? ''),
        notes: json['notes'] as String? ?? '',
        exercises: (json['exercises'] as List?)?.map((e) => ExerciseEntry.fromJson(e as Map<String, dynamic>)).toList() ?? [],
        linkedFormSession: json['linkedFormSession'] as String?,
      );
}
