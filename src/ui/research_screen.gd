class_name ResearchScreen
extends OverlayScreen
## The list of technologies to choose from. Reads only the view it is given. Keys
## do nothing behind it.

signal research_chosen(technology_id: String)

var _list: VBoxContainer = VBoxContainer.new()


func _ready() -> void:
	color = Color(0.05, 0.05, 0.08, 0.92)
	var column: VBoxContainer = add_column(12, 420.0)
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0.0, 420.0)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_list)
	column.add_child(make_heading(32, "Research"))
	column.add_child(scroll)
	column.add_child(make_button("Close (Esc)", hide))


## Lists the technologies, cheapest first.
func open_for(state: GameState, rules: Ruleset, viewer_id: int) -> void:
	show()
	for child: Node in _list.get_children():
		child.queue_free()
	var ids: Array = rules.technologies.keys()
	ids.sort_custom(func(a: String, b: String) -> bool:
		var cost_a: int = rules.technologies[a].cost
		var cost_b: int = rules.technologies[b].cost
		return cost_a < cost_b if cost_a != cost_b else a < b
	)
	for id: String in ids:
		var button: Button = make_button(
			describe(state, rules, viewer_id, id), research_chosen.emit.bind(id)
		)
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.disabled = state.players[viewer_id].researched.has(id) \
				or not state.turns.can_act(viewer_id)
		_list.add_child(button)


## One technology's entry: its cost, or how far along it is, what it still needs
## and its place in the queue, and on a second line what it unlocks.
static func describe(state: GameState, rules: Ruleset, viewer_id: int, id: String) -> String:
	var technology: TechnologyType = rules.technologies[id]
	var player: PlayerState = state.players[viewer_id]
	var unlocked: PackedStringArray = Research.unlocks(rules, id)
	var gives: String = "" if unlocked.is_empty() else "\nUnlocks " + ", ".join(unlocked)
	if player.researched.has(id):
		return "%s (researched)%s" % [technology.name, gives]
	var amount: String = str(technology.cost)
	var progress: int = Research.progress(state, viewer_id, id)
	if progress > 0:
		amount = "%d/%d" % [progress, technology.cost]
	var turns: int = Research.turns_left(state, rules, viewer_id, id)
	if turns > 0:
		amount += ", 1 turn" if turns == 1 else ", %d turns" % turns
	var text: String = "%s (%s)" % [technology.name, amount]
	var missing: PackedStringArray = []
	for needed: String in technology.requires:
		if not player.researched.has(needed):
			missing.append(rules.technologies[needed].name)
	if not missing.is_empty():
		text += "  needs " + ", ".join(missing)
	var place: int = player.research_queue.find(id)
	if place == 0:
		text += "  [researching]"
	elif place > 0:
		text += "  [queued %d]" % (place + 1)
	return text + gives


func _input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if not visible or key == null:
		return
	get_viewport().set_input_as_handled()
	if key.pressed and not key.echo and key.keycode == KEY_ESCAPE:
		hide()
