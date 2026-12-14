import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;

import 'quant_api_dtos.dart';
import 'auth_exceptions.dart';
import 'api_exceptions.dart';
import 'validation_exception.dart';

/// HTTP client for communicating with the Quant Spring Boot backend API.
///
/// TODO: Add authentication headers when auth is implemented.
/// TODO: Add retry logic for network failures.
/// TODO: Add request/response logging for debugging.
class QuantApiClient {
  QuantApiClient({
    required this.baseUrl,
    required Future<String?> Function() tokenProvider,
    http.Client? httpClient,
  })  : _http = httpClient ?? http.Client(),
        _tokenProvider = tokenProvider;

  final String baseUrl;
  final http.Client _http;
  final Future<String?> Function() _tokenProvider;

  QuantApiClient forSession(String token) => QuantApiClient(
        baseUrl: baseUrl,
        tokenProvider: () async => token,
        httpClient: _http,
      );

  /// Get all recipes for the current user.
  ///
  /// GET /api/recipes
  Future<List<RecipeDto>> getAllRecipes() async {
    final uri = Uri.parse('$baseUrl/api/recipes');
    final response = await _http.get(
      uri,
      headers: await _authHeaders(),
    );

    _throwIfUnauthorized(response);

    if (response.statusCode != 200) {
      throw Exception(
        'Failed to load recipes: ${response.statusCode} ${response.reasonPhrase}',
      );
    }

    final List<dynamic> jsonList = jsonDecode(utf8.decode(response.bodyBytes)) as List<dynamic>;
    return jsonList
        .map((json) => RecipeDto.fromJson(json as Map<String, dynamic>))
        .toList();
  }

  /// Get a single recipe by ID.
  ///
  /// GET /api/recipes/{id}
  Future<RecipeDto> getRecipeById(String id) async {
    final uri = Uri.parse('$baseUrl/api/recipes/$id');
    final response = await _http.get(
      uri,
      headers: await _authHeaders(),
    );

    _throwIfUnauthorized(response);

    if (response.statusCode == 404) {
      throw Exception('Recipe not found: $id');
    }

    if (response.statusCode != 200) {
      throw Exception(
        'Failed to load recipe: ${response.statusCode} ${response.reasonPhrase}',
      );
    }

    final json = jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
    return RecipeDto.fromJson(json);
  }

  /// Create or update a recipe.
  ///
  /// POST /api/recipes (for new recipes without ID or with new ID)
  /// PUT /api/recipes/{id} (for existing recipes)
  ///
  /// TODO: Backend should clarify if POST or PUT is used for updates.
  /// For now, we use POST and let backend decide based on ID presence.
  Future<RecipeDto> saveRecipe(RecipeDto dto) async {
    final uri = Uri.parse('$baseUrl/api/recipes');
    final body = jsonEncode(dto.toJson());
    final response = await _http.post(
      uri,
      headers: await _authHeaders(json: true),
      body: body,
    );

    _throwIfUnauthorized(response);

    if (response.statusCode == 400) {
      // backend: { error: "validation_error", message: "...", details: {field: msg}}
      try {
        final decoded = jsonDecode(utf8.decode(response.bodyBytes));
        if (decoded is Map<String, dynamic>) {
          final detailsRaw = decoded["details"];
          if (detailsRaw is Map<String, dynamic>) {
            final details = detailsRaw.map((k, v) => MapEntry(k, v.toString()));

            // Prioriter tittel-feil hvis den finnes
            final titleMsg = details["title"];
            if (titleMsg != null && titleMsg.trim().isNotEmpty) {
              throw ValidationException(titleMsg, details: details);
            }

            // Ellers: første feilmelding
            if (details.isNotEmpty) {
              throw ValidationException(details.values.first, details: details);
            }
          }

          final msg = decoded["message"]?.toString();
          if (msg != null && msg.trim().isNotEmpty) {
            throw ValidationException(msg);
          }
        }
      } on ValidationException {
        rethrow;
      } catch (_) {
        // fall through
      }
      throw ValidationException("Ugyldig input. Sjekk feltene og prøv igjen.");

    }

    if (response.statusCode != 200 && response.statusCode != 201) {
      throw Exception(
        'Failed to save recipe: ${response.statusCode} ${response.reasonPhrase}',
      );
    }


    final json = jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
    return RecipeDto.fromJson(json);
  }

