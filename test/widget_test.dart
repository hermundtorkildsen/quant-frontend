import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quant/auth/auth_gate.dart';
import 'package:quant/main.dart';
import 'package:quant/models/recipe.dart';
import 'package:quant/models/recipe_scale.dart';
import 'package:quant/screens/my_recipes_screen.dart';

const recipe = Recipe(
  id: 'sample',
  title: 'Boller',
  servings: 4,
  ingredients: [
    Ingredient(item: 'Mel', amount: 100.5, unit: 'g', section: 'Deig'),
    Ingredient(item: 'Gjær', amount: 0.00012, unit: 'g'),
    Ingredient(item: 'Vann', amount: 1.5, unit: 'cup'),
    Ingredient(item: 'Salt', notes: 'etter smak'),
  ],
  steps: [RecipeStep(step: 1, instruction: 'Stek ved 200 °C i 15 minutter.')],
);

void main() {
  testWidgets('Mise localizes standard navigation actions to Bokmål', (
    tester,
  ) async {
    await tester.pumpWidget(const QuantApp());
    final context = tester.element(find.byType(AuthGate));

    expect(Localizations.localeOf(context).languageCode, 'nb');
    expect(MaterialLocalizations.of(context).backButtonTooltip, 'Tilbake');
  });

  testWidgets(
    'One-serving recipe passes both old limits and cancellation preserves the display',
    (tester) async {
      const single = Recipe(
        id: 'one',
        title: 'Saus',
        servings: 1,
        ingredients: [Ingredient(item: 'Pepper', amount: 0.25, unit: 'g')],
      );
      await tester.pumpWidget(
        const MaterialApp(home: RecipeDetailScreen(recipe: single)),
      );
      await tester.pumpAndSettle();
      Future<void> tap(String text) async {
        await tester.tap(find.text(text));
        await tester.pumpAndSettle();
      }

      await tap('Endre porsjoner');
      await tester.enterText(find.byType(TextField), '10001');
      await tester.pump();
      await tap('Vis mengder');
      expect(find.text('2500,25 g Pepper'), findsOneWidget);
      await tap('Endre porsjoner');
      await tap('×2');
      await tap('Avbryt');
      expect(find.text('2500,25 g Pepper'), findsOneWidget);
      expect(single.servings, 1);
    },
  );

  test('Saved recipe scales from the original with no cumulative rounding', () {
    final saved = Recipe.fromJson(jsonDecode(jsonEncode(recipe.toJson())));
    final before = jsonEncode(saved.toJson());
    for (final n in [20, 7, 100, 10001, 1, 4]) {
      final scale = RecipeScale.tryCreate(saved, n)!;
      expect(scale.amount(saved.ingredients.first), 100.5 * (n / 4));
      expect(scale.amount(saved.ingredients[1]), 0.00012 * (n / 4));
      expect(scale.ingredient(saved.ingredients.last), 'Salt (etter smak)');
    }
    expect(RecipeScale.tryCreate(saved, 3)!.factor, 0.75);
    expect(
      RecipeScale.tryCreate(saved, 20)!.ingredient(saved.ingredients[1]),
      '0,0006 g Gjær',
    );
    expect(
      RecipeScale.tryCreate(saved, 4)!.amount(saved.ingredients.first),
      100.5,
    );
    expect(jsonEncode(saved.toJson()), before);
  });
  test(
    'Two to fifty, large counts, invalid bases and floating point boundaries',
    () {
      const two = Recipe(
        id: '2',
        title: 'To',
        servings: 2,
        ingredients: [Ingredient(item: 'Mel', amount: 0.125)],
      );
      expect(
        RecipeScale.tryCreate(two, 50)!.ingredient(two.ingredients.single),
        '3,125 Mel',
      );
      expect(RecipeScale.tryCreate(two, RecipeScale.maxCount), isNotNull);
      for (final n in [0, -1, RecipeScale.maxCount + 1]) {
        expect(RecipeScale.tryCreate(two, n), isNull);
      }
      for (final n in [null, 0, -2]) {
        expect(
          RecipeScale.tryCreate(Recipe(id: 'x', title: 'X', servings: n), 2),
          isNull,
        );
      }
      for (final x in [
        double.nan,
        double.infinity,
        double.maxFinite,
        double.minPositive,
      ]) {
        final extreme = Recipe(
          id: 'a',
          title: 'X',
          servings: 4,
          ingredients: [Ingredient(item: 'Mel', amount: x)],
        );
        expect(
          RecipeScale.tryCreate(extreme, x == double.minPositive ? 1 : 20),
          isNull,
        );
      }
      expect(formatQuantity(1e-12), contains('e-12'));
      expect(formatQuantity(1000), '1000');
    },
  );
  testWidgets(
    'Quant detail: direct input, controls, invalid draft, conversion, text sharing and reset',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: RecipeDetailScreen(recipe: recipe)),
      );
      await tester.pumpAndSettle();
      Future<void> tap(String text) async {
        await tester.tap(find.text(text));
        await tester.pumpAndSettle();
      }

      final input = find.byType(TextField);
      await tap('Endre porsjoner');
      for (final draft in [
        '',
        '0',
        '-2',
        '1,5',
        'abc',
        '99999999999999999999999999999',
      ]) {
        await tester.enterText(input, draft);
        await tester.pump();
        expect(
          tester
              .widget<FilledButton>(find.widgetWithText(FilledButton, 'Vis mengder'))
              .onPressed,
          isNull,
        );
      }
      await tester.enterText(input, '20');
      await tester.pump();
      await tester.tap(find.byTooltip('Én porsjon mer'));
      await tester.pump();
      expect(tester.widget<TextField>(input).controller!.text, '21');
      await tester.tap(find.byTooltip('Én porsjon mindre'));
      await tester.pump();
      await tap('Vis mengder');
      expect(find.text('20 porsjoner · original 4'), findsOneWidget);
      expect(find.text('502,5 g Mel'), findsOneWidget);
      expect(find.text('0,0006 g Gjær'), findsOneWidget);
      expect(find.text(RecipeScale.instructionsNotice), findsOneWidget);
      expect(find.text(recipe.steps.single.instruction), findsOneWidget);
      await tap('Bytt måleenheter');
      await tap('Konverter til metrisk');
      expect(find.text('18 dl Vann'), findsOneWidget);
      Navigator.of(tester.element(find.text('18 dl Vann'))).pop();
      await tester.pumpAndSettle();
      String? shared;
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          shared = call.arguments['text'] as String;
        }
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      await tester.tap(find.byTooltip('Oppskriftsvalg'));
      await tester.pumpAndSettle();
      await tap('Del som tekst');
      expect(shared, contains('Porsjoner: 20'));
      expect(shared, contains('502,5 g Mel'));
      expect(shared, contains(RecipeScale.instructionsNotice));
      await tap('Endre porsjoner');
      await tap('Original');
      await tap('Vis mengder');
      expect(find.text('100,5 g Mel'), findsOneWidget);
      expect(find.text('4 porsjoner · juster'), findsOneWidget);
      expect(recipe.servings, 4);
    },
  );
}
