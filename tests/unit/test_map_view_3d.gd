extends GutTest
## The 3D view of the map (issue #52).

const MAIN_SCENE: PackedScene = preload("res://src/ui/main.tscn")
const SETTINGS_PATH: String = "user://test_view_3d_settings.cfg"

var _rules: Ruleset
var _state: GameState
var _simulation: Simulation
var _session: LocalSession
var _map_view: MapView
var _camera: MapCamera
var _view: MapView3D
var _controller: SelectionController
var _a: int
var _b: int


func before_each() -> void:
	_rules = TestRules.load()
	var rows: Array[String] = []
	for row: int in 7:
		rows.append("G G G G G G G G G G G G")
	var map_text: String = JSON.stringify({
		"terrain": {"G": "grassland"}, "features": {}, "rows": rows, "starts": [],
	})
	_state = GameState.new(3)
	_state.map = MapLoader.parse(map_text, _rules.terrain).map
	_a = _state.add_player("A").id
	_b = _state.add_player("B").id
	_simulation = Simulation.new(_state, GameTypes.commands(), _rules)
	DirAccess.remove_absolute(SETTINGS_PATH)


func after_all() -> void:
	DirAccess.remove_absolute(SETTINGS_PATH)


func test_hexes_lie_flat_with_north_away_from_the_camera() -> void:
	var here: Vector3 = MapView3D.hex_to_world(_at(3, 3))
	var east: Vector3 = MapView3D.hex_to_world(_at(4, 3))
	var north: Vector3 = MapView3D.hex_to_world(_at(3, 2))
	assert_eq(here.y, 0.0)
	assert_almost_eq(here.distance_to(east), sqrt(3.0), 0.001)
	assert_almost_eq(here.distance_to(north), sqrt(3.0), 0.001)
	assert_gt(east.x, here.x)
	assert_lt(north.z, here.z)


func test_the_camera_looks_down_and_north_and_follows_pan_and_zoom() -> void:
	_open()
	var camera: Camera3D = _view.camera
	var forward: Vector3 = -camera.global_basis.z
	assert_lt(forward.y, -0.5, "downward")
	assert_lt(forward.z, -0.2, "northward")
	assert_almost_eq(forward.x, 0.0, 0.001, "not turned")

	var before: Vector3 = camera.global_position
	_camera.position += Vector2(96.0, 0.0)
	_view.refresh()
	assert_almost_eq(camera.global_position.x - before.x, 2.0, 0.001, "panned two hex sizes")

	var height: float = camera.global_position.y
	_camera.zoom *= 2.0
	_view.refresh()
	assert_lt(camera.global_position.y, height, "zoomed in")


func test_clicking_a_tile_finds_its_hex() -> void:
	_open()
	for hex: Vector2i in [_at(3, 3), _at(4, 2), _at(6, 4), _at(5, 5)]:
		assert_eq(_view.hex_at(_view.screen_position(hex)), hex)
	assert_null(_view.hex_at(_view.screen_position(_at(30, 3))), "off the map")


func test_clicking_the_body_of_a_unit_finds_its_hex() -> void:
	var unit: Unit = _add("warrior", _a, _at(4, 3))
	_open()
	assert_eq(_view.hex_at(_view.screen_position(unit.position, 0.7)), unit.position)


func test_every_terrain_and_feature_combination_looks_different() -> void:
	var meshes: ViewMeshes = ViewMeshes.load_default()
	var rules: Ruleset = Ruleset.load_default()
	var seen: Array[Array] = []
	for terrain: String in rules.terrain.terrains:
		var features: Array = [""] + rules.terrain.features.keys().filter(
			func(id: String) -> bool:
				return rules.terrain.features[id].allowed_terrain.has(terrain)
		)
		for feature: String in features:
			var tile: Tile = Tile.new(terrain, feature)
			var keys: Array[String] = meshes.tile_keys(tile)
			var paths: Array = keys.map(func(key: String) -> String: return meshes.path_of(key))
			assert_does_not_have(paths, "", "%s %s" % [terrain, feature])
			assert_does_not_have(seen, paths, "%s %s" % [terrain, feature])
			seen.append(paths)


func test_the_games_things_all_have_meshes() -> void:
	var meshes: ViewMeshes = ViewMeshes.load_default()
	var rules: Ruleset = Ruleset.load_default()
	var keys: Array[String] = ["city", "unexplored"]
	for id: String in rules.units:
		keys.append("unit/" + id)
	for id: String in rules.terrain.improvements:
		keys.append("improvement/" + id)
	for key: String in keys:
		var node: Node3D = autofree(meshes.create(key))
		assert_false(ViewMeshes.is_placeholder(node), key)


func test_artists_swap_a_mesh_in_data() -> void:
	var table: MeshSettings = MeshSettings.new()
	table.meshes = {"city": ViewMeshes.load_default().path_of("unit/settler")}
	var meshes: ViewMeshes = ViewMeshes.new(table)
	var node: Node3D = autofree(meshes.create("city"))
	var expected: Node3D = autofree(ViewMeshes.load_default().create("unit/settler"))
	assert_eq(node.scene_file_path, expected.scene_file_path)


