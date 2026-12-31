# smoke: solo timeout=600s
extends SceneTree

# The crane of the second park says that it may be left, and its blows can be avoided. At 60, 90 and 120 Hz, in the park
# itself: a ball at any speed that turns or brakes 0.7 s after the mark is out of a throw's ring in the least time a
# throw warns, and a throw at a rolling ball never warns less, with its mark in the picture. A player who rolls on from
# its ground is let go, bar and all, and keeps every bit of their speed; it comes back to its place with what it had
# lost, and there it is met again. While the two are at it, it stays with the ball. `-- hz=90` runs one clock alone.
# PLANT --plant-short -> [60 Hz: from 20 m/s side is out in time]
# PLANT --plant-follows -> [60 Hz: past its ground it lets the ball go]

const Continued := preload("res://tests/support/continued_run.gd")
const T := preload("res://tests/support/t.gd")
const Aim := preload("res://src/combat/rival_aim.gd")
const Fisher := preload("res://src/combat/rogue_fisher.gd")
const Rival := preload("res://src/combat/rival.gd")

const RATES := [60, 90, 120]
const TURNS_AFTER_S := 0.7
const SPEEDS := [5.0, 10.0, 14.0, 20.0, 28.0]
const LEVEL := Vector2(-275.0, -200.0)
const THROW_WITHIN_S := 180.0
const ROLL_MPS := 20.0
const GONE_WITHIN_S := 30.0

var t := T.new("crane_optional_test")
var _c := Continued.new(self, "crane_optional_test")
var _plan := {}
var _ground := 0.0
var _least: float = 0.9 if T.plant_active("--plant-short") else Aim.LEAST_HURTS_S


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _c.start(2, 1, 1)
	@warning_ignore("unsafe_method_access")
	_c.game.run.set_max_hp(1.0e6)
	var rates := RATES
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("hz="):
			rates = [int(arg.trim_prefix("hz="))]
	var usual := Engine.physics_ticks_per_second
	Engine.max_physics_steps_per_frame = 8
	# Nobody disturbs the ball while its turns are measured.
	_plan = _c.game.world.rogue_plan
	_ground = float(_plan.place.lets_go_m)
	if T.plant_active("--plant-follows"):
		@warning_ignore("unsafe_method_access")
		_plan.place.erase("lets_go_m")
	_c.game.world.rogue_plan = {}
	_c.game.ctx.calm = true
	for hz: int in rates:
		Engine.physics_ticks_per_second = hz
		for speed: float in SPEEDS:
			for how: Variant in ["side", "brake"]:
				await _gets_out(hz, speed, how)
	_c.game.world.rogue_plan = _plan
	for hz: int in rates:
		Engine.physics_ticks_per_second = hz
		await _throws_fairly(hz)
		await _lets_go(hz)
	Engine.physics_ticks_per_second = usual
	_c.close()
	quit(t.verdict())


func _steer(way: Vector3) -> void:
	@warning_ignore("unsafe_method_access")
	var local: Vector3 = _c.game.player.drive_basis.inverse() * way
	_c.game.player.source.hold = {"move": Vector2(local.x, -local.z).limit_length(1.0)}


func _put(at: Vector2, v: Vector3) -> void:
	@warning_ignore("unsafe_method_access")
	_c.game.player.reset_to(_c.game.ctx.terrain.drop_point(at.x, at.y, 1.05), v)
	@warning_ignore("unsafe_method_access")
	_c.game.camera.snap(v if v.length() > 0.1 else Vector3.FORWARD)


# The mark lies where the ball would be if it rolled on. Out of its ring means a ring's width from there.
func _gets_out(hz: int, speed: float, how: String) -> void:
	var way := Vector3.RIGHT
	_put(LEVEL, way * speed)
	_steer(way)
	await _c.ticks(roundi(hz * 0.1))
	@warning_ignore("unsafe_method_access")
	var from: Vector3 = _c.game.player.ball_position()
	@warning_ignore("unsafe_method_access")
	var v: Vector3 = _c.game.player.planar_velocity()
	var turn := Vector3.BACK if how == "side" else -way
	for i in roundi(_least * hz):
		_steer(way if i < TURNS_AFTER_S * hz else turn)
		await physics_frame
	@warning_ignore("unsafe_method_access")
	var off: Vector3 = _c.game.player.ball_position() - from - v * _least
	var ring := float(Fisher.FISH.throw_radius)
	@warning_ignore("return_value_discarded")
	t.check("%d Hz: from %.0f m/s %s is out in time" % [hz, speed, how], Vector2(off.x, off.z).length() > ring, "%.1f m of %.1f" % [Vector2(off.x, off.z).length(), ring])


