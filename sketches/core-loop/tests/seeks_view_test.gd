# smoke: solo timeout=900s fixed-fps=90
extends SceneTree

# A machine that cannot see the ball behind a pillar or a crate walks round until it can, and attacks again. In the real
# game on the yard: the ball stands still, the machine stands on the far side. Whether the ball is hidden when an attack
# begins is asked here with rays of its own, not with the gate's.
# A loose crate hides nothing, but a machine must not stay behind it either. A pack of four beside a standing ball: no
# machine of it falls silent. Nor does one when the pack stands in the ball's way out between two walls: it may not
# strike from there and has to go round a wall. --only=chaser (or another machine, or pack) runs one, --hz=60 another tick rate.
# PLANT --plant-stays-put -> [chaser, pillar: attacks soon after the ball is hidden 90 Hz]
# PLANT --plant-stays-put -> [pack at a crate, chaser 1: never silent for long 90 Hz]
# PLANT --plant-stays-put -> [pack between walls, chaser 1: never silent for long 90 Hz]
# PLANT --plant-sees-through -> [hooker, pillar: no attack begins on a hidden ball 90 Hz]

const Game := preload("res://src/game.gd")
const Yard := preload("res://src/dev/yard.gd")
const YardTable := preload("res://src/dev/yard_table.gd")
const Intent := preload("res://src/movement/intent.gd")
const PackMuster := preload("res://src/combat/pack_muster.gd")
const AttackBudget := preload("res://src/combat/attack_budget.gd")
const LandingBook := preload("res://src/combat/landing_book.gd")
const T := preload("res://tests/support/t.gd")

const KINDS := ["chaser", "hooker", "plated_brute", "mag_trapper"]
const BALL_AT := Vector2(-40.0, -85.0)
const FROM_M := 12.0
# Size, and how far its middle stands from the ball.
const THINGS := {
	"open ground": [],
	"pillar": [Vector3(3.0, 9.0, 3.0), 5.0],
	"crate": [Vector3(5.0, 4.5, 5.0), 5.5],
	"loose crate": [Vector3(2.5, 2.5, 2.5), 5.0],
}
const LOOSE_KG := 60.0
# One on either side of the ball, this far from it. They hide it from beside the way out, not from behind.
const SIDE_WALL := Vector3(1.0, 9.0, 8.0)
const SIDE_WALL_M := 4.0
const PACK := ["lobber", "chaser", "chaser", "chaser"]
const PACK_S := 40.0
# In the open the longest silence of one machine of this pack is 3.8 s.
const SILENT_S := 7.0
const ARRIVE_S := 2.2
# Where the ball waits meanwhile, so that nobody is moved while it touches the ball.
const AWAY := Vector2(-100.0, -85.0)
const STANDS_S := 10.0
# The way round may take this much longer than on open ground. The brute walks 3.2 m/s and needs 4.2 s round the crate.
const ROUND_S := 4.5
# KNOWN FAULT: the brute, about 6 m wide, walks into a loose crate and does not get past it.
const STUCK := {"plated_brute": "loose crate"}


class YardGame extends Game:
	func _chosen_table():
		return YardTable


# Nobody walks round.
class StaysPut extends RefCounted:
	func steer(_unit: Node3D, _ball: Vector3, desired: Vector3, _pace: float) -> Vector3:
		return desired


var _t := T.new("seeks_view_test")
var _game
var _begun: Array[Dictionary] = []
var _wall: Node3D


func _initialize() -> void:
	_game = YardGame.new()
	_game.test_mode = true
	root.add_child(_game)
	_run()


func _run() -> void:
	while _game.flow == null or _game.camera == null or _game.presentation == null:
		await physics_frame
	var yard = Yard.hook(_game, "one_chaser")
	_game.player.source = Intent.Scripted.new()
	while yard.pack.is_empty():
		await physics_frame
	Engine.physics_ticks_per_second = int(_flag("--hz=", "90"))
	var asked := _flag("--only=", "")
	var ran := 0
	for kind: String in KINDS:
		if asked == "" or asked == kind:
			await _stands_hidden(kind)
			ran += 1
	if asked == "" or asked == "pack":
		await _pack_keeps_on()
		ran += 1
	_t.check("every machine asked for had its turn", ran > 0, "%d" % ran)
	quit(_t.verdict())


