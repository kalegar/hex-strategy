extends GutTest
## The technology tree screen (issue #80).

var _rules: Ruleset
var _state: GameState
var _a: int


func before_each() -> void:
	_rules = TestRules.load()
	_rules.technologies.clear()
	_add_technology("mining", 30, [])
	_add_technology("roads", 30, [])
	_add_technology("writing", 30, [])
	_add_technology("masonry", 60, ["mining"])
	_add_technology("currency", 60, ["roads", "writing"])
	_add_technology("engineering", 120, ["masonry", "currency"])
	var rows: Array[String] = []
	for row: int in 9:
		rows.append("G G G G G G G G G G G G G G")
	var map_text: String = JSON.stringify({
		"terrain": {"G": "grassland"}, "features": {}, "rows": rows, "starts": [],
	})
	_state = GameState.new(7)
	_state.map = MapLoader.parse(map_text, _rules.terrain).map
	_a = _state.add_player("A").id
	CityRules.found(_state, _rules, _a, Hex.from_offset(Vector2i(3, 4)))


# Layout

func test_every_technology_is_right_of_what_it_requires() -> void:
	var layout: TechTreeLayout = TechTreeLayout.arrange(_rules)
	for id: String in _rules.technologies:
		assert_has(layout.cells, id)
		if not layout.cells.has(id):
			continue
		for needed: String in _rules.technologies[id].requires:
			assert_gt(layout.cells[id].x, layout.cells.get(needed, Vector2i(99, 0)).x, id)
	_assert_no_shared_cells(layout)


func test_there_is_a_line_to_each_prerequisite() -> void:
	var layout: TechTreeLayout = TechTreeLayout.arrange(_rules)
	for id: String in _rules.technologies:
		for needed: String in _rules.technologies[id].requires:
			assert_true(_joined(layout, needed, id), "%s to %s" % [needed, id])
	assert_eq(layout.links.size(), 5)


func test_a_line_that_skips_a_column_is_kept_clear_of_other_technologies() -> void:
	_add_technology("alchemy", 200, ["writing", "engineering"])
	var layout: TechTreeLayout = TechTreeLayout.arrange(_rules)
	assert_true(_joined(layout, "writing", "alchemy"))
	for link: PackedStringArray in layout.links:
		assert_eq(layout.cells[link[1]].x - layout.cells[link[0]].x, 1, str(link))
	_assert_no_shared_cells(layout)


func test_the_games_tree_is_laid_out() -> void:
	var rules: Ruleset = Ruleset.load_default()
	var layout: TechTreeLayout = TechTreeLayout.arrange(rules)
	for id: String in rules.technologies:
		assert_has(layout.cells, id)
	_assert_no_shared_cells(layout)


# What each one shows

func test_each_technology_is_in_one_of_five_states() -> void:
	_state.players[_a].researched.assign(["mining"])
	_state.players[_a].research_queue.assign(["roads", "writing"])
	var expected: Dictionary = {
		"mining": ResearchScreen.Status.RESEARCHED,
		"roads": ResearchScreen.Status.RESEARCHING,
		"writing": ResearchScreen.Status.QUEUED,
		"masonry": ResearchScreen.Status.AVAILABLE,
		"currency": ResearchScreen.Status.LOCKED,
	}
	var words: Dictionary = {
		"mining": "Researched", "roads": "Researching", "writing": "Queued 2",
		"masonry": "Available", "currency": "Locked",
	}
	for id: String in expected:
		assert_eq(ResearchScreen.status(_state, _rules, _a, id), expected[id], id)
		assert_string_contains(ResearchScreen.describe(_state, _rules, _a, id), words[id])


func test_cost_saved_progress_and_turns_left_are_shown() -> void:
	_state.players[_a].research_points["mining"] = 12
	var text: String = ResearchScreen.describe(_state, _rules, _a, "mining")
	assert_string_contains(text, "12/30")
	assert_string_contains(text, "6 turns")


