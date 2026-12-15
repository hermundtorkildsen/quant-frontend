import 'package:flutter/material.dart';

import '../models/recipe.dart';
import '../models/recipe_scale.dart';

class ScaleRecipeDialog extends StatefulWidget {
  const ScaleRecipeDialog({
    super.key,
    required this.recipe,
    required this.initialServings,
  });
  final Recipe recipe;
  final int initialServings;

  @override
  State<ScaleRecipeDialog> createState() => _ScaleRecipeDialogState();
}

class _ScaleRecipeDialogState extends State<ScaleRecipeDialog> {
  late final _input = TextEditingController(
    text: widget.initialServings.toString(),
  );

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  void _setCount(int n) {
    final text = n.toString();
    setState(
      () => _input.value = TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: text.length),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final base = widget.recipe.servings!;
    final text = _input.text.trim();
    final digits = RegExp(r'^[0-9]+$').hasMatch(text);
    final count = digits ? int.tryParse(text, radix: 10) : null;
    final scale = count == null
        ? null
        : RecipeScale.tryCreate(widget.recipe, count);
    final error = !digits || count == 0
        ? 'Skriv et helt antall porsjoner større enn null.'
        : scale == null
        ? 'Antallet eller en ingrediensmengde er utenfor tallområdet.'
        : null;
    final factor = scale == null ? '' : formatQuantity(scale.factor);
    final approximate =
        scale != null &&
        double.tryParse(factor.replaceFirst(',', '.')) != scale.factor;
    void apply() {
      if (scale != null) Navigator.pop(context, scale);
    }

    return AlertDialog(
      title: const Text('Endre porsjoner'),
      scrollable: true,
      content: SizedBox(
        width: 320,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Originalen er for $base ${base == 1 ? 'porsjon' : 'porsjoner'}. Endringen gjelder bare mengdene du ser.',
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                IconButton(
                  tooltip: 'Én porsjon mindre',
                  icon: const Icon(Icons.remove),
                  onPressed:
                      count != null &&
                          count > 1 &&
                          count <= RecipeScale.maxCount
                      ? () => _setCount(count - 1)
                      : null,
                ),
                Expanded(
                  child: TextField(
                    controller: _input,
                    keyboardType: TextInputType.number,
                    textAlign: TextAlign.center,
                    decoration: const InputDecoration(
                      labelText: 'Porsjoner',
                      border: OutlineInputBorder(),
                    ),
                    onChanged: (_) => setState(() {}),
                    onSubmitted: (_) => apply(),
                  ),
                ),
                IconButton(
                  tooltip: 'Én porsjon mer',
                  icon: const Icon(Icons.add),
                  onPressed:
                      count != null &&
                          count >= 0 &&
                          count < RecipeScale.maxCount
                      ? () => _setCount(count + 1)
                      : null,
                ),
              ],
            ),
            const SizedBox(height: 10),
            Semantics(
              liveRegion: true,
              child: Text(
                error ?? "${approximate ? 'Ca. ' : ''}$factor × originalen",
                style: error == null
                    ? null
                    : TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                for (final n in [1, 2, 3])
                  ActionChip(
                    label: Text(n == 1 ? 'Original' : '×$n'),
                    onPressed: base <= RecipeScale.maxCount ~/ n
                        ? () => _setCount(base * n)
                        : null,
                  ),
              ],
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Avbryt'),
        ),
        FilledButton(
          onPressed: scale == null ? null : apply,
          child: const Text('Vis mengder'),
        ),
      ],
    );
  }
}
