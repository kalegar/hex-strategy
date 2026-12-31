class_name OfferList
extends VBoxContainer
## The offers waiting for the viewer's answer, listed with the messages, each with
## a button that opens it.

signal view_pressed(player_id: int)


func show_state(state: GameState, viewer_id: int) -> void:
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()
	for offer: Deal in Orders.waiting_offers(state, viewer_id):
		var row: PanelContainer = PanelContainer.new()
		var line: HBoxContainer = HBoxContainer.new()
		line.add_theme_constant_override("separation", 12)
		var label: Label = Label.new()
		label.text = "%s makes you an offer" % state.players[offer.from].called()
		var button: Button = Button.new()
		button.text = "View offer"
		# Without focus, the arrow keys keep panning the map.
		button.focus_mode = Control.FOCUS_NONE
		button.pressed.connect(view_pressed.emit.bind(offer.from))
		line.add_child(label)
		line.add_child(button)
		row.add_child(line)
		add_child(row)
	visible = get_child_count() > 0
	# No bigger than what is in it, so that the map beside it can be clicked.
	reset_size()
