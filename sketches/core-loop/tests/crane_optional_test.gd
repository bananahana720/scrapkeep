# smoke: solo timeout=600s
extends SceneTree

# The crane of the second park says that it may be left, and its blows can be avoided. At 60, 90 and 120 Hz, in the park
# itself: a ball at any speed that turns or brakes 0.7 s after the mark is out of a throw's ring in the least time a
# throw warns, and a throw at a rolling ball never warns less, with its mark in the picture. A player who rolls on from
# its ground is let go, bar and all, and keeps every bit of their speed; it comes back to its place with what it had
# lost, and there it is met again. While the two are at it, it stays with the ball.
# PLANT --plant-short -> [60 Hz: from 20 m/s side is out in time]
# PLANT --plant-follows -> [60 Hz: past its ground it lets the ball go]

const Continued := preload("res://tests/support/continued_run.gd")
const T := preload("res://tests/support/t.gd")
const Aim := preload("res://src/combat/rival_aim.gd")
const Fisher := preload("res://src/combat/rogue_fisher.gd")

const RATES := [60, 90, 120]
const TURNS_AFTER_S := 0.7
const SPEEDS := [5.0, 10.0, 14.0, 20.0, 28.0]
const LEVEL := Vector2(-275.0, -200.0)
const THROW_WITHIN_S := 90.0
const ROLL_MPS := 20.0
const GONE_WITHIN_S := 30.0

var t := T.new("crane_optional_test")
var _c := Continued.new(self, "crane_optional_test")
var _least: float = 0.9 if T.plant_active("--plant-short") else Aim.LEAST_HURTS_S


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _c.start(2, 1, 1)
	_c.game.run.set_max_hp(1.0e6)
	var usual := Engine.physics_ticks_per_second
	Engine.max_physics_steps_per_frame = 8
	# Nobody disturbs the ball while its turns are measured.
	var plan: Dictionary = _c.game.world.rogue_plan
	_c.game.world.rogue_plan = {}
	_c.game.ctx.calm = true
	for hz: int in RATES:
		Engine.physics_ticks_per_second = hz
		for speed: float in SPEEDS:
			for how in ["side", "brake"]:
				await _gets_out(hz, speed, how)
	_c.game.world.rogue_plan = plan
	for hz: int in RATES:
		Engine.physics_ticks_per_second = hz
		await _throws_fairly(hz)
		await _lets_go(hz)
	Engine.physics_ticks_per_second = usual
	_c.close()
	quit(t.verdict())


func _steer(way: Vector3) -> void:
	var local: Vector3 = _c.game.player.drive_basis.inverse() * way
	_c.game.player.source.hold = {"move": Vector2(local.x, -local.z).limit_length(1.0)}


func _put(at: Vector2, v: Vector3) -> void:
	_c.game.player.reset_to(_c.game.ctx.terrain.drop_point(at.x, at.y, 1.05), v)
	_c.game.camera.snap(v if v.length() > 0.1 else Vector3.FORWARD)


# The mark lies where the ball would be if it rolled on. Out of its ring means a ring's width from there.
func _gets_out(hz: int, speed: float, how: String) -> void:
	var way := Vector3.RIGHT
	_put(LEVEL, way * speed)
	_steer(way)
	await _c.ticks(hz / 10)
	var from: Vector3 = _c.game.player.ball_position()
	var v: Vector3 = _c.game.player.planar_velocity()
	var turn := Vector3.BACK if how == "side" else -way
	for i in roundi(_least * hz):
		_steer(way if i < TURNS_AFTER_S * hz else turn)
		await physics_frame
	var off: Vector3 = _c.game.player.ball_position() - from - v * _least
	var ring := float(Fisher.FISH.throw_radius)
	t.check("%d Hz: from %.0f m/s %s is out in time" % [hz, speed, how], Vector2(off.x, off.z).length() > ring, "%.1f m of %.1f" % [Vector2(off.x, off.z).length(), ring])


func _meets() -> Node3D:
	var plan: Dictionary = _c.game.world.rogue_plan
	if plan.is_empty():
		plan = _c.game.world._rogue_met
	_c.game.ctx.calm = false
	_put(plan.at + Vector2(0.0, -40.0), Vector3(0.0, 0.0, 14.0))
	for i in 60:
		await physics_frame
		if is_instance_valid(_c.game.world.rogue):
			break
	return _c.game.world.rogue


