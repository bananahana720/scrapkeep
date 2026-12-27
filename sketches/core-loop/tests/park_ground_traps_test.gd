extends SceneTree

# Nobody is locked in: on the baked ground of these parks every spot a ball gets into has a way out again
# (tests/support/ground_traps.gd, on the ground's own 2 m grid).
# Planted: a pit four metres wide between the graph's nodes fails, the same pit is fine when a ball climbs its sides, and
# when a lift stands in it. Under open sky the same pit is one in a deck, and none below the net.

const T := preload("res://tests/support/t.gd")
const Traps := preload("res://tests/support/ground_traps.gd")

const PARKS := ["park_dam", "park_flume", "park_pit", "park_sinkhole", "park_islands", "park_crown", "park_kilns"]

var t := T.new("park_ground_traps_test")


func _initialize() -> void:
	for map_id in PARKS:
		var traps := Traps.find(Traps.of_park(map_id))
		t.check("%s: a ball gets out of every place it gets into" % map_id, traps.is_empty(), "\n".join(traps.slice(0, 8)))
	_planted()
	quit(t.verdict())


func _planted() -> void:
	var land := Traps.of_park("park_dam")
	var node: Vector3 = land["graph"].position(land["graph"].spawn_node)
	var pit := Vector2(node.x + 4.0, node.z + 4.0)
	t.check("plant: a deep narrow pit is a trap", _caught(_dug(land, pit, 9.0), pit), str(pit))
	t.check("plant: a dent of two metres is none", not _caught(_dug(land, pit, 2.0), pit))
	var lifted := _dug(land, pit, 9.0)
	lifted["ways_out"].append(Vector3(pit.x, pit.y, 2.0))
	t.check("plant: a pit with a lift in it is none", not _caught(lifted, pit))
	var deck := Traps.of_park("park_islands")
	var start: Vector3 = deck["graph"].position(deck["graph"].spawn_node)
	var hole := Vector2(start.x + 4.0, start.z + 4.0)
	t.check("plant: a pit in a deck is a trap", _caught(_dug(deck, hole, 9.0), hole))
	t.check("plant: a hole through to the net is none", not _caught(_dug(deck, hole, 200.0), hole))


static func _dug(land: Dictionary, pit: Vector2, depth: float) -> Dictionary:
	var out := land.duplicate(true)
	for k in [Vector2.ZERO, Vector2(2, 0), Vector2(0, 2), Vector2(2, 2)]:
		var at: Vector2 = (pit + k + Vector2.ONE * Traps.HALF) / Traps.STEP
		out["heights"][roundi(at.y) * Traps.SIDE + roundi(at.x)] -= depth
	return out


static func _caught(land: Dictionary, pit: Vector2) -> bool:
	return Traps.find(land).any(func(trap: Dictionary) -> bool: return Vector2(trap["at"].x, trap["at"].z).distance_to(pit) < 6.0)
