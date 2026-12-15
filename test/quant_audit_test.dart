import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:quant/api/quant_api_client.dart';
import 'package:quant/api/quant_http_backend.dart';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:quant/auth/auth_api.dart';
import 'package:quant/auth/login_screen.dart';
import 'package:quant/auth/register_screen.dart';
import 'package:quant/api/auth_exceptions.dart';
import 'package:quant/backend/quant_backend.dart';
import 'package:quant/screens/create_recipe_screen.dart';
import 'package:quant/screens/inbox_screen.dart';
import 'package:quant/screens/quant_home_screen.dart';
import 'package:quant/api/api_exceptions.dart';
import 'package:quant/screens/import_from_text_screen.dart';
import 'package:quant/screens/import_from_url_screen.dart';
import 'package:quant/screens/my_recipes_screen.dart';
import 'package:quant/screens/pizza_recipe_preview.dart';
import 'package:quant/screens/recipe_edit_screen.dart';
import 'package:quant/models/recipe.dart';
import 'package:quant/models/url_recipe_details.dart';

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
Completer<http.Response>? urlResponse;
Future<http.Response> respond(http.Request r) async {
  calls.add(r);
  if (failure != 0) return http.Response('{}', failure);
  final isOther = r.headers['Authorization'] == 'Bearer session-b';
  final path = r.url.path;
  if (path == '/api/recipes/import-url' && urlResponse != null) {
    return urlResponse!.future;
  }
  final data = switch (path) {
    '/api/users/me' => {'username': isOther ? 'another' : 'admin', 'email': isOther ? 'b@example.test' : 'a@example.test', 'admin': false},
    '/api/shares/inbox' => [
      {'id': 'share', 'fromUsername': 'Ada', 'message': 'Test'},
    ],
    '/api/shares/inbox/count' => {'count': 1},
    '/api/recipes' when r.method == 'GET' => [recipe.toJson()],
    '/api/recipes' when r.method == 'POST' => jsonDecode(r.body),
    '/api/recipes/import-url' => {...recipe.toJson(), 'metadata': {
      'source_url': 'https://recipes.example/soup', 'import_method': 'url',
    }},
    '/api/recipes/import-url/confirm' => jsonDecode(r.body),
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
  await t.pumpWidget(RepaintBoundary(
    key: const ValueKey('audit-screenshot'),
    child: MaterialApp(
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xff1f140f)),
        scaffoldBackgroundColor: const Color(0xfff7f4ef),
        fontFamily: _screenshotDirectory.isEmpty ? null : 'AuditScreenFont',
      ),
      debugShowCheckedModeBanner: false,
      home: page,
    ),
  ));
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
const _screenshotDirectory = String.fromEnvironment('QUANT_SCREENSHOT_DIRECTORY');
const _screenshotFonts = String.fromEnvironment('QUANT_SCREENSHOT_FONTS');

Future<void> capture(WidgetTester tester, String name) async {
  if (_screenshotDirectory.isEmpty) return;
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(const ValueKey('audit-screenshot')),
  );
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 2);
    try {
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      await File('$_screenshotDirectory/$name.png').writeAsBytes(bytes!.buffer.asUint8List());
    } finally {
      image.dispose();
    }
  });
}

