class_name GameTypes
## The game's command and entity types. Register new ones here.


static func commands() -> TypeRegistry:
	var types: TypeRegistry = TypeRegistry.new()
	types.register(MoveUnitCommand)
	types.register(AssignRouteCommand)
	types.register(RelocateTradeUnitCommand)
	types.register(EndTurnCommand)
	types.register(DeclareWarCommand)
	types.register(OfferDealCommand)
	types.register(AnswerDealCommand)
	types.register(CancelAgreementCommand)
	types.register(FoundCityCommand)
	types.register(ToggleWorkedTileCommand)
	types.register(SetProductionCommand)
	types.register(BuyBuildingCommand)
	types.register(AttackCommand)
	types.register(CityAttackCommand)
	types.register(SetOrderCommand)
	types.register(BuildCommand)
	types.register(RemoveRoadCommand)
	types.register(QueueMoveCommand)
	types.register(CancelMoveCommand)
	types.register(ResearchCommand)
	return types


## What can change hands in a deal, in the order the trade dialog lists them.
static func deal_item_types() -> Array[GDScript]:
	return [PeaceItem, GoldItem, GoldPerTurnItem, ResourceItem, LuxuryItem, OpenBordersItem, CityItem]


static func deal_items() -> TypeRegistry:
	var types: TypeRegistry = TypeRegistry.new()
	for script: GDScript in deal_item_types():
		types.register(script)
	return types


static func entities() -> TypeRegistry:
	var types: TypeRegistry = TypeRegistry.new()
	types.register(Unit)
	types.register(City)
	return types
