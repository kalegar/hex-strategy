class_name Ruleset
extends RefCounted
## The game's definitions and numbers, shared by every player. Not part of the
## saved state.

const DIR: String = "res://data/"
## Each folder in here is one mod, laid out like the data folder.
const MODS_DIR: String = "user://mods/"
## AI settings that are read for every player alike, so no personality may set
## them.
const SHARED_AI: Array[String] = ["memory_turns"]

var terrain: TerrainCatalog = TerrainCatalog.new()
## Unit, building and project IDs are all different, so an ID names one thing to
## build.
var units: Dictionary[String, UnitType] = {}
var buildings: Dictionary[String, BuildingType] = {}
var projects: Dictionary[String, ProjectType] = {}
var technologies: Dictionary[String, TechnologyType] = {}
var combat: CombatSettings = CombatSettings.new()
var city: CitySettings = CitySettings.new()
var economy: EconomySettings = EconomySettings.new()
var embark: EmbarkSettings = EmbarkSettings.new()
var trade: TradeSettings = TradeSettings.new()
var setup: SetupSettings = SetupSettings.new()
var ai: AiSettings = AiSettings.new()
## The ways AI players differ, by ID.
var personalities: Dictionary[String, PersonalityType] = {}
## The peoples players can lead, by ID. A game without any leaves players without.
var civilizations: Dictionary[String, CivilizationType] = {}
## Who leads them, by ID.
var leaders: Dictionary[String, LeaderType] = {}
## What is wrong with the files that were loaded. A game needs this to be empty.
var problems: Array[String] = []


static func load_default() -> Ruleset:
	return load_from(DIR)


## Loads every definition. The data folder must be one of the game's own, because
## a resource from anywhere else could run code. Mods are limited to JSON.
static func load_from(dir: String, mods_dir: String = "") -> Ruleset:
	var rules: Ruleset = Ruleset.new()
	var found: Array[String] = rules.problems
	rules.terrain = TerrainCatalog.load_from(dir, found, mods_dir)
	var units_found: Dictionary[String, Resource] = Definitions.gather(
		dir, mods_dir, "units", UnitType, "unit", found
	)
	for label: String in units_found:
		var unit: UnitType = units_found[label] as UnitType
		_require(unit.cost > 0, label + ": cost must be more than 0", found)
		_require(unit.movement > 0, label + ": movement must be more than 0", found)
		_require(unit.health > 0, label + ": health must be more than 0", found)
		_require(not unit.name.is_empty(), label + ": the name is missing", found)
		rules.units[label.get_file().get_basename()] = unit
	var buildings_found: Dictionary[String, Resource] = Definitions.gather(
		dir, mods_dir, "buildings", BuildingType, "building", found
	)
	for label: String in buildings_found:
		var building: BuildingType = buildings_found[label] as BuildingType
		var id: String = label.get_file().get_basename()
		_require(building.cost > 0, label + ": cost must be more than 0", found)
		_require(not building.name.is_empty(), label + ": the name is missing", found)
		_require(not rules.units.has(id), label + ": a unit already has this id", found)
		_require(
			building.supplies in ["", "food", "production"],
			label + ": supplies must be food or production", found
		)
		rules.buildings[id] = building
	var projects_found: Dictionary[String, Resource] = Definitions.gather(
		dir, mods_dir, "projects", ProjectType, "project", found
	)
	for label: String in projects_found:
		var project: ProjectType = projects_found[label] as ProjectType
		var id: String = label.get_file().get_basename()
		_require(not project.name.is_empty(), label + ": the name is missing", found)
		_require(
			project.gold_percent >= 0 and project.science_percent >= 0,
			label + ": a percent cannot be negative", found
		)
		_require(
			not rules.units.has(id) and not rules.buildings.has(id),
			label + ": a unit or building already has this id", found
		)
		rules.projects[id] = project
	var technologies_found: Dictionary[String, Resource] = Definitions.gather(
		dir, mods_dir, "technologies", TechnologyType, "technology", found
	)
	for label: String in technologies_found:
		var technology: TechnologyType = technologies_found[label] as TechnologyType
		rules.technologies[label.get_file().get_basename()] = technology
	rules.combat = _load_settings(dir + "rules/combat.tres", rules.combat, found) as CombatSettings
	rules.city = _load_settings(dir + "rules/city.tres", rules.city, found) as CitySettings
	rules.economy = _load_settings(
		dir + "rules/economy.tres", rules.economy, found
	) as EconomySettings
	rules.embark = _load_settings(
		dir + "rules/embark.tres", rules.embark, found
	) as EmbarkSettings
	rules.trade = _load_settings(
		dir + "rules/trade.tres", rules.trade, found
	) as TradeSettings
	rules.setup = _load_settings(dir + "rules/setup.tres", rules.setup, found) as SetupSettings
	rules.ai = _load_settings(dir + "rules/ai.tres", rules.ai, found) as AiSettings
	rules._load_personalities(dir, mods_dir, found)
	rules._load_civilizations(dir, mods_dir, found)
	rules._load_leaders(dir, mods_dir, found)
	found.append_array(rules.check())
	return rules


