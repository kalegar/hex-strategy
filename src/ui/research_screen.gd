class_name ResearchScreen
extends OverlayScreen
## The technology tree, to choose what to research from. Reads only the view it is
## given. Keys do nothing behind it.

signal research_chosen(technology_id: String)

enum Status { RESEARCHED, RESEARCHING, QUEUED, AVAILABLE, LOCKED }

## The size of one technology, and the room between them for the lines.
const NODE_SIZE: Vector2 = Vector2(490.0, 80.0)
const GAP: Vector2 = Vector2(50.0, 6.0)
const FONT_SIZE: int = 12
const LINE_COLOR: Color = Color(0.6, 0.6, 0.68)
## Each one is also named in words, so the color is only a help.
const STATUS_COLORS: Dictionary[Status, Color] = {
	Status.RESEARCHED: Color(0.45, 0.8, 0.45),
	Status.RESEARCHING: Color(1.0, 0.85, 0.3),
	Status.QUEUED: Color(0.5, 0.75, 1.0),
	Status.AVAILABLE: Color(0.95, 0.95, 0.95),
	Status.LOCKED: Color(0.6, 0.6, 0.62),
}

var _queue: Label = Label.new()
var _tree: Control = Control.new()
var _layout: TechTreeLayout = TechTreeLayout.new()


func _ready() -> void:
	color = Color(0.05, 0.05, 0.08, 0.96)
	var margin: MarginContainer = MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side: String in ["left", "top", "right", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 12)
	var column: VBoxContainer = VBoxContainer.new()
	_queue.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_queue.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	# Centered while it fits, and scrolled once it does not.
	_tree.size_flags_horizontal = Control.SIZE_SHRINK_CENTER | Control.SIZE_EXPAND
	_tree.size_flags_vertical = Control.SIZE_SHRINK_CENTER | Control.SIZE_EXPAND
	_tree.draw.connect(_draw_lines)
	scroll.add_child(_tree)
	var close: Button = make_button("Close (Esc)", hide)
	close.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	close.custom_minimum_size = Vector2(240.0, 0.0)
	for child: Control in [make_heading(26, "Research"), _queue, scroll, close]:
		column.add_child(child)
	margin.add_child(column)
	add_child(margin)


func open_for(state: GameState, rules: Ruleset, viewer_id: int) -> void:
	show()
	_queue.text = describe_queue(state, rules, viewer_id)
	for child: Node in _tree.get_children():
		child.queue_free()
	_layout = TechTreeLayout.arrange(rules)
	var extent: Vector2 = Vector2.ZERO
	for id: String in _layout.cells:
		var corner: Vector2 = _corner(_layout.cells[id])
		extent = extent.max(corner + NODE_SIZE)
		if rules.technologies.has(id):
			var button: Button = _technology(state, rules, viewer_id, id)
			button.position = corner
			button.size = NODE_SIZE
			_tree.add_child(button)
	_tree.custom_minimum_size = extent
	_tree.queue_redraw()


static func status(state: GameState, rules: Ruleset, viewer_id: int, id: String) -> Status:
	var player: PlayerState = state.players[viewer_id]
	if player.researched.has(id):
		return Status.RESEARCHED
	var place: int = player.research_queue.find(id)
	if place >= 0:
		return Status.RESEARCHING if place == 0 else Status.QUEUED
	var ready: bool = rules.technologies[id].requires.all(
		func(needed: String) -> bool: return player.researched.has(needed)
	)
	return Status.AVAILABLE if ready else Status.LOCKED


