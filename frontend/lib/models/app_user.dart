class AppUser {
  final String id;
  final String email;
  final String name;
  final Map<String, dynamic> profile;
  final Map<String, dynamic> unitPreferences;
  final Map<String, dynamic> macroGoals;

  const AppUser({
    required this.id,
    required this.email,
    required this.name,
    required this.profile,
    required this.unitPreferences,
    required this.macroGoals,
  });

  factory AppUser.fromJson(Map<String, dynamic> json) => AppUser(
        id: json['id'] as String,
        email: json['email'] as String? ?? '',
        name: json['name'] as String? ?? '',
        profile: (json['profile'] as Map?)?.cast<String, dynamic>() ?? {},
        unitPreferences: (json['unitPreferences'] as Map?)?.cast<String, dynamic>() ?? {},
        macroGoals: (json['macroGoals'] as Map?)?.cast<String, dynamic>() ?? {},
      );
}
