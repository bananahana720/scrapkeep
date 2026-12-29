extends "res://tests/waking_foot_test.gd"

# smoke: timeout=900s fixed-fps=15 (every wait is counted in physics frames)

# PLANT --plant-old-place -> [every ball that left the last floor comes back on open ground]
# PLANT --plant-old-place -> [every ball that left the last floor reaches the climb by steering alone]
# PLANT --plant-blind-return -> [on the first three floors a ball comes back beside the machine, its carts and every mark]

# A ball that leaves the arena of the Waking comes back where it can roll on. On the last floor: thrown out in 24
# directions, returned by the fall below the deck and by the bound beyond the rim. It lands before the foot of the climb,
# keeps its speed, the view is not turned, and it rides within ten seconds by nothing but its look and forward.
# On the first three floors it lands clear of the machine, the carts, an open plate and every mark that is lit.
# Evidence limit: a player of one idea. Returned balls are placed outside, not thrown over the rim.

const DIRECTIONS := 24
const OUT_AT := 19.0
const RIDES_IN := 10.0

var shut: Array[String] = []
var late: Array[String] = []
var slowed: Array[String] = []
var turned: Array[String] = []
var slowest := 0.0


func _suite_name() -> String:
	return "waking_return_test"


func _judge() -> void:
	for hz: int in [90, 60, 120]:
		Engine.physics_ticks_per_second = hz
		for caller: String in ["fall", "bound"]:
			for i in DIRECTIONS:
				await _leaves(caller, i * TAU / DIRECTIONS, hz)
	print("return: %d balls, the slowest rode after %.1f s" % [DIRECTIONS * 6, slowest])
	t.check("every ball that left the last floor comes back on open ground", shut.is_empty(), "%d: %s" % [shut.size(), "; ".join(shut.slice(0, 12))])
	t.check("every ball that left the last floor reaches the climb by steering alone", late.is_empty(), "%d: %s" % [late.size(), "; ".join(late.slice(0, 12))])
	t.check("a returned ball keeps its speed", slowed.is_empty(), "; ".join(slowed.slice(0, 6)))
	t.check("the view is not turned", turned.is_empty(), "; ".join(turned.slice(0, 6)))
	Engine.physics_ticks_per_second = 90
	await _other_floors()


func _leaves(caller: String, angle: float, hz: int) -> void:
	_calm()
	hands.hold = {}
	var way := _out(angle)
	_look(way)
	await physics_frame
	var looked: float = game.ctx.camera.yaw
	var beyond: Vector3 = way * 44.0 + (Vector3.DOWN * 10.5 if caller == "fall" else Vector3.UP * 3.0)
	ball.reset_to(boss.arena_center() + beyond, way * OUT_AT)
	if caller == "bound":
		boss.hold_ball_in()
	else:
		for i in 6:
			await physics_frame
			if _rel().y > 0.0:
				break
	if T.plant_active("--plant-old-place"):
		var old := way * 26.0
		ball.reset_to(boss.arena_center() + old + Vector3.UP * 2.0, -way * OUT_AT)
	var from := _rel()
	var name := "%s %d Hz, %.2f rad" % [caller, hz, angle]
	var where := f.ramp_angle(from)
	var far := Vector2(from.x, from.z).length()
	if where < Floors.RAMP_ARC + 0.1 or where > TAU - 0.1 or absf(far - Floors.ENTRY) > 5.0 or from.y < 0.5:
		shut.append("%s to r %.1f, %.2f rad, %.1f m up" % [name, far, where, from.y])
	var speed: float = Vector2(ball.state.velocity.x, ball.state.velocity.z).length()
	if speed < OUT_AT * 0.95:
		slowed.append("%s: %.1f m/s" % [name, speed])
	if absf(angle_difference(looked, game.ctx.camera.yaw)) > 0.01:
		turned.append(name)
	var began := Engine.get_physics_frames()
	if await _climbs(RIDES_IN):
		slowest = maxf(slowest, (Engine.get_physics_frames() - began) / float(hz))
	else:
		var here := _rel()
		late.append("%s: r %.1f, %.2f rad, %.1f m up" % [name, Vector2(here.x, here.z).length(), f.ramp_angle(here), here.y])
	hands.hold = {}


# Asked four times a second while each floor works on a ball that rolls round, in every direction it could have left by.
func _other_floors() -> void:
	var bad: Array[String] = []
	var asked := 0
	var in_the_way := 0
	for floor_number: int in [1, 2, 3]:
		boss.exit_arena()
		game.flow.in_arena = true
		boss.enter_arena(Vector3.ZERO)
		boss.jump_to_phase(floor_number)
		f = boss.floors
		await _ticks(180)
		if floor_number == 2:
			f.leaves[0] = Floors.TORN
			f.repairs.append(0)
		for i in 80:
			_look(_rel().rotated(Vector3.UP, PI * 0.5) * Vector3(1, 0, 1))
			hands.hold = {"move": Vector2(0, 1)}
			await _ticks(22)
			if boss.phase != floor_number:
				break
			f.opening = 3 if i % 10 == 9 else -1
			for j in DIRECTIONS:
				var way := _out(j * TAU / DIRECTIONS)
				var near: Vector3 = boss.arena_center() + way * 44.0
				var plain := way * 26.0
				var at: Vector3 = (boss.rescue_point(near) - boss.arena_center()) * Vector3(1, 0, 1)
				if T.plant_active("--plant-blind-return"):
					at = plain
				asked += 1
				in_the_way += int(_blocked(plain, floor_number) != "")
				var why := _blocked(at, floor_number)
				if why != "":
					bad.append("floor %d, %.2f rad: %s" % [floor_number, j * TAU / DIRECTIONS, why])
			f.opening = -1
	print("return: %d places asked on floors 1 to 3; %d of the old ones were in the way of something" % [asked, in_the_way])
	t.check("the old place was in the way of something often enough to judge", in_the_way > 20, str(in_the_way))
	t.check("on the first three floors a ball comes back beside the machine, its carts and every mark", bad.is_empty(), "%d: %s" % [bad.size(), "; ".join(bad.slice(0, 10))])


func _blocked(at: Vector3, floor_number: int) -> String:
	if f.opening >= 0 and Floors.sector(at) == f.opening:
		return "over the open plate"
	if floor_number < 3 and at.distance_to(f.hump) < 8.0:
		return "the machine"
	if floor_number == 2:
		for cart: Vector3 in f.brood:
			if at.distance_to(cart) < 3.0:
				return "a cart"
	var deck: Vector3 = boss.arena_center() + Vector3.UP * (f.floor_height(floor_number) + 1.0)
	for mark in boss.active_hazards():
		if mark.contains(deck + at):
			return "a mark: %s" % mark.attack_id
	return ""


func _ticks(count: int) -> void:
	for i in count:
		await physics_frame
