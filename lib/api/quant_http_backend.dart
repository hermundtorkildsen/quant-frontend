import 'dart:io';
import '../backend/quant_backend.dart';
import '../models/recipe.dart';
import 'quant_api_client.dart';
import 'quant_api_dtos.dart';
import '../auth/token_store.dart';
import 'auth_exceptions.dart';


/// HTTP-based implementation of QuantBackend that communicates with a Spring Boot backend.
class QuantBackendHttp implements QuantBackend, UrlRecipeCandidatesBackend {
  QuantBackendHttp(this._apiClient, this._tokenStore);

  final QuantApiClient _apiClient;
  final TokenStore _tokenStore;

  Future<T> _guardAuth<T>(Future<T> Function(QuantApiClient client) action, {bool isImport = false}) async {
    final revision = _tokenStore.revision;
    void checkSession() {
      if (revision != _tokenStore.revision) {
        throw StateError('Økten er endret. Prøv igjen.');
      }
    }
    try {
      final token = await _tokenStore.getToken();
      checkSession();
      if (token == null || token.isEmpty) throw AuthExpiredException();
      final result = await action(_apiClient.forSession(token))
          .timeout(Duration(seconds: isImport ? 65 : 18));
      checkSession();
      return result;
    } on AuthExpiredException {
      checkSession();
      await _tokenStore.clear();
      rethrow;
    }
  }

  @override
  Future<List<Recipe>> getAllRecipes() {
    return _guardAuth((api) async {
      final dtos = await api.getAllRecipes();
      return dtos.map((dto) => _dtoToRecipe(dto)).toList();
    });
  }

  @override
  Future<Recipe?> getRecipeById(String id) {
    return _guardAuth((api) async {
      try {
        final dto = await api.getRecipeById(id);
        return _dtoToRecipe(dto);
      } catch (e) {
        if (e.toString().contains('not found')) {
          return null;
        }
        rethrow;
      }
    });
  }

  @override
  Future<Recipe> saveRecipe(Recipe recipe) {
    return _guardAuth((api) async {
      final dto = _recipeToDto(recipe);
      final savedDto = await api.saveRecipe(dto);
      return _dtoToRecipe(savedDto);
    });
  }


  @override
  Future<void> deleteRecipe(String id) {
    return _guardAuth((api) async {
      await api.deleteRecipe(id);
    });
  }

  @override
  Future<void> shareRecipe(
      String recipeId,
      String toUsername, {
        String? message,
      }) {
    return _guardAuth((api) async {
      await api.shareRecipe(
        recipeId,
        toUsername,
        message: message,
      );
    });
  }

  @override
  Future<void> declineShare(String shareId) async {
    await _guardAuth((api) => api.declineShare(shareId));
  }

  @override
  Future<Recipe> setRecipeFlag(String id, {required bool pin, required bool value}) =>
      _guardAuth((api) async => _dtoToRecipe(await api.setRecipeFlag(id, pin: pin, value: value)));

  @override
  Future<Recipe> markViewed(String recipeId) {
    return _guardAuth((api) async {
      final dto = await api.markViewed(recipeId);
      return _dtoToRecipe(dto);
    });
  }

  @override
  Future<Recipe> importRecipeFromText(String rawText, {String? sourceUrl}) {
    return _guardAuth((api) async {
      final request = ImportRecipeRequestDto(
        text: rawText,
        sourceUrl: sourceUrl,
      );
      final dto = await api.importRecipeFromText(request);
      return _dtoToRecipe(dto);
    }, isImport: true);
  }

  @override
  Future<Recipe> importRecipeFromUrl(String url) => _guardAuth(
        (api) async => _dtoToRecipe(await api.importRecipeFromUrl(url)),
        isImport: true,
      );

  @override
  Future<Recipe> confirmUrlImport(Recipe draft) => _guardAuth(
        (api) async => _dtoToRecipe(await api.confirmUrlImport(_recipeToDto(draft))),
      );

  @override
  Future<List<Recipe>> importUrlCandidates(String url) => _guardAuth(
        (api) async => (await api.importUrlCandidates(url)).map(_dtoToRecipe).toList(),
        isImport: true,
      );

  @override
  Future<Recipe> importRecipeFromImage(File imageFile) {
    return _guardAuth((api) async {
      final dto = await api.importRecipeFromImage(imageFile);
      return _dtoToRecipe(dto);
    }, isImport: true);
  }