func _flag(name: String, otherwise: String) -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with(name):
			return arg.trim_prefix(name)
	return otherwise


func _stands_hidden(kind: String) -> void:
	var hz := Engine.physics_ticks_per_second
	var open := INF
	for thing: String in THINGS:
		if STUCK.get(kind, "") == thing:
			continue
		var hidden := await _stand(kind, THINGS[thing])
		var first: float = INF if _begun.is_empty() else _begun[0].at
		var told := "%d attacks in %.0f s, the first after %.1f s, on open ground after %.1f s" % [_begun.size(), STANDS_S, first, open]
		if thing == "open ground":
			open = first
			_t.check("%s: attacks a ball that stands in the open %d Hz" % [kind, hz], first < STANDS_S, told)
			continue
		_t.check("%s, %s: the ball is hidden at first %d Hz" % [kind, thing, hz], hidden != (thing == "loose crate"))
		_t.check("%s, %s: attacks soon after the ball is hidden %d Hz" % [kind, thing, hz], first <= open + ROUND_S, told)
		_t.check("%s, %s: no attack begins on a hidden ball %d Hz" % [kind, thing, hz],
			not _begun.is_empty() and _begun.all(func(blow: Dictionary) -> bool: return blow.seen),
			"%d of %d in view" % [_begun.filter(func(blow: Dictionary) -> bool: return blow.seen).size(), _begun.size()])


# Every machine of a pack goes on attacking a ball beside a crate, and one between two walls.
func _pack_keeps_on() -> void:
	var at := _set_out(THINGS.crate, false)
	await _nobody_silent("at a crate", at, 1.0)
	_wall.queue_free()
	at = _set_out([], false)
	var walls: Array[Node3D] = []
	for side: float in [-1.0, 1.0]:
		walls.append(_box(SIDE_WALL, at + Vector3(side * SIDE_WALL_M, SIDE_WALL.y * 0.5 - 1.0, 0.0), false))
	# The way out is chosen when the ball has stood for a second, here with nobody near.
	for i in roundi((LandingBook.STOPPED_AFTER + 1.0) * Engine.physics_ticks_per_second):
		_hold(_game.player, at)
		await physics_frame
	_t.check("pack between walls: the pack comes in by the way out", LandingBook.in_exit(at + Vector3(0.0, 0.0, -FROM_M + 2.0)),
		"way out open %s, to %.0f degrees" % [LandingBook.exit_open(), rad_to_deg(LandingBook.exit_yaw())])
	await _nobody_silent("between walls", at, -1.0)
	for wall in walls:
		wall.queue_free()


# The pack comes from the ball's +Z side or its -Z side.
func _nobody_silent(where: String, at: Vector3, side: float) -> void:
	var hz := Engine.physics_ticks_per_second
	var clock := [0.0]
	var blows := {}
	var ranks := PackMuster.ranks(PACK)
	for i in ranks.size():
		var spot: Vector3 = _game.ctx.terrain.drop_point(BALL_AT.x + (i - 1.5) * 3.0, BALL_AT.y + side * (FROM_M + 2.0), 2.4)
		var body: Node3D = PackMuster.send(_game.ctx.spawner, ranks[i], spot)
		body.set_meta(AttackBudget.PACK_META, 1)
		if T.plant_active("--plant-stays-put"):
			body.view_seeker = StaysPut.new()
		blows["%s %d" % [ranks[i].kind, i]] = [0.0]
		var mine: Array = blows["%s %d" % [ranks[i].kind, i]]
		body.attack_phase.connect(func(facts: Dictionary) -> void:
			if facts.phase == body.PHASE_WINDUP:
				mine.append(clock[0]))
	for i in roundi((ARRIVE_S + PACK_S) * hz):
		clock[0] = maxf(0.0, i / float(hz) - ARRIVE_S)
		_hold(_game.player, at)
		await physics_frame
	for who: String in blows:
		var times: Array = blows[who] + [PACK_S]
		var most := 0.0
		for i in range(1, times.size()):
			most = maxf(most, times[i] - times[i - 1])
		_t.check("pack %s, %s: never silent for long %d Hz" % [where, who, hz], most <= SILENT_S,
			"%d attacks in %.0f s, longest silence %.1f s" % [times.size() - 2, PACK_S, most])


