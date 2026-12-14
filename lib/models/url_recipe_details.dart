class UrlRecipeDetails {
  const UrlRecipeDetails({
    this.yields = const [],
    this.notes = const [],
    this.warnings = const [],
    this.alternatives = const [],
  });

  final List<String> yields;
  final List<String> notes;
  final List<String> warnings;
  final List<UrlRecipeMethod> alternatives;

  factory UrlRecipeDetails.fromJson(Map<String, dynamic> json) {
    List<String> strings(String field) =>
        (json[field] as List<dynamic>? ?? const [])
            .whereType<String>()
            .toList();
    return UrlRecipeDetails(
      yields: strings('yields'),
      notes: strings('notes'),
      warnings: strings('warnings'),
      alternatives: (json['alternatives'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(UrlRecipeMethod.fromJson)
          .toList(),
    );
  }

  Map<String, dynamic> toJson() => {
    'yields': yields,
    'notes': notes,
    'warnings': warnings,
    'alternatives': alternatives.map((m) => m.toJson()).toList(),
  };
}

class UrlRecipeMethod {
  const UrlRecipeMethod(this.title, this.steps);

  final String title;
  final List<String> steps;

  factory UrlRecipeMethod.fromJson(Map<String, dynamic> json) =>
      UrlRecipeMethod(
        json['title'] as String,
        (json['steps'] as List<dynamic>).whereType<String>().toList(),
      );

  Map<String, dynamic> toJson() => {'title': title, 'steps': steps};
}
