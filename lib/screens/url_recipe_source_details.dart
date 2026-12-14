import 'package:flutter/material.dart';

import '../models/url_recipe_details.dart';

class UrlRecipeSourceDetails extends StatelessWidget {
  const UrlRecipeSourceDetails({
    super.key,
    required this.details,
    this.onEdited,
  });

  final UrlRecipeDetails details;
  final ValueChanged<UrlRecipeDetails>? onEdited;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      if (details.yields.isNotEmpty) ...[
        Text(
          'Mengde oppgitt i kilden',
          style: Theme.of(context).textTheme.titleSmall,
        ),
        for (final value in details.yields) Text(value),
      ],
      if (onEdited != null)
        TextButton(
          onPressed: () async {
            final updated = await _editSource(context);
            if (context.mounted && updated != null) onEdited!(updated);
          },
          child: const Text('Rediger kildemengde og alternativer'),
        ),
      if (onEdited != null && details.warnings.isNotEmpty)
        ExpansionTile(
          title: const Text('Kontroller før du lagrer'),
          initiallyExpanded: true,
          children: details.warnings
              .map((message) => ListTile(title: Text(message)))
              .toList(),
        ),
      if (details.notes.isNotEmpty)
        ExpansionTile(
          title: const Text('Merknader fra kilden'),
          children: details.notes
              .map((note) => ListTile(title: Text(note)))
              .toList(),
        ),
      for (final method in details.alternatives)
        ExpansionTile(
          title: Text(method.title),
          subtitle: const Text('Alternativ fremgangsmåte'),
          children: method.steps
              .map((step) => ListTile(title: Text(step)))
              .toList(),
        ),
    ],
  );

  Future<UrlRecipeDetails?> _editSource(BuildContext context) async {
    var yields = details.yields.join('\n');
    final alternatives = [
      for (final method in details.alternatives) method.steps.join('\n'),
    ];
    final form = GlobalKey<FormState>();
    List<String> lines(String text) => text
        .split('\n')
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .toList();
    return showDialog<UrlRecipeDetails>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Kildeopplysninger'),
        content: SingleChildScrollView(
          child: Form(
            key: form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  initialValue: yields,
                  decoration: const InputDecoration(
                    labelText: 'Opprinnelig mengde',
                  ),
                  maxLines: null,
                  onChanged: (value) => yields = value,
                  validator: (value) =>
                      lines(value ?? '').length > 8 ||
                          lines(value ?? '').any((line) => line.length > 500)
                      ? 'Bruk opptil åtte linjer på maks 500 tegn.'
                      : null,
                ),
                for (var i = 0; i < alternatives.length; i++)
                  TextFormField(
                    initialValue: alternatives[i],
                    decoration: InputDecoration(
                      labelText: details.alternatives[i].title,
                    ),
                    maxLines: null,
                    onChanged: (value) => alternatives[i] = value,
                    validator: (value) =>
                        lines(value ?? '').length > 40 ||
                            lines(value ?? '').any((line) => line.length > 4000)
                        ? 'Del fremgangsmåten i kortere steg.'
                        : null,
                  ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Avbryt'),
          ),
          FilledButton(
            onPressed: () {
              if (!form.currentState!.validate()) return;
              Navigator.pop(
                context,
                UrlRecipeDetails(
                  yields: lines(yields),
                  notes: details.notes,
                  warnings: details.warnings,
                  alternatives: [
                    for (var i = 0; i < alternatives.length; i++)
                      if (lines(alternatives[i]).isNotEmpty)
                        UrlRecipeMethod(
                          details.alternatives[i].title,
                          lines(alternatives[i]),
                        ),
                  ],
                ),
              );
            },
            child: const Text('Bruk'),
          ),
        ],
      ),
    );
  }
}