  /// Delete a recipe by ID.
  ///
  /// DELETE /api/recipes/{id}
  Future<void> deleteRecipe(String id) async {
    final uri = Uri.parse('$baseUrl/api/recipes/$id');
    final response = await _http.delete(
      uri,
      headers: await _authHeaders(),
    );

    _throwIfUnauthorized(response);

    if (response.statusCode == 404) {
      // Recipe not found - consider this a success (idempotent delete)
      return;
    }

    if (response.statusCode != 200 && response.statusCode != 204) {
      throw Exception(
        'Failed to delete recipe: ${response.statusCode} ${response.reasonPhrase}',
      );
    }
  }

  /// Share a recipe with another user by username.
  ///
  /// POST /api/recipes/{id}/share
  Future<void> shareRecipe(
      String recipeId,
      String toUsername, {
        String? message,
      }) async {
    final uri = Uri.parse('$baseUrl/api/recipes/$recipeId/share');

    final body = {
      "toUsername": toUsername,
      if (message != null && message.trim().isNotEmpty)
        "message": message.trim(),
    };

    final response = await _http.post(
      uri,
      headers: await _authHeaders(json: true),
      body: jsonEncode(body),
    );

    _throwIfUnauthorized(response);



    if (response.statusCode != 200 && response.statusCode != 201) {
      String message = 'Failed to share recipe';

      try {
        final decoded = jsonDecode(utf8.decode(response.bodyBytes));
        if (decoded is Map<String, dynamic>) {
          final backendMessage = decoded['message']?.toString();
          if (backendMessage != null && backendMessage.trim().isNotEmpty) {
            message = backendMessage.trim();
          }
        }
      } catch (_) {
        // ignore parse errors and fall back to generic message
      }

      throw Exception(message);
    }
  }

