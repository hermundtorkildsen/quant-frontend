/// Data Transfer Objects (DTOs) for the Quant Spring Boot backend API.
///
/// These DTOs match the JSON contract used by the backend.
/// See docs/recipe_json_schema.md for the full JSON schema.

import '../models/url_recipe_details.dart';

DateTime? _parseDateTime(dynamic value) {
  if (value == null) return null;
  if (value is DateTime) return value;
  if (value is String) {
    final v = value.trim();
    if (v.isEmpty) return null;
    return DateTime.tryParse(v);
  }
  return null;
}

class RecipeDto {
  const RecipeDto({
    this.id,
    required this.title,
    this.description,
    this.servings,
    this.ingredients = const [],
    this.steps = const [],
    this.metadata,
    this.sharedFromUserId,
    this.sharedFromUsername,
    this.sharedOriginalRecipeId,
    this.favorite = false,
    this.pinned = false,
    this.favoritedAt,
    this.pinnedAt,
    this.createdAt,
    this.updatedAt,
    this.lastViewedAt,
    this.viewCount = 0,
  });

  final String? id;
  final String title;
  final String? description;
  final int? servings;
  final List<IngredientDto> ingredients;
  final List<RecipeStepDto> steps;
  final RecipeMetadataDto? metadata;
  final String? sharedFromUserId;
  final String? sharedFromUsername;
  final String? sharedOriginalRecipeId;
  final bool favorite;
  final bool pinned;
  final DateTime? favoritedAt;
  final DateTime? pinnedAt;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final DateTime? lastViewedAt;
  final int viewCount;

  static bool _parseBool(dynamic value, {bool defaultValue = false}) {
    if (value == null) return defaultValue;
    if (value is bool) return value;
    if (value is num) return value != 0;
    if (value is String) {
      final v = value.trim().toLowerCase();
      if (v == 'true' || v == '1' || v == 'y' || v == 'yes') return true;
      if (v == 'false' || v == '0' || v == 'n' || v == 'no') return false;
    }
    return defaultValue;
  }

  static DateTime? _parseDateTime(dynamic value) {
    if (value == null) return null;
    if (value is DateTime) return value;
    if (value is String) {
      final v = value.trim();
      if (v.isEmpty) return null;
      return DateTime.tryParse(v);
    }
    return null;
  }

  factory RecipeDto.fromJson(Map<String, dynamic> json) {
    return RecipeDto(
      id: json['id'] as String?,
      title: json['title'] as String,
      description: json['description'] as String?,
      servings: json['servings'] as int?,
      ingredients: (json['ingredients'] as List<dynamic>? ?? const [])
          .map((item) => IngredientDto.fromJson(item as Map<String, dynamic>))
          .toList(),
      steps: (json['steps'] as List<dynamic>? ?? const [])
          .map((step) => RecipeStepDto.fromJson(step as Map<String, dynamic>))
          .toList(),
      metadata: json['metadata'] != null
          ? RecipeMetadataDto.fromJson(json['metadata'] as Map<String, dynamic>)
          : null,
      sharedFromUserId: json['sharedFromUserId'] as String?,
      sharedFromUsername: json['sharedFromUsername'] as String?,
      sharedOriginalRecipeId: json['sharedOriginalRecipeId'] as String?,
      favorite: _parseBool(json['favorite']),
      pinned: _parseBool(json['pinned']),
      favoritedAt: _parseDateTime(json['favoritedAt']),
      pinnedAt: _parseDateTime(json['pinnedAt']),
      createdAt: _parseDateTime(json['createdAt'] ?? json['created_at']),
      updatedAt: _parseDateTime(json['updatedAt'] ?? json['updated_at']),
      lastViewedAt: _parseDateTime(json['lastViewedAt'] ?? json['last_viewed_at']),
      viewCount: (json['viewCount'] ?? json['view_count']) is num
          ? (json['viewCount'] ?? json['view_count']).toInt()
          : int.tryParse('${json['viewCount'] ?? json['view_count'] ?? 0}') ?? 0,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      if (id != null) 'id': id,
      'title': title,
      if (description != null) 'description': description,
      if (servings != null) 'servings': servings,
      'ingredients': ingredients.map((item) => item.toJson()).toList(),
      'steps': steps.map((step) => step.toJson()).toList(),
      if (metadata != null) 'metadata': metadata!.toJson(),
      if (sharedFromUserId != null) 'sharedFromUserId': sharedFromUserId,
      if (sharedFromUsername != null) 'sharedFromUsername': sharedFromUsername,
      if (sharedOriginalRecipeId != null)
        'sharedOriginalRecipeId': sharedOriginalRecipeId,
      'favorite': favorite,
      'pinned': pinned,
      if (favoritedAt != null) 'favoritedAt': favoritedAt!.toIso8601String(),
      if (pinnedAt != null) 'pinnedAt': pinnedAt!.toIso8601String(),
      if (createdAt != null) 'createdAt': createdAt!.toIso8601String(),
      if (updatedAt != null) 'updatedAt': updatedAt!.toIso8601String(),
      if (lastViewedAt != null) 'lastViewedAt': lastViewedAt!.toIso8601String(),
      'viewCount': viewCount,
    };
  }
}

