import 'package:flutter/material.dart';

import '../backend/quant_backend.dart';
import '../models/recipe.dart';
import '../models/url_recipe_details.dart';
import 'url_recipe_source_details.dart';
import 'my_recipes_screen.dart';
import '../auth/auth_expired_handler.dart';
import '../api/validation_exception.dart';
import '../api/auth_exceptions.dart';
import '../api/api_exceptions.dart';
import '../models/pizza_recipe_transfer.dart';

/// Screen for editing or creating a recipe.
///
class RecipeEditScreen extends StatefulWidget {
  const RecipeEditScreen({
    super.key,
    required this.recipe,
    this.isImportReview = false,
    this.returnToRecipe = false,
    this.beforeSave,
    this.pizzaTransfer = false,
    this.urlImport = false,
    this.account,
    this.recoveredDraft,
  });

  final Recipe recipe;
  final bool isImportReview;
  final bool returnToRecipe;
  final Future<void> Function()? beforeSave;
  final bool pizzaTransfer;
  final bool urlImport;
  final RecipeEditorAccount? account;
  final RecipeEditorDraft? recoveredDraft;

  @override
  State<RecipeEditScreen> createState() => _RecipeEditScreenState();
}

class _RecipeEditScreenState extends State<RecipeEditScreen> {
  late final TextEditingController _titleController;
  late final TextEditingController _descriptionController;
  late final TextEditingController _servingsController;
  late final TextEditingController _imageUrlController;
  late final TextEditingController _tagsController;

  late List<_EditableIngredient> _editableIngredients;
  late List<_EditableStep> _editableSteps;
  UrlRecipeDetails? _urlDetails;

  final _formKey = GlobalKey<FormState>();
  late final int _sessionRevision;
  RecipeEditorAccount? _account;
  Future<RecipeEditorAccount?>? _identity;
  bool _isSaving = false;
  bool _hasUnsavedChanges = false;

  @override
  void initState() {
    super.initState();
    _sessionRevision = tokenStore.revision;
    _account = widget.account;
    _urlDetails = widget.recipe.metadata?.urlDetails;
    _identity = _account == null ? _loadIdentity() : Future.value(_account);
    _titleController = TextEditingController(text: widget.recipe.title);
    _descriptionController =
        TextEditingController(text: widget.recipe.description ?? '');
    _servingsController = TextEditingController(
        text: widget.recipe.servings?.toString() ?? '');
    _imageUrlController = TextEditingController(
        text: widget.recipe.metadata?.imageUrl ?? '');
    _tagsController = TextEditingController(
        text: (widget.recipe.metadata?.categories ?? []).join(', '));

    // Add listeners to track changes
    _titleController.addListener(_markAsChanged);
    _descriptionController.addListener(_markAsChanged);
    _servingsController.addListener(_markAsChanged);
    _imageUrlController.addListener(_markAsChanged);
    _tagsController.addListener(_markAsChanged);

    _editableIngredients = widget.recipe.ingredients
        .map((ing) => _EditableIngredient(
          amount: ing.amount?.toString().replaceFirst('.', ',') ?? '',
          unit: ing.unit ?? '',
          item: ing.item,
          notes: ing.notes ?? '',
          section: ing.section,
        ))
        .toList();


    _editableSteps = widget.recipe.steps
        .map((step) => _EditableStep(
              stepNumber: step.step,
              instruction: step.instruction,
              notes: step.notes ?? '',
            ))
        .toList();

    final draft = widget.recoveredDraft;
    if (draft != null) {
      _titleController.text = draft.title;
      _descriptionController.text = draft.description;
      _servingsController.text = draft.servings;
      _imageUrlController.text = draft.image;
      _tagsController.text = draft.tags;
      _editableIngredients = draft._ingredients.map((row) => row.copy()).toList();
      _editableSteps = draft._steps.map((row) => row.copy()).toList();
      _urlDetails = draft.urlDetails;
      _hasUnsavedChanges = true;
    }
  }

  Future<RecipeEditorAccount?> _loadIdentity() async {
    try {
      final account = await RecipeEditorAccount.load();
      if (tokenStore.revision == _sessionRevision) _account = account;
      return _account;
    } catch (_) {
      return null;
    }
  }

