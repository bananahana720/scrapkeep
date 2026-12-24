# smoke: solo timeout=900s fixed-fps=90
extends SceneTree

# A machine that cannot see the ball behind a pillar or a crate walks round until it can, and attacks again. In the real
# game on the yard: the ball stands still, the machine stands on the far side. Whether the ball is hidden when an attack
# begins is asked here with rays of its own, not with the gate's.
# --only=chaser (or another machine) runs one, --hz=60 another tick rate.
# PLANT --plant-stays-put -> [chaser, pillar: attacks soon after the ball is hidden 90 Hz]
# PLANT --plant-sees-through -> [hooker, pillar: no attack begins on a hidden ball 90 Hz]

const Game := preload("res://src/game.gd")
const Yard := preload("res://src/dev/yard.gd")
const YardTable := preload("res://src/dev/yard_table.gd")
const Intent := preload("res://src/movement/intent.gd")
const PackMuster := preload("res://src/combat/pack_muster.gd")
const AttackBudget := preload("res://src/combat/attack_budget.gd")
const T := preload("res://tests/support/t.gd")

const KINDS := ["chaser", "hooker", "plated_brute", "mag_trapper"]
const BALL_AT := Vector2(-40.0, -85.0)
const FROM_M := 12.0
# Size, and how far its middle stands from the ball.
const THINGS := {
	"open ground": [],
	"pillar": [Vector3(3.0, 9.0, 3.0), 5.0],
	"crate": [Vector3(5.0, 4.5, 5.0), 5.5],
}
const ARRIVE_S := 2.2
# Where the ball waits meanwhile, so that nobody is moved while it touches the ball.
const AWAY := Vector2(-100.0, -85.0)
const STANDS_S := 10.0
# The way round may take this much longer than on open ground.
const ROUND_S := 4.0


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
		var hidden := await _stand(kind, THINGS[thing])
		var first: float = INF if _begun.is_empty() else _begun[0].at
		var told := "%d attacks in %.0f s, the first after %.1f s, on open ground after %.1f s" % [_begun.size(), STANDS_S, first, open]
		if thing == "open ground":
			open = first
			_t.check("%s: attacks a ball that stands in the open %d Hz" % [kind, hz], first < STANDS_S, told)
			continue
		_t.check("%s, %s: the ball is hidden at first %d Hz" % [kind, thing, hz], hidden)
		_t.check("%s, %s: attacks soon after the ball is hidden %d Hz" % [kind, thing, hz], first <= open + ROUND_S, told)
		_t.check("%s, %s: no attack begins on a hidden ball %d Hz" % [kind, thing, hz],
			not _begun.is_empty() and _begun.all(func(blow: Dictionary) -> bool: return blow.seen),
			"%d of %d in view" % [_begun.filter(func(blow: Dictionary) -> bool: return blow.seen).size(), _begun.size()])


# One machine, one ball, `thing` between them. Whether the ball was hidden when the clock began.
func _stand(kind: String, thing: Array) -> bool:
	for group in ["enemy", "enemy_shot"]:
		for node in get_nodes_in_group(group):
			node.queue_free()
	_begun.clear()
	var hz := Engine.physics_ticks_per_second
	var player = _game.player
	var at: Vector3 = _game.ctx.terrain.drop_point(BALL_AT.x, BALL_AT.y, 1.0)
	var away: Vector3 = _game.ctx.terrain.drop_point(AWAY.x, AWAY.y, 1.0)
	player.reset_to(away)
	_game.flow.beacon.duration = INF
	_game.run.set_max_hp(9000.0)
	_game.run.hp = 9000.0
	AttackBudget.reset_tree(self)
	var wall: Node3D = null
	if not thing.is_empty():
		wall = _box(thing[0], at + Vector3(0.0, thing[0].y * 0.5 - 1.0, thing[1]))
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
	if wall != null:
		wall.queue_free()
	return hidden


func _hold(player, at: Vector3) -> void:
	var off: Vector3 = player.ball_position() - at
	if Vector2(off.x, off.z).length() > 0.5:
		player.reset_to(at)
	player.set_velocity_now(Vector3(0.0, player.state.velocity.y, 0.0))


func _box(size: Vector3, at: Vector3) -> Node3D:
	var body := StaticBody3D.new()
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
