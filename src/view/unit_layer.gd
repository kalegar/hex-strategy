class_name UnitLayer
extends Node2D
## Draws units as placeholder discs: the owner's color and the unit's symbol.

const RADIUS: float = 18.0
const HULL_COLOR: Color = Color(0.55, 0.36, 0.18)
## Where units sharing a hex are drawn, in radiuses from its middle, by how many
## there are. More than this stand in a ring, drawn smaller.
const PLACES: Array = [
	[Vector2.ZERO],
	[Vector2(-0.9, 0.0), Vector2(0.9, 0.0)],
	[Vector2(-0.9, -0.45), Vector2(0.9, -0.45), Vector2(0.0, 0.85)],
]

## How far out the ring is, in radiuses, and how large the units in it are.
const RING: float = 1.35
const CROWDED_SCALE: float = 0.6

## How many units the last drawing drew, so that tests can tell.
var drawn: int = 0
## What was last given to show.
var state: GameState
var rules: Ruleset
var _layout: HexLayout
var _selected_id: int = 0
## Where on its hex each unit is drawn, and how large, by unit ID. Worked out once
## for each state shown, as it takes looking at every unit.
var _places: Dictionary[int, Vector2] = {}
var _scales: Dictionary[int, float] = {}


func show_units(game: GameState, definitions: Ruleset, layout: HexLayout) -> void:
	state = game
	rules = definitions
	_layout = layout
	MapView.repeat(self, layout.period(game.map))
	_places.clear()
	_scales.clear()
	for here: Array in stacks(game, definitions).values():
		for i: int in here.size():
			var unit: Unit = here[i]
			_places[unit.id] = places(here.size())[i]
			_scales[unit.id] = scale_for(here.size())
	queue_redraw()


func select(unit_id: int) -> void:
	_selected_id = unit_id
	queue_redraw()


func _draw() -> void:
	if state == null:
		return
	drawn = 0
	_draw_units()


func _draw_units() -> void:
	for entity: SimEntity in state.entities.values():
		var unit: Unit = entity as Unit
		if unit == null:
			continue
		drawn += 1
		var unit_type: UnitType = rules.units[unit.type_id]
		var center: Vector2 = _layout.hex_to_pixel(unit.position)
		center += place_of(unit.id) * RADIUS
		var size: float = scale_of(unit.id)
		var radius: float = RADIUS * size
		if looks_embarked(state, rules, unit):
			_draw_hull(center)
		var color: Color = owner_color(state, rules, unit.owner_id)
		if unit.moves_left <= 0:
			color = color.darkened(0.45)
		var selected: bool = unit.id == _selected_id
		draw_circle(center, radius, color)
		draw_arc(center, radius, 0.0, TAU, 32,
				MapView.SELECTION_COLOR if selected else Color.WHITE, 4.0 if selected else 1.5, true)
		if unit.health < unit_type.health:
			var bar: Rect2 = Rect2(center + Vector2(-radius, radius + 2.0), Vector2(radius * 2.0, 5.0))
			draw_rect(bar, Color.BLACK)
			bar.size.x *= float(unit.health) / unit_type.health
			draw_rect(bar, Color.LIME_GREEN)
		_draw_badge(center + Vector2(radius * 0.75, -radius * 0.75), unit)
		draw_string(ThemeDB.fallback_font, center + Vector2(-radius, 7.0 * size), unit_type.symbol,
				HORIZONTAL_ALIGNMENT_CENTER, radius * 2.0, int(20 * size))


## A boat under an embarked unit.
func _draw_hull(center: Vector2) -> void:
	var hull: PackedVector2Array = PackedVector2Array()
	for point: Vector2 in [Vector2(-1.7, 0.2), Vector2(1.7, 0.2), Vector2(1.0, 1.45), Vector2(-1.0, 1.45)]:
		hull.append(center + point * RADIUS)
	draw_colored_polygon(hull, HULL_COLOR)
	hull.append(hull[0])
	draw_polyline(hull, Color.WHITE, 1.5, true)


static func looks_embarked(game: GameState, definitions: Ruleset, unit: Unit) -> bool:
	return Embarking.is_embarked(game, definitions, unit)


## Ships come before military units, and those before civilians.
static func rank(definitions: Ruleset, unit: Unit) -> int:
	var type: UnitType = definitions.units[unit.type_id]
	return type.unit_class * 2 + (0 if type.naval else 1)


## Whether one unit comes before another sharing its hex.
static func before(definitions: Ruleset, a: Unit, b: Unit) -> bool:
	var first: int = rank(definitions, a)
	var second: int = rank(definitions, b)
	return first < second if first != second else a.id < b.id


## Where `count` units sharing a hex are drawn, in radiuses from its middle.
static func places(count: int) -> Array:
	if count <= PLACES.size():
		return PLACES[count - 1]
	var ring: Array = []
	for i: int in count:
		ring.append(Vector2(0.0, -RING).rotated(TAU * i / count))
	return ring


## How large each of `count` units sharing a hex is drawn.
static func scale_for(count: int) -> float:
	return CROWDED_SCALE if count > PLACES.size() else 1.0


## The units on a hex, in order of rank.
static func stack(game: GameState, definitions: Ruleset, hex: Vector2i) -> Array[Unit]:
	var units: Array[Unit] = []
	units.assign(game.units_at(hex))
	units.sort_custom(func(a: Unit, b: Unit) -> bool:
		return before(definitions, a, b)
	)
	return units


## The units on each hex that has any, in order of rank, found in one pass.
static func stacks(game: GameState, definitions: Ruleset) -> Dictionary[Vector2i, Array]:
	var result: Dictionary[Vector2i, Array] = {}
	for entity: SimEntity in game.entities.values():
		var unit: Unit = entity as Unit
		if unit != null:
			result.get_or_add(unit.position, []).append(unit)
	for here: Array in result.values():
		here.sort_custom(func(a: Unit, b: Unit) -> bool:
			return before(definitions, a, b)
		)
	return result


## Where on its hex a shown unit is drawn, in radiuses from the middle.
func place_of(unit_id: int) -> Vector2:
	return _places[unit_id]


## How large a shown unit is drawn.
func scale_of(unit_id: int) -> float:
	return _scales[unit_id]


## A mark for the unit's order, or for being dug in.
func _draw_badge(center: Vector2, unit: Unit) -> void:
	var text: String = badge(unit)
	if text.is_empty():
		return
	draw_circle(center, 8.0, Color.BLACK)
	draw_string(ThemeDB.fallback_font, center + Vector2(-8.0, 5.0), text,
			HORIZONTAL_ALIGNMENT_CENTER, 16.0, 13)


static func badge(unit: Unit) -> String:
	match unit.order:
		Unit.Order.SKIP:
			return "-"
		Unit.Order.SLEEP:
			return "Z"
		Unit.Order.ALERT:
			return "!"
		Unit.Order.BUILD, Unit.Order.REMOVE_ROAD:
			return "B"
	if unit.goal != null:
		return ">"
	return "F" if unit.fortified else ""


## The color a player's units and cities are drawn in.
static func owner_color(state: GameState, rules: Ruleset, player_id: int) -> Color:
	var player: PlayerState = state.players.get(player_id)
	var civilization: CivilizationType = null if player == null \
			else rules.civilizations.get(player.civilization)
	if civilization != null:
		return civilization.color
	# By seat, as in games from before there were civilizations.
	var colors: Array[Color] = rules.setup.player_colors
	return colors[(player_id - 1) % colors.size()]
