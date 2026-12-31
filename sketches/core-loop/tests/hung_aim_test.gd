# smoke: timeout=120s
extends SceneTree
# PLANT --plant-caller -> [no other code turns its aim to a target]
# PLANT --plant-not-card -> [gather_plate thrown from the ball to that point strikes it]
# PLANT --plant-off -> [a view on a hanging load gives a valid aim on the floor under it]
# PLANT --plant-stays -> [and no longer once it is let go]
# PLANT --plant-takes -> [a load let go leaves the ordinary aim]
# PLANT --plant-under -> [passing under counts for no other weapon]
# PLANT --plant-valve -> [a shut valve's target leaves the ordinary aim]

# Tally's cards and the cream targets: a card aimed at a hanging load lands under it and takes it along. Stub game.

const T := preload("res://tests/support/t.gd")
const HungLoad := preload("res://src/combat/hung_load.gd")
const TallyKit := preload("res://src/combat/tally_kit.gd")
const Weapons := preload("res://src/combat/weapons.gd")
const Events := preload("res://src/core/game_events.gd")

const BALL := Vector3(0, 1, 0)
const EYE := Vector3(0, 4, 8)

class Stone extends "res://src/combat/island_ballast.gd":
	func whole() -> Node3D:
		return _whole

class Rig extends "res://src/combat/caisson_rig.gd":
	func hang_valve(lip: Transform3D) -> void:
		_valve(lip, 0.0, Vector3.FORWARD, false)

	func target_at() -> Vector3:
		return valves[0].target.global_position

class Kit extends "res://src/combat/tally_kit.gd":
	# The plate itself needs the whole game. Only where it was cast matters here.
	func run_gather(point: Vector3, valid: bool) -> bool:
		last_card = {"at": point}
		return valid

	func _tag_marked() -> bool:
		return false

class Ball:
	func ball_position() -> Vector3:
		return Vector3(0, 1, 0)

class Context:
	var root: Node3D
	var player := Ball.new()
	var events: Events
	var way := Vector3.FORWARD

	func aim_origin() -> Vector3:
		return Vector3(0, 4, 8)

	func aim_forward() -> Vector3:
		return way

class Floor:
	func floor_at(at: Vector3) -> Vector3:
		return Vector3(at.x, 0.0, at.z)

class Bowl:
	func height(_x: float, _z: float) -> float:
		return 0.0

var t := T.new("hung_aim_test")
var _shots: Array[Array] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var world := Node3D.new()
	root.add_child(world)
	var events := Events.new()
	world.add_child(events)
	var _joined := events.shot_fired.connect(func(weapon: String, from: Vector3, to: Vector3) -> void: _shots.append([weapon, from, to]))
	var ctx := Context.new()
	ctx.root = world
	ctx.events = events
	var kit := Kit.new()
	kit.ctx = ctx
	kit.combat = Floor.new()
	await physics_frame
	_hanging(world, ctx, kit)
	_not_hanging(world, ctx, kit)
	_other_weapons()
	_leaves_the_group(world)
	_valve(world, ctx, kit)
	world.free()
	quit(t.verdict())


func _load(world: Node3D, at: Vector3) -> Node3D:
	var hung := Node3D.new()
	world.add_child(hung)
	HungLoad.pose(hung, at, 0.5)
	return hung


func _look(ctx: Context, at: Vector3) -> void:
	ctx.way = EYE.direction_to(at)


# The aim as it is with no target anywhere.
func _plain(kit: Kit) -> Dictionary:
	var held := get_nodes_in_group(HungLoad.TARGETS)
	for node in held:
		node.remove_from_group(HungLoad.TARGETS)
	var aim := kit.card_aim()
	for node in held:
		node.add_to_group(HungLoad.TARGETS)
	return aim


func _hanging(world: Node3D, ctx: Context, kit: Kit) -> void:
	var hung := _load(world, Vector3(0, 0, -15))
	var at := hung.global_position
	_look(ctx, at + Vector3.RIGHT * (6.0 if T.plant_active("--plant-off") else 0.0))
	var aim := kit.card_aim()
	var point: Vector3 = aim.point
	var _a := t.check("a view on a hanging load gives a valid aim on the floor under it", aim.valid
			and point.distance_to(Vector3(at.x, 0, at.z)) < 0.01, "%s, load at %s" % [aim, at])
	_shots.clear()
	var _cast := kit.tap_gather()
	var _b := t.check("a gather cast there strikes it", _shots.size() == 1 and _shots[0][0] == "gather_plate"
			and HungLoad.struck(at, _shots[0][1], _shots[0][2], _shots[0][0]), str(_shots))
	for card: String in Weapons.CARDS:
		var id := Weapons.RAPID_LASER if T.plant_active("--plant-not-card") else card
		var _c := t.check("%s thrown from the ball to that point strikes it" % card, HungLoad.struck(at, BALL, aim.point, id))
	hung.free()


