class_name GameTypes
## The game's command and entity types. Register new ones here.


static func commands() -> TypeRegistry:
	var types: TypeRegistry = TypeRegistry.new()
	types.register(MoveUnitCommand)
	return types


static func entities() -> TypeRegistry:
	var types: TypeRegistry = TypeRegistry.new()
	types.register(Unit)
	return types
