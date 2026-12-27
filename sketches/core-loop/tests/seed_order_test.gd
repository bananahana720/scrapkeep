extends SceneTree

# What ties are settled by, and which two figures a machine wears, must not hang on object ids: those
# shift with every unrelated object a run makes. Each scene is played twice, the second time with
# throwaway objects made in between, and has to come out the same.
# PLANT --plant-id-number -> [one seed paints the same numbers, whatever else was made]

const T := preload("res://tests/support/t.gd")
const MachineBody := preload("res://src/presentation/machine_body.gd")
const AttackBudget := preload("res://src/combat/attack_budget.gd")
const LandingBook := preload("res://src/combat/landing_book.gd")
const WaitingPlaces := preload("res://src/combat/waiting_places.gd")

const Destructibles := preload("res://src/world/destructibles.gd")

const CREW := 12

var _t := T.new("seed_order_test")


class Run:
	var run_seed := 0


class Yard extends Node3D:
	var run := Run.new()


class Unit extends CharacterBody3D:
	var kind := "chaser"
	var half_height := 1.0
	var world_root: Node3D
	var serial := 0

	func lod_slot_id() -> int:
		return serial


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var plain := _numbers(7, 0)
	_t.eq("one seed paints the same numbers, whatever else was made", _numbers(7, 5), plain)
	_t.check("another seed paints others", _numbers(8, 0) != plain)
	_t.check("the numbers have two figures and are not all one",
		plain.all(func(n: int) -> bool: return n >= 10 and n <= 99) and plain.any(func(n: int) -> bool: return n != plain[0]), str(plain))
	_t.eq("two hits on one tick are listed in the order they were booked", _booked(false), ["a", "b"])
	_t.eq("and so they are when the younger machine books first", _booked(true), ["b", "a"])
	_two_on_one_spot()
	_equal_turns()
	_equal_shrapnel()
	quit(_t.verdict())


func _unit(yard: Yard, serial: int) -> Unit:
	var unit := Unit.new()
	unit.world_root = yard
	unit.serial = serial
	var hull := CollisionShape3D.new()
	hull.shape = SphereShape3D.new()
	unit.add_child(hull)
	yard.add_child(unit)
	return unit


func _numbers(run_seed: int, junk: int) -> Array:
	var yard := Yard.new()
	yard.run.run_seed = run_seed
	root.add_child(yard)
	var out := []
	var thrown := []
	for i in CREW:
		for k in junk:
			thrown.append(Node.new())
		var unit := _unit(yard, i + 1)
		var body = MachineBody.stand("chaser", unit, -1.0)
		body.seat(unit)
		out.append(absi(hash(body.get_instance_id())) % 90 + 10 if T.plant_active("--plant-id-number") else body.number)
	for node: Node in thrown:
		node.free()
	yard.free()
	return out


func _booked(younger_first: bool) -> Array:
	AttackBudget.reset_tree(null)
	var yard := Yard.new()
	root.add_child(yard)
	var a := _unit(yard, 1)
	var b := _unit(yard, 2)
	a.name = "a"
	b.name = "b"
	LandingBook.watch(Vector3.ZERO, 0.0, true, 1)
	for unit: Unit in [b, a] if younger_first else [a, b]:
		LandingBook.claim(unit, 1.0)
		unit.position = Vector3(1.0 if unit == a else 2.0, 0.0, 0.0)
	var out := LandingBook.incoming().map(func(hit: Dictionary) -> String: return "a" if hit.from.x < 1.5 else "b")
	AttackBudget.reset_tree(null)
	yard.free()
	return out


# The pair, with the younger object first in the tree when `swapped`.
func _pair(yard: Yard, swapped: bool) -> Array:
	var older := _unit(yard, 1)
	var younger := _unit(yard, 2)
	if swapped:
		yard.move_child(younger, 0)
	return [younger, older] if swapped else [older, younger]


func _two_on_one_spot() -> void:
	for swapped: bool in [false, true]:
		WaitingPlaces.forget()
		LandingBook.watch(Vector3.ZERO, 0.0, true, 1, true)
		var yard := Yard.new()
		root.add_child(yard)
		var pair := _pair(yard, swapped)
		var ways := []
		for round_no in 2:
			ways.clear()
			for unit: Unit in pair:
				ways.append(WaitingPlaces.spread(unit, Vector3.ZERO, 5.0))
		_t.check("two on one spot part to either side, the first in the tree to the left%s" % (", also when it is the younger object" if swapped else ""),
			ways[0].x < -0.5 and ways[1].x > 0.5, str(ways))
		WaitingPlaces.forget()
		AttackBudget.reset_tree(null)
		yard.free()


# Two that ask to strike on one tick: the first in the tree gets the turn, whoever asks first and whichever is older.
func _equal_turns() -> void:
	for swapped: bool in [false, true]:
		for last_asks_first: bool in [false, true]:
			AttackBudget.reset_tree(self)
			var yard := Yard.new()
			root.add_child(yard)
			var pair := _pair(yard, swapped)
			for unit: Unit in pair:
				unit.set_meta(AttackBudget.ALLY_WAITING, 0)
				unit.add_to_group(AttackBudget.ALLY_WAITING)
			var order := [pair[1], pair[0]] if last_asks_first else pair
			var got := order.map(func(unit: Unit) -> bool: return AttackBudget.ask_ally(unit))
			_t.eq("two waited equally long, %s object first in the tree, %s asks first: the first in the tree gets the turn" % ["younger" if swapped else "older", "the last" if last_asks_first else "it"],
				got, [false, true] if last_asks_first else [true, false])
			AttackBudget.reset_tree(self)
			yard.free()


# Machines all equally far from a break are struck in the order of the tree.
func _equal_shrapnel() -> void:
	for swapped: bool in [false, true]:
		var yard := Yard.new()
		root.add_child(yard)
		var found := _pair(yard, swapped).map(func(unit: Unit) -> Array: return [5.0, unit])
		found.reverse()
		found.sort_custom(Destructibles.struck_before)
		_t.eq("two equally far from a break, %s object first in the tree: the first in the tree is struck first" % ("younger" if swapped else "older"),
			found.map(func(hit: Array) -> int: return hit[1].get_index()), [0, 1])
		yard.free()
