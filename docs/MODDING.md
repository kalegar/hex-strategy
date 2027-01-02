# Modding

A mod is a folder in `user://mods/` (on Windows, `%APPDATA%\Godot\app_userdata\<game>\mods\`), laid out like the game's `data/` folder:

```
mods/
  spears/
    units/pikeman.json
    buildings/
    projects/
    terrain/
    features/
    improvements/
    technologies/
    resources/
    personalities/
    civilizations/
    leaders/
```

Mods use JSON only. A mod can add new definitions, but not replace existing ones. Mistakes are listed on the start screen with the mod and file, and no game starts until they are fixed.

Each file is named after its `id`. Fields left out keep their defaults. The fields are those of the definition scripts in `src/sim/` (`unit_type.gd`, `building_type.gd`, `terrain_type.gd`, `feature_type.gd`, `improvement_type.gd`, `technology_type.gd`, `project_type.gd`, `resource_type.gd`, `personality_type.gd`, `civilization_type.gd`, `leader_type.gd`); the files in `data/` are examples.

```json
{"id": "pikeman", "name": "Pikeman", "symbol": "P", "cost": 18, "strength": 25}
```

Choices such as `unit_class` are written by name (`"military"`, `"civilian"`, `"trade"`), and colors as `"#6a9f4b"`.

A unit with `naval` set is a ship, which moves on terrain that has `water` set. Other units cross it embarked, unless `can_embark` is false; the numbers for that are in `rules/embark.tres`.

Terrain and features have a `height` (what stands on them hides what is behind it from anyone looking from a lower level) and an `elevation` (the level a unit standing there looks from). In a map, a tile is its terrain's letter followed by one for each feature.

A personality is a way for an AI player to behave. Its `overrides` change any of the settings in `src/sim/ai_settings.gd` but `memory_turns`, by name, and an AI seat has its leader's, or without a leader picks among all at random:

```json
{"id": "raider", "name": "Raider",
 "overrides": {"war_turn": 10, "build_order": ["monument", "walls"]}}
```

A civilization is what a player leads. It has a `color`, and `city_names` for its cities in the order founded:

```json
{"id": "gnomes", "name": "Gnomes", "color": "#10a0f0", "city_names": ["Cogwheel", "Springford"]}
```

A leader belongs to a `civilization` and has a `personality`, both by id:

```json
{"id": "brenna", "name": "Brenna", "civilization": "humans", "personality": "wary"}
```

An improvement is something workers build. It goes on any passable land with `anywhere`, and otherwise on the `terrains` listed (when the tile has no feature) and on the `features` listed. `bonuses` adds yields on some ground:

```json
{"id": "orchard", "name": "Orchard", "symbol": "Or", "turns": 3, "food": 1,
 "terrains": ["grassland"], "bonuses": {"grassland": {"gold": 1}}}
```

A resource is something a map places on a tile. Its `kind` is `"strategic"` or `"luxury"`, `food`, `production` and `gold` are added to the tile's yields, and `improvement` connects it, on any ground. With `revealed_by` it is hidden, and gives nothing, until that technology is researched. A strategic resource's tile holds `amount_min` to `amount_max` of it:

```json
{"id": "niter", "name": "Niter", "symbol": "Ni", "kind": "strategic", "production": 1,
 "improvement": "mine", "revealed_by": "writing", "amount_min": 1, "amount_max": 3}
```

A building's `culture` is what it adds each turn to its city's Culture, which grows the city's borders:

```json
{"id": "theatre", "name": "Theatre", "cost": 30, "culture": 3}
```

A building with `"only_captured": true` can be built only in a city its owner captured. A building with `"moves_capital": true` makes its city the capital, and one with `"cannot_be_bought": true` has to be produced.

A building's `faith` is what it adds each turn to its owner's Faith. Its `military_production_percent` speeds land military units, and its `city_sight` lets its owner see that much further around the city's land.

A building's `happiness` is what it adds to its owner's Happiness. One with `"ends_occupation": true` ends the unrest of a captured city, and is destroyed when the city is captured again.

A building's `supplies`, `"food"` or `"production"`, lets its city send that to another of its owner's cities by a trade route.

A project, in `projects/`, is something a city works on that is never finished. `gold_percent` and `science_percent` are the parts of the city's production that become gold and science each turn:

```json
{"id": "feast", "name": "Feast", "gold_percent": 25, "requires_technology": "calendar"}
```

A unit, building or improvement can name a technology in `requires_technology`, and then cannot be built until it is researched.

A unit or building can use up strategic resources: `"requires_resources": {"iron": 1}`.

A technology can also give bonuses in `bonuses`, each a whole number above 0: `trade_routes` (routes running at once) and `embarked_movement`. For example `"bonuses": {"trade_routes": 1}`.

A technology lists the ids of the technologies it needs first in `requires`:

```json
{"id": "alchemy", "name": "Alchemy", "cost": 90, "requires": ["writing"]}
```

A saved game that uses a mod needs that mod to load. New terrain and features only appear on maps that use them, and mods cannot add maps yet.
