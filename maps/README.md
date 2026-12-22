# Maps

A map is a JSON file.

| Key | Contents |
| --- | --- |
| `name` | Display name |
| `terrain` | Character to terrain ID (`data/terrain/`) |
| `features` | Character to feature ID (`data/features/`) |
| `rows` | One string per row, north first. Tiles are separated by spaces |
| `starts` | One `[column, row]` per player, counted from 0 |
| `resources` | Optional. A list of `{"at": [column, row], "id": "iron", "amount": 3}`, where the ID is from `data/resources/`. Without `amount`, it is rolled when the game starts. |
| `wraps` | Optional. `true` joins the east edge to the west edge. Needs at least 60 columns. |

A tile is a terrain character, optionally followed by a feature character: `G` or `Gf`.

Odd rows (the second, fourth, ...) sit half a hex to the east of even rows.

With an even number of rows, turning the map 180 degrees keeps every hex adjacency, so a map whose south half is the rotated north half is fair to two players. `wide_seas.json`, which the game is played on, and `twin_shores.json` are made this way. Their resources are in turned places too, but a luxury there may differ (Gold on one side, Silver on the other), so that players have something to trade.