## What is wrong with the numbers, or with what they refer to.
func check() -> Array[String]:
	var found: Array[String] = []
	_require(combat.base_damage > 0.0, "combat.tres: base_damage must be more than 0", found)
	_require(combat.strength_scale > 0.0, "combat.tres: strength_scale must be more than 0", found)
	_require(
		combat.min_factor > 0.0 and combat.max_factor >= combat.min_factor,
		"combat.tres: the factors must be more than 0 and in order", found
	)
	_require(combat.city_health > 0, "combat.tres: city_health must be more than 0", found)
	for field: String in [
		"min_distance", "max_radius", "food_per_citizen", "growth_cost_base",
		"border_cost_base", "max_queue", "resistance_citizens_per_turn",
	]:
		var value: int = city.get(field)
		_require(value > 0, "city.tres: %s must be more than 0" % field, found)
	for field: String in [
		"happiness_per_luxury", "happiness_per_citizen", "happiness_per_city", "happiness_unpaid",
		"happiness_per_captured", "resistance_base_turns",
		"happy_culture", "very_unhappy_production_penalty",
	]:
		var points: int = city.get(field)
		_require(points >= 0, "city.tres: %s cannot be negative" % field, found)
	_require(
		city.happy_growth_percent > 0 and city.unhappy_growth_percent > 0,
		"city.tres: the growth percents must be more than 0", found
	)
	_require(
		city.very_unhappy_production_penalty < 100,
		"city.tres: very_unhappy_production_penalty must be under 100", found
	)
	var city_road: ImprovementType = terrain.improvements.get(city.road)
	_require(city_road != null and city_road.road, "city.tres: there is no road '%s'" % city.road, found)
	_require(economy.free_military_units >= 0, "economy.tres: free_military_units cannot be negative", found)
	_require(economy.military_upkeep >= 0, "economy.tres: military_upkeep cannot be negative", found)
	_require(economy.building_price_multiple > 0, "economy.tres: building_price_multiple must be more than 0", found)
	for field: String in [
		"unpaid_damage_penalty", "unpaid_damage_penalty_max", "unpaid_production_grace",
		"unpaid_production_penalty", "unpaid_production_penalty_max",
	]:
		var amount: int = economy.get(field)
		_require(amount >= 0, "economy.tres: %s cannot be negative" % field, found)
	_require(economy.unpaid_damage_penalty_max < 100, "economy.tres: unpaid_damage_penalty_max must be under 100", found)
	_require(economy.unpaid_production_penalty_max < 100, "economy.tres: unpaid_production_penalty_max must be under 100", found)
	for id: String in buildings:
		var needed: String = buildings[id].requires
		if needed.is_empty():
			continue
		if not buildings.has(needed):
			found.append("%s: requires '%s', which is not a building" % [id, needed])
			continue
		# Following the chain of requirements must come to an end.
		var chain: Dictionary[String, bool] = {id: true}
		while not needed.is_empty() and buildings.has(needed):
			if chain.has(needed):
				found.append("%s: its requirements lead back to '%s'" % [id, needed])
				break
			chain[needed] = true
			needed = buildings[needed].requires
	_require(city.science >= 0, "city.tres: science cannot be negative", found)
	_check_technologies(found)
	_check_resources(found)
	_check_requirements(found)
	for definitions: Dictionary in [units, buildings, projects, terrain.improvements]:
		for id: String in definitions:
			var needed: String = definitions[id].get("requires_technology")
			_require(
				needed.is_empty() or technologies.has(needed),
				"%s: requires_technology '%s' is not a technology" % [id, needed], found
			)
	_require(
		embark.requires_technology.is_empty() or technologies.has(embark.requires_technology),
		"embark.tres: requires_technology '%s' is not a technology" % embark.requires_technology, found
	)
	_require(
		embark.movement > 0 and embark.strength > 0,
		"embark.tres: movement and strength must be more than 0", found
	)
	_require(trade.duration > 0, "trade.tres: duration must be more than 0", found)
	_require(trade.route_turns > 0, "trade.tres: route_turns must be more than 0", found)
	_require(
		trade.route_base_gold >= 0 and trade.route_yield_percent >= 0,
		"trade.tres: route gold cannot be negative", found
	)
	_require(
		city.stale_after_turns >= 0 and city.stale_loss >= 0,
		"city.tres: stale_after_turns and stale_loss cannot be negative", found
	)
	_require(trade.base_route_limit >= 0, "trade.tres: base_route_limit cannot be negative", found)
	_require(not setup.starting_units.is_empty(), "setup.tres: there are no starting units", found)
	for id: String in setup.starting_units:
		_require(units.has(id), "setup.tres: there is no unit '%s'" % id, found)
	_require(
		FileAccess.file_exists(setup.map_path),
		"setup.tres: there is no map at '%s'" % setup.map_path, found
	)
	_require(not setup.player_colors.is_empty(), "setup.tres: there are no player colors", found)
	_check_ai(ai, "ai.tres", found)
	return found


