extends SceneTree
# smoke: fixed-fps=60

# A ball that hangs in a gap and only creeps along it is set free too (core/wedge_rescue.gd, Pen). The rescue counts by the
# area the ball does not leave, not by the last half metre.
#   held    without the rescue it creeps more than half a metre and gets nowhere;
#   freed   after 6 s of pushing all round, at 60, 90 and 120 Hz: at rest, on ground it had rolled over, outside the area;
#   never   in a room it can cross, with only two ways pushed, against a current, and beside something that moves: a gate
#           that may open, a machine. Each case is played again with its one rule taken out, and then the ball is moved.
# PLANT --plant-no-pen -> [60 Hz: the ball is set free]
# PLANT --plant-always -> [the ball is left alone], every rule out at once

const Rig := preload("res://tests/support/wedge_rig.gd")
const T := preload("res://tests/support/t.gd")

const RATES := [60, 90, 120]
const PENNED_S := 6.0
const LATEST_S := 8.0
const AREA_M := 6.0

var t := T.new("wedge_rescue_gap_test")
var rig: Rig


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var usual := Engine.physics_ticks_per_second
	rig = Rig.new(self)
	rig.light()
	for hz: int in RATES:
		Engine.physics_ticks_per_second = hz
		await _held("%d Hz" % hz)
		await _freed("%d Hz" % hz)
	Engine.physics_ticks_per_second = usual
	await _never("a room it can cross", _room, [["_fast_s > FAST_MOST_S", "false"]])
	await _never("only two ways", _two_ways, [["failed.size() >= ROUND and ", ""]])
	await _never("against a current", _current, [["world.pushes_at(ball)", "false"]])
	await _never("a gate may open", _gate, [[" or body is AnimatableBody3D", ""]])
	await _never("machines stand round it", _machines, [[" or body.is_in_group(\"enemy\")", ""]])
	rig.free_all()
	quit(t.verdict())


# What a stuck player does, one way after the other, a second each. Returns where the ball was put, and after how long.
func _all_round(seconds: float) -> Array:
	var spent := [0.0]
	for i in roundi(seconds):
		var turned := TAU * ((i * 3) % 8) / 8.0
		var to: Vector3 = await rig.push(Vector2(sin(turned), cos(turned)), 1.0, {}, func() -> void: spent[0] += 1.0 / Engine.physics_ticks_per_second)
		if to.is_finite():
			return [to, spent[0]]
	return [Vector3.INF, spent[0]]


func _held(label: String) -> void:
	rig.gap()
	rig.rescue = null
	await rig.into_gap()
	var from := rig.at()
	var far := 0.0
	for way: Vector2 in [Rig.AHEAD, Rig.BACK, Rig.RIGHT, Rig.LEFT, Rig.AHEAD]:
		await rig.push(way, 1.0)
		far = maxf(far, rig.at().distance_to(from))
	rig.clear()
	t.check("%s: without the rescue it creeps and gets nowhere" % label, far > 0.5 and far < AREA_M, "%.2f m in 5 s" % far)


func _freed(label: String) -> void:
	rig.gap()
	rig.rescue = Rig.planted([["if _pen.due() and", "if false and"]] if T.plant_active("--plant-no-pen") else [])
	await rig.into_gap()
	var from := rig.at()
	var out: Array = await _all_round(12.0)
	rig.clear()
	var to: Vector3 = out[0]
	if not t.check("%s: the ball is set free" % label, to.is_finite(), "from %s" % from):
		return
	t.check("%s: not before 6 s, nor long after" % label, out[1] >= PENNED_S - 0.02 and out[1] <= LATEST_S, "%.2f s" % out[1])
	t.check("%s: outside the area, on ground it had rolled over" % label,
		to.distance_to(from) > AREA_M and absf(to.y - Rig.REST.y) < 0.1 and to.z <= 0.5 and to.z > from.z, "%s from %s" % [to, from])
	await rig.wait(0.5)
	t.check("%s: at rest" % label, rig.at().distance_to(to) < 0.25, "%.2f m on in half a second" % rig.at().distance_to(to))


# `play` returns where the rescue put the ball, INF when it left it alone.
func _never(label: String, play: Callable, without: Array) -> void:
	var always := T.plant_active("--plant-always")
	rig.rescue = Rig.planted(without if always else [])
	var to: Vector3 = await play.call()
	rig.clear()
	t.check("%s: the ball is left alone" % label, not to.is_finite(), "put at %s" % to)
	if always:
		return
	rig.rescue = Rig.planted(without)
	to = await play.call()
	rig.clear()
	t.check("%s: without the rule it is moved" % label, to.is_finite())


# Four walls six metres apart, with the ball held to each of three in turn.
func _room() -> Vector3:
	rig.put(Rig.REST + Vector3(0.0, 0.0, 14.0), Vector3.FORWARD * 8.0)
	await rig.push(Rig.AHEAD, 0.6)
	for side: float in [-1.0, 1.0]:
		rig.box(Vector3(8.0, 6.0, 0.6), Transform3D(Basis.IDENTITY, Vector3(0.0, 3.0, -14.0 + side * 3.3)))
		rig.box(Vector3(0.6, 6.0, 8.0), Transform3D(Basis.IDENTITY, Vector3(side * 3.3, 3.0, -14.0)))
	var middle := Vector3(0.0, Rig.REST.y, -14.0)
	while rig.at().distance_to(middle) > 0.1:
		rig.put(rig.at().move_toward(middle, 2.0))
		await rig.tick()
	for i in 5:
		var to: Vector3 = await rig.push([Rig.AHEAD, Rig.RIGHT, Rig.BACK, Rig.LEFT][i % 4], 2.0)
		if to.is_finite():
			return to
	return Vector3.INF


func _two_ways() -> Vector3:
	rig.gap()
	await rig.into_gap()
	for i in 5:
		var to: Vector3 = await rig.push(Rig.LEFT if i % 2 == 0 else Rig.RIGHT, 2.0)
		if to.is_finite():
			return to
	return Vector3.INF


func _current() -> Vector3:
	rig.gap()
	await rig.into_gap()
	rig.ctx.root.world.pushes = true
	var out: Array = await _all_round(10.0)
	rig.ctx.root.world.pushes = false
	return out[0]


func _gate() -> Vector3:
	rig.gap(func(size: Vector3, lies: Transform3D) -> void: rig.box(size, lies, AnimatableBody3D.new()))
	await rig.into_gap()
	return (await _all_round(10.0))[0]


func _machines() -> Vector3:
	rig.gap(func(size: Vector3, lies: Transform3D) -> void: rig.box(size, lies).add_to_group("enemy"))
	await rig.into_gap()
	return (await _all_round(10.0))[0]
