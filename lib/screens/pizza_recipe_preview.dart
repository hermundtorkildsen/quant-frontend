import 'package:flutter/material.dart';

import '../backend/quant_backend.dart';
import '../models/pizza_recipe_transfer.dart';
import 'recipe_edit_screen.dart';

Future<void> openPizzaRecipePreview(
  BuildContext context,
  List<int> bytes,
) async {
  final draft = PizzaRecipeTransfer.decode(bytes);

  Future<void> ensureUnique() async {
    final recipes = await quantBackend.getAllRecipes();
    if (PizzaRecipeTransfer.alreadyImported(draft, recipes)) {
      throw const FormatException(
        'Denne pizzaoppskriften er allerede importert.',
      );
    }
  }

  await ensureUnique();
  if (!context.mounted) return;
  await Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => RecipeEditScreen(
        recipe: draft,
        isImportReview: true,
        beforeSave: ensureUnique,
      ),
    ),
  );
}