  RecipeEditorDraft _snapshot() => RecipeEditorDraft._(
        recipe: widget.recipe,
        isImportReview: widget.isImportReview,
        pizzaTransfer: widget.pizzaTransfer,
        urlImport: widget.urlImport,
        title: _titleController.text,
        description: _descriptionController.text,
        servings: _servingsController.text,
        image: _imageUrlController.text,
        tags: _tagsController.text,
        urlDetails: _urlDetails,
        ingredients: _editableIngredients.map((row) => row.copy()).toList(),
        steps: _editableSteps.map((row) => row.copy()).toList(),
      );

  @override
  void dispose() {
    _titleController.removeListener(_markAsChanged);
    _descriptionController.removeListener(_markAsChanged);
    _servingsController.removeListener(_markAsChanged);
    _imageUrlController.removeListener(_markAsChanged);
    _tagsController.removeListener(_markAsChanged);
    _titleController.dispose();
    _descriptionController.dispose();
    _servingsController.dispose();
    _imageUrlController.dispose();
    _tagsController.dispose();
    super.dispose();
  }

  void _markAsChanged() {
    if (!_hasUnsavedChanges) {
      setState(() {
        _hasUnsavedChanges = true;
      });
    }
  }

  List<String> _existingSections() {
    final set = <String>{};
    for (final ing in _editableIngredients) {
      final s = normalizeSection(ing.section);
      if (s != null && s.isNotEmpty) set.add(s);
    }
    final list = set.toList()..sort();
    return list;
  }

