extends RefCounted

# What a part costs.

const Parts := preload("res://src/build/parts.gd")
const Relics := preload("res://src/build/relics.gd")
const RingRows := preload("res://src/core/ring_rows.gd")

# The share of its price that a part is worth when it is paid out.
const SELL_SHARE := 0.5


static func price(part_id: String, stage: int, purchases := 0) -> int:
	return RingRows.part_price(stage, _tier(part_id), purchases)


# What one copy more than a part can hold is worth: the share a sale pays. Nobody is paid for a burden.
static func surplus_price(part_id: String, stage: int) -> int:
	return 0 if Parts.is_burden(part_id) else floori(float(price(part_id, stage)) * SELL_SHARE)


static func off_shelf_price(tier: int, stage: int, purchases := 0) -> int:
	return RingRows.part_price(stage, tier, purchases)


static func _tier(part_id: String) -> int:
	if Relics.is_relic(part_id):
		return 3
	var d: Resource = Parts.def(part_id)
	return d.tier if d != null else 1


static func tier_of(part_id: String) -> int:
	return clampi(_tier(part_id), 1, 3)
