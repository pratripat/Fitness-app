class MacroItem {
  final String name;
  final double calories;
  final double protein;
  final double carbs;
  final double fat;

  const MacroItem({required this.name, required this.calories, required this.protein, required this.carbs, required this.fat});

  factory MacroItem.fromJson(Map<String, dynamic> json) => MacroItem(
        name: json['name'] as String? ?? '',
        calories: (json['calories'] as num?)?.toDouble() ?? 0,
        protein: (json['protein'] as num?)?.toDouble() ?? 0,
        carbs: (json['carbs'] as num?)?.toDouble() ?? 0,
        fat: (json['fat'] as num?)?.toDouble() ?? 0,
      );

  Map<String, dynamic> toJson() => {'name': name, 'calories': calories, 'protein': protein, 'carbs': carbs, 'fat': fat};
}

class Totals {
  final double calories;
  final double protein;
  final double carbs;
  final double fat;

  const Totals({this.calories = 0, this.protein = 0, this.carbs = 0, this.fat = 0});

  factory Totals.fromJson(Map<String, dynamic>? json) => Totals(
        calories: (json?['calories'] as num?)?.toDouble() ?? 0,
        protein: (json?['protein'] as num?)?.toDouble() ?? 0,
        carbs: (json?['carbs'] as num?)?.toDouble() ?? 0,
        fat: (json?['fat'] as num?)?.toDouble() ?? 0,
      );

  Map<String, dynamic> toJson() => {'calories': calories, 'protein': protein, 'carbs': carbs, 'fat': fat};

  Totals operator +(Totals o) =>
      Totals(calories: calories + o.calories, protein: protein + o.protein, carbs: carbs + o.carbs, fat: fat + o.fat);

  Totals scaledBy(double f) => Totals(
        calories: (calories * f).roundToDouble(),
        protein: (protein * f).roundToDouble(),
        carbs: (carbs * f).roundToDouble(),
        fat: (fat * f).roundToDouble(),
      );
}

/// Confidence/ambiguity signal from the vision model for a macro estimate.
/// `level` is one of: confident | uncertain_portion | uncertain_dish.
class EstimateConfidence {
  final String level;
  final String reason;

  const EstimateConfidence({this.level = 'confident', this.reason = ''});

  factory EstimateConfidence.fromJson(Map<String, dynamic>? json) => EstimateConfidence(
        level: json?['level'] as String? ?? 'confident',
        reason: json?['reason'] as String? ?? '',
      );

  bool get isUncertain => level != 'confident';

  String get label => switch (level) {
        'uncertain_portion' => 'uncertain — portion size ambiguous',
        'uncertain_dish' => 'uncertain — dish identification ambiguous',
        _ => 'confident',
      };
}

class MacroEntry {
  final String id;
  final String mealType;
  final String? photoRef;
  final List<MacroItem> items;
  final Totals totals;
  final Totals? correctedTotals;
  final EstimateConfidence confidence;
  final DateTime? timestamp;

  const MacroEntry({
    required this.id,
    required this.mealType,
    this.photoRef,
    required this.items,
    required this.totals,
    this.correctedTotals,
    this.confidence = const EstimateConfidence(),
    this.timestamp,
  });

  Totals get effectiveTotals => correctedTotals ?? totals;

  factory MacroEntry.fromJson(Map<String, dynamic> json) => MacroEntry(
        id: json['id'] as String,
        mealType: json['mealType'] as String? ?? 'snack',
        photoRef: json['photoRef'] as String?,
        items: (json['items'] as List?)?.map((e) => MacroItem.fromJson(e as Map<String, dynamic>)).toList() ?? [],
        totals: Totals.fromJson(json['totals'] as Map<String, dynamic>?),
        correctedTotals: json['correctedTotals'] == null ? null : Totals.fromJson(json['correctedTotals'] as Map<String, dynamic>),
        confidence: EstimateConfidence.fromJson(json['confidence'] as Map<String, dynamic>?),
        timestamp: DateTime.tryParse(json['timestamp'] as String? ?? ''),
      );
}