## The rules as an AI with this personality judges by them: the same, but for the
## numbers it changes. These rules, for no personality or an unknown one.
func for_personality(id: String) -> Ruleset:
	var personality: PersonalityType = personalities.get(id)
	if personality == null or personality.overrides.is_empty():
		return self
	var copy: Ruleset = Ruleset.new()
	for property: Dictionary in get_property_list():
		if property["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE:
			var field: String = property["name"]
			copy.set(field, get(field))
	copy.ai = ai.duplicate()
	for field: String in personality.overrides:
		_override(copy.ai, field, personality.overrides[field])
	return copy


func _load_personalities(dir: String, mods_dir: String, found: Array[String]) -> void:
	var gathered: Dictionary[String, Resource] = Definitions.gather(
		dir, mods_dir, "personalities", PersonalityType, "personality", found
	)
	for label: String in gathered:
		var personality: PersonalityType = gathered[label] as PersonalityType
		_require(not personality.name.is_empty(), label + ": the name is missing", found)
		var changed: AiSettings = ai.duplicate()
		for field: Variant in personality.overrides:
			var problem: String = _override(changed, str(field), personality.overrides[field])
			_require(problem.is_empty(), "%s: %s %s" % [label, field, problem], found)
		_check_ai(changed, label, found)
		personalities[label.get_file().get_basename()] = personality


func _load_civilizations(dir: String, mods_dir: String, found: Array[String]) -> void:
	var gathered: Dictionary[String, Resource] = Definitions.gather(
		dir, mods_dir, "civilizations", CivilizationType, "civilization", found
	)
	for label: String in gathered:
		var civilization: CivilizationType = gathered[label] as CivilizationType
		_require(not civilization.name.is_empty(), label + ": the name is missing", found)
		_require(
			civilization.city_names.all(
				func(city: String) -> bool: return not city.strip_edges().is_empty()
			),
			label + ": a city name is blank", found
		)
		civilizations[label.get_file().get_basename()] = civilization


## Needs the civilizations and personalities loaded first.
func _load_leaders(dir: String, mods_dir: String, found: Array[String]) -> void:
	var gathered: Dictionary[String, Resource] = Definitions.gather(
		dir, mods_dir, "leaders", LeaderType, "leader", found
	)
	for label: String in gathered:
		var leader: LeaderType = gathered[label] as LeaderType
		_require(not leader.name.is_empty(), label + ": the name is missing", found)
		_require(
			civilizations.has(leader.civilization),
			"%s: there is no civilization '%s'" % [label, leader.civilization], found
		)
		_require(
			personalities.has(leader.personality),
			"%s: there is no personality '%s'" % [label, leader.personality], found
		)
		leaders[label.get_file().get_basename()] = leader


## The IDs of those who lead a civilization, in order.
func leaders_of(civilization: String) -> Array[String]:
	var found: Array[String] = []
	for id: String in leaders:
		if leaders[id].civilization == civilization:
			found.append(id)
	found.sort()
	return found


## Sets one AI setting from plain data. Returns why the value will not do, or an
## empty string.
static func _override(settings: AiSettings, field: String, value: Variant) -> String:
	if SHARED_AI.has(field):
		return "cannot differ between personalities"
	match typeof(settings.get(field)):
		TYPE_BOOL:
			if typeof(value) != TYPE_BOOL:
				return "must be true or false"
			settings.set(field, value)
		TYPE_INT:
			var number: Variant = PlainData.to_int_or_null(value)
			if number == null:
				return "must be a whole number"
			settings.set(field, number)
		TYPE_STRING:
			if typeof(value) != TYPE_STRING:
				return "must be text"
			settings.set(field, value)
		TYPE_ARRAY:
			if typeof(value) != TYPE_ARRAY or not (value as Array).all(
					func(item: Variant) -> bool: return typeof(item) == TYPE_STRING):
				return "must be a list of text"
			var list: Array[String] = []
			list.assign(value)
			settings.set(field, list)
		_:
			return "is not an AI setting"
	return ""


## The IDs the AI is told to prefer are not checked, so that a mod may leave some
## of the game's definitions out.
static func _check_ai(settings: AiSettings, label: String, found: Array[String]) -> void:
	for field: String in [
		"hexes_per_city", "min_cities", "settle_radius", "first_city_radius", "peace_offer_interval",
		"deal_offer_interval", "deal_receive_turns",
	]:
		var value: int = settings.get(field)
		_require(value > 0, "%s: %s must be more than 0" % [label, field], found)
	_require(
		settings.max_cities >= settings.min_cities, label + ": max_cities cannot be under min_cities",
		found
	)
	_require(
		settings.return_health >= settings.retreat_health,
		label + ": return_health cannot be under retreat_health", found
	)
	for field: String in [
		"max_settlers", "explorers", "defenders_per_city", "spare_military", "site_food_weight",
		"site_production_weight", "site_gold_weight", "site_coast_bonus", "site_distance_penalty",
		"site_good_enough_percent", "site_unseen_value", "threat_radius", "war_soldiers",
		"settler_danger", "attack_trade_percent", "memory_turns",
		"war_turn", "war_strength_percent", "war_min_soldiers", "muster_soldiers", "muster_radius",
		"siege_soldiers", "war_ranged", "retreat_health", "forts_per_city", "fort_enemy_range",
		"worker_fort_value", "work_need_percent", "buy_gold_reserve", "buy_reserve_turns",
		"buy_skip_turns",
		"peace_outmatched_percent", "peace_price_percent", "peace_resource_value",
		"peace_luxury_value", "peace_borders_value", "city_value_per_citizen",
		"city_value_strategic", "city_value_luxury", "city_value_building_percent",
		"city_value_upkeep_turns",
		"war_score_price_percent", "war_score_give_in",
		"war_weariness_give_in", "war_price_fade_turns",
		"workers_per_city", "max_workers", "worker_strategic_value", "worker_luxury_value",
		"worker_yield_value", "worker_worked_bonus", "worker_road_value",
		"worker_distance_penalty", "worker_caution_turns",
		"deal_resource_wanted", "deal_spare_luxury_percent", "plunder_danger",
	]:
		var amount: int = settings.get(field)
		_require(amount >= 0, "%s: %s cannot be negative" % [label, field], found)


func _check_technologies(found: Array[String]) -> void:
	for id: String in technologies:
		var technology: TechnologyType = technologies[id]
		_require(technology.cost > 0, id + ": cost must be more than 0", found)
		_require(not technology.name.is_empty(), id + ": the name is missing", found)
		for kind: Variant in technology.bonuses:
			var amount: Variant = technology.bonuses[kind]
			_require(
				Research.BONUS_NAMES.has(kind) and typeof(amount) in [TYPE_INT, TYPE_FLOAT]
						and amount > 0 and amount == int(amount),
				"%s: the bonus '%s' must be a known kind, with a whole number above 0" % [id, kind],
				found
			)
		# Everything it rests on, however far down, must exist and not be itself.
		var seen: Dictionary[String, bool] = {}
		var unchecked: Array[String] = technology.requires.duplicate()
		while not unchecked.is_empty():
			var needed: String = unchecked.pop_back()
			if needed == id:
				found.append("%s: its requirements lead back to itself" % id)
				break
			if seen.has(needed):
				continue
			seen[needed] = true
			if technologies.has(needed):
				unchecked.append_array(technologies[needed].requires)
		for needed: String in technology.requires:
			_require(
				technologies.has(needed),
				"%s: requires '%s', which is not a technology" % [id, needed], found
			)


func _check_resources(found: Array[String]) -> void:
	for id: String in terrain.resources:
		var resource: ResourceType = terrain.resources[id]
		_require(not resource.name.is_empty(), id + ": the name is missing", found)
		var improvement: ImprovementType = terrain.improvements.get(resource.improvement)
		_require(
			improvement != null and not improvement.road,
			"%s: there is no improvement '%s'" % [id, resource.improvement], found
		)
		_require(
			resource.revealed_by.is_empty() or technologies.has(resource.revealed_by),
			"%s: revealed_by '%s' is not a technology" % [id, resource.revealed_by], found
		)
		_require(
			resource.kind != ResourceType.Kind.STRATEGIC
					or (resource.amount_min > 0 and resource.amount_max >= resource.amount_min),
			id + ": the amounts must be more than 0 and in order", found
		)


## What units and buildings use up must be strategic resources.
func _check_requirements(found: Array[String]) -> void:
	for definitions: Dictionary in [units, buildings]:
		for id: String in definitions:
			var needs: Dictionary = definitions[id].get("requires_resources")
			for resource: Variant in needs:
				var type: ResourceType = terrain.resources.get(resource)
				var amount: Variant = needs[resource]
				_require(
					type != null and type.kind == ResourceType.Kind.STRATEGIC
							and typeof(amount) in [TYPE_INT, TYPE_FLOAT]
							and amount > 0 and amount == int(amount),
					"%s: requires_resources '%s' must be a strategic resource, with a whole number above 0"
							% [id, resource],
					found
				)


## Whether cities can build this unit or building ID.
func is_item(id: String) -> bool:
	return units.has(id) or buildings.has(id) or projects.has(id)


func item_name(id: String) -> String:
	if projects.has(id):
		return projects[id].name
	return units[id].name if units.has(id) else buildings[id].name


## Production needed to build a unit or building. 0 for a project, which is never
## finished.
func item_cost(id: String) -> int:
	if projects.has(id):
		return 0
	return units[id].cost if units.has(id) else buildings[id].cost


static func _require(met: bool, problem: String, found: Array[String]) -> void:
	if not met:
		found.append(problem)


## The settings in a file, or the defaults if it cannot be used.
static func _load_settings(path: String, defaults: Resource, found: Array[String]) -> Resource:
	var settings: Resource = load(path) if ResourceLoader.exists(path) else null
	if settings == null or settings.get_script() != defaults.get_script():
		found.append("%s: missing or not a settings file" % path.get_file())
		return defaults
	return settings
