import 'package:flutter/material.dart';

import '../api/api_exceptions.dart';
import '../auth/auth_expired_handler.dart';
import '../backend/quant_backend.dart';
import '../models/recipe_source_url.dart';
import '../models/recipe.dart';
import 'import_from_text_screen.dart';
import 'recipe_edit_screen.dart';

export '../models/recipe_source_url.dart';

class ImportFromUrlScreen extends StatefulWidget {
  const ImportFromUrlScreen({
    super.key,
    required this.initialUrl,
    this.embedded = false,
  });

  final String initialUrl;
  final bool embedded;

  @override
  State<ImportFromUrlScreen> createState() => _ImportFromUrlScreenState();
}

class _ImportFromUrlScreenState extends State<ImportFromUrlScreen> {
  late final _url = TextEditingController(text: widget.initialUrl);
  int _attempt = 0;
  bool _loading = false;
  bool _offerText = false;
  String? _error;

  @override
  void dispose() {
    _attempt++;
    _url.dispose();
    super.dispose();
  }

  String _normalizedUrl() {
    final input = _url.text.trim();
    return input.isNotEmpty && !input.contains(':') ? 'https://$input' : input;
  }

  Future<void> _retrieve() async {
    if (_loading) return;
    final url = _normalizedUrl();
    if (!validRecipeHttpsUrl(url)) {
      setState(() {
        _error = 'Skriv inn en gyldig HTTPS-lenke til en offentlig oppskrift.';
        _offerText = false;
      });
      return;
    }

    final attempt = ++_attempt;
    final session = tokenStore.revision;
    FocusScope.of(context).unfocus();
    setState(() {
      _loading = true;
      _error = null;
      _offerText = false;
    });
    try {
      final backend = quantBackend;
      final recipes = backend is UrlRecipeCandidatesBackend
          ? await (backend as UrlRecipeCandidatesBackend).importUrlCandidates(url)
          : [await backend.importRecipeFromUrl(url)];
      if (!mounted || attempt != _attempt || ModalRoute.of(context)?.isCurrent != true) return;
      if (recipes.isEmpty) throw const FormatException('No recipe preview');
      setState(() => _loading = false);
      final recipe = recipes.length == 1 ? recipes.single : await _chooseRecipe(recipes);
      if (!mounted || recipe == null || attempt != _attempt || tokenStore.revision != session) return;
      await Navigator.of(context).push<void>(MaterialPageRoute(
        builder: (_) => RecipeEditScreen(
          recipe: recipe,
          isImportReview: true,
          urlImport: true,
        ),
      ));
    } catch (error) {
      if (!mounted || attempt != _attempt) return;
      if (await maybeHandleAuthExpired(context, error) || !mounted || attempt != _attempt) return;
      setState(() {
        _error = recipeRequestMessage(error, 'Kunne ikke hente oppskriften. Prøv igjen.');
        _offerText = error is! ApiException ||
            !const {'recipe_url_duplicate', 'recipe_url_invalid', 'import_limit'}.contains(error.code);
      });
    } finally {
      if (mounted && attempt == _attempt) setState(() => _loading = false);
    }
  }

  Future<Recipe?> _chooseRecipe(List<Recipe> recipes) => showModalBottomSheet<Recipe>(
        context: context,
        showDragHandle: true,
        builder: (context) => SafeArea(
          child: ListView(
            shrinkWrap: true,
            children: [
              const ListTile(title: Text('Velg oppskrift fra siden')),
              for (final recipe in recipes)
                ListTile(
                  title: Text(recipe.title),
                  onTap: () => Navigator.pop(context, recipe),
                ),
            ],
          ),
        ),
      );

  void _cancel() {
    _attempt++;
    setState(() {
      _loading = false;
      _error = null;
    });
  }

  void _openText() {
    final url = _normalizedUrl();
    Navigator.of(context).push<void>(MaterialPageRoute(
      builder: (_) => ImportFromTextScreen(
        initialSourceUrl: validRecipeHttpsUrl(url) ? url : '',
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final body = ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text('Importer fra URL', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 8),
        const Text('Lim inn lenken til oppskriften. Mise henter ingredienser og fremgangsmåte, og du kan sjekke alt før du lagrer.'),
        const SizedBox(height: 16),
        TextField(
          controller: _url,
          enabled: !_loading,
          keyboardType: TextInputType.url,
          autocorrect: false,
          enableSuggestions: false,
          textInputAction: TextInputAction.go,
          onSubmitted: (_) => _retrieve(),
          decoration: InputDecoration(
            labelText: 'Oppskriftslenke',
            hintText: 'https://eksempel.no/oppskrift',
            errorText: _error,
            errorMaxLines: 4,
            border: const OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 16),
        if (_loading) ...[
          const LinearProgressIndicator(semanticsLabel: 'Henter oppskriften'),
          const SizedBox(height: 12),
          const Text('Henter oppskriften …'),
          TextButton(onPressed: _cancel, child: const Text('Avbryt import')),
        ] else
          FilledButton.icon(
            onPressed: _retrieve,
            icon: const Icon(Icons.link),
            label: const Text('Hent oppskrift'),
          ),
        if (_offerText)
          TextButton(
            onPressed: _openText,
            child: const Text('Importer fra tekst i stedet'),
          ),
      ],
    );
    return widget.embedded ? body : Scaffold(
      appBar: AppBar(title: const Text('Importer oppskrift')),
      body: SafeArea(child: body),
    );
  }
}