  Future<bool> _onWillPop() async {
    if (_isSaving) return false;
    if (!_hasUnsavedChanges) {
      return true;
    }

    final shouldPop = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Forkast endringer?'),
        content: const Text(
          'Du har ulagrede endringer. Vil du forkaste dem?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Avbryt'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Forkast'),
          ),
        ],
      ),
    );

    if (shouldPop == true && widget.recoveredDraft != null && _account != null) {
      recipeEditorDrafts.remove(_account!, widget.recoveredDraft!);
    }
    return shouldPop ?? false;
  }

  static double? _amount(String input) {
    final text = input.trim().replaceAll(',', '.');
    if (text.endsWith('.')) return null;
    final number = double.tryParse(text);
    return number != null && number.isFinite && number >= 0 ? number : null;
  }

  Future<void> _onSave() async {
    if (_isSaving || !_formKey.currentState!.validate()) {
      return;
    }

    setState(() {
      _isSaving = true;
    });

    try {
      if (tokenStore.revision != _sessionRevision) {
        throw const FormatException('Kontoen er endret. Åpne oppskriften på nytt.');
      }
      final account = await _identity ?? await _loadIdentity();
      if (!mounted) return;
      if (tokenStore.revision != _sessionRevision) {
        throw const FormatException('Kontoen er endret. Åpne oppskriften på nytt.');
      }
      // Build ingredients from editable model
      final ingredients = _editableIngredients
          .map((editable) => Ingredient(
                amount: _amount(editable.amount),
                unit: editable.unit.trim().isEmpty
                    ? null
                    : editable.unit.trim(),
                item: editable.item.trim(),
                notes: editable.notes.trim().isEmpty
                    ? null
                    : editable.notes.trim(),
                section: editable.section,
              ))
          .toList();

      // Build steps from editable model
      final steps = _editableSteps
          .asMap()
          .entries
          .map((entry) => RecipeStep(
                step: entry.key + 1,
                instruction: entry.value.instruction.trim(),
                notes: entry.value.notes.trim().isEmpty
                    ? null
                    : entry.value.notes.trim(),
              ))
          .toList();

      // Parse tags
      final tags = _tagsController.text
          .split(',')
          .map((t) => t.trim())
          .where((t) => t.isNotEmpty)
          .toList();

      // Build metadata
      final existingMetadata = widget.recipe.metadata;
      final metadata = RecipeMetadata(
        sourceUrl: existingMetadata?.sourceUrl,
        author: existingMetadata?.author,
        language: existingMetadata?.language,
        categories: tags,
        imageUrl: _imageUrlController.text.trim().isEmpty
            ? null
            : _imageUrlController.text.trim(),
        calculatorId: existingMetadata?.calculatorId,
        importMethod: existingMetadata?.importMethod,
        urlDetails: _urlDetails,
      );

      final updatedRecipe = Recipe(
        id: widget.recipe.id,
        title: _titleController.text.trim(),
        description: _descriptionController.text.trim().isEmpty
            ? null
            : _descriptionController.text.trim(),
        servings: int.tryParse(_servingsController.text.trim()),
        ingredients: ingredients,
        steps: steps,
        metadata: metadata,

        sharedFromUserId: widget.recipe.sharedFromUserId,
        sharedFromUsername: widget.recipe.sharedFromUsername,
        sharedOriginalRecipeId: widget.recipe.sharedOriginalRecipeId,

        isFavorite: widget.recipe.isFavorite,
        isPinned: widget.recipe.isPinned,
        favoritedAt: widget.recipe.favoritedAt,
        pinnedAt: widget.recipe.pinnedAt,

        createdAt: widget.recipe.createdAt,
        updatedAt: widget.recipe.updatedAt,
        lastViewedAt: widget.recipe.lastViewedAt,
        viewCount: widget.recipe.viewCount,
      );

      if (widget.pizzaTransfer) {
        if (account == null) {
          throw const FormatException('Kunne ikke bekrefte kontoen. Prøv igjen.');
        }
        final recipes = await quantBackend.getAllRecipes();
        if (PizzaRecipeTransfer.alreadyImported(widget.recipe, recipes)) {
          throw const FormatException('Denne pizzaoppskriften er allerede importert.');
        }
      }
      await widget.beforeSave?.call();
      if (!mounted) return;
      if (tokenStore.revision != _sessionRevision) {
        throw const FormatException('Kontoen er endret. Åpne oppskriften på nytt.');
      }
      final savedRecipe = widget.urlImport
          ? await quantBackend.confirmUrlImport(updatedRecipe)
          : await quantBackend.saveRecipe(updatedRecipe);

      if (!mounted) return;

      if (account != null && widget.recoveredDraft != null) {
        recipeEditorDrafts.remove(account, widget.recoveredDraft!);
      }
      setState(() {
        _hasUnsavedChanges = false;
      });

      if (widget.returnToRecipe) {
        Navigator.of(context).pop(savedRecipe);
        return;
      }

      // Navigate to recipe detail screen, replacing the edit screen
      // and clearing navigation history to prevent returning to import flow
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(
          builder: (_) => RecipeDetailScreen(recipe: savedRecipe),
        ),
        (route) => route.isFirst,
      );
    } catch (e) {
      if (!mounted) return;

      // Auth expired → clear + send til login (samme som i MyRecipesScreen)
      if (e is AuthExpiredException && _account != null) {
        recipeEditorDrafts.save(_account!, _snapshot());
        await handleAuthExpired(context,
            message: 'Logg inn på samme konto for å fortsette med utkastet.');
        return;
      }
      final handled = await maybeHandleAuthExpired(context, e);
      if (handled || !mounted) return;

      // Validation errors → vis pen melding
      if (e is ValidationException) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message)),
        );
        return;
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e is FormatException ? e.message : recipeRequestMessage(e, 'Kunne ikke lagre oppskriften. Prøv igjen.')),
        ),
      );
    } finally {

      if (mounted) {
        setState(() {
          _isSaving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return WillPopScope(
      onWillPop: _onWillPop,
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            widget.isImportReview
                ? 'Gjennomgå oppskrift'
                : widget.recipe.title.isEmpty
                    ? 'Ny oppskrift'
                    : 'Rediger oppskrift',
          ),
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            tooltip: MaterialLocalizations.of(context).backButtonTooltip,
            onPressed: () async {
              final shouldPop = await _onWillPop();
              if (shouldPop && mounted) {
                Navigator.of(context).pop();
              }
            },
          ),
          actions: [
            if (_isSaving)
              const Padding(
                padding: EdgeInsets.all(16.0),
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              )
            else
              TextButton(
                onPressed: _onSave,
                child: const Text('Lagre'),
              ),
          ],
        ),
        body: Form(
          key: _formKey,
          child: SingleChildScrollView(
            padding: const EdgeInsets.only(
              left: 16,
              right: 16,
              top: 16,
              bottom: 80,
            ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (widget.pizzaTransfer && _account != null) ...[
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.account_circle_outlined),
                  title: Text('Lagrer til @${_account!.username}'),
                  subtitle: const Text('Oppskriften lagres når du trykker Lagre.'),
                ),
                const SizedBox(height: 12),
              ],
              TextFormField(
                autofocus: widget.recipe.title.isEmpty && widget.recoveredDraft == null,
                controller: _titleController,
                decoration: const InputDecoration(
                  labelText: 'Tittel',
                  border: OutlineInputBorder(),
                ),
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'Tittel er påkrevd';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _descriptionController,
                decoration: const InputDecoration(
                  labelText: 'Beskrivelse',
                  border: OutlineInputBorder(),
                ),
                maxLines: 3,
              ),
              if (widget.recipe.metadata?.sourceUrl != null &&
                  widget.recipe.metadata!.sourceUrl!.isNotEmpty) ...[
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.link, size: 16),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Kilde: ${widget.recipe.metadata!.sourceUrl}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 16),
              if (widget.urlImport && _urlDetails != null)
                UrlRecipeSourceDetails(
                  details: _urlDetails!,
                  onEdited: (value) => setState(() {
                    _urlDetails = value;
                    _hasUnsavedChanges = true;
                  }),
                ),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _servingsController,
                      decoration: const InputDecoration(
                        labelText: 'Porsjoner',
                        border: OutlineInputBorder(),
                        helperText: 'Må være et heltall',
                      ),
                      keyboardType: TextInputType.number,
                      validator: (value) {
                        if (value != null && value.trim().isNotEmpty) {
                          final servings = int.tryParse(value.trim());
                          if (servings == null || servings <= 0 || servings > 2147483647) {
                            return 'Bruk 1–2 147 483 647';
                          }
                        }
                        return null;
                      },
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: TextFormField(
                      controller: _imageUrlController,
                      decoration: const InputDecoration(
                        labelText: 'Bilde-URL',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _tagsController,
                decoration: const InputDecoration(
                  labelText: 'Tagger (kommaseparert)',
                  border: OutlineInputBorder(),
                  helperText: 'f.eks. Pizza, Deig, Italiensk',
                ),
              ),
              const SizedBox(height: 24),
              const Text(
                'Ingredienser',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              ..._editableIngredients.asMap().entries.expand((entry) {
                final index = entry.key;
                final ingredient = entry.value;
                final section = ingredient.section;
                return [
                  if (widget.urlImport && section != null && section.isNotEmpty &&
                      (index == 0 || _editableIngredients[index - 1].section != section))
                    Padding(
                      padding: const EdgeInsets.only(top: 8, bottom: 4),
                      child: Text(section, style: Theme.of(context).textTheme.titleSmall),
                    ),
                  _EditableIngredientWidget(
                  key: ingredient.rowKey,
                  ingredient: ingredient,
                  sectionSuggestions: _existingSections(),
                  onChanged: (updated) {
                    setState(() {
                      ingredient.amount = updated.amount;
                      ingredient.unit = updated.unit;
                      ingredient.item = updated.item;
                      ingredient.notes = updated.notes;
                      ingredient.section = updated.section;
                      _hasUnsavedChanges = true;
                    });
                  },
                  onDelete: () {
                    setState(() {
                      _editableIngredients.removeAt(index);
                      _hasUnsavedChanges = true;
                    });
                  },
                  ),
                ];
              }),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () {
                  setState(() {
                    _editableIngredients.add(_EditableIngredient(
                      amount: '',
                      unit: '',
                      item: '',
                      notes: '',
                    ));
                    _hasUnsavedChanges = true;
                  });
                },
                icon: const Icon(Icons.add),
                label: const Text('Legg til ingrediens'),
              ),
              const SizedBox(height: 24),
              const Text(
                'Steg',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              ..._editableSteps.asMap().entries.map((entry) {
                final index = entry.key;
                final step = entry.value;
                return _EditableStepWidget(
                  key: step.rowKey,
                  step: step,
                  number: index + 1,
                  onChanged: (updated) {
                    setState(() {
                      step.instruction = updated.instruction;
                      step.notes = updated.notes;
                      _hasUnsavedChanges = true;
                    });
                  },
                  onDelete: () {
                    setState(() {
                      _editableSteps.removeAt(index);
                      _hasUnsavedChanges = true;
                    });
                  },
                );
              }),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () {
                  setState(() {
                    _editableSteps.add(_EditableStep(
                      stepNumber: _editableSteps.length + 1,
                      instruction: '',
                      notes: '',
                    ));
                    _hasUnsavedChanges = true;
                  });
                },
                icon: const Icon(Icons.add),
                label: const Text('Legg til steg'),
              ),
              const SizedBox(height: 32),
            ],
          ),
        ),
      ),
      ),
    );
  }
}

