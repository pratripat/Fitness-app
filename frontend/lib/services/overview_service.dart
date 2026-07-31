import '../core/api_client.dart';
import '../models/overview.dart';

class OverviewService {
  final ApiClient api;
  OverviewService(this.api);

  Future<AIOverview> get({String type = 'daily', String scope = 'combined', bool force = false}) async {
    final res = await api.get('/api/overview', query: {
      'type': type,
      'scope': scope,
      if (force) 'force': '1',
    });
    return AIOverview.fromJson((res as Map)['overview'] as Map<String, dynamic>);
  }
}
