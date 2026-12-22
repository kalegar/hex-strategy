class_name GameTypes
## The game's command and entity types. Register new ones here.


static func commands() -> TypeRegistry:
	var types: TypeRegistry = TypeRegistry.new()
	types.register(MoveUnitCommand)
	types.register(EndTurnCommand)
	types.register(DeclareWarCommand)
	types.register(MakePeaceCommand)
	types.register(FoundCityCommand)
	types.register(ToggleWorkedTileCommand)
	types.register(SetProductionCommand)
	types.register(BuyBuildingCommand)
	types.register(AttackCommand)
	types.register(CityAttackCommand)
	types.register(SetOrderCommand)
	types.register(BuildCommand)
	types.register(QueueMoveCommand)
	types.register(CancelMoveCommand)
	types.register(ResearchCommand)
	return types


static func entities() -> TypeRegistry:
	var types: TypeRegistry = TypeRegistry.new()
	types.register(Unit)
	types.register(City)
	return types
