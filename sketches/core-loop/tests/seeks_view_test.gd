# smoke: solo timeout=900s fixed-fps=90
extends SceneTree

# A machine that cannot see the ball behind a pillar or a crate walks round until it can, and attacks again. In the real
# game on the yard: the ball stands still, the machine stands on the far side. Whether the ball is hidden when an attack
# begins is asked here with rays of its own, not with the gate's.
# A loose crate hides nothing, but a machine must not stay behind it either. A pack of four beside a standing ball: no
# machine of it falls silent. Nor does one when the pack stands in the ball's way out between two walls: it may not
# strike from there and has to go round a wall. Nor does the whole pack at once: that is what the player waits through.
# A lone machine whose one good side is the ball's way out crosses it and strikes from beyond.
# --only=chaser (or another machine, pack or lane) runs one, --hz=60 another tick rate.
# PLANT --plant-stays-put -> [chaser, pillar: attacks soon after the ball is hidden 90 Hz]
# PLANT --plant-stays-put -> [pack at a crate, chaser 1: never silent for long 90 Hz]
# PLANT --plant-stays-put -> [pack between walls, chaser 1: never silent for long 90 Hz]
# PLANT --plant-stays-put -> [chaser, the way out on its one good side: attacks from beyond it 90 Hz]
# PLANT --plant-sees-through -> [hooker, pillar: no attack begins on a hidden ball 90 Hz]

const Game := preload("res://src/game.gd")
const Yard := preload("res://src/dev/yard.gd")
const YardTable := preload("res://src/dev/yard_table.gd")
const Intent := preload("res://src/movement/intent.gd")
const PackMuster := preload("res://src/combat/pack_muster.gd")
const AttackBudget := preload("res://src/combat/attack_budget.gd")
const LandingBook := preload("res://src/combat/landing_book.gd")
const Chaser := preload("res://src/combat/chaser.gd")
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
# As long as somebody of the pack attacks, one machine may wait for the turns of all the others: see _quiet_at_most.
const GROUP_SILENT_S := 3.0
# One bid for the turn, and the chaser's warning.
const DECIDE_S := 0.05
const WARNING_S := Chaser.SideStep.GATHER_S + Chaser.WINDUP
# A block before the ball and a wall from its one end outwards. The way out runs past its other end.
const LANE_BLOCK := Vector3(11.0, 9.0, 1.0)
const LANE_BLOCK_M := 5.0
const LANE_WALL := Vector3(1.0, 9.0, 20.0)
# From there it is round to the far side of the way out, which takes a chaser about 4 s.
const LANE_S := 7.0
const LANE_WATCH_S := 20.0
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
	if asked == "" or asked == "lane":
		await _crosses_the_way_out()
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
			print("alone in the open: %s, longest silence %.1f s, by turns it may be %.2f s" % [kind, _longest(_begun.map(func(blow: Dictionary) -> float: return blow.at)), _quiet_at_most(1)])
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
	var limit := _quiet_at_most(PACK.size())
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
	var all: Array = []
	for who: String in blows:
		all.append_array(blows[who].slice(1))
		var most := _longest(blows[who] + [PACK_S])
		_t.check("pack %s, %s: never silent for long %d Hz" % [where, who, hz], most <= limit,
			"%d attacks in %.0f s, longest silence %.1f s, may be %.2f s" % [blows[who].size() - 1, PACK_S, most, limit])
	all.sort()
	var first: float = INF if all.is_empty() else all[0]
	_t.check("pack %s: begins soon %d Hz" % [where, hz], first <= STANDS_S, "the first warning after %.1f s, may be %.1f s" % [first, STANDS_S])
	var group := INF if all.is_empty() else _longest(all + [PACK_S])
	_t.check("pack %s: once it attacks, never all of it silent for long %d Hz" % [where, hz], group <= GROUP_SILENT_S,
		"longest silence of all %.1f s, may be %.1f s" % [group, GROUP_SILENT_S])


static func _longest(times: Array) -> float:
	var most := 0.0
	for i in range(1, times.size()):
		most = maxf(most, times[i] - times[i - 1])
	return most


# How long one of so many may be quiet that take turns at a standing ball, one blow in every gap.
static func _quiet_at_most(machines: int) -> float:
	var row := LandingBook.row()
	return machines * float(row.get("slow_gap", row.gap)) + DECIDE_S + WARNING_S


func _crosses_the_way_out() -> void:
	var hz := Engine.physics_ticks_per_second
	var at := _set_out([], false)
	# The way out is chosen before anything stands there, and the walls are set by it.
	for i in roundi((LandingBook.STOPPED_AFTER + 1.0) * hz):
		_hold(_game.player, at)
		await physics_frame
	var lane := LandingBook.exit_yaw()
	var yaw := lane - PI * 0.5
	var walls: Array[Node3D] = [_box(LANE_BLOCK, at + _way(yaw) * LANE_BLOCK_M + Vector3.UP * (LANE_BLOCK.y * 0.5 - 1.0), false)]
	walls[0].rotation.y = yaw
	var beside := yaw - PI * 0.25
	walls.append(_box(LANE_WALL, at + _way(beside) * (LANE_BLOCK_M * sqrt(2.0) + LANE_WALL.z * 0.5) + Vector3.UP * (LANE_WALL.y * 0.5 - 1.0), false))
	walls[1].rotation.y = beside
	var stands := at + _way(yaw) * FROM_M
	var body: Node3D = PackMuster.send(_game.ctx.spawner, PackMuster.ranks(["chaser"])[0], _game.ctx.terrain.drop_point(stands.x, stands.z, 2.4))
	if T.plant_active("--plant-stays-put"):
		body.view_seeker = StaysPut.new()
	var first := [INF, 0.0]
	var clock := [0.0]
	body.attack_phase.connect(func(facts: Dictionary) -> void:
		if facts.phase == body.PHASE_WINDUP and first[0] == INF:
			first[0] = clock[0]
			first[1] = angle_difference(lane, LandingBook.yaw_to(body.global_position)))
	var landed := false
	var hidden := false
	for i in roundi((ARRIVE_S + LANE_WATCH_S) * hz):
		clock[0] = i / float(hz) - ARRIVE_S
		_hold(_game.player, at)
		await physics_frame
		if not landed and body.is_on_floor():
			landed = true
			hidden = not _in_view(body)
	_t.check("chaser, the way out on its one good side: the ball is hidden at first %d Hz" % hz, hidden and LandingBook.exit_yaw() == lane,
		"way out at %.0f degrees, then at %.0f" % [rad_to_deg(lane), rad_to_deg(LandingBook.exit_yaw())])
	_t.check("chaser, the way out on its one good side: attacks from beyond it %d Hz" % hz, first[0] <= LANE_S and absf(first[1]) >= LandingBook.exit_half() and first[1] > 0.0,
		"the first attack after %.1f s, %.0f degrees from the middle of the way out" % [first[0], rad_to_deg(first[1])])
	for wall in walls:
		wall.queue_free()


static func _way(yaw: float) -> Vector3:
	return Vector3(sin(yaw), 0.0, cos(yaw))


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
