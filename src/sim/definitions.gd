class_name Definitions
## Finds and reads definition files, from the game's data and from mods.
##
## The game's own files may be resources (.tres) or JSON. Mods may use only JSON,
## which is read as plain data: a resource file can carry code that would run on
## loading.

const MAX_BYTES: int = 1024 * 1024


## Every definition of one kind, keyed by where it came from, such as
## "warrior.tres" or "my_mod/units/pikeman.json". Each has a different id, matching
## its file name. Anything wrong is added to `found`, and left out.
static func gather(
	data_dir: String, mods_dir: String, folder: String, kind: GDScript, noun: String,
	found: Array[String]
) -> Dictionary[String, Resource]:
	var result: Dictionary[String, Resource] = {}
	var ids: Dictionary[String, bool] = {}
	var own: String = data_dir.path_join(folder)
	for file: String in ResourceLoader.list_directory(own):
		if file.get_extension() == "json":
			_add(result, ids, file, _read_json(own.path_join(file), kind, file, found), noun, found)
		elif file.get_extension() in ["tres", "res"]:
			var definition: Resource = load(own.path_join(file))
			if definition == null or definition.get_script() != kind:
				found.append("%s: not a %s definition" % [file, noun])
				continue
			_add(result, ids, file, definition, noun, found)
	for mod: String in _folders(mods_dir):
		var path: String = mods_dir.path_join(mod).path_join(folder)
		if not DirAccess.dir_exists_absolute(path):
			continue
		for file: String in DirAccess.get_files_at(path):
			var label: String = "%s/%s/%s" % [mod, folder, file]
			if file.get_extension() == "json":
				var definition: Resource = _read_json(path.path_join(file), kind, label, found)
				_add(result, ids, label, definition, noun, found)
			elif file.get_extension() in ["tres", "res"]:
				found.append(label + ": mods must use JSON")
	return result


static func _folders(dir: String) -> PackedStringArray:
	if dir.is_empty() or not DirAccess.dir_exists_absolute(dir):
		return PackedStringArray()
	var folders: PackedStringArray = DirAccess.get_directories_at(dir)
	# So that mods load in the same order everywhere.
	folders.sort()
	return folders


static func _add(
	result: Dictionary[String, Resource], ids: Dictionary[String, bool], label: String,
	definition: Resource, noun: String, found: Array[String]
) -> void:
	if definition == null:
		return
	var id: String = definition.get("id")
	var file_name: String = label.get_file().get_basename()
	if id != file_name:
		found.append("%s: the id is '%s' but must match the file name" % [label, id])
	if ids.has(file_name):
		found.append("%s: there is already a %s '%s'" % [label, noun, file_name])
		return
	ids[file_name] = true
	result[label] = definition


## A definition of this kind built from a JSON object, or null. Fields left out
## keep their defaults.
static func _read_json(
	path: String, kind: GDScript, label: String, found: Array[String]
) -> Resource:
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() > MAX_BYTES:
		found.append(label + ": cannot be read, or is too large")
		return null
	# Not parse_string, which reports bad input as an engine error.
	var json: JSON = JSON.new()
	if json.parse(file.get_as_text()) != OK or typeof(json.data) != TYPE_DICTIONARY:
		found.append(label + ": not valid JSON")
		return null
	var definition: Resource = kind.new()
	var fields: Dictionary[String, Dictionary] = {}
	for property: Dictionary in definition.get_property_list():
		var usage: int = property["usage"]
		if usage & PROPERTY_USAGE_SCRIPT_VARIABLE and usage & PROPERTY_USAGE_STORAGE:
			fields[property["name"]] = property
	var data: Dictionary = json.data
	var complete: bool = true
	for key: String in data:
		if not fields.has(key):
			found.append("%s: there is no field '%s'" % [label, key])
			complete = false
			continue
		var problem: String = _set_field(definition, fields[key], data[key])
		if not problem.is_empty():
			found.append("%s: %s %s" % [label, key, problem])
			complete = false
	return definition if complete else null


## Sets one field from plain data. Returns why the value will not do, or an empty
## string.
static func _set_field(definition: Resource, property: Dictionary, value: Variant) -> String:
	var field: String = property["name"]
	match property["type"]:
		TYPE_STRING:
			if typeof(value) != TYPE_STRING:
				return "must be text"
			definition.set(field, value)
		TYPE_BOOL:
			if typeof(value) != TYPE_BOOL:
				return "must be true or false"
			definition.set(field, value)
		TYPE_FLOAT:
			if typeof(value) != TYPE_FLOAT:
				return "must be a number"
			definition.set(field, value)
		TYPE_INT:
			if property["hint"] == PROPERTY_HINT_ENUM:
				return _set_choice(definition, property, value)
			var number: Variant = PlainData.to_int_or_null(value)
			if number == null:
				return "must be a whole number"
			definition.set(field, number)
		TYPE_COLOR:
			if typeof(value) != TYPE_STRING or not Color.html_is_valid(str(value)):
				return "must be a color such as \"#6a9f4b\""
			definition.set(field, Color.html(str(value)))
		TYPE_DICTIONARY:
			# What may be inside is for whoever loads this kind to check.
			if typeof(value) != TYPE_DICTIONARY:
				return "must be an object"
			definition.set(field, value)
		TYPE_ARRAY:
			if typeof(value) != TYPE_ARRAY:
				return "must be a list of text"
			var items: Array = value
			if not items.all(func(item: Variant) -> bool: return typeof(item) == TYPE_STRING):
				return "must be a list of text"
			var list: Array = definition.get(field)
			list.assign(items)
		_:
			return "cannot be set from JSON"
	return ""


## For a field with a fixed set of values, written by name.
static func _set_choice(definition: Resource, property: Dictionary, value: Variant) -> String:
	var names: PackedStringArray = []
	var hint: String = property["hint_string"]
	for entry: String in hint.split(","):
		var parts: PackedStringArray = entry.split(":")
		var choice: String = parts[0].to_snake_case()
		names.append(choice)
		if typeof(value) == TYPE_STRING and str(value) == choice:
			var field: String = property["name"]
			definition.set(field, parts[1].to_int() if parts.size() > 1 else names.size() - 1)
			return ""
	return "must be one of " + ", ".join(names)