# The first blow it throws at a ball that rolls to and fro on its ground.
func _throws_fairly(hz: int) -> void:
	var rogue := await _meets()
	if not t.check("%d Hz: (premise) the crane is met" % hz, is_instance_valid(rogue)):
		return
	var home := Vector3(rogue.place.at[0], 0.0, rogue.place.at[1])
	var warned := 0
	var shown := false
	for i in roundi(THROW_WITHIN_S * hz):
		var ball: Vector3 = _c.game.player.ball_position()
		var back := home - ball
		back.y = 0.0
		_steer(back.normalized() if back.length() > 35.0 else Vector3.BACK)
		await physics_frame
		var mark: Node3D = rogue.telegraph() if rogue.act in [rogue.Act.LIFT, rogue.Act.THROW] else null
		if mark == null:
			# Left behind it drops what it had lifted, and nothing lands.
			warned = 0
			continue
		if warned == 0:
			shown = _c.game.camera.cam.is_position_in_frustum(mark.center + Vector3.UP)
		warned += 1
		if rogue.act == rogue.Act.THROW:
			# What is in the air has warned for its winding up already.
			warned += roundi(float(rogue.FISH.throw_beats) * rogue.beat() * hz)
			break
	t.check("%d Hz: a throw warns %.1f s at the least" % [hz, Aim.LEAST_HURTS_S], warned >= (Aim.LEAST_HURTS_S - 0.05) * hz, "%.2f s" % (warned / float(hz)))
	t.check("%d Hz: and its mark is in the picture" % hz, shown)


func _lets_go(hz: int) -> void:
	var rogue := await _meets()
	if not t.check("%d Hz: (premise) it is still there" % hz, is_instance_valid(rogue)):
		return
	if T.plant_active("--plant-follows"):
		_c.game.world._rogue_met.place = _c.game.world._rogue_met.place.duplicate()
		_c.game.world._rogue_met.place.erase("lets_go_m")
	rogue.hp = rogue.max_hp * 0.8
	var had: float = rogue.hp / rogue.max_hp
	var ground := float(rogue.place.lets_go_m)
	var away := Vector2(rogue.place.at[0], rogue.place.at[1]) + Vector2(ground + 25.0, 0.0)
	rogue._since_ram = 0.0
	_put(away, Vector3.ZERO)
	await _c.ticks(hz)
	t.check("%d Hz: just rammed, it stays with the ball" % hz, not rogue.leaving)
	rogue._since_ram = INF
	rogue.begin_act(rogue.Act.LIFT)
	_put(away, Vector3.RIGHT * ROLL_MPS)
	_steer(Vector3.RIGHT)
	await _c.ticks(3)
	var before: float = _c.game.player.planar_velocity().length()
	t.check("%d Hz: past its ground it lets the ball go" % hz, rogue.leaving and rogue.sent_home)
	t.check("%d Hz: and what it had begun is over" % hz, rogue.telegraph() == null)
	await _c.ticks(3)
	t.check("%d Hz: the ball keeps its speed" % hz, _c.game.player.planar_velocity().length() > before - 0.5)
	t.check("%d Hz: its bar goes" % hz, _c.game.hud.boss_plate == null or not _c.game.hud.boss_plate.rogue())
	for i in roundi(GONE_WITHIN_S * hz):
		_put(away, Vector3.ZERO)
		await physics_frame
		if not is_instance_valid(rogue) or rogue.is_home():
			break
	t.check("%d Hz: it goes home, or out of sight" % hz, not is_instance_valid(rogue) or rogue.is_home())
	var again := await _meets()
	# In the middle of a leap home it comes down first.
	for i in 5 * hz:
		if not is_instance_valid(again) or not again.leaving:
			break
		_put(_c.game.world._rogue_met.at + Vector2(0.0, -40.0), Vector3.ZERO)
		await physics_frame
	if t.check("%d Hz: back at its place it is met again" % hz, is_instance_valid(again) and not again.leaving):
		t.check("%d Hz: with what it had lost" % hz, absf(again.hp / again.max_hp - had) < 0.02, "%.2f of %.2f" % [again.hp / again.max_hp, had])
