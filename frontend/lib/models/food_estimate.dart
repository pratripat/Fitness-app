import 'macro_entry.dart';

class FoodSearchResult {
  final String name;
  final double kcalPer100g;
  final double proteinPer100g;
  final double carbsPer100g;
  final double fatPer100g;

  const FoodSearchResult({
    required this.name,
    required this.kcalPer100g,
    required this.proteinPer100g,
    required this.carbsPer100g,
    required this.fatPer100g,
  });

  factory FoodSearchResult.fromJson(Map<String, dynamic> json) => FoodSearchResult(
        name: json['name'] as String? ?? '',
        kcalPer100g: (json['kcalPer100g'] as num?)?.toDouble() ?? 0,
        proteinPer100g: (json['proteinPer100g'] as num?)?.toDouble() ?? 0,
        carbsPer100g: (json['carbsPer100g'] as num?)?.toDouble() ?? 0,
        fatPer100g: (json['fatPer100g'] as num?)?.toDouble() ?? 0,
      );

  Totals forGrams(int grams) => Totals(
        calories: kcalPer100g * grams / 100,
        protein: proteinPer100g * grams / 100,
        carbs: carbsPer100g * grams / 100,
        fat: fatPer100g * grams / 100,
      );
}

class IngredientEstimate {
  final String name;
  final int grams;
  final Totals per100g;
  final Totals macros;
  final String calculation;

  const IngredientEstimate({
    required this.name,
    required this.grams,
    required this.per100g,
    required this.macros,
    required this.calculation,
  });

  factory IngredientEstimate.fromJson(Map<String, dynamic> json) => IngredientEstimate(
        name: json['name'] as String? ?? '',
        grams: (json['grams'] as num?)?.toInt() ?? 0,
        per100g: Totals.fromJson(json['per100g'] as Map<String, dynamic>?),
        macros: Totals.fromJson(json['macros'] as Map<String, dynamic>?),
        calculation: json['calculation'] as String? ?? '',
      );

  Map<String, dynamic> toJson() => {
        'name': name,
        'grams': grams,
        'per100g': per100g.toJson(),
        'macros': macros.toJson(),
        'calculation': calculation,
      };
}

class FoodEstimate {
  final List<IngredientEstimate> items;
  final Totals totals;
  final List<String> unknownItems;
  final String model;

  const FoodEstimate({
    required this.items,
    required this.totals,
    this.unknownItems = const [],
    this.model = '',
  });

  factory FoodEstimate.fromJson(Map<String, dynamic> json) => FoodEstimate(
        items: (json['items'] as List?)?.map((e) => IngredientEstimate.fromJson(e as Map<String, dynamic>)).toList() ?? [],
        totals: Totals.fromJson(json['totals'] as Map<String, dynamic>?),
        unknownItems: (json['unknownItems'] as List?)?.map((e) => e.toString()).toList() ?? [],
        model: json['model'] as String? ?? '',
      );

  Map<String, dynamic> toJson() => {
        'items': items.map((e) => e.toJson()).toList(),
        'totals': totals.toJson(),
        'unknownItems': unknownItems,
        'model': model,
      };
}

class MealSelection {
  final FoodSearchResult food;
  int grams;

  MealSelection(this.food, this.grams);

  Totals get totals => food.forGrams(grams);
}
