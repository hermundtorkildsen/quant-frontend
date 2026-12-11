import 'recipe.dart';

/// A temporary view. Always calculate from the original, never the last display.
class RecipeScale {
  const RecipeScale._(this.servings, this.factor);

  // Consecutive integers are exactly representable through this boundary
  // across Dart native and web, including before conversion to a double ratio.
  static const maxCount = 9007199254740991;
  final int? servings;
  final double factor;
  bool get changed => factor != 1;

  static RecipeScale original(Recipe recipe) =>
      RecipeScale._(recipe.servings, 1);

  static RecipeScale? tryCreate(Recipe recipe, int target) {
    final base = recipe.servings;
    if (base == null ||
        base <= 0 ||
        base > maxCount ||
        target <= 0 ||
        target > maxCount) {
      return null;
    }
    final scale = RecipeScale._(target, target / base);
    for (final row in recipe.ingredients) {
      final amount = scale.amount(row);
      if (amount != null &&
          (!amount.isFinite || (amount == 0 && row.amount != 0))) {
        return null;
      }
    }
    return scale;
  }

  double? amount(Ingredient row) =>
      row.amount == null ? null : row.amount! * factor;

  String ingredient(Ingredient row) => [
    if (amount(row) case final value?) formatQuantity(value),
    if (row.unit?.trim().isNotEmpty == true) row.unit!,
    row.item,
    if (row.notes?.trim().isNotEmpty == true) '(${row.notes})',
  ].join(' ');

  static const instructionsNotice =
      'Bruk de skalerte mengdene i ingredienslisten. Tall i oppskriftsteksten og notatene gjelder originalen.';
}

String formatQuantity(double value) {
  if (!value.isFinite) return 'Ugyldig mengde';
  if (value == 0) return '0';
  final magnitude = value.abs();
  if (magnitude < 0.000001 || magnitude >= 1e21) {
    return value.toStringAsExponential(5).replaceFirst('.', ',');
  }
  final text = magnitude >= 1
      ? value.toStringAsFixed(3)
      : value.toStringAsPrecision(6);
  return text.replaceFirst(RegExp(r'\.?0+$'), '').replaceFirst('.', ',');
}
