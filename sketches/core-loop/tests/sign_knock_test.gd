extends "res://tests/support/stay_company_rig.gd"

# A sign on a post and the mast of a relay answer the ball in the tick it runs into them (src/world/crew_sign.gd,
# src/world/relay_stake.gd, src/core/lean.gd). A slow ball makes a sign lean over and swing back, a fast one lays it down
# at once, the way the ball goes. The mast always stands again. Each touch is heard once, in iron or in timber.
# smoke: timeout=300s
# PLANT --plant-late -> [over by a hand's breadth within 0.1 s]
# PLANT --plant-mute -> [heard once]
# PLANT --plant-stiff -> [the mast leans]
# PLANT --plant-ahead -> [it falls out of the way of the lens]
# PLANT --plant-lies -> [a slow ball]

const CrewSign := preload("res://src/world/crew_sign.gd")
const RelayStake := preload("res://src/world/relay_stake.gd")
const Activities := preload("res://src/world/activities.gd")
const EventKinds := preload("res://src/core/event_kinds.gd")
const SfxBank := preload("res://src/presentation/sfx_bank.gd")
const SLOW := 5.0
const FAST := 24.0

var _heard := []


func _initialize() -> void:
	if T.plant_active("--plant-late"):
		_plant(CrewSign, "const FALL_PUSH := 0.4", "const FALL_PUSH := 0.0")
	if T.plant_active("--plant-ahead"):
		_plant(CrewSign, "const FALL_ON := 0.5", "const FALL_ON := 50.0")
	if T.plant_active("--plant-lies"):
		_plant(CrewSign, "const FALL_MPS := 10.0", "const FALL_MPS := 1.0")
	if T.plant_active("--plant-stiff"):
		_plant(RelayStake, "const LEANS := 0.08", "const LEANS := 0.0")
	if T.plant_active("--plant-mute"):
		_plant(Activities, "			ctx.events.world_fact.emit(knock, ball)", "			pass")
	_run.call_deferred()


func _plant(script: Resource, was: String, now: String) -> void:
	var code := script as GDScript
	assert(code.source_code.contains(was))
	code.source_code = code.source_code.replace(was, now)
	code.reload()


func _run() -> void:
	await _start("sign_knock_test")
	for hz: int in [60, 90, 120]:
		for style: String in ["steel", "boards", "pennant"]:
			_alone(style, hz)
			for speed: float in [11.0, 16.0, 24.0, 40.0]:
				_before_the_lens(style, hz, speed)
	for fact: String in ["sign_knocked", "wheel_knocked"]:
		t.check("the bank has %s" % fact, SfxBank.TRIM_DB.has(EventKinds.WORLD_ROWS[fact]["sound"]))
	g.events.world_fact.connect(func(kind: String, _at: Vector3) -> void:
		if kind in ["sign_knocked", "wheel_knocked"]:
			_heard.append(kind))
	for stage: int in [1, 3, 5]:
		await _enter(stage, true)
		await _in_park(stage)
	g.free()
	quit(t.verdict())


# Rolls a ball past the middle of a sign that stands by itself.
func _alone(style: String, hz: int) -> void:
	for speed: float in [SLOW, FAST]:
		var told := "%s, %d Hz, %.0f m/s" % [style, hz, speed]
		var post: CrewSign = CrewSign.make("cross", Color.WHITE, CrewSign.WIDTH_M, CrewSign.CENTRE_M, {"sign": style})
		root.add_child(post)
		var lean := post.get_node("Lean") as Node3D
		var velocity := Vector3(0.0, 0.0, speed)
		var ball := Vector3(0.5, 1.0, -6.0)
		var knocks := 0
		var since := -1
		var soon := 0.0
		var most := 0.0
		var way := Vector3.ZERO
		for i in int(12.0 / speed * hz) + 4 * hz:
			if post.brush(ball, velocity):
				knocks += 1
				since = 0
			ball += velocity / hz
			post._process(1.0 / hz)
			var angle := lean.basis.y.angle_to(Vector3.UP)
			if since >= 0:
				since += 1
				if since <= int(0.1 * hz):
					soon = maxf(soon, angle)
			if angle > most:
				most = angle
				way = lean.basis.y
		var left := lean.basis.y.angle_to(Vector3.UP)
		t.check("%s: struck once" % told, knocks == 1, str(knocks))
		t.check("%s: the way the ball goes" % told, way.dot(post.global_basis.inverse() * Vector3.BACK) > 0.0, str(way))
		if speed < CrewSign.FALL_MPS or speed == SLOW:
			t.check("%s: a slow ball makes it lean and it stands straight again" % told, not post.fallen and most > 0.05 and left < 0.0001, "%.3f, left %.3f" % [most, left])
		else:
			t.check("%s: a fast ball lays it down" % told, post.fallen and left > 1.4, "%.2f" % left)
		# 0.05 rad is 33 cm at the height of its picture.
		t.check("%s: over by a hand's breadth within 0.1 s" % told, soon > 0.05, "%.3f" % soon)
		post.free()


