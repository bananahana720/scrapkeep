extends SceneTree

# smoke: timeout=300s fixed-fps=60 (every wait is counted in physics frames)

# PLANT --plant-weak-way-back -> [a ball that is led back keeps its speed, 34 m/s]
# PLANT --plant-edge-lets-go -> [a ball that hops onto the edge stays in the hall]
# PLANT --plant-low-bend -> [a ball rolled out at 40 m/s keeps half its speed]
# PLANT --plant-rope-pushed -> [a ball on its rope is left alone]

# A ball thrown out over the rim of the Waking is led back in by a push, the same on its way out and back.
# It is thrown from the air over the highest floor, straight and slanting, at three clock rates.
# Hard throws that come down on the rim and hop onto its edge stay in the hall, and a ball rolled out fast comes back fast.
# Its speed over the ground where it comes in again is held against the speed it went out with, at the same distance.

const Game := preload("res://src/game.gd")
const Harness := preload("res://tests/doubles/module_harness.gd")
const Waking := preload("res://src/boss/waking.gd")
const T := preload("res://tests/support/t.gd")

const SPEEDS := [20.0, 34.0, 45.0]
const SLANTS := [0.0, 20.0, 40.0]
const KEEPS := 0.05
# Throws that left the hall while a ball on the edge was let go: the way out, how far out and how high it
# starts, its slant, its speed over the ground and upwards.
const HARD := [
	[0.076, 21.445, 3.576, -23.022, 25.255, 11.916],
	[0.611, 17.367, 3.503, -62.585, 41.682, 13.982],
	[0.826, 16.522, 7.831, 46.75, 28.396, 8.424],
	[1.985, 28.023, 7.219, 45.486, 26.041, 2.348],
	[2.427, 21.6, 4.696, -42.264, 22.278, 10.636],
	[2.81, 17.818, 7.753, 61.077, 42.346, 6.164],
	[2.854, 26.939, 6.782, 67.733, 39.693, 3.927],
	[3.293, 25.103, 6.729, -48.084, 34.926, 6.079],
	[5.671, 22.721, 4.506, 42.252, 31.474, 11.539],
	[5.949, 25.809, 13.068, -66.502, 34.614, -2.164],
]
const ROLLED_MPS := 40.0
const ROLLED_KEEPS := 0.5

var t := T.new("waking_rim_throw_test")
var game
var boss
var ball


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	game = Game.new()
	game.test_mode = true
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	Harness.boot(game)
	Harness.enter_world(game, 2)
	boss = Harness.module(game, 2)
	ball = game.player
	game.run.max_hp = 100000.0
	game.run.hp = 100000.0
	if T.plant_active("--plant-low-bend"):
		_cut_ledge(range(1, 9).map(func(j): return lerpf(pow(j / 8.0, 3.0), j / 8.0, 0.35)))
	var shares := {}
	var farthest := 0.0
	for hz: int in [90, 60, 120]:
		Engine.physics_ticks_per_second = hz
		for speed: float in SPEEDS:
			for slant: float in SLANTS:
				var way := await _throw(speed, slant)
				print("throw %3d Hz %2d m/s %2d deg: out with %.1f m/s, in with %.1f m/s, farthest %.1f m" % [hz, speed, slant, way.x, way.y, way.z])
				shares.get_or_add(speed, []).append(way.y / way.x if way.x > 0.0 else 0.0)
				farthest = maxf(farthest, way.z)
	var gone := []
	var slow := []
	var above: float = boss.rim.above
	for hz: int in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		if T.plant_active("--plant-edge-lets-go"):
			boss.rim.above = INF
		for k in HARD.size():
			if await _leaves(HARD[k]):
				gone.append("%d at %d Hz" % [k, hz])
		for k in 8:
			# Each starts another part of a tick's way further in, so that it meets the bend at another place.
			var kept := await _rolled(TAU * (k + 0.3) / 8.0, 25.0 - ROLLED_MPS / hz * k / 8.0)
			if kept < ROLLED_KEEPS:
				slow.append("%.2f at %d Hz" % [kept, hz])
	t.check("a ball that hops onto the edge stays in the hall", gone.is_empty(), ", ".join(gone))
	t.check("a ball rolled out at 40 m/s keeps half its speed", slow.is_empty(), ", ".join(slow))
	boss.rim.above = above
	Engine.physics_ticks_per_second = 90
	for speed: float in SPEEDS:
		t.check("a ball that is led back keeps its speed, %d m/s" % speed, shares[speed].all(func(s): return absf(s - 1.0) <= KEEPS),
			" ".join(shares[speed].map(func(s): return "%.3f" % s)))
	t.check("no thrown ball gets beyond the rim", farthest < Waking.PAD_RADIUS + 1.0, "%.1f m" % farthest)
	ball.reset_to(boss.arena_center() + Vector3.UP * (boss.floors.floor_height(boss.phase) + 16.0) + Vector3.BACK * 32.0, Vector3.BACK * 20.0)
	for i in 3:
		await physics_frame
	ball.kit.hooked = not T.plant_active("--plant-rope-pushed")
	boss.lead_back(Vector3.BACK * 33.0, 16.0)
	t.check("a ball on its rope is left alone", ball.body().external_accel == Vector3.ZERO, str(ball.body().external_accel))
	ball.kit.hooked = false
	game.free()
	quit(t.verdict())


