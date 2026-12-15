import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:quant/models/pizza_recipe_transfer.dart';
import 'package:quant/models/recipe_scale.dart';

void main() {
  const transfer = '0123456789abcdef0123456789abcdef';
  final payload = {
    'format': 'quant.pizza-recipe',
    'version': 1,
    'transfer_id': transfer,
    'recipe': {
      'id': 'existing-quant-recipe-id',
      'name': 'Poolish pizza',
      'ingredients': [
        {
          'name': 'Gjær',
          'amount': 0.123456789,
          'unit': 'g',
          'section': 'Fordeig',
        },
      ],
      'instructions': ['Bland fordeigen.'],
      'metadata': {'style': 'Pizza', 'method': 'poolish', 'ball_count': 4, 'hydration_percent': 65.02293577981652},
    },
  };
  List<int> encode(Map<String, Object?> input) =>
      utf8.encode(jsonEncode(input));

  test('preserves amounts and sections with a fresh Quant recipe ID', () {
    final draft = PizzaRecipeTransfer.decode(encode(payload));
    expect(draft.id, isNot(transfer));
    expect(draft.id, isNot('existing-quant-recipe-id'));
    expect(draft.servings, 4);
    expect(draft.description, contains('Hydrering 65,0 %'));
    expect(draft.ingredients.single.amount, 0.123456789);
    expect(draft.ingredients.single.section, 'Fordeig');
    expect(draft.steps.single.instruction, 'Bland fordeigen.');
    final scaled = RecipeScale.tryCreate(draft, 20)!;
    expect(scaled.amount(draft.ingredients.single), 0.123456789 * 5);
    expect(draft.ingredients.single.amount, 0.123456789);
    expect(draft.servings, 4);
    final another = PizzaRecipeTransfer.decode(encode(payload));
    expect(another.id, isNot(draft.id));
    expect(PizzaRecipeTransfer.alreadyImported(another, [draft]), isTrue);
  });

  test('rejects unknown versions, invalid IDs and oversized files', () {
    expect(
      () => PizzaRecipeTransfer.decode(encode({...payload, 'version': 2})),
      throwsFormatException,
    );
    expect(
      () => PizzaRecipeTransfer.decode(
        encode({...payload, 'transfer_id': 'existing-id'}),
      ),
      throwsFormatException,
    );
    expect(
      () => PizzaRecipeTransfer.decode(List.filled(256 * 1024 + 1, 32)),
      throwsFormatException,
    );
  });
}