## One technology's entry, in three lines: its name and where it stands; its cost
## or progress and the turns until it would be done; what it still needs and unlocks.
static func describe(state: GameState, rules: Ruleset, viewer_id: int, id: String) -> String:
	var technology: TechnologyType = rules.technologies[id]
	var player: PlayerState = state.players[viewer_id]
	var amount: String = str(technology.cost)
	var progress: int = Research.progress(state, viewer_id, id)
	if progress > 0:
		amount = "%d/%d" % [progress, technology.cost]
	amount += " science"
	var turns: int = Research.turns_until(state, rules, viewer_id, id)
	if turns > 0:
		amount += ", 1 turn" if turns == 1 else ", %d turns" % turns
	var standing: String = ""
	match status(state, rules, viewer_id, id):
		Status.RESEARCHED:
			standing = "Researched"
		Status.RESEARCHING:
			standing = "Researching"
		Status.QUEUED:
			standing = "Queued %d" % (player.research_queue.find(id) + 1)
		Status.AVAILABLE:
			standing = "Available"
		Status.LOCKED:
			standing = "Locked"
	var missing: PackedStringArray = []
	if not player.researched.has(id):
		for needed: String in technology.requires:
			if not player.researched.has(needed):
				missing.append(rules.technologies[needed].name)
	var gives: PackedStringArray = []
	# Beside the cost, as the line below may have no room for it.
	if not missing.is_empty():
		amount += ". Needs " + ", ".join(missing)
	var unlocked: PackedStringArray = Research.unlocks(rules, id)
	if not unlocked.is_empty():
		gives.append("Unlocks " + ", ".join(unlocked))
	var revealed: PackedStringArray = []
	for resource: ResourceType in rules.terrain.resources.values():
		if resource.revealed_by == id:
			revealed.append(resource.name)
	if not revealed.is_empty():
		gives.append("Reveals " + ", ".join(revealed))
	gives.append_array(Research.bonus_lines(rules, id))
	return "%s · %s\n%s\n%s" % [technology.name, standing, amount, ". ".join(gives)]


## What is queued, in the order it will be researched.
static func describe_queue(state: GameState, rules: Ruleset, viewer_id: int) -> String:
	var queue: Array[String] = state.players[viewer_id].research_queue
	if queue.is_empty():
		return "Nothing queued. Click a technology to research it."
	var names: PackedStringArray = []
	for i: int in queue.size():
		names.append("%d. %s" % [i + 1, rules.technologies[queue[i]].name])
	return "Queue: " + ", ".join(names)


func _technology(state: GameState, rules: Ruleset, viewer_id: int, id: String) -> Button:
	var text: String = describe(state, rules, viewer_id, id)
	var button: Button = make_button(text, research_chosen.emit.bind(id))
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	# A long list of unlocks is cut off rather than spilling over its neighbors.
	button.clip_text = true
	button.tooltip_text = text
	button.disabled = state.players[viewer_id].researched.has(id) \
			or not state.turns.can_act(viewer_id)
	var tint: Color = STATUS_COLORS[status(state, rules, viewer_id, id)]
	button.add_theme_font_size_override("font_size", FONT_SIZE)
	for kind: String in ["font_color", "font_hover_color", "font_pressed_color", "font_disabled_color"]:
		button.add_theme_color_override(kind, tint)
	for kind: String in ["normal", "hover", "pressed", "disabled"]:
		var box: StyleBoxFlat = StyleBoxFlat.new()
		box.bg_color = Color(0.24, 0.24, 0.3) if kind == "hover" else Color(0.13, 0.13, 0.17)
		box.border_color = tint
		box.set_border_width_all(2)
		box.set_corner_radius_all(4)
		box.content_margin_left = 8.0
		box.content_margin_right = 8.0
		button.add_theme_stylebox_override(kind, box)
	return button


static func _corner(cell: Vector2i) -> Vector2:
	return Vector2(cell) * (NODE_SIZE + GAP)


## From each technology to what requires it, and on across any gap in between.
func _draw_lines() -> void:
	var middle: Vector2 = Vector2(0.0, NODE_SIZE.y / 2.0)
	var across: Vector2 = Vector2(NODE_SIZE.x, 0.0)
	for link: PackedStringArray in _layout.links:
		var from: Vector2 = _corner(_layout.cells[link[0]]) + across + middle
		var to: Vector2 = _corner(_layout.cells[link[1]]) + middle
		_tree.draw_line(from, to, LINE_COLOR, 2.0, true)
	for key: String in _layout.cells:
		# Only a gap has this in its key.
		if key.contains(">"):
			var start: Vector2 = _corner(_layout.cells[key]) + middle
			_tree.draw_line(start, start + across, LINE_COLOR, 2.0, true)


func _input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if not visible or key == null:
		return
	get_viewport().set_input_as_handled()
	if key.pressed and not key.echo and key.keycode == KEY_ESCAPE:
		hide()
