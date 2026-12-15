import 'dart:convert';
import 'dart:math';

import '../models/recipe.dart';

class PizzaRecipeTransfer {
  static const _format = 'quant.pizza-recipe';
  static const _markerPrefix = 'pizza-transfer-v1:';

  static Recipe decode(List<int> bytes) {
    if (bytes.length > 256 * 1024) {
      throw const FormatException('Oppskriftsfilen er for stor.');
    }
    final root = jsonDecode(utf8.decode(bytes));
    if (root is! Map<String, dynamic> ||
        root['format'] != _format ||
        root['version'] != 1) {
      throw const FormatException(
        'Ukjent format eller versjon for pizzaoppskrift.',
      );
    }
    final transferId = root['transfer_id'];
    final recipe = root['recipe'];
    if (transferId is! String ||
        transferId.length != 32 ||
        !RegExp(r'^[0-9a-f]{32}$').hasMatch(transferId) ||
        recipe is! Map<String, dynamic>) {
      throw const FormatException('Ugyldig pizzaoppskrift.');
    }
    final items = recipe['ingredients'];
    final instructions = recipe['instructions'];
    if (items is! List ||
        items.isEmpty ||
        items.length > 100 ||
        instructions is! List ||
        instructions.length > 100) {
      throw const FormatException(
        'Ugyldig liste over ingredienser eller trinn.',
      );
    }
    final ingredients = items.map((item) {
      if (item is! Map<String, dynamic>) {
        throw const FormatException('Ugyldig ingrediens.');
      }
      final amount = item['amount'];
      if (amount is! num ||
          !amount.isFinite ||
          amount < 0 ||
          item['unit'] != 'g') {
        throw const FormatException('Mengden må være et positivt tall i gram.');
      }
      return Ingredient(
        item: _readText(item['name'], 150),
        amount: amount.toDouble(),
        unit: 'g',
        section: item['section'] == null
            ? null
            : _readText(item['section'], 100),
      );
    }).toList();
    final steps = [
      for (var i = 0; i < instructions.length; i++)
        RecipeStep(step: i + 1, instruction: _readText(instructions[i], 2000)),
    ];
    final metadata = recipe['metadata'];
    final balls = metadata is Map ? metadata['ball_count'] : null;
    final style = metadata is Map ? metadata['style'] : null;
    final method = metadata is Map ? metadata['method'] : null;
    final methodLabel = switch (method) {
      'poolish' => 'Poolish',
      'biga' => 'Biga',
      'direct' => 'Direkte deig',
      _ => null,
    };
    final hydration = metadata is Map ? metadata['hydration_percent'] : null;
    final quantitiesEdited =
        metadata is Map && metadata['quantities_edited'] == true;
    final details = [
      if (style is String && style.trim().isNotEmpty && style.length <= 100)
        style.trim(),
      if (methodLabel != null) methodLabel,
      if (hydration is num && hydration.isFinite && !quantitiesEdited)
        'Hydrering ${hydration.toStringAsFixed(1).replaceFirst('.', ',')} %',
    ];
    final random = Random.secure();
    final id = List.generate(
      16,
      (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
    return Recipe(
      id: id,
      title: _readText(recipe['name'], 120),
      description: details.isEmpty ? null : details.join(' · '),
      servings: balls is int && balls > 0 && balls <= 100000 ? balls : 1,
      ingredients: ingredients,
      steps: steps,
      metadata: RecipeMetadata(
        categories: const ['Pizza'],
        calculatorId: '$_markerPrefix$transferId',
        importMethod: 'pizza-transfer',
      ),
    );
  }

  static bool alreadyImported(Recipe draft, Iterable<Recipe> recipes) {
    final marker = draft.metadata?.calculatorId;
    return marker != null &&
        recipes.any((recipe) => recipe.metadata?.calculatorId == marker);
  }

  static String _readText(Object? value, int maxLength) {
    if (value is! String || value.trim().isEmpty || value.length > maxLength) {
      throw const FormatException(
        'Oppskriften inneholder et ugyldig tekstfelt.',
      );
    }
    return value.trim();
  }
}