  @override
  Future<Recipe> importRecipeFromFile(
      List<int> bytes,
      String filename,
      ) {
    return _guardAuth((api) async {
      final dto = await api.importRecipeFromFile(
        bytes,
        filename,
      );
      return _dtoToRecipe(dto);
    }, isImport: true);
  }

  @override
  Future<int> getInboxCount() {
    return _guardAuth((api) async {
      return await api.getInboxCount();
    });
  }

  @override
  Future<List<Map<String, dynamic>>> getInbox() {
    return _guardAuth((api) async {
      return await api.getInbox();
    });
  }

  @override
  Future<Recipe> acceptShare(String shareId) {
    return _guardAuth((api) async {
      final dto = await api.acceptShare(shareId);
      return _dtoToRecipe(dto);
    });
  }

  @override
  Future<Map<String, dynamic>> getMe() {
    return _guardAuth((api) async {
      return await api.getMe();
    });
  }




  Recipe _dtoToRecipe(RecipeDto dto) {
    return Recipe(
      id: dto.id ?? DateTime.now().millisecondsSinceEpoch.toString(),
      title: dto.title,
      description: dto.description,
      servings: dto.servings,
      ingredients: dto.ingredients
          .map((ing) => Ingredient(
        amount: ing.amount,
        unit: ing.unit,
        item: ing.item,
        notes: ing.notes,
        section: ing.section,
      ))
          .toList(),
      steps: dto.steps
          .map((step) => RecipeStep(
        step: step.step,
        instruction: step.instruction,
        notes: step.notes,
      ))
          .toList(),
      metadata: dto.metadata != null
          ? RecipeMetadata(
        sourceUrl: dto.metadata!.sourceUrl,
        author: dto.metadata!.author,
        language: dto.metadata!.language,
        categories: dto.metadata!.categories,
        imageUrl: dto.metadata!.imageUrl,
        calculatorId: dto.metadata!.calculatorId,
        importMethod: dto.metadata!.importMethod,
        urlDetails: dto.metadata!.urlDetails,
      )
          : null,

      sharedFromUserId: dto.sharedFromUserId,
      sharedFromUsername: dto.sharedFromUsername,
      sharedOriginalRecipeId: dto.sharedOriginalRecipeId,

      // NEW: map flags + timestamps from backend
      isFavorite: dto.favorite,
      isPinned: dto.pinned,
      favoritedAt: dto.favoritedAt,
      pinnedAt: dto.pinnedAt,

      // NEW: sorting/usage fields
      createdAt: dto.createdAt,
      updatedAt: dto.updatedAt,
      lastViewedAt: dto.lastViewedAt,
      viewCount: dto.viewCount,
    );
  }


  RecipeDto _recipeToDto(Recipe recipe) {
    return RecipeDto(
      id: recipe.id,
      title: recipe.title,
      description: recipe.description,
      servings: recipe.servings,
      ingredients: recipe.ingredients
          .map((ing) => IngredientDto(
        amount: ing.amount,
        unit: ing.unit,
        item: ing.item,
        notes: ing.notes,
        section: ing.section,
      ))
          .toList(),
      steps: recipe.steps
          .map((step) => RecipeStepDto(
        step: step.step,
        instruction: step.instruction,
        notes: step.notes,
      ))
          .toList(),
      metadata: recipe.metadata != null
          ? RecipeMetadataDto(
        sourceUrl: recipe.metadata!.sourceUrl,
        author: recipe.metadata!.author,
        language: recipe.metadata!.language,
        categories: recipe.metadata!.categories,
        imageUrl: recipe.metadata!.imageUrl,
        calculatorId: recipe.metadata!.calculatorId,
        importMethod: recipe.metadata!.importMethod,
        urlDetails: recipe.metadata!.urlDetails,
      )
          : null,

      sharedFromUserId: recipe.sharedFromUserId,
      sharedFromUsername: recipe.sharedFromUsername,
      sharedOriginalRecipeId: recipe.sharedOriginalRecipeId,

      // ✅ send flags + timestamps to backend
      favorite: recipe.isFavorite,
      pinned: recipe.isPinned,
      favoritedAt: recipe.favoritedAt,
      pinnedAt: recipe.pinnedAt,
      createdAt: recipe.createdAt,
      updatedAt: recipe.updatedAt,
      lastViewedAt: recipe.lastViewedAt,
      viewCount: recipe.viewCount,
    );
  }
}