func test_a_missing_mesh_shows_a_placeholder() -> void:
	var table: MeshSettings = MeshSettings.new()
	table.meshes = {"city": "res://art/nothing_here.tscn", "unexplored": "user://mod.tscn"}
	var meshes: ViewMeshes = ViewMeshes.new(table)
	for key: String in ["city", "unexplored", "unit/pikeman"]:
		var node: Node3D = autofree(meshes.create(key))
		assert_true(ViewMeshes.is_placeholder(node), key)


func test_units_cities_and_improvements_are_stacked_on_the_tiles() -> void:
	var city: City = CityRules.found(_state, _rules, _a, _at(3, 3))
	_state.map.get_tile(_at(4, 3)).improvement_id = "farm"
	_state.map.get_tile(_at(4, 3)).features = ["forest"]
	var unit: Unit = _add("warrior", _a, _at(4, 3))
	_open()
	var tile: Node3D = _view.tile_node(_at(4, 3))
	for layer: String in ["Base", "Feature", "Improvement"]:
		assert_not_null(tile.get_node_or_null(layer), layer)
	assert_not_null(_view.tile_node(city.position).get_node_or_null("Road"))
	assert_almost_eq(_view.city_node(city.id).position, MapView3D.hex_to_world(city.position),
			Vector3.ONE * 0.001)
	assert_not_null(_view.unit_node(unit.id))


func test_hills_are_raised_with_everything_on_them() -> void:
	_state.map.get_tile(_at(4, 3)).features = ["forest", "hills"]
	var unit: Unit = _add("warrior", _a, _at(4, 3))
	_add("warrior", _a, _at(3, 3))
	_open()
	var height: float = _view.tile_node(unit.position).position.y
	assert_gt(height, 0.0)
	assert_eq(_view.tile_node(_at(3, 3)).position.y, 0.0)
	assert_eq(_view.unit_node(unit.id).position.y, height)
	assert_not_null(_view.tile_node(unit.position).get_node_or_null("Feature"))
	assert_not_null(_view.tile_node(unit.position).get_node_or_null("Feature2"))
	assert_eq(_view.hex_at(_view.screen_position(unit.position)), unit.position)


func test_military_and_civilian_units_on_a_city_can_be_told_apart() -> void:
	var city: City = CityRules.found(_state, _rules, _a, _at(3, 3))
	var guard: Unit = _add("warrior", _a, city.position)
	var settler: Unit = _add("settler", _a, city.position)
	_open()
	var one: Node3D = _view.unit_node(guard.id)
	var other: Node3D = _view.unit_node(settler.id)
	assert_gt(one.position.distance_to(other.position), 0.6)
	assert_ne(one.get_node("Model").scene_file_path, other.get_node("Model").scene_file_path)
	for unit: Unit in [guard, settler]:
		assert_eq(_view.hex_at(_view.screen_position(city.position)), city.position)
		assert_ne(_view.overlay.unit_text(unit.id), "")


func test_units_and_cities_show_their_owners_color() -> void:
	var city: City = CityRules.found(_state, _rules, _a, _at(3, 3))
	var mine: Unit = _add("warrior", _a, _at(4, 3))
	var theirs: Unit = _add("warrior", _b, _at(5, 3))
	_open()
	for pair: Array in [[_view.city_node(city.id), _a], [_view.unit_node(mine.id), _a],
			[_view.unit_node(theirs.id), _b]]:
		var disc: MeshInstance3D = pair[0].get_node("Owner")
		assert_eq(
			(disc.material_override as StandardMaterial3D).albedo_color,
			UnitLayer.owner_color(_state, _rules, pair[1])
		)


func test_fog_hides_what_the_player_cannot_know() -> void:
	var watcher: Unit = _add("warrior", _a, _at(2, 3))
	var city: City = CityRules.found(_state, _rules, _b, _at(4, 3))
	var hidden: Unit = _add("warrior", _b, _at(10, 3))
	_reveal()
	watcher.position = _at(1, 0)
	_reveal()
	_state.map.get_tile(_at(10, 3)).features = ["forest"]
	_open()

	assert_null(_view.unit_node(hidden.id), "out of sight")
	assert_null(_view.tile_node(_at(10, 3)).get_node_or_null("Feature"), "unexplored")
	assert_not_null(_view.city_node(city.id), "remembered")
	assert_true(MapView3D.is_fogged(_view.city_node(city.id)))
	assert_true(MapView3D.is_fogged(_view.tile_node(city.position)))
	assert_false(MapView3D.is_fogged(_view.tile_node(watcher.position)))
	assert_gt(_view.border_count(), 0)


