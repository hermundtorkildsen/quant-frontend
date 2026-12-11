import 'dart:async';
import 'package:quant/api/quant_api_client.dart';
import 'package:quant/api/quant_http_backend.dart';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:quant/auth/auth_api.dart';
import 'package:quant/api/auth_exceptions.dart';
import 'package:quant/backend/quant_backend.dart';
import 'package:quant/screens/inbox_screen.dart';
import 'package:quant/screens/import_from_text_screen.dart';
import 'package:quant/screens/import_from_url_screen.dart';
import 'package:quant/screens/my_recipes_screen.dart';
import 'package:quant/screens/pizza_recipe_preview.dart';
import 'package:quant/screens/recipe_edit_screen.dart';
import 'package:quant/models/recipe.dart';

const recipe = Recipe(
  id: 'r1',
  title: 'Suppe med løk',
  servings: 4,
  ingredients: [
    Ingredient(item: 'Salt', amount: 2),
    Ingredient(item: 'Løk', amount: 0.125, section: 'Base'),
  ],
  steps: [
    RecipeStep(step: 1, instruction: 'Del løken'),
    RecipeStep(step: 2, instruction: 'Kok'),
  ],
);
final calls = <http.Request>[];
int failure = 0;
Future<http.Response> respond(http.Request r) async {
  calls.add(r);
  if (failure != 0) return http.Response('{}', failure);
  final path = r.url.path;
  final data = switch (path) {
    '/api/users/me' => {'username': 'admin', 'admin': false},
    '/api/shares/inbox' => [
      {'id': 'share', 'fromUsername': 'Ada', 'message': 'Test'},
    ],
    '/api/shares/inbox/count' => {'count': 1},
    '/api/recipes' when r.method == 'GET' => [recipe.toJson()],
    '/api/recipes' when r.method == 'POST' => jsonDecode(r.body),
    '/api/auth/register' => {'token': 'fixture-only-value'},
    _ => recipe.toJson(),
  };
  return http.Response.bytes(utf8.encode(jsonEncode(data)), 200);
}

Future<void> launch(WidgetTester t, Widget page) async {
  t.view.physicalSize = const Size(420, 900);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  await t.pumpWidget(MaterialApp(home: page));
  await t.pumpAndSettle();
}

Future<void> tap(WidgetTester t, Finder f) async {
  await t.ensureVisible(f);
  await t.pumpAndSettle();
  await t.tap(f);
  await t.pumpAndSettle();
}

Finder field(String label) => find.byWidgetPredicate(
  (w) => w is TextField && w.decoration?.labelText == label,
);
Iterable<http.Request> get saves =>
    calls.where((r) => r.method == 'POST' && r.url.path == '/api/recipes');
