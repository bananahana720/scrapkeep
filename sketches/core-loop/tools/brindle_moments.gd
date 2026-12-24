extends SceneTree
# One moment of the fight with Admiral Brindle through the ball's own camera, for whoever has to judge its look.
# There is no save. It prints "MOMENT <second of the film> <what>".
# godot --path sketches/core-loop --resolution 1280x720 --fixed-fps 30 --write-movie <film.avi> \
#   --script res://tools/brindle_moments.gd -- --moment=arrival
# --moment is arrival (add --forward to hold forward), furnace (add --away for the mouth turned from the ball),
# clump (a hooked load that is held and never let go; --behind keeps the player's own view), charge (a pilot plays the third phase for 30 s)
# or hurt (a ball on the scooter's tail costs him a case).

const Game := preload("res://src/game.gd")
const Harness := preload("res://tools/support/boss_harness.gd")
const Intent := preload("res://src/movement/intent.gd")
const BotDriver := preload("res://tools/bot_driver.gd")
const SkillBand := preload("res://tools/skill_band.gd")
const SimClock := preload("res://src/core/sim_clock.gd")

const HZ := 90
# Where the ball lies to the mouth: a little beside the line of sight, or it covers it.
const ASIDE := 0.24
const LOAD_ASIDE := 0.5
const NEAR := 20.0
const FAR := 34.0

var _args := {}
var _game
var _boss
var _pilot
var _place := Vector3.INF
var _hook: Node3D


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		_args[arg.get_slice("=", 0).trim_prefix("--")] = arg.get_slice("=", 1)
	SimClock.ticks = true
	seed(7919)
	Engine.physics_ticks_per_second = HZ
	_game = Game.new()
	_game.test_mode = true
	root.add_child(_game)
	_run()


func _run() -> void:
	while _game.flow == null:
		await physics_frame
	await _wait(0.5)
	match _args.get("moment", ""):
		"arrival":
			await _arrival()
		"furnace":
			await _furnace()
		"clump":
			await _clump()
		"charge":
			await _charge()
		"hurt":
			await _hurt()
		_:
			printerr("--moment=arrival, furnace, clump, charge or hurt")
	quit(0)


func _say(what: String) -> void:
	print("MOMENT %.1f %s" % [Engine.get_process_frames() / 30.0, what])


func _wait(seconds: float) -> void:
	for i in roundi(seconds * HZ):
		await physics_frame


func _enter() -> void:
	_game.player.source = Intent.Scripted.new()
	Harness.start_run(_game)
	_game.run.enter_stage(2)


func _arrival() -> void:
	_enter()
	if _args.has("forward"):
		_game.player.source.hold = {"move": Vector2(0.0, 1.0)}
	_game.flow.enter_boss(Vector3(14.0, 0.0, 0.0))
	_say("he comes in over the rim")
	await _wait(3.0)
	_say("he is on his circle")
	await _wait(2.0)


func _furnace() -> void:
	_enter()
	_game.ctx.calm = true
	_game.flow.enter_boss(Vector3(14.0, 0.0, 0.0))
	_boss = _game.ctx.boss
	while _boss.clock < 3.2:
		await physics_frame
	_place = _spot()
	physics_frame.connect(_hold)
	await _wait(1.0)
	_say("at rest")
	while _boss.works.loads.all(func(l): return l.is_dead()):
		await physics_frame
	_place = _spot()
	await _wait(1.0)
	_say("a load hangs")
	_hook = _boss.works.loads.filter(func(l): return not l.is_dead()).front()
	await _wait(1.0)
	_say("the ball is hooked to it")
	_hook.retire()
	_hook = null
	_game.player.kit.hooked = false
	_game.player.kit.anchor_body = null
	_boss.works.score(1, _boss.works.mouth())
	_say("the load goes in")
	await _wait(2.0)


# Keeps the ball in its place, the lens on the ship, the hook on its load and, if asked, the mouth turned away.
func _hold() -> void:
	if not is_instance_valid(_boss) or not is_instance_valid(_boss.ship):
		return
	_game.player.reset_to(_place, Vector3.ZERO)
	_game.run.heal(1000.0)
	var mouth: Vector3 = _boss.works.mouth()
	_game.camera.snap((mouth - _place).slide(Vector3.UP).normalized().rotated(Vector3.UP, ASIDE), 0.05)
	if _hook != null:
		_game.player.kit.hooked = true
		_game.player.kit.anchor_body = _hook
		_game.player.kit.rope = 60.0
	if _args.has("away"):
		var throat: Node3D = _boss.ship.get_node("FurnaceThroat")
		var from: Vector3 = (mouth - _place).slide(Vector3.UP)
		throat.basis = Basis.looking_at(throat.get_parent_node_3d().global_basis.inverse() * from) * Basis(Vector3.RIGHT, -PI * 0.5)


