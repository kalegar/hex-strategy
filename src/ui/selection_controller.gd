class_name SelectionController
extends RefCounted
## Turns clicks on the map into selections of units and cities, and into commands.

## The selected unit or city, or 0.
var selected_id: int = 0
## The player at the screen. Only their units and cities can be selected.
var player_id: int = 0

var _session: GameSession
var _rules: Ruleset
var _map_view: MapView
var _state: GameState
var _search: Movement.Search

## Sent when the selection, or what is selected, changes.
signal selection_updated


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
	_map_view.cities.show_cities(state, _map_view.layout)
	_select(selected_id)


## Selects a unit or city on the clicked hex; clicking again moves on to the next.
## While a city is selected, clicking its other tiles locks or releases them.
func click(hex: Variant) -> void:
	var here: Array[int] = []
	if hex != null:
		var coordinates: Vector2i = hex
		var units: Array[Unit] = []
		for unit: Unit in _state.units_at(coordinates):
			if unit.owner_id == player_id:
				units.append(unit)
		# Military first, then civilian, then the city.
		units.sort_custom(func(a: Unit, b: Unit) -> bool:
			return _rules.units[a.type_id].unit_class < _rules.units[b.type_id].unit_class
		)
		for unit: Unit in units:
			here.append(unit.id)
		var city: City = _state.city_at(coordinates)
		if city != null and city.owner_id == player_id:
			here.append(city.id)
		var selected: City = selected_city()
		if here.is_empty() and selected != null and _state.city_of(coordinates) == selected.id:
			_session.submit(ToggleWorkedTileCommand.create(player_id, selected.id, coordinates))
			return
	if here.is_empty():
		_select(0)
		return
	_select(here[(here.find(selected_id) + 1) % here.size()])


func selected_city() -> City:
	return _state.get_entity(selected_id) as City


## Why the selected unit cannot found a city, or an empty string if it can.
## Null if it is not a unit that founds cities.
func founding_problem() -> Variant:
	var unit: Unit = _state.get_entity(selected_id) as Unit
	if unit == null or not _rules.units[unit.type_id].founds_cities:
		return null
	var visible: Dictionary[Vector2i, bool] = Visibility.visible_hexes(_state, _rules, player_id)
	return FoundCityCommand.check(_state, _rules, unit, visible)


func found_city() -> void:
	if founding_problem() == "":
		_session.submit(FoundCityCommand.create(player_id, selected_id))


## Orders the selected unit to move.
func order(hex: Vector2i) -> void:
	if _search == null or not _search.destinations.has(hex):
		return
	_session.submit(MoveUnitCommand.create(player_id, selected_id, hex))


func _select(id: int) -> void:
	var unit: Unit = _state.get_entity(id) as Unit
	var city: City = _state.get_entity(id) as City
	selected_id = id if unit != null or city != null else 0
	_search = Movement.search(_state, _rules, unit) if unit != null else null
	_map_view.units.select(selected_id)
	_map_view.cities.select(selected_id)
	var reachable: Array[Vector2i] = []
	if _search != null:
		reachable = _search.destinations
		_map_view.select(unit.position)
	_map_view.show_reachable(reachable)
	_preview()
	selection_updated.emit()


func _preview() -> void:
	var path: Array[Vector2i] = []
	if _search != null and _map_view.hovered != null:
		var hovered: Vector2i = _map_view.hovered
		path = _search.path_to(hovered)
		if not path.is_empty():
			var unit: Unit = _state.get_entity(selected_id) as Unit
			path.push_front(unit.position)
	_map_view.show_path(path)