void main() {
  setUpAll(() async {
    if (_screenshotDirectory.isNotEmpty) {
      Future<void> loadFont(String family, String file) async {
        final font = await File('$_screenshotFonts/$file').readAsBytes();
        await (FontLoader(family)..addFont(Future.value(ByteData.sublistView(font)))).load();
      }
      await loadFont('AuditScreenFont', 'roboto-regular.ttf');
      await loadFont('MaterialIcons', 'materialicons-regular.otf');
    }
    http.runWithClient(() => quantBackend, () => MockClient(respond));
  });
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({'quant_jwt': 'session-a'});
    calls.clear();
    failure = 0;
    urlResponse = null;
  });
  test('sign-in and registration errors use Bokmål and retain the error code', () async {
    final api = AuthApi(
      baseUrl: 'https://example.test',
      httpClient: MockClient((request) async => http.Response(jsonEncode({
        'error': 'validation_error',
        'message': request.url.path.endsWith('/login')
            ? 'Invalid credentials'
            : 'Email already in use',
      }), 400)),
    );
    await expectLater(
      api.login(email: 'a@example.test', password: 'synthetic'),
      throwsA(isA<ApiException>()
          .having((e) => e.message, 'message', 'Feil e-post eller passord.')
          .having((e) => e.code, 'code', 'validation_error')),
    );
    await expectLater(
      api.register(email: 'a@example.test', password: 'synthetic', username: 'tester'),
      throwsA(isA<ApiException>().having(
        (e) => e.message, 'message', 'E-postadressen er allerede i bruk. Prøv å logge inn.',
      )),
    );
  });

  testWidgets('leaving a new recipe warns only after editing', (t) async {
    await launch(t, const CreateRecipeScreen());

    await tap(t, find.text('Skriv selv'));
    expect(find.byType(RecipeEditScreen), findsOneWidget);
    await t.tap(field('Tittel'));
    await t.pumpAndSettle();
    await t.pageBack();
    await t.pumpAndSettle();
    expect(find.byType(RecipeEditScreen), findsNothing);
    expect(find.text('Gå tilbake uten å lagre?'), findsNothing);

    await tap(t, find.text('Skriv selv'));
    await t.enterText(field('Tittel'), 'Suppe');
    await t.pageBack();
    await t.pumpAndSettle();
    expect(find.text('Gå tilbake uten å lagre?'), findsOneWidget);
    await tap(t, find.text('Avbryt'));
    expect(find.text('Suppe'), findsOneWidget);
    await t.pageBack();
    await t.pumpAndSettle();
    await tap(t, find.text('Forkast endringer'));
    expect(find.byType(RecipeEditScreen), findsNothing);
    expect(saves, isEmpty);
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
      'http://127.0.0.1/recipe',
      'http://[::1]/recipe',
      'http://printer.local/recipe',
    ]) {
      expect(validRecipeUrl(bad), false);
    }
    expect(validRecipeUrl('https://example.test/recipe'), true);
  });
  testWidgets('edit and save returns to the filtered library from recipe detail', (t) async {
    await launch(t, const MyRecipesScreen());
    final search = find.byType(TextField).first;
    await t.enterText(search, 'løk');
    await t.pump(const Duration(milliseconds: 200));
    await tap(t, find.text(recipe.title));
    await tap(t, find.text('Endre porsjoner'));
    await t.enterText(field('Porsjoner'), '20');
    await tap(t, find.text('Vis mengder'));
    await tap(t, find.text('Rediger'));
    await t.enterText(field('Tittel'), 'Ny løksuppe');
    await tap(t, find.text('Lagre'));
    expect(find.text('Ny løksuppe'), findsOneWidget);
    expect(find.text('20 porsjoner · original 4'), findsOneWidget);
    expect(saves, hasLength(1));
    await t.pageBack();
    await t.pumpAndSettle();
    expect(find.text('Mine oppskrifter'), findsOneWidget);
    expect(t.widget<TextField>(search).controller!.text, 'løk');
    expect(find.text('Ny løksuppe'), findsOneWidget);
  });

  testWidgets('clear recipe search restores the library', (t) async {
    await launch(t, const MyRecipesScreen());
    final search = find.byType(TextField).first;
    await t.enterText(search, 'ingen treff');
    await t.pump(const Duration(milliseconds: 200));
    expect(find.text(recipe.title), findsNothing);
    await tap(t, find.byTooltip('Tøm søk'));
    await t.pump(const Duration(milliseconds: 200));
    expect(t.widget<TextField>(search).controller!.text, isEmpty);
    expect(find.text(recipe.title), findsOneWidget);
  });

  testWidgets('sign-in and registration stay scrollable with the keyboard and large text', (t) async {
    await launch(t, const LoginScreen());
    t.view.physicalSize = const Size(320, 540);
    t.view.viewInsets = const FakeViewPadding(bottom: 270);
    t.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(t.view.resetViewInsets);
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    await t.scrollUntilVisible(
      find.text('Opprett konto'),
      90,
      scrollable: find.descendant(
        of: find.byType(ListView),
        matching: find.byType(Scrollable),
      ).first,
    );
    await tap(t, find.text('Opprett konto'));
    expect(find.byType(RegisterScreen), findsOneWidget);
    expect(t.takeException(), isNull);
    await t.scrollUntilVisible(
      find.text('Tilbake til innlogging'),
      90,
      scrollable: find.descendant(
        of: find.byType(ListView),
        matching: find.byType(Scrollable),
      ).first,
    );
    await tap(t, find.text('Tilbake til innlogging'));
    expect(find.byType(LoginScreen), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('URL import fetches from the link and saves only the edited review', (t) async {
    await launch(t, const ImportFromUrlScreen(initialUrl: ''));
    await t.enterText(field('Oppskriftslenke'), 'https://recipes.example/soup');
    await tap(t, find.text('Hent oppskrift'));
    expect(find.text('Gjennomgå oppskrift'), findsOneWidget);
    expect(field('Oppskriftslenke'), findsNothing);
    expect(calls.where((r) => r.url.path.endsWith('/import-text')), isEmpty);
    final fetch = calls.singleWhere((r) => r.url.path.endsWith('/import-url'));
    expect(jsonDecode(fetch.body), {'url': 'https://recipes.example/soup'});
    expect(calls.where((r) => r.url.path.endsWith('/confirm')), isEmpty);
    await t.enterText(field('Tittel'), 'Redigert suppe');
    await tap(t, find.text('Lagre'));
    final confirm = calls.singleWhere((r) => r.url.path.endsWith('/import-url/confirm'));
    expect(jsonDecode(confirm.body)['title'], 'Redigert suppe');
    expect(saves, isEmpty);
  });

  testWidgets('cancelled URL import ignores a late result', (t) async {
    urlResponse = Completer<http.Response>();
    await launch(t, const ImportFromUrlScreen(initialUrl: 'https://recipes.example/soup'));
    await t.tap(find.text('Hent oppskrift'));
    await t.pump();
    expect(find.text('Avbryt import'), findsOneWidget);
    await t.tap(find.text('Avbryt import'));
    await t.pump();
    urlResponse!.complete(http.Response(jsonEncode(recipe.toJson()), 200));
    await t.pumpAndSettle();
    expect(find.text('Hent oppskrift'), findsOneWidget);
    expect(find.text('Gjennomgå oppskrift'), findsNothing);
    expect(calls.where((r) => r.url.path.endsWith('/confirm')), isEmpty);
  });

  testWidgets('URL picker opens only the selected candidate and confirms its source details', (t) async {
    urlResponse = Completer<http.Response>()..complete(
      http.Response.bytes(utf8.encode(jsonEncode([
        {...recipe.toJson(), 'id': 'first', 'title': 'Vanlige vafler'},
        {...recipe.toJson(), 'id': 'second', 'title': 'Havrevafler', 'metadata': {
          'source_url': 'https://recipes.example/waffles', 'import_method': 'url',
          'urlDetails': {
            'yields': ['12 vafler'],
            'warnings': ['Kontroller mengden: 2–3 dl melk'],
            'alternatives': [{'title': 'Ovnsbakt variant', 'steps': ['Bruk en liten form.']}],
          },
        }},
      ])), 200),
    );
    await launch(t, const ImportFromUrlScreen(initialUrl: 'https://recipes.example/waffles'));
    await tap(t, find.text('Hent oppskrift'));
    expect(find.text('Velg oppskrift fra siden'), findsOneWidget);
    await tap(t, find.text('Havrevafler'));
    expect(find.text('Gjennomgå oppskrift'), findsOneWidget);
    expect(find.text('12 vafler'), findsOneWidget);
    expect(find.text('Kontroller mengden: 2–3 dl melk'), findsOneWidget);
    await tap(t, find.text('Rediger kildemengde og alternativer'));
    await t.enterText(field('Opprinnelig mengde'), '10 store vafler');
    await tap(t, find.text('Bruk'));
    expect(calls.where((r) => r.url.path.endsWith('/confirm')), isEmpty);
    await tap(t, find.text('Lagre'));
    final post = calls.singleWhere((r) => r.url.path.endsWith('/import-url/confirm'));
    final draft = jsonDecode(post.body) as Map<String, dynamic>;
    expect(draft['title'], 'Havrevafler');
    expect(draft['metadata']['urlDetails']['yields'], ['10 store vafler']);
    expect(draft['metadata']['urlDetails']['alternatives'][0]['steps'], ['Bruk en liten form.']);
    expect(saves, isEmpty);
  });

  const urlAudit = String.fromEnvironment('QUANT_URL_AUDIT_DIRECTORY');

  testWidgets('saved URL details keep group order and stay outside the numbered method', (t) async {
    const imported = Recipe(
      id: 'url-groups',
      title: 'Pizza med saus',
      servings: 4,
      ingredients: [
        Ingredient(item: 'Tomat', amount: 100, unit: 'g', section: 'Saus'),
        Ingredient(item: '2–3 ss olje', section: 'Saus'),
        Ingredient(item: 'Mel', amount: 200, unit: 'g', section: 'Bunn'),
      ],
      steps: [RecipeStep(step: 1, instruction: 'Stek pizzaen.')],
      metadata: RecipeMetadata(importMethod: 'url', urlDetails: UrlRecipeDetails(
        yields: ['To pizzaer'],
        alternatives: [UrlRecipeMethod('Alternativ steking', ['Bruk stein.'])],
      )),
    );
    await launch(t, const RecipeDetailScreen(recipe: imported));
    expect(t.getTopLeft(find.text('Saus')).dy, lessThan(t.getTopLeft(find.text('Bunn')).dy));
    expect(find.text('2. '), findsNothing);
    await tap(t, find.text('Alternativ steking'));
    expect(find.text('Bruk stein.'), findsOneWidget);
    await tap(t, find.text('Endre porsjoner'));
    await tap(t, find.text('×2'));
    await tap(t, find.text('Vis mengder'));
    expect(find.text('200 g Tomat'), findsOneWidget);
    expect(find.text('2–3 ss olje'), findsOneWidget);
    expect(imported.servings, 4);
    expect(imported.ingredients.first.amount, 100);

    String? shared;
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') shared = call.arguments['text'] as String;
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(SystemChannels.platform, null));
    await t.tap(find.byTooltip('Oppskriftsvalg'));
    await t.pumpAndSettle();
    await tap(t, find.text('Del som tekst'));
    expect(shared, contains('200 g Tomat'));
    expect(shared, contains('2–3 ss olje'));
    expect(shared, contains('To pizzaer'));
    expect(shared, contains('Alternativ steking'));
    expect(shared!.indexOf('Saus'), lessThan(shared!.indexOf('Bunn')));
  });

  if (urlAudit.isNotEmpty) {
    for (final caseId in [1, 3, 4, 6, 7, 10, 13, 15, 16, 34, 36, 37]) {
      testWidgets('captured URL case $caseId reaches the editable Flutter preview', (t) async {
        final number = caseId.toString().padLeft(2, '0');
        final json = File('$urlAudit/$number.json').readAsBytesSync();
        final candidates = (jsonDecode(utf8.decode(json)) as List<dynamic>)
            .cast<Map<String, dynamic>>();
        urlResponse = Completer<http.Response>()..complete(http.Response.bytes(json, 200));
        await launch(t, const ImportFromUrlScreen(initialUrl: 'https://recipes.example/recipe'));
        await tap(t, find.text('Hent oppskrift'));
        if (candidates.length > 1) {
          await tap(t, find.text(candidates.last['title'] as String));
        }
        expect(find.text('Gjennomgå oppskrift'), findsOneWidget);
        expect(t.widget<TextField>(field('Tittel')).controller!.text, candidates.last['title']);
        final source = candidates.last['metadata']['urlDetails'] as Map<String, dynamic>;
        for (final label in source['yields'] as List<dynamic>) {
          expect(find.text(label as String), findsOneWidget);
        }
        expect(calls.where((r) => r.url.path.endsWith('/confirm')), isEmpty);
      });
    }
  }

  testWidgets('unreachable site offers the existing text importer as a fallback', (t) async {
    await launch(t, const ImportFromUrlScreen(initialUrl: 'https://recipes.example/soup'));
    urlResponse = Completer<http.Response>()..complete(
      http.Response('{"error":"recipe_site_blocked"}', 502),
    );
    await tap(t, find.text('Hent oppskrift'));
    expect(find.text('Nettstedet lar ikke Mise hente oppskriften automatisk.'), findsOneWidget);
    await tap(t, find.text('Importer fra tekst i stedet'));
    expect(find.byType(ImportFromTextScreen), findsOneWidget);
    expect(t.widget<TextField>(field('Kildelenke (valgfritt)')).controller!.text,
        'https://recipes.example/soup');
  });

  testWidgets('duplicate URL shows a clear error and does not open review', (t) async {
    await launch(t, const ImportFromUrlScreen(initialUrl: 'https://recipes.example/soup'));
    urlResponse = Completer<http.Response>()..complete(
      http.Response('{"error":"recipe_url_duplicate"}', 409),
    );
    await tap(t, find.text('Hent oppskrift'));
    expect(find.textContaining('finnes allerede i Mine oppskrifter'), findsOneWidget);
    expect(find.text('Gjennomgå oppskrift'), findsNothing);
    expect(find.text('Importer fra tekst i stedet'), findsNothing);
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
  test('import quota feedback reads the status, stable error code and retry header', () async {
    final client = QuantApiClient(
      baseUrl: 'https://example.test',
      tokenProvider: () async => 'session-a',
      httpClient: MockClient((_) async => http.Response(
        '{"error":"import_busy","message":"untrusted raw provider details"}',
        429, headers: {'retry-after': '3'},
      )),
    );
    final backend = QuantBackendHttp(client, tokenStore);
    await expectLater(
      backend.importRecipeFromText('Salt'),
      throwsA(isA<ApiException>().having((e) => e.message, 'message',
          'En import pågår. Vent 3 sekunder.')),
    );
  });

  testWidgets('auth expiry retains an exact draft only for its original account', (t) async {
    await launch(t, const RecipeEditScreen(recipe: recipe));
    await t.enterText(field('Tittel'), 'Mitt private utkast');
    await t.enterText(field('Mengde').first, '0,00023');
    failure = 401;
    await tap(t, find.text('Lagre'));
    expect(await tokenStore.getToken(), isNull);
    failure = 0;
    await tokenStore.setToken('session-b');
    await t.pumpWidget(const MaterialApp(key: ValueKey('other'), home: QuantHomeScreen()));
    await t.pumpAndSettle();
    expect(find.text('Fortsett på utkast'), findsNothing);
    expect(find.text('Mitt private utkast'), findsNothing);
    await tokenStore.setToken('session-a');
    await t.pumpWidget(const MaterialApp(key: ValueKey('owner'), home: QuantHomeScreen()));
    await t.pumpAndSettle();
    await tap(t, find.text('Fortsett på utkast'));
    expect(t.widget<TextField>(field('Tittel')).controller!.text, 'Mitt private utkast');
    expect(t.widget<TextField>(field('Mengde').first).controller!.text, '0,00023');
    await tap(t, find.text('Lagre'));
    expect(jsonDecode(saves.last.body)['ingredients'][0]['amount'], 0.00023);
  });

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
      expect(find.textContaining('Ingen har sendt'), findsNothing);
      failure = 0;
      await tap(t, find.textContaining('Prøv igjen'));
      await tap(t, find.text('Fra Ada'));
      failure = 500;
      await tap(t, find.widgetWithText(OutlinedButton, 'Avslå'));
      expect(find.text('Fra Ada'), findsOneWidget);
      failure = 0;
      await tap(t, find.text('Fra Ada'));
      await tap(t, find.widgetWithText(OutlinedButton, 'Avslå'));
      expect(find.textContaining('Ingen har sendt'), findsOneWidget);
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
      await capture(t, 'recipes-after');
      final favorite = find.byTooltip('Legg til favoritt');
      final pinned = find.byTooltip('Fest oppskrift');
      expect(t.getSize(favorite).height, greaterThanOrEqualTo(48));
      expect(t.getSize(pinned).width, greaterThanOrEqualTo(48));
      await tap(t, favorite);
      await tap(t, pinned);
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
      await tap(t, find.byTooltip('Oppskriftsvalg'));
      await tap(t, find.text('Lag en kopi'));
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
    await tap(t, find.text('Endre porsjoner'));
    await t.enterText(find.byType(TextField), '20');
    await tap(t, find.text('Vis mengder'));
    await capture(t, 'reading-after');
    await tap(t, find.byTooltip('Oppskriftsvalg'));
    await tap(t, find.text('Del originalen i Mise'));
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
        expect(find.text('Du er logget inn som @admin'), findsOneWidget);
        if (!change) await capture(t, 'pizza-review-after');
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
