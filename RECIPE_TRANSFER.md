# Pizza recipe transfer v1

Pizza writes a UTF-8 JSON file using the system Save As dialog. In Quant,
choose **Importer fra fil** and select that file. Quant opens its existing
recipe editor for review. Save there to add a new recipe to your account.

```json
{
  "format": "quant.pizza-recipe",
  "version": 1,
  "transfer_id": "0123456789abcdef0123456789abcdef",
  "recipe": {
    "name": "Pizza dough",
    "ingredients": [{"name": "Flour", "amount": 600.123456, "unit": "g", "section": "Final dough"}],
    "instructions": ["Mix and knead."],
    "metadata": {"style": "Neapolitan", "method": "direct", "ball_count": 4}
  }
}
```

The transfer ID identifies the exported recipe for duplicate detection. It is
stable across exports of one Pizza recipe. Duplicating the recipe in Pizza
generates a new transfer ID. Quant generates a separate random recipe ID.
It checks for the transfer ID before preview and again before saving. These
checks suppress repeat imports in normal use. Simultaneous saves on separate
devices are not a database-enforced uniqueness guarantee.

Ingredients use nonnegative finite gram amounts. The optional section keeps
preferment and final dough separate. Instructions appear in order. Metadata
may include style, method, dough ball count and weight, baker's percentages,
preferment settings, and planned fermentation temperatures and times. A
`quantities_edited` flag indicates when the metadata describes the starting
formula. Quant accepts at most 256 KiB and validates the format and version.