void main() {
  setUpAll(() {
    http.runWithClient(() => quantBackend, () => MockClient(respond));
  });
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({'quant_jwt': 'session-a'});
    calls.clear();
    failure = 0;
  });
  test('registration does not log the response or session', () async {
    final old = debugPrint;
    final messages = <String>[];
    debugPrint = (String? text, {int? wrapWidth}) => messages.add(text ?? '');
    addTearDown(() => debugPrint = old);
    await AuthApi(
      baseUrl: 'https://example.test',
      httpClient: MockClient(respond),
    ).register(
      email: 'a@example.test',
      password: 'test-only',
      username: 'fixture',
    );
    expect(messages.join(), isNot(contains('fixture-only-value')));
  });
  test('URL import accepts web URLs only without embedded credentials', () {
    for (final bad in [
      'file:///tmp/sample',
      'javascript:void(0)',
      'https://',
      'https://user@example.test/',
      'data:text/plain,hello',
    ]) {
      expect(validRecipeUrl(bad), false);
    }
    expect(validRecipeUrl('https://example.test/recipe'), true);
  });
  for (final status in [200, 401]) {
    test(
      'late response $status cannot expose data or sign out the next account',
      () async {
        final response = Completer<http.Response>();
        final started = Completer<void>();
        final backend = QuantBackendHttp(
          QuantApiClient(
            baseUrl: 'https://example.test',
            tokenProvider: tokenStore.getToken,
            httpClient: MockClient((r) {
              started.complete();
              return response.future;
            }),
          ),
          tokenStore,
        );
        final request = backend.getAllRecipes();
        await started.future;
        await tokenStore.setToken('session-b');
        response.complete(http.Response('[]', status));
        await expectLater(request, throwsStateError);
        expect(await tokenStore.getToken(), 'session-b');
      },
    );
  }
  test('expired inbox request clears the invalid session', () async {
    failure = 401;
    await expectLater(
      quantBackend.declineShare('share'),
      throwsA(isA<AuthExpiredException>()),
    );
    expect(await tokenStore.getToken(), isNull);
  });
  testWidgets(
    'remove rows, reject invalid quantities and save Norwegian decimal without losing section',
    (t) async {
      await launch(t, const RecipeEditScreen(recipe: recipe));
      await tap(t, find.byTooltip('Slett').first);
      expect(t.widget<TextField>(field('Ingrediens')).controller!.text, 'Løk');
      await tap(t, find.byTooltip('Slett').at(1));
      expect(find.text('Steg 1'), findsOneWidget);
      expect(t.widget<TextField>(field('Instruksjon')).controller!.text, 'Kok');
      for (final bad in ['1,', 'NaN', '-1', '1e999']) {
        await t.enterText(field('Mengde'), bad);
        await tap(t, find.text('Lagre'));
        expect(saves, isEmpty);
        expect(find.text('Ugyldig mengde'), findsOneWidget);
      }
      await t.enterText(field('Mengde'), '1,25');
      await tap(t, find.text('Lagre'));
      final body = jsonDecode(saves.single.body);
      expect(body['ingredients'][0]['amount'], 1.25);
      expect(body['ingredients'][0]['section'], 'Base');
      expect(body['steps'][0]['instruction'], 'Kok');
      expect(find.text('Suppe med løk'), findsOneWidget);
    },
  );
  testWidgets(
    'inbox failures remain retryable and decline removes only after success',
    (t) async {
      failure = 503;
      await launch(t, const InboxScreen());
      expect(find.textContaining('Ingen delte'), findsNothing);
      failure = 0;
      await tap(t, find.textContaining('Prøv igjen'));
      await tap(t, find.text('Fra Ada'));
      failure = 500;
      await tap(t, find.widgetWithText(OutlinedButton, 'Avslå'));
      expect(find.text('Fra Ada'), findsOneWidget);
      failure = 0;
      await tap(t, find.text('Fra Ada'));
      await tap(t, find.widgetWithText(OutlinedButton, 'Avslå'));
      expect(find.textContaining('Ingen delte'), findsOneWidget);
    },
  );
  testWidgets(
    'list recovers and flags use narrow updates even for username admin',
    (t) async {
      failure = 500;
      await launch(t, const MyRecipesScreen());
      failure = 0;
      await tap(t, find.textContaining('Prøv igjen'));
      expect(find.text('Suppe med løk'), findsOneWidget);
      await tap(t, find.byIcon(Icons.star).last);
      await tap(t, find.byIcon(Icons.push_pin).last);
      expect(calls.where((r) => r.method == 'PUT').map((r) => r.url.path), [
        '/api/recipes/r1/favorite',
        '/api/recipes/r1/pin',
      ]);
      expect(saves, isEmpty);
      await t.enterText(find.byType(TextField).first, 'xyz');
      await t.pump(const Duration(milliseconds: 600));
      await t.pumpAndSettle();
      expect(find.text('Suppe med løk'), findsNothing);
    },
  );
  testWidgets(
    'text import requires review, does not log input or save on open',
    (t) async {
      await launch(t, const ImportFromTextScreen());
      final old = debugPrint;
      final messages = <String>[];
      debugPrint = (String? text, {int? wrapWidth}) => messages.add(text ?? '');
      try {
        await t.enterText(
          find.byType(TextField).first,
          'Unique-audit-test Soup with salt and onions',
        );
        await tap(t, find.text('Importer'));
        expect(find.text('Gjennomgå oppskrift'), findsOneWidget);
      } finally {
        debugPrint = old;
      }
      expect(messages.join(), isNot(contains('Unique-audit-test')));
      expect(saves, isEmpty);
    },
  );
  testWidgets('duplicate remains a draft on back and creates only on Save', (
    t,
  ) async {
    await launch(t, const RecipeDetailScreen(recipe: recipe));
    Future<void> duplicate() async {
      await tap(t, find.byTooltip('Meny'));
      await tap(t, find.text('Dupliser'));
      expect(find.text('Kopi av Suppe med løk'), findsOneWidget);
      expect(saves, isEmpty);
    }

    await duplicate();
    await tap(t, find.byIcon(Icons.arrow_back));
    await t.pumpAndSettle();
    await duplicate();
    await tap(t, find.text('Lagre'));
    final body = jsonDecode(saves.single.body);
    expect(body['id'], anyOf('', isNull));
    expect(body['ingredients'][1]['amount'], 0.125);
    expect(body['title'], 'Kopi av Suppe med løk');
  });
  testWidgets('share confirmation identifies original portions after scaling', (
    t,
  ) async {
    await launch(t, const RecipeDetailScreen(recipe: recipe));
    await tap(t, find.text('Skaler'));
    await t.enterText(find.byType(TextField), '20');
    await tap(t, find.text('Bruk'));
    await tap(t, find.byTooltip('Meny'));
    await tap(t, find.text('Del original i app'));
    expect(find.text('Del originalen (4 porsjoner)'), findsOneWidget);
    expect(saves, isEmpty);
  });
  for (final change in [false, true]) {
    testWidgets(
      'Pizza review checks session and explicit confirmation, changed=$change',
      (t) async {
        final bytes = utf8.encode(
          jsonEncode({
            'format': 'quant.pizza-recipe',
            'version': 1,
            'transfer_id': '0123456789abcdef0123456789abcdef',
            'recipe': {
              'name': 'Pizza',
              'ingredients': [
                {'name': 'Mel', 'amount': 123.456789, 'unit': 'g'},
              ],
              'instructions': ['Bland.'],
            },
          }),
        );
        await launch(
          t,
          Builder(
            builder: (context) => TextButton(
              onPressed: () => openPizzaRecipePreview(context, bytes),
              child: const Text('Open'),
            ),
          ),
        );
        await tap(t, find.text('Open'));
        expect(saves, isEmpty);
        await t.enterText(field('Tittel'), 'Min pizza');
        if (change) await tokenStore.setToken('session-b');
        await tap(t, find.text('Lagre'));
        if (change) {
          expect(saves, isEmpty);
          expect(find.textContaining('Kontoen er endret'), findsOneWidget);
        } else {
          expect(saves.single.headers['Authorization'], 'Bearer session-a');
          expect(jsonDecode(saves.single.body)['title'], 'Min pizza');
        }
      },
    );
  }
}