# The speed over the ground on the way out and in where the push begins, and how far out it came.
func _throw(speed: float, slant: float) -> Vector3:
	boss.floors.next_attack = boss.floors.age + 1000.0
	boss.floors.age = minf(boss.floors.age, 1.0)
	var way := Vector3.BACK.rotated(Vector3.UP, deg_to_rad(slant)) * speed
	var deck: float = boss.floors.floor_height(boss.phase)
	ball.reset_to(boss.arena_center() + Vector3.UP * (deck + 16.0) + Vector3.BACK * 24.0, way + Vector3.UP * 14.0)
	var out := Vector3.ZERO
	var was := 24.0
	for i in 2 * Engine.physics_ticks_per_second:
		await physics_frame
		var far: float = ((ball.shown_position() - boss.arena_center()) * Vector3(1, 0, 1)).length()
		out.z = maxf(out.z, far)
		if was < boss.rim.FROM and far >= boss.rim.FROM and out.x == 0.0:
			out.x = ball.planar_velocity().length()
		elif out.x > 0.0 and far < boss.rim.FROM:
			out.y = ball.planar_velocity().length()
			break
		if T.plant_active("--plant-weak-way-back") and far < was:
			boss.rim.let_go()
			ball.add_external_accel(Vector3.BACK * 40.0)
		was = far
	return out


# How far from the middle of the hall the ball is, INF when it is out of the hall.
func _far_out() -> float:
	var at: Vector3 = ball.shown_position() - boss.arena_center()
	var far := Vector2(at.x, at.z).length()
	return INF if far > Waking.PAD_RADIUS + 1.0 or at.y < boss.floors.floor_height(boss.phase) - 2.0 else far


func _start(way: float, far: float, high: float, slant: float, speed: float, up: float) -> void:
	boss.floors.next_attack = boss.floors.age + 1000.0
	boss.floors.age = minf(boss.floors.age, 1.0)
	var out := Vector3(sin(way), 0.0, cos(way))
	ball.reset_to(boss.arena_center() + Vector3.UP * (boss.floors.floor_height(boss.phase) + 1.02 + high) + out * far,
		out.rotated(Vector3.UP, deg_to_rad(slant)) * speed + Vector3.UP * up)


func _leaves(throw: Array) -> bool:
	_start(throw[0], throw[1], throw[2], throw[3], throw[4], throw[5])
	for i in 4 * Engine.physics_ticks_per_second:
		await physics_frame
		if _far_out() == INF:
			return true
	return false


# The share of its speed a ball has when it comes back in over the foot of the rim.
func _rolled(way: float, far_out: float) -> float:
	_start(way, far_out, 0.0, 0.0, ROLLED_MPS, 0.0)
	var went := false
	for i in 5 * Engine.physics_ticks_per_second:
		await physics_frame
		var far := _far_out()
		went = went or far > Waking.BANK_IN + 0.5
		if went and far < Waking.BANK_IN - 0.5:
			return ball.planar_velocity().length() / ROLLED_MPS
	return 0.0


# The rim with another ledge: how much of a climb of 2 m lies behind each even step from the lip to the wall.
func _cut_ledge(climbs: Array) -> void:
	var cut: PackedVector2Array = Waking.bank_profile().slice(0, -1)
	var lip := cut[-1]
	for j in climbs.size():
		cut.append(Vector2(lerpf(lip.x, Waking.PAD_RADIUS, (j + 1.0) / climbs.size()), lerpf(lip.y, 7.0, climbs[j])))
	for j in cut.size():
		cut[j].y += Waking.PAD_THICK * 0.5
	boss.floor_bodies()[boss.phase].get_node("RimBank").shape.set_faces(Waking.bank_faces(cut))
