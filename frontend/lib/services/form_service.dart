import '../core/api_client.dart';
import '../models/form_session.dart';

class FormService {
  final ApiClient api;
  FormService(this.api);

  Future<FormSession> create(FormSessionDraft draft) async {
    final res = await api.post('/api/form', body: draft.toJson());
    return FormSession.fromJson((res as Map)['session'] as Map<String, dynamic>);
  }

  Future<List<FormSession>> list({DateTime? date}) async {
    final q = date != null ? {'date': date.toIso8601String()} : null;
    final res = await api.get('/api/form', query: q);
    return ((res as Map)['sessions'] as List).map((e) => FormSession.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<String> coachingLine(String id) async {
    final res = await api.post('/api/form/$id/coaching');
    return (res as Map)['coachingLine'] as String;
  }
}

class FormSessionDraft {
  final String exerciseType;
  final int durationSec;
  final int repCount;
  final List<RepSummary> repSummaries;
  final DateTime date;
  final String llmCoachingNotes;

  FormSessionDraft({
    required this.exerciseType,
    this.durationSec = 0,
    this.repCount = 0,
    this.repSummaries = const [],
    required this.date,
    this.llmCoachingNotes = '',
  });

  Map<String, dynamic> toJson() => {
        'exerciseType': exerciseType,
        'durationSec': durationSec,
        'repCount': repCount,
        'repSummaries': repSummaries.map((r) => r.toJson()).toList(),
        'date': date.toIso8601String(),
        'llmCoachingNotes': llmCoachingNotes,
      };
}