  /// Mark a recipe as viewed (increments viewCount and updates lastViewedAt).
  ///
  /// POST /api/recipes/{id}/view
  Future<RecipeDto> setRecipeFlag(String id, {required bool pin, required bool value}) async {
    final action = pin ? 'pin' : 'favorite';
    final response = await _http.put(
      Uri.parse('$baseUrl/api/recipes/${Uri.encodeComponent(id)}/$action'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({(pin ? 'pinned' : 'favorite'): value}),
    );
    _throwIfUnauthorized(response);
    if (response.statusCode != 200) {
      throw Exception('Kunne ikke lagre endringen.');
    }
    return RecipeDto.fromJson(jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>);
  }

  Future<RecipeDto> markViewed(String id) async {
    final uri = Uri.parse('$baseUrl/api/recipes/$id/view');
    final response = await _http.post(
      uri,
      headers: await _authHeaders(),
    );

    _throwIfUnauthorized(response);

    if (response.statusCode == 404) {
      throw Exception('Recipe not found: $id');
    }

    if (response.statusCode != 200) {
      throw Exception(
        'Failed to mark viewed: ${response.statusCode} ${response.reasonPhrase}',
      );
    }

    final json = jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
    return RecipeDto.fromJson(json);
  }

  Future<Map<String, dynamic>> getMe() async {
    final uri = Uri.parse('$baseUrl/api/users/me');
    final response = await _http.get(
      uri,
      headers: await _authHeaders(),
    );

    _throwIfUnauthorized(response);

    if (response.statusCode != 200) {
      throw Exception(
        'Failed to load me: ${response.statusCode} ${response.reasonPhrase}',
      );
    }

    final json = jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
    return json;
  }


  Future<RecipeDto> importRecipeFromUrl(String url) =>
      _postUrlImport('import-url', {'url': url});

  Future<List<RecipeDto>> importUrlCandidates(String url) async {
    final result = await _urlImportJson('import-url?candidates=true', {'url': url});
    if (result is Map<String, dynamic>) {
      // Earlier backends ignore the query parameter and return a single recipe.
      return [RecipeDto.fromJson(result)];
    }
    return (result as List<dynamic>)
        .map((item) => RecipeDto.fromJson(item as Map<String, dynamic>))
        .toList();
  }

  Future<RecipeDto> confirmUrlImport(RecipeDto dto) =>
      _postUrlImport('import-url/confirm', dto.toJson());

  Future<RecipeDto> _postUrlImport(String action, Map<String, dynamic> data) async =>
      RecipeDto.fromJson(await _urlImportJson(action, data) as Map<String, dynamic>);

  Future<dynamic> _urlImportJson(String action, Map<String, dynamic> data) async {
    final response = await _http.post(
      Uri.parse('$baseUrl/api/recipes/$action'),
      headers: await _authHeaders(json: true),
      body: jsonEncode(data),
    );
    _throwIfUnauthorized(response);
    if (response.statusCode != 200 && response.statusCode != 201) {
      throw _urlFailure(response);
    }
    return jsonDecode(utf8.decode(response.bodyBytes));
  }

  ApiException _urlFailure(http.Response response) {
    if (response.statusCode == 429) return _limitedImport(response, codeOverride: 'import_limit');
    Object? code;
    try {
      final body = jsonDecode(utf8.decode(response.bodyBytes));
      if (body is Map) code = body['error'];
    } on FormatException {
      // Gateways can return non-JSON bodies.
    }
    final message = switch (code) {
      'recipe_url_invalid' => 'Mise kan bare hente oppskrifter fra offentlige HTTPS-lenker.',
      'recipe_site_blocked' => 'Nettstedet lar ikke Mise hente oppskriften automatisk.',
      'recipe_site_unavailable' => 'Mise fikk ikke kontakt med oppskriftssiden.',
      'recipe_site_timeout' => 'Oppskriftssiden svarte ikke i tide.',
      'recipe_page_too_large' => 'Oppskriftssiden er for stor til å importere.',
      'recipe_not_found_on_page' => 'Mise fant ingen lesbar oppskrift med ingredienser og fremgangsmåte.',
      'recipe_url_multiple' => 'Siden inneholder flere oppskrifter. Velg en oppskrift fra en egen lenke eller importer den fra tekst.',
      'recipe_url_duplicate' => 'En oppskrift fra denne lenken finnes allerede i Mine oppskrifter.',
      'recipe_url_busy' => 'Lenkeimport er opptatt. Prøv igjen om litt.',
      _ when response.statusCode == 404 || response.statusCode == 405 =>
        'Denne versjonen av Mise-backenden støtter ikke automatisk lenkeimport ennå.',
      _ => _importFailure(response).message,
    };
    return ApiException(message, code: code is String ? code : null);
  }

  /// Import a recipe from raw text using AI parsing.
  ///
  /// POST /api/recipes/import-text
  Future<RecipeDto> importRecipeFromText(ImportRecipeRequestDto request) async {
    final uri = Uri.parse('$baseUrl/api/recipes/import-text');
    final body = jsonEncode(request.toJson());
    final response = await _http.post(
      uri,
      headers: await _authHeaders(json: true),
      body: body,
    );

    _throwIfUnauthorized(response);

    if (response.statusCode != 200 && response.statusCode != 201) {
      throw _importFailure(response);
    }

    final json = jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
    return RecipeDto.fromJson(json);
  }

  Future<RecipeDto> importRecipeFromImage(File imageFile) async {
    if (await imageFile.length() > 5 * 1024 * 1024) {
      throw ApiException('Bildet er for stort. Velg et bilde på maks 5 MB.');
    }
    final uri = Uri.parse('$baseUrl/api/recipes/import-image');

    final request = http.MultipartRequest('POST', uri);

    final headers = await _authHeaders();
    request.headers.addAll(headers);

    request.files.add(
      await http.MultipartFile.fromPath(
        'image',
        imageFile.path,
      ),
    );

    final streamedResponse = await _http.send(request);
    final response = await http.Response.fromStream(streamedResponse);

    _throwIfUnauthorized(response);

    if (response.statusCode != 200 && response.statusCode != 201) {
      throw _importFailure(response);
    }

    final json = jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
    return RecipeDto.fromJson(json);
  }

  /// Import a recipe from file (pdf, docx, txt)
  ///
  /// POST /api/recipes/import-file
  Future<RecipeDto> importRecipeFromFile(List<int> bytes, String filename) async {
    if (bytes.length > 5 * 1024 * 1024) {
      throw ApiException('Filen er for stor. Velg en fil på maks 5 MB.');
    }
    final uri = Uri.parse('$baseUrl/api/recipes/import-file');

    final request = http.MultipartRequest('POST', uri);

    final token = await _tokenProvider();
    if (token != null && token.isNotEmpty) {
      request.headers['Authorization'] = 'Bearer $token';
    }

    request.files.add(
      http.MultipartFile.fromBytes(
        'file',
        bytes,
        filename: filename,
      ),
    );

    final streamed = await _http.send(request);
    final response = await http.Response.fromStream(streamed);

    _throwIfUnauthorized(response);

    if (response.statusCode != 200 && response.statusCode != 201) {
      throw _importFailure(response);
    }

    final json = jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
    return RecipeDto.fromJson(json);
  }

  ApiException _importFailure(http.Response response) {
    return switch (response.statusCode) {
      400 => ApiException('Sjekk oppskriftsteksten, filen eller kildelenken.'),
      413 => ApiException('Innholdet er for stort. Del opp teksten eller velg en mindre fil.'),
      422 => ApiException('Mise kunne ikke lese oppskriften. Prøv med tydeligere tekst eller et skarpere bilde.'),
      429 => _limitedImport(response),
      502 || 503 || 504 => ApiException('Import er midlertidig utilgjengelig. Prøv igjen om litt.'),
      _ => ApiException('Kunne ikke importere oppskriften. Prøv igjen.'),
    };
  }

  ApiException _limitedImport(http.Response response, {String? codeOverride}) {
    Object? code;
    try {
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is Map) code = decoded['error'];
    } on FormatException {
      // Also handle rate limits returned by the edge or an older backend.
    }
    final seconds = int.tryParse(response.headers['retry-after'] ?? '');
    final wait = seconds != null && seconds > 0 && seconds <= 60
        ? ' Vent $seconds sekunder.'
        : ' Prøv igjen senere.';
    return ApiException(switch (code) {
      'import_busy' => 'En import pågår.$wait',
      'import_daily_limit' => 'Du har nådd importgrensen for de siste 24 timene.$wait',
      'import_service_limit' => 'Mise har nådd den felles importgrensen.$wait',
      _ => 'For mange importer på kort tid.$wait',
    }, code: codeOverride);
  }

