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

  final account = await RecipeEditorAccount.load();
  final recipes = await quantBackend.getAllRecipes();
  if (account == null || await tokenStore.getToken() != session) {
    throw const FormatException('Kunne ikke bekrefte mottakerkontoen.');
  }
  if (PizzaRecipeTransfer.alreadyImported(draft, recipes)) {
    throw const FormatException('Denne pizzaoppskriften er allerede importert.');
  }
  if (!context.mounted) return;
  await Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => RecipeEditScreen(
        recipe: draft,
        isImportReview: true,
        pizzaTransfer: true,
        account: account,
      ),
    ),
  );
}
