import 'dart:io';
import '../core/api_client.dart';
import '../models/food_estimate.dart';
import '../models/macro_entry.dart';

class MacroService {
  final ApiClient api;
  MacroService(this.api);

  Future<List<MacroEntry>> list({DateTime? date}) async {
    final q = date != null ? {'date': date.toIso8601String()} : null;
    final res = await api.get('/api/macros', query: q);
    return ((res as Map)['entries'] as List).map((e) => MacroEntry.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<MacroEntry> get(String id) async {
    final res = await api.get('/api/macros/$id');
    return MacroEntry.fromJson((res as Map)['entry'] as Map<String, dynamic>);
  }

  Future<MacroEntry> create(File photo, {String mealType = 'snack'}) async {
    final res = await api.upload('/api/macros', file: photo, fields: {'mealType': mealType});
    return MacroEntry.fromJson((res as Map)['entry'] as Map<String, dynamic>);
  }

  Future<List<FoodSearchResult>> searchFoods(String q) async {
    final res = await api.get('/api/foods/search', query: {'q': q});
    return ((res as Map)['foods'] as List).map((e) => FoodSearchResult.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<FoodEstimate> estimateFromText(String description, {FoodEstimate? previous, String? correction}) async {
    final body = <String, dynamic>{
      'description': description,
      'previous': ?previous?.toJson(),
      'correction': ?correction,
    };
    final res = await api.post('/api/macros/from-text', body: body);
    return FoodEstimate.fromJson((res as Map)['estimate'] as Map<String, dynamic>);
  }

  Future<MacroEntry> createManual({required List<MacroItem> items, required Totals totals, String mealType = 'snack'}) async {
    final res = await api.post('/api/macros/manual', body: {
      'items': items.map((e) => e.toJson()).toList(),
      'totals': totals.toJson(),
      'mealType': mealType,
    });
    return MacroEntry.fromJson((res as Map)['entry'] as Map<String, dynamic>);
  }

  Future<MacroEntry> update(String id, {List<MacroItem>? items, Totals? correctedTotals, String? mealType, DateTime? timestamp}) async {
    final body = <String, dynamic>{
      'items': items?.map((e) => e.toJson()).toList(),
      'correctedTotals': correctedTotals?.toJson(),
      'mealType': mealType,
      'timestamp': timestamp?.toIso8601String(),
    };
    final res = await api.patch('/api/macros/$id', body: body);
    return MacroEntry.fromJson((res as Map)['entry'] as Map<String, dynamic>);
  }

  Future<void> delete(String id) => api.delete('/api/macros/$id');
}
