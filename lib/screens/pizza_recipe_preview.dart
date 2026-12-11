import 'package:flutter/material.dart';

import '../backend/quant_backend.dart';
import '../models/pizza_recipe_transfer.dart';
import 'recipe_edit_screen.dart';

Future<void> openPizzaRecipePreview(
  BuildContext context,
  List<int> bytes,
) async {
  final draft = PizzaRecipeTransfer.decode(bytes);
  final session = await tokenStore.getToken();
  if (session == null || session.isEmpty) {
    throw const FormatException('Logg inn og send oppskriften på nytt.');
  }

  Future<void> ensureUnique() async {
    final recipes = await quantBackend.getAllRecipes();
    if (await tokenStore.getToken() != session) {
      throw const FormatException('Kontoen er endret. Send oppskriften på nytt.');
    }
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
