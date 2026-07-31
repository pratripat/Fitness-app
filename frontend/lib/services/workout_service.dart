import '../core/api_client.dart';
import '../models/workout.dart';

class WorkoutService {
  final ApiClient api;
  WorkoutService(this.api);

  Future<List<WorkoutSession>> list({DateTime? date}) async {
    final q = date != null ? {'date': date.toIso8601String()} : null;
    final res = await api.get('/api/workouts', query: q);
    return ((res as Map)['sessions'] as List).map((e) => WorkoutSession.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<WorkoutSession> get(String id) async {
    final res = await api.get('/api/workouts/$id');
    return WorkoutSession.fromJson((res as Map)['session'] as Map<String, dynamic>);
  }

  Future<WorkoutSession> create({DateTime? date, String notes = '', List<ExerciseEntry> exercises = const []}) async {
    final res = await api.post('/api/workouts', body: {
      'date': date?.toIso8601String(),
      'notes': notes,
      'exercises': exercises.map((e) => e.toJson()).toList(),
    });
    return WorkoutSession.fromJson((res as Map)['session'] as Map<String, dynamic>);
  }

  Future<WorkoutSession> update(String id, {String? notes, List<ExerciseEntry>? exercises, String? linkedFormSession}) async {
    final body = <String, dynamic>{
      'notes': notes,
      'exercises': exercises?.map((e) => e.toJson()).toList(),
      'linkedFormSession': linkedFormSession,
    };
    final res = await api.patch('/api/workouts/$id', body: body);
    return WorkoutSession.fromJson((res as Map)['session'] as Map<String, dynamic>);
  }

  Future<void> delete(String id) => api.delete('/api/workouts/$id');
}