class _EditableIngredient {
  final Key rowKey = UniqueKey();
  _EditableIngredient({
    required this.amount,
    required this.unit,
    required this.item,
    required this.notes,
    this.section,
  });

  _EditableIngredient copy() => _EditableIngredient(
        amount: amount, unit: unit, item: item, notes: notes, section: section,
      );

  String amount;
  String unit;
  String item;
  String notes;
  String? section;
}

class _EditableIngredientWidget extends StatelessWidget {
  const _EditableIngredientWidget({
    super.key,
    required this.ingredient,
    required this.sectionSuggestions,
    required this.onChanged,
    required this.onDelete,
  });

  final _EditableIngredient ingredient;
  final void Function(_EditableIngredient) onChanged;
  final VoidCallback onDelete;
  final List<String> sectionSuggestions;


  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(8.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  flex: 3,
                  child: TextFormField(
                    initialValue: ingredient.item,
                      decoration: const InputDecoration(
                      labelText: 'Ingrediens',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    onChanged: (value) {
                      onChanged(_EditableIngredient(
                        amount: ingredient.amount,
                        unit: ingredient.unit,
                        item: value,
                        notes: ingredient.notes,
                        section: ingredient.section,
                      ));
                    },
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.delete_outline),
                  onPressed: onDelete,
                  tooltip: 'Slett',
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  flex: 2,
                  child: TextFormField(
                    initialValue: ingredient.amount,
                    validator: (value) => value != null && value.trim().isNotEmpty &&
                            _RecipeEditScreenState._amount(value) == null
                        ? 'Ugyldig mengde'
                        : null,
                      decoration: const InputDecoration(
                      labelText: 'Mengde',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    onChanged: (value) {
                      onChanged(_EditableIngredient(
                        amount: value,
                        unit: ingredient.unit,
                        item: ingredient.item,
                        notes: ingredient.notes,
                        section: ingredient.section,
                      ));
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 2,
                  child: TextFormField(
                    initialValue: ingredient.unit,
                      decoration: const InputDecoration(
                      labelText: 'Enhet',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    onChanged: (value) {
                      onChanged(_EditableIngredient(
                        amount: ingredient.amount,
                        unit: value,
                        item: ingredient.item,
                        notes: ingredient.notes,
                        section: ingredient.section,
                      ));
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            TextFormField(
              initialValue: ingredient.notes,
              decoration: const InputDecoration(
                labelText: 'Notater (valgfritt)',
                border: OutlineInputBorder(),
                isDense: true,
              ),
              maxLines: 2,
              onChanged: (value) {
                onChanged(_EditableIngredient(
                  amount: ingredient.amount,
                  unit: ingredient.unit,
                  item: ingredient.item,
                  notes: value,
                  section: ingredient.section,
                ));
              },
            ),
            const SizedBox(height: 8),
            TextFormField(
              initialValue: ingredient.section ?? '',
              decoration: const InputDecoration(
                labelText: 'Seksjon (valgfritt)',
                border: OutlineInputBorder(),
                isDense: true,
                helperText: 'Skriv ny seksjon',
              ),
              onChanged: (value) {
                final normalized = normalizeSection(value);
                onChanged(_EditableIngredient(
                  amount: ingredient.amount,
                  unit: ingredient.unit,
                  item: ingredient.item,
                  notes: ingredient.notes,
                  section: normalized,
                ));
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _EditableStep {
  final Key rowKey = UniqueKey();
  _EditableStep({
    required this.stepNumber,
    required this.instruction,
    required this.notes,
  });

  final int stepNumber;
  _EditableStep copy() => _EditableStep(
        stepNumber: stepNumber, instruction: instruction, notes: notes,
      );

  String instruction;
  String notes;
}

class _EditableStepWidget extends StatelessWidget {
  const _EditableStepWidget({
    super.key,
    required this.step,
    required this.number,
    required this.onChanged,
    required this.onDelete,
  });

  final _EditableStep step;
  final int number;
  final void Function(_EditableStep) onChanged;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(8.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  'Steg $number',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                ),
                const Spacer(),
                IconButton(
                  icon: const Icon(Icons.delete_outline),
                  onPressed: onDelete,
                  tooltip: 'Slett',
                ),
              ],
            ),
            const SizedBox(height: 8),
            TextFormField(
              initialValue: step.instruction,
                    decoration: const InputDecoration(
                labelText: 'Instruksjon',
                border: OutlineInputBorder(),
                isDense: true,
              ),
              maxLines: 3,
              onChanged: (value) {
                onChanged(_EditableStep(
                  stepNumber: step.stepNumber,
                  instruction: value,
                  notes: step.notes,
                ));
              },
            ),
            const SizedBox(height: 8),
            TextFormField(
              initialValue: step.notes,
              decoration: const InputDecoration(
                labelText: 'Notater (valgfritt)',
                border: OutlineInputBorder(),
                isDense: true,
              ),
              maxLines: 2,
              onChanged: (value) {
                onChanged(_EditableStep(
                  stepNumber: step.stepNumber,
                  instruction: step.instruction,
                  notes: value,
                ));
              },
            ),
          ],
        ),
      ),
    );
  }
}

String? normalizeSection(String? raw) {
  if (raw == null) return null;

  var s = raw.trim().replaceAll(RegExp(r'\s+'), ' ');
  if (s.isEmpty) return null;

  final parts = s.split(' ');
  s = parts.map((w) {
    if (w.isEmpty) return w;
    final lower = w.toLowerCase();
    return lower[0].toUpperCase() + lower.substring(1);
  }).join(' ');

  return s;
}

/// A verified identity from the existing /api/users/me contract.
class RecipeEditorAccount {
  const RecipeEditorAccount(this.email, this.username);
  final String email;
  final String username;

  static Future<RecipeEditorAccount?> load() async {
    final me = await quantBackend.getMe();
    final email = (me['email'] as String?)?.trim().toLowerCase();
    final username = (me['username'] as String?)?.trim();
    if (email == null || email.isEmpty || username == null || username.isEmpty) return null;
    return RecipeEditorAccount(email, username);
  }
}

class RecipeEditorDraft {
  RecipeEditorDraft._({
    required this.recipe, required this.isImportReview, required this.pizzaTransfer, required this.urlImport,
    required this.title, required this.description, required this.servings,
    required this.image, required this.tags,
    this.urlDetails,
    required List<_EditableIngredient> ingredients,
    required List<_EditableStep> steps,
  }) : _ingredients = ingredients, _steps = steps;

  final Recipe recipe;
  final bool isImportReview;
  final bool pizzaTransfer;
  final bool urlImport;
  final String title, description, servings, image, tags;
  final UrlRecipeDetails? urlDetails;
  final List<_EditableIngredient> _ingredients;
  final List<_EditableStep> _steps;
}

/// Only held for the lifetime of the process. Lookups require a freshly
/// verified account, so switching accounts cannot display another user's draft.
class RecipeEditorDrafts<T> {
  final _drafts = <String, T>{};

  void save(RecipeEditorAccount account, T draft) => _drafts[account.email] = draft;
  T? forAccount(RecipeEditorAccount account) => _drafts[account.email];
  void remove(RecipeEditorAccount account, T draft) {
    if (identical(_drafts[account.email], draft)) _drafts.remove(account.email);
  }
}

final recipeEditorDrafts = RecipeEditorDrafts<RecipeEditorDraft>();
