extends GutTest
## The flat view draws each unit and city once, and has the engine repeat the
## drawing on a wrapping map (issue #165).

var _rules: Ruleset
var _state: GameState
var _view: MapView


func before_each() -> void:
	_rules = TestRules.load()


func test_each_unit_and_city_is_drawn_once_on_a_wrapping_map() -> void:
	await _show(true)
	assert_eq(_view.units.drawn, 2)
	assert_eq(_view.cities.drawn, 1)


func test_the_drawing_repeats_a_map_apart() -> void:
	await _show(true)
	assert_gt(_view.period(), 0.0)
	for layer: CanvasItem in [_view.units, _view.cities]:
		assert_eq(MapView.repeated_every(layer), _view.period())


func test_a_map_that_does_not_wrap_is_not_repeated() -> void:
	await _show(true)
	# The same view, then shown a map that ends at its edges.
	await _show(false, _view)
	for layer: CanvasItem in [_view.units, _view.cities]:
		assert_eq(MapView.repeated_every(layer), 0.0)
	assert_eq(_view.units.drawn, 2)


func _show(wraps: bool, view: MapView = null) -> void:
	var rows: Array[String] = []
	for row: int in 9:
		rows.append(" ".join(Array(range(60)).map(func(_i: int) -> String: return "G")))
	_state = GameState.new(7)
	_state.map = MapLoader.parse(JSON.stringify({
		"terrain": {"G": "grassland"}, "features": {}, "rows": rows, "starts": [], "wraps": wraps,
	}), _rules.terrain).map
	var player: int = _state.add_player("A").id
	CityRules.found(_state, _rules, player, Hex.from_offset(Vector2i(0, 4)))
	for column: int in [1, 30]:
		_state.add_entity(Unit.create(_rules.units["warrior"], player, Hex.from_offset(Vector2i(column, 2))))
	_view = view if view != null else add_child_autofree(MapView.new())
	_view.catalog = _rules.terrain
	_view.show_map(_state.map)
	_view.units.show_units(_state, _rules, _view.layout)
	_view.cities.show_cities(_state, _rules, _view.layout)
	await wait_process_frames(2)
