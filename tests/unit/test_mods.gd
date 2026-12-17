extends GutTest
## Definitions in JSON, including ones added by mods.

const MAIN_SCENE: PackedScene = preload("res://src/ui/main.tscn")
const MODS: String = "user://test_mods/"
const PIKEMAN: Dictionary = {
	"id": "pikeman", "name": "Pikeman", "symbol": "P", "cost": 18, "strength": 25,
}


func before_each() -> void:
	_remove(MODS)


func after_all() -> void:
	_remove(MODS)


func test_no_mods_folder_is_fine() -> void:
	var rules: Ruleset = Ruleset.load_from(TestRules.DIR, MODS)
	assert_eq(rules.problems, [] as Array[String])


func test_a_mod_adds_a_unit_with_defaults_for_what_it_leaves_out() -> void:
	_write("spears/units/pikeman.json", PIKEMAN)
	var rules: Ruleset = Ruleset.load_from(TestRules.DIR, MODS)
	assert_eq(rules.problems, [] as Array[String])
	var unit: UnitType = rules.units["pikeman"]
	assert_eq([unit.name, unit.cost, unit.strength], ["Pikeman", 18, 25])
	assert_eq([unit.movement, unit.health, unit.sight], [2, 100, 2])
	assert_eq(unit.unit_class, UnitType.UnitClass.MILITARY)


func test_a_mod_adds_buildings_terrain_and_features() -> void:
	_write("more/buildings/shrine.json", {"id": "shrine", "name": "Shrine", "cost": 25, "gold": 2})
	_write("more/terrain/ash.json", {
		"id": "ash", "name": "Ash", "color": "#404040", "decoration": "peak",
		"movement_cost": 2,
	})
	_write("more/features/ruins.json", {
		"id": "ruins", "name": "Ruins", "allowed_terrain": ["ash", "grassland"],
	})
	var rules: Ruleset = Ruleset.load_from(TestRules.DIR, MODS)
	assert_eq(rules.problems, [] as Array[String])
	assert_eq(rules.buildings["shrine"].gold, 2)
	assert_eq(rules.terrain.terrains["ash"].color, Color("#404040"))
	assert_eq(rules.terrain.terrains["ash"].decoration, TerrainType.Decoration.PEAK)
	assert_eq(rules.terrain.features["ruins"].allowed_terrain, ["ash", "grassland"])


func test_the_games_own_folder_may_use_json() -> void:
	var rules: Ruleset = Ruleset.load_from("res://tests/fixtures/json_data/")
	assert_eq(rules.units["pikeman"].strength, 25)


func test_mistakes_name_the_mod_and_file() -> void:
	_write("bad/units/typo.json", PIKEMAN.merged({"id": "typo", "strenght": 3}, true))
	_write("bad/units/text.json", PIKEMAN.merged({"id": "text", "cost": "cheap"}, true))
	_write("bad/units/half.json", PIKEMAN.merged({"id": "half", "movement": 1.5}, true))
	_write("bad/units/kind.json", PIKEMAN.merged({"id": "kind", "unit_class": "navy"}, true))
	_write("bad/units/other.json", PIKEMAN)
	_write("bad/units/warrior.json", PIKEMAN.merged({"id": "warrior"}, true))
	_write_text("bad/units/broken.json", "{ not json")
	var report: String = "\n".join(Ruleset.load_from(TestRules.DIR, MODS).problems)
	for expected: String in [
		"bad/units/typo.json: there is no field 'strenght'",
		"bad/units/text.json: cost must be a whole number",
		"bad/units/half.json: movement must be a whole number",
		"bad/units/kind.json: unit_class must be one of military, civilian",
		"bad/units/other.json: the id is 'pikeman' but must match the file name",
		"bad/units/warrior.json: there is already a unit 'warrior'",
		"bad/units/broken.json: not valid JSON",
	]:
		assert_string_contains(report, expected)


func test_a_resource_file_in_a_mod_is_never_loaded() -> void:
	_write_text("sneaky/units/trap.tres", "[gd_resource type=\"Resource\" format=3]\n\n[resource]\n")
	var rules: Ruleset = Ruleset.load_from(TestRules.DIR, MODS)
	assert_false(rules.units.has("trap"))
	assert_string_contains("\n".join(rules.problems), "sneaky/units/trap.tres: mods must use JSON")


func test_a_modded_unit_can_be_built_and_saved() -> void:
	_write("spears/units/pikeman.json", PIKEMAN)
	var rules: Ruleset = Ruleset.load_from(TestRules.DIR, MODS)
	var names: Array[String] = ["A", "B"]
	rules.setup = rules.setup.duplicate()
	rules.setup.starting_units = ["pikeman"]
	var game: GameSetup.Result = GameSetup.new_local_game(rules.setup.map_path, names, 1, rules)
	var path: String = MODS + "save.json"
	assert_eq(game.session.save_game(path), "")
	assert_eq(SaveGame.read(path, rules, GameTypes.entities()).error, "")
	assert_true(rules.is_item("pikeman"))


func test_the_game_loads_mods() -> void:
	_write("spears/units/pikeman.json", PIKEMAN)
	var main: Node = MAIN_SCENE.instantiate()
	main.set("data_dir", TestRules.DIR)
	main.set("mods_dir", MODS)
	add_child_autofree(main)
	assert_true(main.get("_rules").units.has("pikeman"))


func _write(path: String, data: Dictionary) -> void:
	_write_text(path, JSON.stringify(data))


func _write_text(path: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute((MODS + path).get_base_dir())
	var file: FileAccess = FileAccess.open(MODS + path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func _remove(dir: String) -> void:
	if not DirAccess.dir_exists_absolute(dir):
		return
	for folder: String in DirAccess.get_directories_at(dir):
		_remove(dir.path_join(folder))
	for file: String in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(file))
	DirAccess.remove_absolute(dir)
