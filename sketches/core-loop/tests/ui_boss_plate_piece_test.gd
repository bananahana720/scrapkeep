extends SceneTree

const BossPlate := preload("res://src/ui/boss_plate.gd")
const Worlds := preload("res://src/core/worlds.gd")

# A piece of the boss counts until it is gone: a crack shows in it and takes nothing off its length.
# The bar of a begun fight stays until it is won or the ball has left the place, in the picture or not;
# a rogue's goes with the rogue. A machine that holds its plate keeps a seen one until it is gone.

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


class Holder:
	extends Machine
	var holds := true

	func holds_its_plate() -> bool:
		return holds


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

	for hz: int in [60, 90, 120]:
		_begun_fight(plate, hz)
	for id: String in Worlds.BOSSES:
		_t.check("%s is fought in a closed arena" % id, bool(Worlds.BOSSES[id].get("bar", {}).get("closed", false)))
	plate.leaves = {}
	plate.bind(machine)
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
	var holder := Holder.new()
	holder.set_meta("plate_name", "Holder")
	root.add_child(holder)
	plate.bind(holder)
	plate.watch(false, 0.1)
	_t.check("one that holds its plate has none before it was seen", not plate.in_mind())
	plate.watch(true, 0.1)
	plate.watch(false, BossPlate.SEEN_SECONDS * 20.0)
	_t.check("seen once, it keeps it out of the picture", plate.in_mind())
	holder.holds = false
	plate.watch(false, 0.1)
	_t.check("and no longer once it lets go", not plate.in_mind())
	plate.bind(machine, FightPhases.mini("machine", "machine"))
	plate.watch(true, BossPlate.EMPTY_SECONDS * 2.0)
	_t.check("a boss with phases keeps its plate between two of them", plate.in_mind())
	quit(_t.verdict())


# How often the bar came or went in these seconds, the ball that far from the machine's home.
func _watch(plate, hz: int, seconds: float, here: bool, away: Callable) -> int:
	var turns := 0
	for i in roundi(seconds * hz):
		var was: bool = plate.in_mind()
		plate.watch(here, 1.0 / hz, away.call(float(i) / hz))
		turns += int(plate.in_mind() != was)
	return turns


func _begun_fight(plate, hz: int) -> void:
	var rule: Dictionary = Worlds.FIGHT_BAR
	var at := func(metres: float) -> Callable: return func(_s: float) -> float: return metres
	plate.leaves = rule
	plate.bind(plate.body())
	_watch(plate, hz, 5.0, false, at.call(60.0))
	_t.check("%d Hz: before the first sight of the machine there is no bar" % hz, not plate.in_mind())
	_watch(plate, hz, 0.1, true, at.call(60.0))
	_t.check("%d Hz: with it the bar comes" % hz, plate.in_mind())
	_t.eq("%d Hz: twenty seconds behind rocks, 110 m off, it stays" % hz, [_watch(plate, hz, 20.0, false, at.call(110.0)), plate.in_mind()], [0, true])
	_t.eq("%d Hz: a short way out of the place it stays" % hz, [_watch(plate, hz, rule.leave_s - 0.5, false, at.call(rule.leave_m + 20.0)), plate.in_mind()], [0, true])
	_watch(plate, hz, 1.0, false, at.call(60.0))
	_t.eq("%d Hz: the ball that has left takes it away" % hz, [_watch(plate, hz, rule.leave_s + 0.5, false, at.call(rule.leave_m + 20.0)), plate.in_mind()], [1, false])
	_t.eq("%d Hz: and from there the machine in the picture does not bring it back" % hz, _watch(plate, hz, 5.0, true, at.call(rule.leave_m + 20.0)), 0)
	_watch(plate, hz, 0.1, true, at.call(60.0))
	_t.check("%d Hz: back at the place it is there" % hz, plate.in_mind())
	var border := func(s: float) -> float: return rule.leave_m - 4.0 + 8.0 * sin(TAU * s)
	_t.check("%d Hz: at the border it does not flicker" % hz, _watch(plate, hz, 40.0, true, border) <= 1)
	plate.leaves = rule.merged({"closed": true}, true)
	plate.bind(plate.body())
	_watch(plate, hz, 0.1, true, at.call(60.0))
	_t.eq("%d Hz: in a closed arena nothing but the end takes it" % hz, [_watch(plate, hz, 40.0, false, at.call(400.0)), plate.in_mind()], [0, true])
