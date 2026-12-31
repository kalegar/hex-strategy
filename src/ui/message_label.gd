class_name MessageLabel
extends Label
## The messages at the top left. A line about something on the map takes a click,
## which asks to be shown the place. Clicks anywhere else go to the map.

signal place_chosen(hex: Vector2i)

var _lines: Array[MessageLine] = []
## What showing them put here. Other text set since leads nowhere.
var _shown: String = ""


func show_lines(lines: Array[MessageLine]) -> void:
	_lines = lines
	_shown = "\n".join(lines.map(func(line: MessageLine) -> String: return line.text))
	text = _shown


## The area the words of a line cover, however it is wrapped.
func line_rect(index: int) -> Rect2:
	var parts: PackedStringArray = text.split("\n")
	var start: int = 0
	for i: int in index:
		start += parts[i].length() + 1
	var result: Rect2 = Rect2()
	for i: int in range(start, start + parts[index].length()):
		var box: Rect2 = get_character_bounds(i)
		if box.has_area():
			result = box if not result.has_area() else result.merge(box)
	return result


func _has_point(point: Vector2) -> bool:
	return _line_at(point) != null


func _gui_input(event: InputEvent) -> void:
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click == null or not click.pressed or click.button_index != MOUSE_BUTTON_LEFT:
		return
	var line: MessageLine = _line_at(click.position)
	if line != null:
		place_chosen.emit(line.next_place())


## The line with a place under this point, or null.
func _line_at(point: Vector2) -> MessageLine:
	if text != _shown:
		return null
	var first: int = 0
	for line: MessageLine in _lines:
		# A line's text may itself break.
		var count: int = line.text.count("\n") + 1
		if not line.places.is_empty():
			for i: int in range(first, first + count):
				if line_rect(i).has_point(point):
					return line
		first += count
	return null