func _meets() -> Node3D:
	_c.game.ctx.calm = false
	_put(_plan.at + Vector2(0.0, -40.0), Vector3(0.0, 0.0, 14.0))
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
	@warning_ignore("unsafe_property_access")
	var home := Vector3(rogue.place.at[0], 0.0, rogue.place.at[1])
	var warned := 0
	var shown := false
	for i in roundi(THROW_WITHIN_S * hz):
		@warning_ignore("unsafe_method_access")
		var ball: Vector3 = _c.game.player.ball_position()
		var back := home - ball
		back.y = 0.0
		# To and fro on its ground, another way every five seconds.
		_steer(back.normalized() if back.length() > 35.0 else Vector3.BACK.rotated(Vector3.UP, 1.3 * floorf(i / (5.0 * hz))))
		await physics_frame
		@warning_ignore("unsafe_method_access", "unsafe_property_access")
		var mark: Node3D = rogue.telegraph() if rogue.act in [rogue.Act.LIFT, rogue.Act.THROW] else null
		if mark == null:
			# Left behind it drops what it had lifted, and nothing lands.
			warned = 0
			continue
		if warned == 0:
			@warning_ignore("unsafe_method_access", "unsafe_property_access")
			shown = _c.game.camera.cam.is_position_in_frustum(mark.center + Vector3.UP)
		warned += 1
		@warning_ignore("unsafe_property_access")
		if rogue.act == rogue.Act.THROW:
			# What is in the air has warned for its winding up already.
			@warning_ignore("unsafe_method_access", "unsafe_property_access")
			warned += roundi(float(rogue.FISH.throw_beats) * rogue.beat() * hz)
			break
	@warning_ignore("return_value_discarded")
	t.check("%d Hz: a throw warns %.1f s at the least" % [hz, Aim.LEAST_HURTS_S], warned >= (Aim.LEAST_HURTS_S - 0.05) * hz, "%.2f s" % (warned / float(hz)))
	@warning_ignore("return_value_discarded")
	t.check("%d Hz: and its mark is in the picture" % hz, shown)


# Out of sight it is gone the moment it is sent home, and waits at its place to be met again.
func _went_home(rogue: Variant) -> bool:
	if is_instance_valid(rogue):
		return rogue.leaving and rogue.sent_home
	@warning_ignore("unsafe_method_access")
	return _c.game.world.rogue_plan.has("kept")


func _lets_go(hz: int) -> void:
	var rogue := await _meets()
	if not t.check("%d Hz: (premise) it is still there" % hz, is_instance_valid(rogue)):
		return
	@warning_ignore("unsafe_property_access")
	rogue.hp = rogue.max_hp * 0.8
	@warning_ignore("unsafe_property_access")
	var had: float = rogue.hp / rogue.max_hp
	@warning_ignore("unsafe_property_access")
	var away := Vector2(rogue.place.at[0], rogue.place.at[1]) + Vector2(_ground + 25.0, 0.0)
	# Rammed on the way out: the two are still at it.
	@warning_ignore("unsafe_property_access")
	_put(Vector2(rogue.place.at[0], rogue.place.at[1]), Vector3.RIGHT * ROLL_MPS)
	await _c.ticks(2)
	@warning_ignore("unsafe_method_access")
	rogue.on_struck("ram", "", {})
	var stays_s := 0.0
	@warning_ignore("unsafe_property_access")
	while is_instance_valid(rogue) and not rogue.leaving and stays_s < Rival.AT_IT_S + 1.0:
		if absf(stays_s - Rival.AT_IT_S + 1.0) < 0.5 / hz:
			@warning_ignore("unsafe_method_access", "unsafe_property_access")
			rogue.begin_act(rogue.Act.LIFT)
		_put(away, Vector3.RIGHT * ROLL_MPS)
		await physics_frame
		stays_s += 1.0 / hz
	@warning_ignore("return_value_discarded")
	t.check("%d Hz: just rammed, it stays with the ball" % hz, stays_s > Rival.AT_IT_S - 0.2, "%.1f s" % stays_s)
	_steer(Vector3.RIGHT)
	@warning_ignore("unsafe_method_access")
	var before: float = _c.game.player.planar_velocity().length()
	@warning_ignore("return_value_discarded")
	t.check("%d Hz: past its ground it lets the ball go" % hz, _went_home(rogue))
	@warning_ignore("return_value_discarded", "unsafe_method_access")
	t.check("%d Hz: and what it had begun is over" % hz, not is_instance_valid(rogue) or rogue.telegraph() == null)
	await _c.ticks(3)
	@warning_ignore("return_value_discarded", "unsafe_method_access")
	t.check("%d Hz: the ball keeps its speed" % hz, _c.game.player.planar_velocity().length() > before - 0.5)
	@warning_ignore("return_value_discarded", "unsafe_method_access")
	t.check("%d Hz: its bar goes" % hz, _c.game.hud.boss_plate == null or not _c.game.hud.boss_plate.rogue())
	for i in roundi(GONE_WITHIN_S * hz):
		_put(away, Vector3.ZERO)
		await physics_frame
		@warning_ignore("unsafe_method_access")
		if not is_instance_valid(rogue) or rogue.is_home():
			break
	@warning_ignore("return_value_discarded", "unsafe_method_access")
	t.check("%d Hz: it goes home, or out of sight" % hz, not is_instance_valid(rogue) or rogue.is_home())
	var again := await _meets()
	# In the middle of a leap home it comes down first.
	for i in 5 * hz:
		@warning_ignore("unsafe_property_access")
		if not is_instance_valid(again) or not again.leaving:
			break
		_put(_plan.at + Vector2(0.0, -40.0), Vector3.ZERO)
		await physics_frame
	@warning_ignore("unsafe_property_access")
	if t.check("%d Hz: back at its place it is met again" % hz, is_instance_valid(again) and not again.leaving):
		@warning_ignore("return_value_discarded", "unsafe_property_access")
		t.check("%d Hz: with what it had lost" % hz, absf(again.hp / again.max_hp - had) < 0.02, "%.2f of %.2f" % [again.hp / again.max_hp, had])
