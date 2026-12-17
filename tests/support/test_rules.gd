class_name TestRules
## Fixed definitions for tests, so that tweaking the game's data does not break
## them.

const DIR: String = "res://tests/fixtures/data/"


static func load() -> Ruleset:
	return Ruleset.load_from(DIR)
