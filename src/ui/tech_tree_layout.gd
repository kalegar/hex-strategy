class_name TechTreeLayout
extends RefCounted
## Where each technology goes in the tree, worked out from what it requires.
##
## A technology's column is one past the furthest of its requirements, and its row
## is as near to theirs as is free.

## Cells as (column, row), by technology ID. A key that is not a technology is a
## gap kept free for a line passing through a column.
var cells: Dictionary[String, Vector2i] = {}
## Lines to draw, each from one key of cells to another in the next column.
var links: Array[PackedStringArray] = []


static func arrange(rules: Ruleset) -> TechTreeLayout:
	var layout: TechTreeLayout = TechTreeLayout.new()
	var columns: Dictionary[String, int] = {}
	# Per key, the keys in the column before that its lines come from.
	var parents: Dictionary[String, Array] = {}
	var ids: Array = rules.technologies.keys()
	ids.sort()
	for id: String in ids:
		parents[id] = []
		columns[id] = _column(rules, id, columns)
	for id: String in ids:
		for needed: String in rules.technologies[id].requires:
			var from: String = needed
			for column: int in range(columns[needed] + 1, columns[id]):
				# Shared by every line from the same technology.
				var gap: String = "%s>%d" % [needed, column]
				if not parents.has(gap):
					parents[gap] = [from]
					columns[gap] = column
				from = gap
			parents[id].append(from)
			layout.links.append(PackedStringArray([from, id]))
	for key: String in parents:
		if not rules.technologies.has(key):
			layout.links.append(PackedStringArray([parents[key][0], key]))
	layout._place(rules, columns, parents)
	return layout


static func _column(rules: Ruleset, id: String, known: Dictionary[String, int]) -> int:
	if known.has(id):
		return known[id]
	var column: int = 0
	for needed: String in rules.technologies[id].requires:
		column = maxi(column, _column(rules, needed, known) + 1)
	known[id] = column
	return column


## Fills in the cells a column at a time, so that each one's parents are placed.
func _place(
	rules: Ruleset, columns: Dictionary[String, int], parents: Dictionary[String, Array]
) -> void:
	var last: int = 0
	for key: String in columns:
		last = maxi(last, columns[key])
	for column: int in last + 1:
		var here: Array = columns.keys().filter(
			func(key: String) -> bool: return columns[key] == column
		)
		var wanted: Dictionary[String, int] = {}
		for key: String in here:
			var total: int = 0
			for parent: String in parents[key]:
				total += cells[parent].y
			wanted[key] = 0 if parents[key].is_empty() else floori(float(total) / parents[key].size())
		here.sort_custom(func(a: String, b: String) -> bool:
			if wanted[a] != wanted[b]:
				return wanted[a] < wanted[b]
			var cost_a: int = rules.technologies[a].cost if rules.technologies.has(a) else 0
			var cost_b: int = rules.technologies[b].cost if rules.technologies.has(b) else 0
			return cost_a < cost_b if cost_a != cost_b else a < b
		)
		var free: int = 0
		for key: String in here:
			var row: int = maxi(wanted[key], free)
			cells[key] = Vector2i(column, row)
			free = row + 1