func test_selection_highlights_and_paths_are_shown() -> void:
	var unit: Unit = _add("warrior", _a, _at(3, 3))
	_state.diplomacy.declare_war(_a, _b)
	_add("warrior", _b, _at(4, 3))
	_open()
	_view.left_click(_view.screen_position(unit.position))
	_view.refresh()
	assert_eq(_controller.selected_id, unit.id)
	assert_gt(_view.highlight_count("reachable"), 0)
	assert_eq(_view.highlight_count("target"), 1)
	assert_eq(_view.highlight_count("selected"), 1)

	# A move is only previewed while the button is held.
	_map_view.press_order(Vector2.ZERO)
	_view.hover(_view.screen_position(_at(3, 1)))
	_view.refresh()
	assert_eq(_view.highlight_count("hover"), 1)
	assert_gt(_view.highlight_count("path"), 0)

	_view.hover(_view.screen_position(_at(8, 3)))
	_view.refresh()
	assert_ne(_view.overlay.turns_text(), "")


func test_right_clicking_orders_a_move_and_shows_the_queue() -> void:
	var unit: Unit = _add("warrior", _a, _at(3, 3))
	_open()
	_view.left_click(_view.screen_position(unit.position))
	_view.right_click(_view.screen_position(_at(4, 3)))
	assert_eq(unit.position, _at(4, 3))

	_view.right_click(_view.screen_position(_at(9, 3)))
	_view.refresh()
	assert_eq(unit.goal, _at(9, 3))
	assert_gt(_view.highlight_count("queued"), 0)


func test_city_labels_are_shown_and_open_the_city() -> void:
	var city: City = CityRules.found(_state, _rules, _a, _at(5, 3))
	_open()
	assert_string_contains(_view.overlay.city_text(city.id), city.name)
	_view.left_click(_view.overlay.city_label_rect(city.id).get_center())
	assert_eq(_controller.selected_id, city.id)


func test_the_setting_switches_views_and_is_remembered() -> void:
	var main: Node = MAIN_SCENE.instantiate()
	main.set("data_dir", TestRules.DIR)
	main.set("mods_dir", "")
	main.set("settings_path", SETTINGS_PATH)
	add_child_autofree(main)
	main.start_game()
	var flat: MapView = main.get_node("MapView")
	var solid: MapView3D = main.get_node("MapView3D")
	assert_true(flat.visible, "2D by default")
	assert_false(solid.visible)

	(main.get_node("Hud/SettingsButton") as Button).pressed.emit()
	var menu: SettingsMenu = main.get_node("Hud/Settings")
	var toggle: CheckButton = menu.find_children("*", "CheckButton", true, false)[1]
	toggle.button_pressed = true

	assert_false(flat.visible)
	assert_true(solid.visible)
	assert_true(solid.camera.current)
	assert_true(UserSettings.new(SETTINGS_PATH).is_on(UserSettings.VIEW_3D))


## Builds both views of the state as player A sees it.
func _open() -> void:
	_reveal()
	_map_view = add_child_autofree(MapView.new())
	_camera = add_child_autofree(MapCamera.new())
	_session = LocalSession.new(_simulation, GameTypes.entities())
	_controller = SelectionController.new(_session, _rules, _map_view)
	var game: GameState = _session.get_view(_a)
	_map_view.show_map(game.map)
	_map_view.update_map(game.map, Visibility.visible_hexes(game, _rules, _a))
	_controller.show_state(game, _a)
	_session.events_received.connect(
		func(player: int, _events: Array[GameEvent]) -> void:
			if player == _a:
				_controller.show_state(_session.get_view(_a), _a)
	)
	_camera.position = _map_view.layout.hex_to_pixel(_at(4, 3))
	_camera.zoom = Vector2.ONE
	_view = add_child_autofree(MapView3D.new())
	_view.follow(_map_view, _camera)
	_view.set_active(true)
	_view.refresh()


func _add(type_id: String, owner: int, hex: Vector2i) -> Unit:
	var unit: Unit = Unit.create(_rules.units[type_id], owner, hex)
	_state.add_entity(unit)
	return unit


func _reveal() -> void:
	for player: int in _state.players:
		Visibility.reveal(_state, _rules, player)


func _at(column: int, row: int) -> Vector2i:
	return Hex.from_offset(Vector2i(column, row))


func test_city_labels_carry_the_production_line_for_own_cities_only() -> void:
	var city: City = CityRules.found(_state, _rules, _a, _at(5, 3))
	city.queue.assign(["warrior"])
	var other: City = CityRules.found(_state, _rules, _b, _at(7, 3))
	other.queue.assign(["warrior"])
	_open()
	assert_string_contains(_view.overlay.city_text(city.id), _rules.item_name("warrior"))
	var box: Rect2 = _view.overlay.city_label_rect(city.id)
	assert_eq(_view.overlay.city_at(box.position + Vector2(box.size.x / 2.0, box.size.y - 3.0)), city.id)
	assert_false(_view.overlay.city_text(other.id).contains(_rules.item_name("warrior")))
