class_name TypeRegistry
extends RefCounted
## Maps the type names found in data to the scripts allowed to decode them.
##
## Only registered scripts can be created, so data never chooses what code runs.
## A registered script needs a type_name() method and an _init() with no required
## arguments.

var _scripts: Dictionary[String, GDScript] = {}


func register(script: GDScript) -> void:
	var instance: RefCounted = script.new()
	var type_name: String = instance.call("type_name")
	assert(not _scripts.has(type_name), "Type registered twice: " + type_name)
	_scripts[type_name] = script


## A new instance of the named type, or null if it is not registered.
func create(type_name: String) -> RefCounted:
	if not _scripts.has(type_name):
		return null
	var instance: RefCounted = _scripts[type_name].new()
	return instance
