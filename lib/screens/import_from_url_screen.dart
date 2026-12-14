import 'package:flutter/material.dart';

import 'import_from_text_screen.dart';

export '../models/recipe_source_url.dart';

/// Recipe URLs are source references. The app never opens or fetches them itself.
class ImportFromUrlScreen extends StatelessWidget {
  const ImportFromUrlScreen({
    super.key,
    required this.initialUrl,
    this.embedded = false,
  });

  final String initialUrl;
  final bool embedded;

  @override
  Widget build(BuildContext context) => ImportFromTextScreen(
        embedded: embedded,
        initialSourceUrl: initialUrl,
        webRecipe: true,
      );
}
