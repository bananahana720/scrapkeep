extends SceneTree

const BossPlate := preload("res://src/ui/boss_plate.gd")

# A piece of the boss counts until it is gone: a crack shows in it and takes nothing off its length.
# The plate stands only for a machine that is in the picture, or was a moment ago.

var _t := preload("res://tests/support/t.gd").new("ui_boss_plate_piece_test")


class Machine:
	extends Node3D
	var left := 4
	var cracked := false
	var asks := {}

	func fight() -> String:
		return "posture"

	func is_dead() -> bool:
		return false

	func chunk_count() -> int:
		return 4

	func chunks_left() -> int:
		return left

	func chunk_cracked() -> bool:
		return cracked

	func tally() -> Dictionary:
		return asks

	func staggered() -> bool:
		return false

	func posture() -> float:
		return 0.0


func _initialize() -> void:
	var machine := Machine.new()
	machine.set_meta("plate_name", "Machine")
	root.add_child(machine)
	var plate = BossPlate.new()
	plate.set_process(false)
	root.add_child(plate)
	plate.bind(machine)

	machine.left = 2
	_t.eq("two of four whole pieces are half the bar, unbroken", [plate.health(), plate.wear()], [0.5, 0.0])
	machine.cracked = true
	_t.check("a crack shows and takes nothing off", plate.health() == 0.5 and plate.wear() > 0.0, "%.2f %.2f" % [plate.health(), plate.wear()])
	machine.cracked = false
	machine.asks = {"of": 6, "left": 3}
	_t.eq("half the work on a piece breaks it half and takes nothing off", [plate.health(), plate.wear()], [0.5, 0.5])
	machine.asks = {}
	machine.left = 1
	_t.eq("a piece that is gone is gone", plate.health(), 0.25)

	var piece := Rect2(100.0, 40.0, 50.0, 14.0)
	for worn in [0.01, 0.5, 0.99]:
		var shards: Array = BossPlate.shards(piece, worn)
		var box := Rect2(shards[0][0], Vector2.ZERO)
		for shard in shards:
			for point in shard:
				box = box.expand(point)
		_t.check("the broken piece is as long as the whole one at %.2f" % worn, is_equal_approx(box.position.x, piece.position.x) and is_equal_approx(box.end.x, piece.end.x)
			and shards.size() >= 2, "%s in %d shards" % [box, shards.size()])
	_t.check("and the more it is worked on the more it is broken", BossPlate.shards(piece, 0.99).size() > BossPlate.shards(piece, 0.01).size())

	_t.check("a machine not seen yet has no plate", not plate.in_mind())
	plate.watch(true, 0.1)
	_t.check("in the picture it has", plate.in_mind())
	plate.watch(false, BossPlate.SEEN_SECONDS - 0.1)
	_t.check("and for a moment after", plate.in_mind())
	plate.watch(false, 0.2)
	_t.check("then no longer", not plate.in_mind())

	plate.watch(true, 0.1)
	machine.left = 0
	plate.watch(true, BossPlate.EMPTY_SECONDS - 0.1)
	_t.check("the last blow is seen on the empty bar", plate.in_mind() and plate.health() == 0.0)
	plate.watch(true, 0.2)
	_t.check("then the bar goes, though the beaten machine is still in the picture", not plate.in_mind())
	plate.bind(machine, FightPhases.mini("machine", "machine"))
	plate.watch(true, BossPlate.EMPTY_SECONDS * 2.0)
	_t.check("a boss with phases keeps its plate between two of them", plate.in_mind())
	quit(_t.verdict())
