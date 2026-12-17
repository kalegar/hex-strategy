class_name UserSettings
extends RefCounted
## Preferences for this machine, remembered between sessions. They are not part of
## the game state.
##
## To add a setting, add an entry to OPTIONS and read it where it applies.

const PATH: String = "user://settings.cfg"
const AUTO_FOCUS: String = "auto_focus_next"
const VIEW_3D: String = "view_3d"
## Every setting is on or off for now.
const OPTIONS: Array[Dictionary] = [{
	"key": AUTO_FOCUS,
	"label": "Auto-focus next action",
	"description": "When your turn starts, and after a unit is done or a city gets\n"
			+ "something to build, select whatever needs you next.",
	"default": true,
}, {
	"key": VIEW_3D,
	"label": "3D map (preview)",
	"description": "Show the map in 3D, with placeholder models.",
	"default": false,
}]
const _SECTION: String = "settings"

## A setting was changed.
signal changed

var _path: String
var _file: ConfigFile = ConfigFile.new()


func _init(path: String = PATH) -> void:
	_path = path
	# A missing or unreadable file leaves every setting at its default.
	if FileAccess.file_exists(path) and _file.load(path) != OK:
		_file = ConfigFile.new()


func is_on(key: String) -> bool:
	var value: Variant = null
	if _file.has_section_key(_SECTION, key):
		value = _file.get_value(_SECTION, key)
	if typeof(value) == TYPE_BOOL:
		return value
	for option: Dictionary in OPTIONS:
		if option["key"] == key:
			return option["default"]
	return false


## Takes effect at once and is saved.
func set_on(key: String, value: bool) -> void:
	_file.set_value(_SECTION, key, value)
	changed.emit()
	var error: Error = _file.save(_path)
	if error != OK:
		push_warning("Could not save settings: " + error_string(error))