func test_turns_include_what_has_to_come_first() -> void:
	# 3 science a turn.
	assert_eq(Research.turns_until(_state, _rules, _a, "mining"), 10)
	assert_eq(Research.turns_until(_state, _rules, _a, "masonry"), 30)
	_state.players[_a].research_queue.assign(["roads", "writing", "currency"])
	assert_eq(Research.turns_until(_state, _rules, _a, "writing"), 20, "after roads")
	assert_string_contains(ResearchScreen.describe(_state, _rules, _a, "writing"), "20 turns")


# The screen

func test_the_screen_places_the_tree_and_shows_the_queue_order() -> void:
	_state.players[_a].research_queue.assign(["mining", "masonry"])
	var screen: ResearchScreen = add_child_autofree(ResearchScreen.new())
	screen.open_for(_state, _rules, _a)
	await wait_process_frames(2)
	var mining: Button = _button(screen, "Mining")
	var masonry: Button = _button(screen, "Masonry")
	var engineering: Button = _button(screen, "Engineering")
	assert_lt(mining.global_position.x + mining.size.x, masonry.global_position.x)
	assert_lt(masonry.global_position.x + masonry.size.x, engineering.global_position.x)
	var labels: PackedStringArray = []
	for node: Node in screen.find_children("*", "Label", true, false):
		labels.append((node as Label).text)
	assert_string_contains("\n".join(labels), "1. Mining, 2. Masonry")


func test_technologies_do_not_overlap() -> void:
	# The game's own tree, whose entries have the most to say.
	var rules: Ruleset = Ruleset.load_default()
	_state.players[_a].research_queue.assign(["roads", "writing", "currency"])
	var screen: ResearchScreen = add_child_autofree(ResearchScreen.new())
	screen.open_for(_state, rules, _a)
	await wait_process_frames(2)
	var shown: Array[Rect2] = []
	for id: String in rules.technologies:
		var button: Button = _button(screen, rules.technologies[id].name)
		var area: Rect2 = button.get_rect()
		for other: Rect2 in shown:
			assert_false(area.intersects(other), "%s %s overlaps %s" % [id, area, other])
		shown.append(area)


func test_a_locked_technology_can_be_clicked() -> void:
	var screen: ResearchScreen = add_child_autofree(ResearchScreen.new())
	watch_signals(screen)
	screen.open_for(_state, _rules, _a)
	await wait_process_frames(1)
	var button: Button = _button(screen, "Engineering")
	assert_false(button.disabled)
	button.pressed.emit()
	assert_signal_emitted_with_parameters(screen, "research_chosen", ["engineering"])


func test_a_new_technology_appears_without_ui_code() -> void:
	_add_technology("alchemy", 90, ["writing"])
	var screen: ResearchScreen = add_child_autofree(ResearchScreen.new())
	screen.open_for(_state, _rules, _a)
	await wait_process_frames(1)
	assert_not_null(_button(screen, "Alchemy"))


# Helpers

func _add_technology(id: String, cost: int, requires: Array) -> void:
	var technology: TechnologyType = TechnologyType.new()
	technology.id = id
	technology.name = id.capitalize()
	technology.cost = cost
	technology.requires.assign(requires)
	_rules.technologies[id] = technology


## Whether lines lead from one to the other, directly or through gaps.
func _joined(layout: TechTreeLayout, from: String, to: String) -> bool:
	for link: PackedStringArray in layout.links:
		if link[0] != from:
			continue
		if link[1] == to:
			return true
		if not _rules.technologies.has(link[1]) and _joined(layout, link[1], to):
			return true
	return false


func _assert_no_shared_cells(layout: TechTreeLayout) -> void:
	var taken: Dictionary[Vector2i, String] = {}
	for key: String in layout.cells:
		assert_false(taken.has(layout.cells[key]), "%s shares a cell" % key)
		taken[layout.cells[key]] = key


func _button(node: Node, prefix: String) -> Button:
	for child: Node in node.find_children("*", "Button", true, false):
		if not child.is_queued_for_deletion() and (child as Button).text.begins_with(prefix):
			return child as Button
	return null
