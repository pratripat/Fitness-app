class AIOverview {
  final String id;
  final String type;
  final String scope;
  final DateTime? date;
  final String generatedText;
  final DateTime? generatedAt;
  final String model;

  const AIOverview({
    required this.id,
    required this.type,
    required this.scope,
    this.date,
    this.generatedText = '',
    this.generatedAt,
    this.model = '',
  });

  factory AIOverview.fromJson(Map<String, dynamic> json) => AIOverview(
        id: json['id'] as String,
        type: json['type'] as String? ?? '',
        scope: json['scope'] as String? ?? '',
        date: DateTime.tryParse(json['date'] as String? ?? ''),
        generatedText: json['generatedText'] as String? ?? '',
        generatedAt: DateTime.tryParse(json['generatedAt'] as String? ?? ''),
        model: json['model'] as String? ?? '',
      );
}