  Future<Map<String, String>> _authHeaders({bool json = false}) async {
    final headers = <String, String>{};
    if (json) headers['Content-Type'] = 'application/json';

    final token = await _tokenProvider();
    if (token != null && token.isNotEmpty) {
      headers['Authorization'] = 'Bearer $token';
    }
    return headers;
  }

  void _throwIfUnauthorized(http.Response response) {
    if (response.statusCode != 401) return;

    String msg = "Økten er utløpt";

    // prøv å hente message fra backend JSON, men ikke swallow vår egen throw
    try {
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is Map<String, dynamic>) {
        msg = (decoded["message"] as String?) ?? msg;
      }
    } catch (_) {
      // ignore parse errors
    }

    throw AuthExpiredException(message: msg);
  }

  Future<int> getInboxCount() async {
    final uri = Uri.parse('$baseUrl/api/shares/inbox/count');
    final response = await _http.get(
      uri,
      headers: await _authHeaders(),
    );

    _throwIfUnauthorized(response);

    if (response.statusCode != 200) {
      throw Exception(
        'Failed to load inbox count: ${response.statusCode} ${response.reasonPhrase}',
      );
    }

    final json = jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
    return json['count'] as int;
  }


  Future<List<Map<String, dynamic>>> getInbox() async {
    final uri = Uri.parse('$baseUrl/api/shares/inbox');
    final response = await _http.get(
      uri,
      headers: await _authHeaders(),
    );

    _throwIfUnauthorized(response);

    if (response.statusCode != 200) {
      throw Exception(
        'Failed to load inbox: ${response.statusCode} ${response.reasonPhrase}',
      );
    }

    final List<dynamic> jsonList = jsonDecode(utf8.decode(response.bodyBytes));
    return jsonList.cast<Map<String, dynamic>>();
  }

  Future<RecipeDto> acceptShare(String shareId) async {
    final uri = Uri.parse('$baseUrl/api/shares/$shareId/accept');
    final response = await _http.post(
      uri,
      headers: await _authHeaders(),
    );

    _throwIfUnauthorized(response);

    if (response.statusCode != 200) {
      throw Exception(
        'Failed to accept share: ${response.statusCode} ${response.reasonPhrase}',
      );
    }

    final json = jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
    return RecipeDto.fromJson(json);
  }

  Future<void> declineShare(String shareId) async {
    final uri = Uri.parse('$baseUrl/api/shares/$shareId/decline');
    final response = await _http.post(
      uri,
      headers: await _authHeaders(),
    );

    _throwIfUnauthorized(response);

    if (response.statusCode != 200) {
      throw Exception(
        'Failed to decline share: ${response.statusCode} ${response.reasonPhrase}',
      );
    }
  }
}
