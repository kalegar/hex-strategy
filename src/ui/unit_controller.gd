class_name UnitController
extends RefCounted
## Turns clicks on the map into unit selection and move commands.

var selected_id: int = 0
## The player at the screen. Only their units can be selected.
var player_id: int = 0

var _session: GameSession
var _rules: Ruleset
var _map_view: MapView
var _state: GameState
var _search: Movement.Search


func _init(session: GameSession, rules: Ruleset, map_view: MapView) -> void:
	_session = session
	_rules = rules
	_map_view = map_view
	_map_view.hex_clicked.connect(click)
	_map_view.hex_ordered.connect(order)
	_map_view.hover_changed.connect(_preview.unbind(1))


## Takes a new view of the game, after something has changed.
## A change of player clears the selection.
func show_state(state: GameState, viewer_id: int) -> void:
	if viewer_id != player_id:
		player_id = viewer_id
		selected_id = 0
	_state = state
	_map_view.units.show_units(state, _rules, _map_view.layout)
	_select(selected_id)


## Selects a unit on the clicked hex. Clicking again moves on to the next one.
func click(hex: Variant) -> void:
	var here: Array[Unit] = []
	if hex != null:
		var coordinates: Vector2i = hex
		for unit: Unit in _state.units_at(coordinates):
			if unit.owner_id == player_id:
				here.append(unit)
	if here.is_empty():
		_select(0)
		return
	# Military first, then whichever follows the one already selected.
	here.sort_custom(func(a: Unit, b: Unit) -> bool:
		return _rules.units[a.type_id].unit_class < _rules.units[b.type_id].unit_class
	)
	var current: int = -1
	for i: int in here.size():
		if here[i].id == selected_id:
			current = i
	_select(here[(current + 1) % here.size()].id)


## Orders the selected unit to move.
func order(hex: Vector2i) -> void:
	if _search == null or not _search.destinations.has(hex):
		return
	var unit: Unit = _state.get_entity(selected_id) as Unit
	_session.submit(MoveUnitCommand.create(player_id, unit.id, hex))


func _select(unit_id: int) -> void:
	var unit: Unit = _state.get_entity(unit_id) as Unit
	selected_id = unit.id if unit != null else 0
	_search = Movement.search(_state, _rules, unit) if unit != null else null
	_map_view.units.select(selected_id)
	var reachable: Array[Vector2i] = []
	if _search != null:
		reachable = _search.destinations
		_map_view.select(unit.position)
	_map_view.show_reachable(reachable)
	_preview()


func _preview() -> void:
	var path: Array[Vector2i] = []
	if _search != null and _map_view.hovered != null:
		var hovered: Vector2i = _map_view.hovered
		path = _search.path_to(hovered)
		if not path.is_empty():
			var unit: Unit = _state.get_entity(selected_id) as Unit
			path.push_front(unit.position)
	_map_view.show_path(path)