# The lens follows the ball 6 to 10 m behind it. The falling picture never comes nearer to it than the standing one.
func _before_the_lens(style: String, hz: int, speed: float) -> void:
	var post: CrewSign = CrewSign.make("cross", Color.WHITE, CrewSign.WIDTH_M, CrewSign.CENTRE_M, {"sign": style})
	root.add_child(post)
	var head := post.get_node("Lean/Head") as Node3D
	var up := head.global_position
	var velocity := Vector3(0.0, 0.0, speed)
	var ball := Vector3(0.5, 1.0, -4.0)
	var short := 0.0
	for i in int(20.0 / speed * hz):
		post.brush(ball, velocity)
		ball += velocity / hz
		post._process(1.0 / hz)
		for back: float in [6.0, 8.0, 10.0]:
			var lens := Vector3(ball.x, 4.0, ball.z - back)
			var least := Vector2(up.x - lens.x, up.y - lens.y).length()
			short = maxf(short, least - lens.distance_to(head.global_position))
	t.check("%s, %d Hz, %.0f m/s: it falls out of the way of the lens" % [style, hz, speed], post.fallen and short < 0.3, "%.2f m nearer than standing" % short)
	post.free()


func _in_park(stage: int) -> void:
	for i in 1800:
		if g.world.activities.is_built():
			break
		await physics_frame
	var signs := 0
	for s in g.world.activities.sites:
		var post: CrewSign = s.view.sign_post
		if signs < 2 and post.visible and not post.fallen:
			signs += 1
			var told := "stage %d, the sign of %s" % [stage, s.id]
			var slow: Array = await _past(post.global_position, SLOW)
			t.check("%s: heard once" % told, slow == [post.knock_fact()] and not post.fallen, str(slow))
			var fast: Array = await _past(post.global_position, FAST)
			t.check("%s: a fast ball lays it down, heard once" % told, fast == [post.knock_fact()] and post.fallen, str(fast))
		if is_instance_valid(s.stake_post):
			await _mast(s.stake_post, "stage %d, the mast" % stage)
	t.check("stage %d has signs" % stage, signs > 0)


func _mast(mast: RelayStake, told: String) -> void:
	var stand := mast.find_child("Stand", true, false) as Node3D
	for speed: float in [SLOW, FAST]:
		var heard: Array = await _past(mast.global_position, speed, stand)
		t.check("%s, %.0f m/s: heard once" % [told, speed], heard == ["wheel_knocked"], str(heard))
		t.check("%s, %.0f m/s: the mast leans" % [told, speed], _most > 0.006 and _most < 0.1, "%.4f" % _most)
	await _ticks(4 * Engine.physics_ticks_per_second)
	t.check("%s stands straight again" % told, stand.basis.y.angle_to(Vector3.UP) < 0.0001)


var _most := 0.0


# Holds the ball on a line past the foot, whatever stands around it.
func _past(foot: Vector3, speed: float, stand: Node3D = null) -> Array:
	var hz := Engine.physics_ticks_per_second
	var at := foot + Vector3(0.4, 0.0, -6.0)
	g.player.reset_to(at + Vector3(0.0, 1.0, -6.0))
	await _ticks(4)
	_heard.clear()
	_most = 0.0
	for i in int(12.0 / speed * hz):
		at.z += speed / hz
		var here := Vector3(at.x, foot.y + 1.0, at.z)
		g.player.reset_to(here, Vector3(0.0, 0.0, speed))
		g.player.body().global_position = here
		await physics_frame
		if stand != null:
			_most = maxf(_most, stand.basis.y.angle_to(Vector3.UP))
	return _heard.duplicate()


func _ticks(n: int) -> void:
	for i in n:
		await physics_frame