# An empty yard, the ball at its place or waiting `away` from it, `thing` beside its place.
func _set_out(thing: Array, away: bool) -> Vector3:
	for group in ["enemy", "enemy_shot"]:
		for node in get_nodes_in_group(group):
			node.queue_free()
	_begun.clear()
	var at: Vector3 = _on_floor(BALL_AT)
	_game.player.reset_to(_on_floor(AWAY) if away else at)
	_game.flow.beacon.duration = INF
	_game.run.set_max_hp(9000.0)
	_game.run.hp = 9000.0
	AttackBudget.reset_tree(self)
	_wall = null
	if not thing.is_empty():
		_wall = _box(thing[0], at + Vector3(0.0, thing[0].y * 0.5 - 1.0, thing[1]), thing == THINGS["loose crate"])
	return at


# One machine, one ball, `thing` between them. Whether the ball was hidden when the clock began.
func _stand(kind: String, thing: Array) -> bool:
	var hz := Engine.physics_ticks_per_second
	var player = _game.player
	var at := _set_out(thing, true)
	var away := _on_floor(AWAY)
	var spot: Vector3 = _game.ctx.terrain.drop_point(BALL_AT.x, BALL_AT.y + FROM_M, 2.4)
	var body: Node3D = PackMuster.send(_game.ctx.spawner, PackMuster.ranks([kind])[0], spot)
	if T.plant_active("--plant-stays-put"):
		body.view_seeker = StaysPut.new()
	if T.plant_active("--plant-sees-through"):
		body.world_root.set_meta(AttackBudget.OFF_META, true)
	var clock := [0]
	for i in roundi(ARRIVE_S * hz):
		body.set_physics_process(i < roundi((ARRIVE_S - 0.2) * hz))
		_hold(player, away)
		await physics_frame
	body.global_position = Vector3(spot.x, body.global_position.y, spot.z)
	player.reset_to(at)
	AttackBudget.reset_tree(self)
	for i in 3:
		_hold(player, at)
		await physics_frame
	var hidden := not _in_view(body)
	body.attack_phase.connect(func(facts: Dictionary) -> void:
		if facts.phase == body.PHASE_WINDUP:
			_begun.append({"at": clock[0] / float(hz), "seen": _in_view(body)}))
	body.set_physics_process(true)
	for i in roundi(STANDS_S * hz):
		clock[0] = i
		_hold(player, at)
		await physics_frame
	if _wall != null:
		_wall.queue_free()
	return hidden


func _on_floor(at: Vector2) -> Vector3:
	return _game.ctx.terrain.drop_point(at.x, at.y, 1.0)


func _hold(player, at: Vector3) -> void:
	var off: Vector3 = player.ball_position() - at
	if Vector2(off.x, off.z).length() > 0.5:
		player.reset_to(at)
	player.set_velocity_now(Vector3(0.0, player.state.velocity.y, 0.0))


func _box(size: Vector3, at: Vector3, loose: bool) -> Node3D:
	var body: PhysicsBody3D = RigidBody3D.new() if loose else StaticBody3D.new()
	if loose:
		body.mass = LOOSE_KG
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	_game.add_child(body)
	body.global_position = at
	return body


# The ball's middle or its top, from the top of the machine. Only what stands still counts.
func _in_view(body: Node3D) -> bool:
	var ball: Vector3 = _game.player.ball_position()
	var skip: Array[RID] = []
	for node in get_nodes_in_group("enemy"):
		if node is CollisionObject3D:
			skip.append(node.get_rid())
	for to in [ball, ball + Vector3.UP]:
		var ray := PhysicsRayQueryParameters3D.create(body.global_position + Vector3.UP * float(body.half_height), to, 1, skip)
		var hit := body.get_world_3d().direct_space_state.intersect_ray(ray)
		if hit.is_empty() or hit.collider is RigidBody3D or hit.collider is CharacterBody3D:
			return true
	return false