class IngredientDto {
  const IngredientDto({
    this.amount,
    this.unit,
    required this.item,
    this.notes,
    this.section,
  });

  final double? amount;
  final String? unit;
  final String item;
  final String? notes;
  final String? section;


  factory IngredientDto.fromJson(Map<String, dynamic> json) {
    return IngredientDto(
      amount: (json['amount'] as num?)?.toDouble(),
      unit: json['unit'] as String?,
      item: json['item'] as String,
      notes: json['notes'] as String?,
      section: json['section'] as String?,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      if (amount != null) 'amount': amount,
      if (unit != null) 'unit': unit,
      'item': item,
      if (notes != null) 'notes': notes,
      if (section != null) 'section': section,
    };
  }
}

class RecipeStepDto {
  const RecipeStepDto({
    required this.step,
    required this.instruction,
    this.notes,
  });

  final int step;
  final String instruction;
  final String? notes;

  factory RecipeStepDto.fromJson(Map<String, dynamic> json) {
    return RecipeStepDto(
      step: json['step'] as int,
      instruction: json['instruction'] as String,
      notes: json['notes'] as String?,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'step': step,
      'instruction': instruction,
      if (notes != null) 'notes': notes,
    };
  }
}

class RecipeMetadataDto {
  const RecipeMetadataDto({
    this.sourceUrl,
    this.author,
    this.language,
    this.categories = const [],
    this.imageUrl,
    this.calculatorId,
    this.importMethod,
    this.urlDetails,
  });

  final String? sourceUrl;
  final String? author;
  final String? language;
  final List<String> categories;
  final String? imageUrl;
  final String? calculatorId;
  final String? importMethod;
  final UrlRecipeDetails? urlDetails;

  factory RecipeMetadataDto.fromJson(Map<String, dynamic> json) {
    // Support both camelCase and snake_case for backwards compatibility
    return RecipeMetadataDto(
      sourceUrl: json['source_url'] as String? ?? json['sourceUrl'] as String?,
      urlDetails: json['urlDetails'] is Map<String, dynamic>
          ? UrlRecipeDetails.fromJson(json['urlDetails'] as Map<String, dynamic>)
          : null,
      author: json['author'] as String?,
      language: json['language'] as String?,
      categories: (json['categories'] as List<dynamic>? ?? const [])
          .map((item) => item as String)
          .toList(),
      imageUrl: json['image_url'] as String? ?? json['imageUrl'] as String?,
      calculatorId: json['calculator_id'] as String? ?? json['calculatorId'] as String?,
      importMethod: json['import_method'] as String? ?? json['importMethod'] as String?,
    );
  }

  Map<String, dynamic> toJson() {
    // Use snake_case to match backend JSON contract
    return {
      'source_url': sourceUrl ?? '',
      if (urlDetails != null) 'urlDetails': urlDetails!.toJson(),
      'author': author ?? '',
      if (language != null) 'language': language,
      'categories': categories,
      if (imageUrl != null) 'image_url': imageUrl,
      if (calculatorId != null) 'calculator_id': calculatorId,
      if (importMethod != null) 'import_method': importMethod,
    };
  }
}

class ImportRecipeRequestDto {
  const ImportRecipeRequestDto({
    required this.text,
    this.sourceUrl,
  });

  final String text;
  final String? sourceUrl;

  factory ImportRecipeRequestDto.fromJson(Map<String, dynamic> json) {
    return ImportRecipeRequestDto(
      text: json['text'] as String,
      sourceUrl: json['source_url'] as String? ?? json['sourceUrl'] as String?,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'text': text,
      if (sourceUrl != null) 'source_url': sourceUrl,
    };
  }
}
