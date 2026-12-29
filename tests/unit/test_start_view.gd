extends GutTest
## A new game opens close in on the player's settler (#193).

const MAIN_SCENE: PackedScene = preload("res://src/ui/main.tscn")
const SETTINGS_PATH: String = "user://test_start_view.cfg"
const SAVES_DIR: String = "user://test_start_view_saves"

var _main: Node
var _camera: MapCamera
var _handover: HandoverScreen
var _window_size: Vector2i


## Headless runs have a square window, and the amounts shown are for a wide one.
func before_all() -> void:
	_window_size = get_tree().root.size
	get_tree().root.size = Vector2i(1152, 648)


func after_all() -> void:
	get_tree().root.size = _window_size


func before_each() -> void:
	_main = MAIN_SCENE.instantiate()
	# Never the real preferences of whoever runs the tests.
	DirAccess.remove_absolute(SETTINGS_PATH)
	_main.set("settings_path", SETTINGS_PATH)
	_main.set("saves_dir", SAVES_DIR)
	_main.set("data_dir", TestRules.DIR)
	_main.set("mods_dir", "")
	add_child_autofree(_main)
	_camera = _main.get_node("MapCamera")
	_handover = _main.get_node("Hud/Handover")


func test_the_first_player_starts_close_in_on_their_settler() -> void:
	_main.start_game()
	_assert_start_view("behind the hand over screen")
	_handover.dismiss()
	_assert_start_view("on their turn")


func test_the_second_player_starts_on_their_own_settler() -> void:
	_main.start_game()
	_handover.dismiss()
	TestTurns.skip_all(_main)
	TestTurns.press_end(_main)
	_handover.dismiss()
	assert_eq(_main.get("_viewer_id"), 2)
	_assert_zoomed_out_start_view("player 2")


func test_a_game_against_the_computer_starts_on_the_settler() -> void:
	var ai_seats: Array[int] = [2]
	_main.start_game(StartScreen.DEFAULT_NAMES, ai_seats)
	_assert_start_view("against the computer")


func test_it_does_not_depend_on_auto_focus() -> void:
	(_main.get("_settings") as UserSettings).set_on(UserSettings.AUTO_FOCUS, false)
	_main.start_game()
	_handover.dismiss()
	_assert_start_view("auto-focus off")


func test_the_3d_view_shows_the_same() -> void:
	(_main.get("_settings") as UserSettings).set_on(UserSettings.VIEW_3D, true)
	_main.start_game()
	_handover.dismiss()
	var solid: MapView3D = _main.get("_map_view_3d")
	solid.refresh()
	var screen: Rect2 = Rect2(Vector2.ZERO, _camera.get_viewport_rect().size)
	for hex: Vector2i in _visible_hexes():
		assert_true(screen.has_point(solid.screen_position(hex)), "%s is on screen" % hex)
	var settler: Vector2 = solid.screen_position(_settler_hex())
	assert_almost_eq(settler.x, screen.size.x / 2.0, 1.0)
	assert_almost_eq(settler.y, screen.size.y / 2.0, 1.0)
	_assert_close_in("3D")


func test_a_later_turn_keeps_where_the_player_left_the_camera() -> void:
	(_main.get("_settings") as UserSettings).set_on(UserSettings.AUTO_FOCUS, false)
	_main.start_game()
	_handover.dismiss()
	TestTurns.skip_all(_main)
	_camera.position = Vector2(111.0, 99.0)
	_camera.zoom = Vector2(2.0, 2.0)
	TestTurns.press_end(_main)
	_handover.dismiss()
	TestTurns.skip_all(_main)
	TestTurns.press_end(_main)
	_handover.dismiss()
	assert_eq([_camera.position, _camera.zoom], [Vector2(111.0, 99.0), Vector2(2.0, 2.0)])


## Only the start of a game is framed on the settler.
func test_a_loaded_later_game_shows_the_whole_map() -> void:
	_main.start_game()
	_handover.dismiss()
	for player: int in 2:
		TestTurns.skip_all(_main)
		TestTurns.press_end(_main)
		_handover.dismiss()
	assert_eq((_main.get("_view") as GameState).turn, 2)
	_main.save_game("later")
	_main.load_game("later")
	var map_view: MapView = _main.get_node("MapView")
	assert_eq(_camera.position, map_view.bounds().get_center())


func _settler_hex() -> Vector2i:
	var view: GameState = _main.get("_view")
	return Orders.waiting_unit(view, _main.get("_viewer_id")).position


func _visible_hexes() -> Array[Vector2i]:
	var hexes: Array[Vector2i] = []
	hexes.assign(Visibility.visible_hexes(
		_main.get("_view"), _main.get("_rules"), _main.get("_viewer_id")
	).keys())
	return hexes


## About 9 or 10 tiles across and 5 or 6 down.
func _assert_close_in(context: String) -> void:
	var shown: Vector2 = _camera.get_viewport_rect().size / _camera.zoom.x
	var across: float = shown.x / (sqrt(3.0) * MapView.HEX_SIZE)
	# Rows of pointed hexes overlap, so each adds three quarters of a hex's height.
	var down: float = shown.y / (1.5 * MapView.HEX_SIZE)
	assert_between(across, 9.0, 10.0, context + ": tiles across")
	assert_between(down, 5.0, 6.05, context + ": tiles down")


func _assert_start_view(context: String) -> void:
	_assert_centered_on_all_that_is_seen(context)
	_assert_close_in(context)


## A unit a row from the settler sees too far for the usual amount, so the view
## zooms out, and no farther than it must.
func _assert_zoomed_out_start_view(context: String) -> void:
	_assert_centered_on_all_that_is_seen(context)
	var map_view: MapView = _main.get_node("MapView")
	var rows_away: float = 0.0
	for hex: Vector2i in _visible_hexes():
		var away: Vector2 = map_view.layout.hex_to_pixel(hex) - _camera.position
		rows_away = maxf(rows_away, absf(away.y))
	var shown: Vector2 = _camera.get_viewport_rect().size / _camera.zoom.x
	assert_almost_eq(shown.y / 2.0, rows_away + MapView.HEX_SIZE, 1.0,
			context + ": the farthest tile seen is at the edge")
	assert_gt(shown.y, 6.0 * 1.5 * MapView.HEX_SIZE, context + ": farther out than usual")


func _assert_centered_on_all_that_is_seen(context: String) -> void:
	var map_view: MapView = _main.get_node("MapView")
	var settler: Vector2 = map_view.layout.hex_to_pixel(_settler_hex())
	assert_almost_eq(_camera.position.x, settler.x, 1.0, context + ": centered")
	assert_almost_eq(_camera.position.y, settler.y, 1.0, context + ": centered")
	var shown: Vector2 = _camera.get_viewport_rect().size / _camera.zoom.x
	var area: Rect2 = Rect2(_camera.position - shown / 2.0, shown)
	for hex: Vector2i in _visible_hexes():
		assert_true(area.has_point(map_view.layout.hex_to_pixel(hex)),
				"%s: %s is on screen" % [context, hex])