func _not_hanging(world: Node3D, ctx: Context, kit: Kit) -> void:
	for case: String in ["let go", "hidden", "behind the eye", "over 30 m away", "6 m beside the view"]:
		var place := Vector3(0, 0, -15)
		if case == "behind the eye":
			place.z = 20.0
		elif case == "over 30 m away":
			place.z = -40.0
		var hung := _load(world, place)
		var at := hung.global_position
		_look(ctx, at + Vector3.RIGHT * (6.0 if case == "6 m beside the view" else 0.0))
		if case == "behind the eye":
			# Straight away from it.
			ctx.way = at.direction_to(EYE)
		if case == "let go":
			HungLoad.free_rope(hung)
		elif case == "hidden":
			hung.visible = false
		if T.plant_active("--plant-takes"):
			# A good load in the view, where none should count.
			var _good := _load(world, EYE + ctx.way * 10.0 - Vector3.UP * HungLoad.height(0.5))
		var aim := kit.card_aim()
		var _a := t.eq("a load %s leaves the ordinary aim" % case, aim, _plain(kit))
		for node in get_nodes_in_group(HungLoad.TARGETS):
			node.free()
		if is_instance_valid(hung):
			hung.free()


# Only a card looks for targets, and only cards and the three low weapons count when passing under one.
func _other_weapons() -> void:
	var callers: Array[String] = []
	_callers("res://src", callers)
	if T.plant_active("--plant-caller"):
		callers.append("res://src/combat/combat.gd")
	callers.sort()
	var _a := t.eq("no other code turns its aim to a target", callers,
			["res://src/combat/hung_load.gd", "res://src/combat/tally_kit.gd"] as Array[String])
	var under: Array[String] = []
	for weapon: String in Weapons.ALL:
		if HungLoad.struck(Vector3(0, 10, -15), BALL, Vector3(0, 0, -15), weapon):
			under.append(weapon)
	if T.plant_active("--plant-under"):
		under.append(Weapons.RAPID_LASER)
	under.sort()
	var low: Array = HungLoad.GROUND_WEAPONS.duplicate()
	low.sort()
	var _b := t.eq("passing under counts for no other weapon", Array(under), low)


func _callers(folder: String, out: Array[String]) -> void:
	for sub in DirAccess.get_directories_at(folder):
		_callers(folder.path_join(sub), out)
	for file in DirAccess.get_files_at(folder):
		if file.ends_with(".gd") and FileAccess.get_file_as_string(folder.path_join(file)).contains("aimed_at("):
			out.append(folder.path_join(file))


# The islands' stone itself: in the group while it hangs, out once it is let go or shot.
func _leaves_the_group(world: Node3D) -> void:
	for case: String in ["let go", "shot"]:
		var stone := Stone.new()
		world.add_child(stone)
		stone.fall(Vector3(0, 0, -15), Vector3.BACK, HungLoad.WARN)
		stone.advance(1.0)
		var whole: Node3D = stone.whole()
		var _a := t.check("the stone is a target while it hangs (%s)" % case, whole.is_in_group(HungLoad.TARGETS))
		if not T.plant_active("--plant-stays"):
			if case == "shot":
				stone.shatter(Bowl.new(), true)
			else:
				stone.advance(0.8)
		var _b := t.check("and no longer once it is %s" % case, not whole.is_in_group(HungLoad.TARGETS))
		stone.free()


func _valve(world: Node3D, ctx: Context, kit: Kit) -> void:
	var rig := Rig.new()
	world.add_child(rig)
	rig.hang_valve(Transform3D(Basis.IDENTITY, Vector3(0, 0, -15)))
	var at: Vector3 = rig.target_at()
	_look(ctx, at)
	for open: bool in [false, true, false]:
		rig.turn_valves(0.0, [0] if open != T.plant_active("--plant-valve") else [])
		var aim := kit.card_aim()
		var point: Vector3 = aim.point
		if open:
			var _a := t.check("an open valve's target takes the card under it", aim.valid
					and point.distance_to(Vector3(at.x, 0, at.z)) < 0.01
					and HungLoad.struck(rig.valves[0].at(), BALL, aim.point, "balance_due"), "%s, target at %s" % [aim, at])
		else:
			var _b := t.eq("a shut valve's target leaves the ordinary aim", aim, _plain(kit))
	rig.free()
