# smoke: fixed-fps=15 timeout=600s (the real Pit, the real ball, headless)
extends SceneTree

# Kest's way out of the Pit, worked by the counterweight: the real ball on the real skip over the last edge.
# A slam takes the skip to the bottom, brings the cage to the top, frees Kest and throws the ball out toward the
# headframe; a touch only moves the machine a little; a ball that rides the skip down, or is parked under or
# behind it, is never held; the end is the same at 60, 90 and 120 steps; a retry puts it back.
# `-- plant_stop` (the lip never drops), `-- plant_rope` (the cage rises and the skip stays) and
# `-- plant_never` (the machine never says it is done) must each turn it red.

const T := preload("res://tests/support/t.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Rig := preload("res://src/world/counterweight_rescue.gd")

const STAGE := 3
const HEADFRAME := Vector2(0.0, 255.0)
const RUN_UP := 34.0
const SLOWEST_OUT := 14.0
const AIM_DEG := 25.0
const ROPE_SLACK := 0.02
const RATES := [60, 90, 120]
const PILOT := "demolitions_caster"


class Stopper:
	extends "res://src/world/counterweight_rescue.gd"

	func _physics_process(delta: float) -> void:
		super(delta)
		gate_open = 0.0
		_pose()


class LooseRope:
	extends "res://src/world/counterweight_rescue.gd"

	func _physics_process(delta: float) -> void:
		super(delta)
		skip_body().global_position.y = _skip_at.y


class NeverDone:
	extends "res://src/world/counterweight_rescue.gd"

	func _arrive() -> void:
		rise = travel
		speed = 0.0
		spent = true


var t
var game
var player
var spec: Dictionary
var rescued: Array = []


func _initialize() -> void:
	t = T.new("counterweight_rescue_test")
	if t.refused:
		return
	_run()


func _run() -> void:
	await _open()
	var rig = game.world.rescue.cage("dig")
	if t.check("the Pit stands its rescue on the counterweight", rig is Rig):
		t.check("the cage starts at the bottom of its travel and nothing marks it", rig.rise == 0.0 and not rig.spent and game.world.rescue.waiting().is_empty())
		t.check("the skip's floor is level with the bench", absf(rig.skip_top().y - rig.ledge().y) < 0.05, "%.2f and %.2f" % [rig.skip_top().y, rig.ledge().y])
		await _touch()
		await _slam()
		await _ride()
		await _parked()
		await _rates()
		await _retry()
	game.free()
	quit(t.verdict())


func _open() -> void:
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	player = game.player
	player.source = Intent.Scripted.new()
	game.events.rescue_completed.connect(func(quest: String): rescued.append(quest))
	game.flow.press_start()
	game.flow.choose_class(0)
	game.ctx.calm = true
	game.flow.enter_stage(STAGE, Vector3.ZERO, false)
	await _frames(90)
	spec = game.ctx.terrain.map().rescue_sites[0]


func _frames(count: int) -> void:
	for i in count:
		await physics_frame


func _seconds(seconds: float) -> void:
	await _frames(roundi(seconds * Engine.physics_ticks_per_second))


# A machine as the stage first stands it, of the planted kind when one is asked for.
func _fresh():
	var site = game.world.rescue
	for c in site.cages:
		c.free()
	site.cages.clear()
	site.forget()
	rescued.clear()
	var args := OS.get_cmdline_user_args()
	var rig = Stopper.new() if "plant_stop" in args else (LooseRope.new() if "plant_rope" in args else (NeverDone.new() if "plant_never" in args else Rig.new()))
	site.add_child(rig)
	rig.setup(game.ctx, site, spec)
	site.cages.append(rig)
	return rig


func _place(at: Vector3, velocity: Vector3) -> void:
	player.source.hold = {}
	player.source.press = {}
	player.reset_to(at, velocity)


func _rope_drift(rig, length: float) -> float:
	return absf((rig.wheel_at().y - (rig.cage_body().global_position.y + Rig.CAGE_TOP)) + PI * Rig.WHEEL_RADIUS
		+ (rig.wheel_at().y - (rig.skip_body().global_position.y + Rig.RING_UP)) - length)


# Rolls at the skip along the chute's line and, asked to, hops and slams onto it, or hops onto it and stays on.
func _drive(rig, speed: float, slam: bool, heft := 1.0, hop := false) -> Dictionary:
	player.heft_of = func() -> float: return heft
	var fwd: Vector3 = rig.forward()
	var centre: Vector3 = rig.skip_top()
	var from: Vector3 = centre - fwd * RUN_UP
	from.y = game.ctx.terrain.height(from.x, from.z) + 1.05
	_place(from, fwd * speed)
	game.camera.snap(fwd)
	var length: float = rig.rope_length()
	var run := {"rise": 0.0, "free": false, "out": 0.0, "off_deg": 180.0, "rope": 0.0, "left": false}
	var hz := float(Engine.physics_ticks_per_second)
	var jumped := -1.0
	for i in roundi(9.0 * hz):
		await physics_frame
		var clock := i / hz
		var ball: Vector3 = player.shown_position()
		var v: Vector3 = player.body().linear_velocity
		var along: float = (ball - centre).dot(fwd)
		var hold := {"move": Vector2(0, 1)} if rig.blows == 0 and along < 0.0 else {}
		if slam:
			if jumped < 0.0 and along > -maxf(5.0, Vector2(v.x, v.z).length() * 0.47):
				jumped = clock
				player.source.press["jump_pressed"] = true
			if jumped >= 0.0 and clock - jumped > 0.3 and rig.blows == 0:
				hold["brake_held"] = true
		if hop and jumped < 0.0 and along > -maxf(5.0, Vector2(v.x, v.z).length() * 0.95):
			jumped = clock
			player.source.press["jump_pressed"] = true
		player.source.hold = hold
		run["rise"] = maxf(run["rise"], rig.rise)
		run["rope"] = maxf(run["rope"], _rope_drift(rig, length))
		var local: Vector3 = ball - rig.skip_top()
		if rig.spent and not run["left"] and (absf(local.dot(fwd)) > 4.3 or absf(local.dot(rig.side())) > 4.0):
			run["left"] = true
			var aim := HEADFRAME - Vector2(ball.x, ball.z)
			run["out"] = Vector2(v.x, v.z).length()
			run["off_deg"] = rad_to_deg(absf(Vector2(v.x, v.z).angle_to(aim)))
			break
	run["free"] = rig.spent
	return run


func _touch() -> void:
	var rig = _fresh()
	var at: Vector3 = rig.skip_top() - rig.forward() * 2.0 + Vector3.UP * 1.05
	_place(at, rig.forward() * 4.0)
	var top := 0.0
	var drift := 0.0
	var length: float = rig.rope_length()
	for i in roundi(5.0 * Engine.physics_ticks_per_second):
		await physics_frame
		top = maxf(top, rig.rise)
		drift = maxf(drift, _rope_drift(rig, length))
	t.check("a light touch moves the pair a metre or two", top >= 1.0 and top <= 3.0, "%.2f m" % top)
	t.check("and lets them sink back without freeing anyone", rig.rise < 0.01 and not rig.spent and rescued.is_empty(), "rise %.2f" % rig.rise)
	t.check("the rope keeps its length through a touch", drift < ROPE_SLACK, "%.3f m" % drift)


func _slam() -> void:
	for heft in [1.0, 3.2]:
		for speed in [14.0, 24.0]:
			var rig = _fresh()
			var run := await _drive(rig, speed, true, heft)
			var id := "a slam at %.0f m/s, heft %.1f" % [speed, heft]
			t.check("%s takes the skip to the bottom and frees Kest" % id, run["free"] and rescued == ["dig"], "rise %.1f of %.1f, %s" % [run["rise"], rig.travel, str(rescued)])
			t.check("%s: the rope keeps its length" % id, run["rope"] < ROPE_SLACK, "%.3f m" % run["rope"])
			t.check("%s leaves the chute rolling toward the headframe" % id, run["left"] and run["out"] >= SLOWEST_OUT and run["off_deg"] <= AIM_DEG,
				"left %s at %.1f m/s, %.0f degrees off" % [run["left"], run["out"], run["off_deg"]])
	t.check("%s is unlocked by the counterweight rescue" % PILOT, game.ctx.profile.has_pilot(PILOT))
	game.world.rescue.complete("dig")
	t.eq("and the rescue is told once", rescued, ["dig"])


# A hop lands on the floor and rides it down while it tips up around the ball.
func _ride() -> void:
	var rig = _fresh()
	var run := await _drive(rig, 24.0, false, 1.0, true)
	t.check("a ball that rides the skip down is not left inside it", run["free"] and run["left"],
		"free %s, left %s, at %.1f m/s" % [run["free"], run["left"], run["out"]])


# A ball parked where the iron comes down gets pushed out by it, and can drive away.
func _parked() -> void:
	var rig = _fresh()
	var fwd: Vector3 = rig.forward()
	var side: Vector3 = rig.side()
	var floor_y: float = rig.skip_top().y - rig.travel - Rig.LIP_REST
	var under: Vector3 = Vector3(rig.skip_top().x, floor_y + 1.05, rig.skip_top().z)
	var spots := {"under the skip": under, "under the skip's far side": under + side * 1.8,
		"between the skip and the rock": under - fwd * 3.6, "under the cage": Vector3(rig.cage_base().x, floor_y + 1.05, rig.cage_base().z)}
	for spot: String in spots:
		rig = _fresh()
		_place(spots[spot], Vector3.ZERO)
		await _seconds(0.3)
		# Up and all the way down again for the cage, all the way down for the skip.
		rig.strike(8.0 if spot == "under the cage" else 60.0, 1.0)
		var deepest := 0.0
		for i in roundi(12.0 * Engine.physics_ticks_per_second):
			await physics_frame
			deepest = maxf(deepest, game.ctx.terrain.height(player.shown_position().x, player.shown_position().z) + 0.6 - player.shown_position().y)
		var before: Vector3 = player.shown_position()
		var moved := 0.0
		for way in [Vector2(0, 1), Vector2(1, 0), Vector2(-1, 0), Vector2(0, -1)]:
			game.camera.snap(fwd)
			player.source.hold = {"move": way}
			await _seconds(1.5)
			moved = maxf(moved, before.distance_to(player.shown_position()))
		var rest: Vector3 = before - rig.skip_top()
		t.check("a ball parked %s is never pinned" % spot, deepest < 0.3 and moved > 3.0, "%.2f m into the ground, pushed to %.1f along %.1f side %.1f up, then drove %.1f m" % [deepest, rest.dot(fwd), rest.dot(side), rest.y, moved])


func _rates() -> void:
	var was := Engine.physics_ticks_per_second
	var ends := []
	for rate: int in RATES:
		Engine.physics_ticks_per_second = rate
		var rig = _fresh()
		await _frames(5)
		var run := await _drive(rig, 14.0, true)
		ends.append([rate, run["free"], run["left"], run["out"]])
	Engine.physics_ticks_per_second = was
	t.check("the same slam ends the same at 60, 90 and 120 steps",
		ends.all(func(e): return e[1] and e[2] and e[3] >= SLOWEST_OUT), str(ends))


func _retry() -> void:
	var rig = _fresh()
	rig.strike(2.0, 1.0)
	await _seconds(0.3)
	t.check("the machine is off its rest", rig.rise > 0.3, "%.2f" % rig.rise)
	game.flow.enter_stage(STAGE, Vector3.ZERO, true)
	await _frames(60)
	var again = game.world.rescue.cage("dig")
	t.check("a retry puts it back", again is Rig and again != rig and again.rise == 0.0 and not again.spent and game.world.rescue.cages.size() == 1)
	again.strike(60.0, 1.0)
	await _seconds(3.0)
	game.flow.enter_stage(STAGE, Vector3.ZERO, true)
	await _frames(60)
	var freed = game.world.rescue.cage("dig")
	t.check("a retry after the rescue finds Kest already out", freed is Rig and freed.spent and absf(freed.rise - freed.travel) < 0.01)
