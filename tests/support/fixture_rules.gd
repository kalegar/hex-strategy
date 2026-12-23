class_name TestRules
## Fixed definitions for tests, so that tweaking the game's data does not break
## them.

const DIR: String = "res://tests/fixtures/data/"


## A copy of its own each time. Loaded resources are shared, so without that a
## test that changes a number would change it for tests that run later.
static func load() -> Ruleset:
	var rules: Ruleset = Ruleset.load_from(DIR)
	rules.combat = rules.combat.duplicate(true)
	rules.city = rules.city.duplicate(true)
	rules.economy = rules.economy.duplicate(true)
	rules.embark = rules.embark.duplicate(true)
	rules.setup = rules.setup.duplicate(true)
	rules.trade = rules.trade.duplicate(true)
	rules.ai = rules.ai.duplicate(true)
	for definitions: Dictionary in [
		rules.units, rules.buildings, rules.technologies, rules.terrain.terrains,
		rules.terrain.features, rules.terrain.improvements,
	]:
		for id: String in definitions:
			definitions[id] = definitions[id].duplicate(true)
	return rules
