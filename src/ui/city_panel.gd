class_name CityPanel
extends PanelContainer
## Describes the selected city.

@onready var _label: Label = $Margin/Label


## Hides the panel if there is no city.
func show_city(state: GameState, city: City, rules: Ruleset) -> void:
	visible = city != null
	if city != null:
		_label.text = describe(state, city, rules)


static func describe(state: GameState, city: City, rules: Ruleset) -> String:
	var yields: Yields = CityRules.yields(state, rules, city)
	return "\n".join(PackedStringArray([
		city.name,
		"Population %d" % city.population,
		"Food %d (%+d a turn)" % [city.food_stored, CityRules.food_surplus(state, rules, city)],
		"Grows at %d" % CityRules.growth_cost(city.population),
		"Production %d a turn" % yields.production,
		"Gold %d a turn" % yields.gold,
		"Borders %d/%d" % [city.border_progress, CityRules.border_cost(state, city)],
		"",
		"Click a tile to lock a citizen there,",
		"and again to release it.",
	]))
