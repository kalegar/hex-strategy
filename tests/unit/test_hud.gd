extends GutTest

const MAIN_SCENE: PackedScene = preload("res://src/ui/main.tscn")
const SETTINGS_PATH: String = "user://test_hud.cfg"

var _main: Node
var _bar: TurnBar
var _panel: UnitPanel
var _handover: HandoverScreen
var _camera: MapCamera
var _selection: SelectionController


func before_each() -> void:
	_main = MAIN_SCENE.instantiate()
	# Never the real preferences of whoever runs the tests.
	DirAccess.remove_absolute(SETTINGS_PATH)
	_main.set("settings_path", SETTINGS_PATH)
	_main.set("data_dir", TestRules.DIR)
	_main.set("mods_dir", "")
	add_child_autofree(_main)
	_bar = _main.get_node("Hud/TurnBar")
	_panel = _main.get_node("Hud/UnitPanel")
	_handover = _main.get_node("Hud/Handover")
	_camera = _main.get_node("MapCamera")


func test_the_game_waits_on_the_start_screen() -> void:
	var start: StartScreen = _main.get_node("Hud/Start")
	assert_true(start.visible)
	assert_null(_main.get("_session"))


func test_starting_with_names() -> void:
	var start: StartScreen = _main.get_node("Hud/Start")
	var edits: Array[Node] = start.find_children("*", "LineEdit", true, false)
	(edits[0] as LineEdit).text = "  Ada  "
	var button: Button = start.find_children("*", "Button", true, false)[0]
	button.pressed.emit()
	for node: Node in _main.get_node("Hud/Setup").find_children("*", "Button", true, false):
		if (node as Button).text == "Start game":
			(node as Button).pressed.emit()
	assert_false(start.visible)
	assert_true(_handover.visible)
	assert_eq((_bar.get_child(0) as Label).text, "Turn 1: Ada")
	var state: GameState = _main.get("_session").get("_simulation").state
	assert_eq(state.players[2].name, "Player 2")


func test_the_screen_is_covered_between_players() -> void:
	_start()
	_handover.dismiss()
	_end_turn()
	assert_true(_handover.visible)
	assert_eq(_handover.color.a, 1.0)


func test_keys_do_nothing_behind_the_hand_over_screen() -> void:
	_start()
	var title: Label = _bar.get_child(0)
	_press(KEY_SPACE)
	assert_eq(_selection.selected_id, 0)
	_press(KEY_ENTER)
	assert_false(_handover.visible, "Enter starts the turn")
	assert_eq(title.text, "Turn 1: Player 1", "and does not also end it")


func test_each_player_gets_their_own_camera_back() -> void:
	# Auto-focus would move on from a remembered spot to reach the selection.
	(_main.get("_settings") as UserSettings).set_on(UserSettings.AUTO_FOCUS, false)
	_start()
	_handover.dismiss()
	# Orders first, because going to a unit moves the camera.
	TestTurns.skip_all(_main)
	_camera.position = Vector2(111.0, 99.0)
	_camera.zoom = Vector2(2.0, 2.0)
	_bar.end_turn_pressed.emit()
	_handover.dismiss()
	assert_ne(_camera.zoom, Vector2(2.0, 2.0))
	# Orders first, because going to a unit moves the camera.
	TestTurns.skip_all(_main)
	_camera.position = Vector2(300.0, 200.0)
	_bar.end_turn_pressed.emit()
	_handover.dismiss()
	assert_eq([_camera.position, _camera.zoom], [Vector2(111.0, 99.0), Vector2(2.0, 2.0)])


func test_the_unit_panel_follows_the_selection() -> void:
	_start()
	assert_false(_panel.visible)
	var view: GameState = _main.get("_view")
	var unit: Unit = Orders.waiting_unit(view, _main.get("_viewer_id"))
	_selection.select_entity(unit.id)
	assert_true(_panel.visible)
	_panel.order_pressed.emit(Unit.Order.SKIP)
	# Skipping may have moved the focus on, so go back to look.
	_selection.select_entity(unit.id)
	var shown: Array[Node] = _panel.find_children("*", "Label", true, false)
	assert_string_contains((shown[1] as Label).text, "Skipping this turn")
	_end_turn()
	assert_false(_panel.visible, "the next player has nothing selected")


func test_a_blank_status_for_a_unit_without_orders() -> void:
	var rules: Ruleset = TestRules.load()
	var unit: Unit = Unit.create(rules.units["archer"], 1, Vector2i.ZERO)
	assert_eq(UnitPanel.describe(unit, rules.units["archer"]),
			"Moves 2/2   Health 100/100   Strength 10   Ranged 16, range 2")


func _start() -> void:
	_main.start_game()
	_selection = _main.get("_selection")


func _end_turn() -> void:
	TestTurns.press_end(_main)


func _press(code: Key) -> void:
	var event: InputEventKey = InputEventKey.new()
	event.keycode = code
	event.pressed = true
	get_viewport().push_input(event)
