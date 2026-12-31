class_name AttackReport
## Words what a player is told about attacks on them, summing several into one
## sentence for each attacker.
##
## Each report is the data of a combat event sent to the defender.


## `names` holds the players' names, by ID. Empty if there are no reports.
static func summarize(
	reports: Array[Dictionary], rules: Ruleset, names: Dictionary[int, String]
) -> String:
	return "\n".join(lines(reports, rules, names).map(
		func(line: MessageLine) -> String: return line.text
	))


## A line for each attacker, leading to what they hit. Never to where they fired
## from.
static func lines(
	reports: Array[Dictionary], rules: Ruleset, names: Dictionary[int, String]
) -> Array[MessageLine]:
	var by_attacker: Dictionary[int, Array] = {}
	for report: Dictionary in reports:
		by_attacker.get_or_add(report["attacker"], []).append(report)
	var result: Array[MessageLine] = []
	for attacker: int in by_attacker:
		var line: MessageLine = MessageLine.new(_sentence(names[attacker], by_attacker[attacker], rules))
		for report: Dictionary in by_attacker[attacker]:
			line.add_place(MessageLine.place_of(report, null))
		result.append(line)
	return result


static func _sentence(who: String, reports: Array, rules: Ruleset) -> String:
	# What is gone, and so is not also listed as hit.
	var gone: Dictionary[int, bool] = {}
	var lost_cities: Array[String] = []
	var lost_units: Array[String] = []
	for report: Dictionary in reports:
		var hit: Dictionary = report["hit"]
		if report["captured"] and hit.has("city"):
			lost_cities.append(hit["city"])
			gone[hit["id"]] = true
		for unit: Dictionary in report["destroyed_units"] + report["captured_units"]:
			lost_units.append(rules.units[unit["unit"]].name)
			gone[unit["id"]] = true
	var lost: Array[String] = lost_cities + _counted(lost_units)
	if reports.size() == 1:
		if not lost.is_empty():
			return "%s attacked: you lost %s" % [who, _listed(lost)]
		var target: Dictionary = reports[0]["hit"]
		var named: String = target["city"] if target.has("city") \
				else "your " + rules.units[target["unit"]].name
		return "%s attacked %s (%d damage)" % [who, named, reports[0]["dealt"]]

	var hit_cities: Array[String] = []
	var hit_units: Array[String] = []
	var listed: Dictionary[int, bool] = {}
	for report: Dictionary in reports:
		var hit: Dictionary = report["hit"]
		if gone.has(hit["id"]) or listed.has(hit["id"]):
			continue
		listed[hit["id"]] = true
		if hit.has("city"):
			hit_cities.append(hit["city"])
		else:
			hit_units.append(rules.units[hit["unit"]].name)
	var still_there: Array[String] = hit_cities + _counted(hit_units)
	var text: String = "%s attacked you %d times" % [who, reports.size()]
	if lost.is_empty():
		return "%s: hit %s" % [text, _listed(still_there)]
	text += ": you lost " + _listed(lost)
	if not still_there.is_empty():
		text += ". Also hit: " + _listed(still_there)
	return text


## Each name once, in the order first met: "a Warrior", or "Warrior x2".
static func _counted(names: Array[String]) -> Array[String]:
	var counts: Dictionary[String, int] = {}
	for unit_name: String in names:
		counts[unit_name] = counts.get(unit_name, 0) + 1
	var result: Array[String] = []
	for unit_name: String in counts:
		if counts[unit_name] > 1:
			result.append("%s x%d" % [unit_name, counts[unit_name]])
		else:
			var article: String = "an" if unit_name.left(1).to_lower() in "aeiou" else "a"
			result.append("%s %s" % [article, unit_name])
	return result


## "a", "a and b" or "a, b and c".
static func _listed(items: Array[String]) -> String:
	if items.size() < 2:
		return "".join(items)
	return "%s and %s" % [", ".join(items.slice(0, -1)), items.back()]