# The place from which nothing stands before the mouth.
func _spot() -> Vector3:
	var mouth: Vector3 = _boss.works.mouth()
	var best := -INF
	var at: Vector3 = _boss.arena.point_at(0.9, FAR, 1.05)
	for r in [24.0, 32.0, 40.0]:
		for k in 72:
			var p: Vector3 = _boss.arena.point_at(TAU * k / 72.0, r, 1.05)
			var off := (mouth - p).slide(Vector3.UP)
			if off.length() < NEAR or off.length() > FAR:
				continue
			var eye: Vector3 = p - off.normalized().rotated(Vector3.UP, ASIDE) * 8.0 + Vector3.UP * 3.0
			var clear := 0
			for side in [-4.0, 0.0, 4.0]:
				var ray := PhysicsRayQueryParameters3D.create(eye, mouth + off.normalized().cross(Vector3.UP) * side)
				ray.exclude = [_game.player.body().get_rid(), _boss.ship.hull.get_rid()]
				clear += int(root.get_world_3d().direct_space_state.intersect_ray(ray).is_empty())
			var score := clear * 100.0 - off.length()
			if score > best:
				best = score
				at = p
	return at


func _clump() -> void:
	_enter()
	_game.ctx.calm = true
	_game.flow.enter_boss(Vector3(14.0, 0.0, 0.0))
	_boss = _game.ctx.boss
	while _boss.works.loads.all(func(l): return l.is_dead()):
		await physics_frame
		_game.run.heal(1000.0)
	var clump: Node3D = _boss.works.loads.filter(func(l): return not l.is_dead()).front()
	var out: Vector3 = (clump.global_position - _boss.ship.global_position).slide(Vector3.UP).normalized()
	var at: Vector3 = clump.global_position + out * 12.0
	at.y = _boss.arena.ground(at) + 1.05
	_game.player.reset_to(at, out.cross(Vector3.UP) * 3.0)
	_hook = clump
	if _args.has("behind"):
		_game.camera.snap(-out, 0.0)
	else:
		physics_frame.connect(_watch_load)
	await _wait(0.5)
	_game.player.source.hold = {"harpoon_held": true}
	_game.player.grapple_to(clump.global_position, Vector3.ZERO, clump)
	_say("the ball hooks the load and holds on")
	while not clump.airborne():
		await physics_frame
	_say("it tears off")
	await _wait(3.0)


# The lens on the load, turned so far aside that the ball does not cover it.
func _watch_load() -> void:
	if is_instance_valid(_hook) and is_instance_valid(_boss.ship):
		var way: Vector3 = _hook.global_position - _game.player.ball_position()
		_game.camera.snap(way.slide(Vector3.UP).normalized().rotated(Vector3.UP, LOAD_ASIDE), 0.0)


func _charge() -> void:
	_pilot = BotDriver.new(_game, "skipper", 3)
	_pilot.class_index = BotDriver.class_index_for(3, "demolitions_caster")
	_pilot.band = SkillBand.make("learner", 3, 3)
	_pilot.start()
	await physics_frame
	_game.run.enter_stage(2)
	_game.flow.enter_boss(Vector3(16.0, 0.0, 0.5))
	_boss = _game.ctx.boss
	_game.run.max_hp = 150.0
	_game.run.heal(150.0)
	await _wait(0.5)
	_boss.jump_to_phase(3)
	var was := ""
	for i in 30 * HZ:
		_pilot.tick(1.0 / HZ)
		await physics_frame
		if not is_instance_valid(_boss.ship) or _boss.phase != 3 or _boss.state != _boss.FIGHT:
			break
		var now := "he runs" if _boss.charging() else ("he stands open" if _boss.stunned() else ("he winds up" if _boss.charge_coming() else "he waits"))
		if now != was:
			was = now
			_say(now)


func _hurt() -> void:
	_enter()
	_game.ctx.calm = true
	_game.flow.enter_boss(Vector3(14.0, 0.0, 0.0))
	_boss = _game.ctx.boss
	await _wait(0.5)
	for crane_load in _boss.works.loads:
		crane_load.stolen = 2
	_boss.jump_to_phase(4)
	while not _boss.scooter_landed():
		await physics_frame
	var before: Vector3 = _boss.scooter.global_position
	await _wait(0.2)
	var arena: Node3D = _boss.arena
	var at: Vector3 = _boss.scooter.global_position
	var way := signf(arena.tangent(arena.angle_of(at)).dot(at - before))
	var there: float = arena.angle_of(at) - way * 0.3
	var along: Vector3 = arena.tangent(there) * way
	_game.player.reset_to(arena.point_at(there, arena.radius_of(at), 1.05), along * 27.0)
	_game.camera.snap(along, 0.0)
	_say("the ball is on his tail")
	for i in 3 * HZ:
		await physics_frame
		if _boss.scooter_speed() > 20.0:
			_say("it costs him a case")
			break
	await _wait(2.5)
