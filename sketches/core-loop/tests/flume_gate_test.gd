# PLANT --plant-stiff-leaf -> [a fast ball never meets solid steel]
extends SceneTree

# The flaps in the drum's outlet, stepped by hand at 60, 90 and 120 Hz. `--plant-stiff-leaf` hides the ball's speed from them.
const Gate := preload("res://src/combat/flume_gate.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const T := preload("res://tests/support/t.gd")

const FAR := Vector3(-20.0, 1.0, 0.0)
var t := T.new("flume_gate_test")


func _initialize() -> void:
	_run_all.call_deferred()


func _run_all() -> void:
	for hz: int in [60, 90, 120]:
		_closes(hz)
		_never_touches(hz)
		_lets_go(hz)
		_gives_way(hz)
		_holds_slow(hz)
		_shuts_nobody_out(hz)
	_leans()
	await _ends()
	t.check("every flap covers the outlet", is_equal_approx(Gate.WIDTH * Gate.COUNT, 51.0))
	quit(t.verdict())


func _gate() -> Gate:
	var gate := Gate.new()
	root.add_child(gate)
	return gate


func _run(gate: Gate, hz: int, seconds: float, ball: Vector3, hold := true) -> void:
	for i in roundi(hz * seconds):
		gate.step(1.0 / hz, ball, Vector3.ZERO, hold)


func _closes(hz: int) -> void:
	var gate := _gate()
	var foamed: Array[int] = []
	var began := []
	gate.foams.connect(func(_at: Vector3) -> void: foamed.append(0))
	for i in hz * 4:
		gate.step(1.0 / hz, FAR, Vector3.ZERO, true)
		for k in Gate.COUNT:
			if gate.flaps[k].up > 0.0 and began.size() == k:
				began.append(float(i) / hz)
	t.check("shut at %d Hz" % hz, gate.shut())
	t.eq("each flap foams once", foamed.size(), Gate.COUNT)
	t.eq("each flap rises", began.size(), Gate.COUNT)
	t.check("the first foams before it rises", began[0] >= Gate.WARN - 2.0 / hz)
	for k in range(1, began.size()):
		t.check("one after the other", began[k] - began[k - 1] >= Gate.APART - 2.0 / hz)
	gate.free()


# A ball that races for the outlet from any spot, at any speed, never meets a flap on its way up.
func _never_touches(hz: int) -> void:
	for speed: float in [15.0, 24.0, 30.0, 40.0]:
		for start: float in [0.0, 0.4, 0.8, 1.2, 1.6, 2.0]:
			for index in Gate.COUNT:
				var gate := _gate()
				_run(gate, hz, start, FAR)
				var goal := Vector3(Gate.HINGE + Gate.LENGTH + 6.0, 1.0, Gate.FIRST + Gate.WIDTH * (index + 0.5))
				var way := (goal - FAR).normalized()
				var ball := FAR
				var nearest := INF
				while ball.x < Gate.HINGE:
					gate.step(1.0 / hz, ball, way * speed, true)
					for k in Gate.COUNT:
						if gate.flaps[k].rising and gate.flaps[k].up < 1.0:
							nearest = minf(nearest, Gate.gap(k, ball))
					ball += way * speed / hz
				t.check("a moving flap keeps clear", nearest >= Gate.SPARE - speed / hz - 0.01,
						"%.1f m at %.0f m/s, flap %d, %.1f s" % [nearest, speed, index, start])
				gate.free()
	var gate := _gate()
	_run(gate, hz, 3.0, Vector3(20.0, 1.0, 0.0))
	t.eq("a ball at the sill keeps the flap down", gate.flaps[4].up, 0.0)
	gate.free()


# How far the ball's middle is from a leaf that stands, or INF with none in its way.
func _steel(gate: Gate, ball: Vector3) -> float:
	var nearest := INF
	for k in Gate.COUNT:
		if not gate.flaps[k].rising:
			continue
		var to: Vector3 = gate.flaps[k].body.transform.affine_inverse() * ball
		var at := Vector3(clampf(to.x, -Gate.WIDTH * 0.5, Gate.WIDTH * 0.5), 0.0, clampf(to.z, -Gate.LENGTH, 0.0))
		nearest = minf(nearest, to.distance_to(at))
	return nearest


# A fast ball, rolling or falling, straight or across, in the middle of a leaf or on a seam, finds the leaf lying flat.
func _gives_way(hz: int) -> void:
	var stiff := "--plant-stiff-leaf" in OS.get_cmdline_user_args()
	for speed: float in [16.0, 22.0, 30.0, 40.0]:
		for aside: float in ([0.0] if speed < 20.0 else [-40.0, 0.0, 40.0]):
			for down: float in [0.0, 12.0]:
				for place: float in [1.5, 2.0, 2.1, 2.5]:
					var gate := _gate()
					_run(gate, hz, 4.0, FAR)
					var way := Vector3.RIGHT.rotated(Vector3.UP, deg_to_rad(aside)) * speed + Vector3.DOWN * down
					var meet := Vector3(Gate.HINGE + 0.5, 1.0 + down * 0.05, Gate.FIRST + Gate.WIDTH * place)
					var ball := meet - way * 0.6
					var fell := [0]
					gate.falls.connect(func(_at: Vector3) -> void: fell[0] += 1)
					var nearest := INF
					while ball.x < Gate.HINGE + Gate.LENGTH + 1.0:
						gate.step(1.0 / hz, ball, Vector3.ZERO if stiff else way, true)
						ball += way / hz
						ball.y = maxf(ball.y, Tuning.RADIUS)
						nearest = minf(nearest, _steel(gate, ball))
					var label := "%d Hz, %.0f m/s at %.0f degrees, falling %.0f, at %.1f" % [hz, speed, aside, down, place]
					t.check("a fast ball never meets solid steel", nearest >= Tuning.RADIUS - 0.02, "%.2f m: %s" % [nearest, label])
					t.check("only the leaves in its way fall", fell[0] >= 1 and fell[0] <= 2, "%d: %s" % [fell[0], label])
					gate.free()
	var gate := _gate()
	_run(gate, hz, 4.0, FAR)
	for i in hz:
		gate.step(1.0 / hz, Vector3(Gate.HINGE - 1.0, 1.0, 0.0), Vector3.RIGHT * 30.0, true)
	t.eq("a knocked leaf lies down", gate.flaps[4].up, 0.0)
	_run(gate, hz, 4.0, FAR)
	t.check("it rises again behind the ball", gate.shut())
	gate.free()


func _holds_slow(hz: int) -> void:
	var gate := _gate()
	_run(gate, hz, 4.0, FAR)
	for way: Vector3 in [Vector3.RIGHT * 12.0, Vector3(4.0, 0.0, 30.0), Vector3.LEFT * 30.0]:
		for i in hz / 4:
			gate.step(1.0 / hz, Vector3(Gate.HINGE - 0.7, 1.0, 0.0), way, true)
		t.check("a slow or passing ball finds the leaf standing", gate.shut(), str(way))
	gate.free()


# A ball that knocks one leaf flat, comes to rest just outside and rolls back in beside it finds no leaf in its way.
func _shuts_nobody_out(hz: int) -> void:
	for far: float in [Gate.LENGTH - 0.5, Gate.LENGTH + 1.5]:
		var gate := _gate()
		_run(gate, hz, 4.0, FAR)
		var ball := Vector3(Gate.HINGE - 4.0, 1.0, Gate.FIRST + Gate.WIDTH * 4.5)
		while ball.x < Gate.HINGE + far:
			gate.step(1.0 / hz, ball, Vector3.RIGHT * 17.0, true)
			ball.x += 17.0 / hz
		var way := Vector3(-2.0, 0.0, -6.0)
		var nearest := INF
		while ball.x > Gate.HINGE - 3.0:
			gate.step(1.0 / hz, ball, way, true)
			ball += way / hz
			nearest = minf(nearest, _steel(gate, ball))
		t.check("no leaf holds a ball out", nearest >= Tuning.RADIUS - 0.02, "%.2f m, %d Hz, %.1f m past the hinges" % [nearest, hz, far])
		_run(gate, hz, 4.0, FAR)
		t.check("they shut again behind it", gate.shut())
		gate.free()


func _lets_go(hz: int) -> void:
	var gate := _gate()
	_run(gate, hz, 4.0, FAR)
	_run(gate, hz, 0.5, FAR, false)
	t.check("drops when the player dies", gate.flaps.all(func(flap) -> bool: return flap.up == 0.0))
	_run(gate, hz, 4.0, FAR)
	t.check("rises for the next try", gate.shut())
	_run(gate, hz, 0.5, Vector3(Gate.HINGE + Gate.LENGTH + 3.0, 1.0, 0.0))
	t.check("drops when the ball is out", gate.flaps.all(func(flap) -> bool: return flap.up == 0.0))
	_run(gate, hz, 4.0, Vector3(Gate.HINGE + 2.0, 1.0, 0.0))
	t.check("stays down in the doorway", gate.flaps[4].up == 0.0)
	_run(gate, hz, 4.0, FAR)
	gate.tear()
	_run(gate, hz, 1.0, FAR)
	t.check("torn for good", gate.torn and gate.flaps.all(func(flap) -> bool: return flap.foam() == 0.0))
	gate.free()


# How the leaves stand: out of the drum, and never into it.
func _leans() -> void:
	var gate := _gate()
	_run(gate, 90, 4.0, FAR)
	for flap in gate.flaps:
		var tip: Vector3 = flap.body.transform * Vector3(0.0, 0.0, -Gate.LENGTH)
		t.near("the tip leans out", tip.x, Gate.HINGE + Gate.LENGTH * cos(Gate.RAISED), 0.01)
		t.near("the tip stands high", tip.y, Gate.LENGTH * sin(Gate.RAISED), 0.01)
	_run(gate, 90, 1.0, FAR, false)
	var tip: Vector3 = gate.flaps[0].body.transform * Vector3(0.0, 0.0, -Gate.LENGTH)
	t.near("lying, it reaches out of the drum", tip.x, Gate.HINGE + Gate.LENGTH, 0.01)
	t.near("lying, it is flush", tip.y, 0.0, 0.01)
	gate.free()


func _seconds(s: float) -> void:
	for i in roundi(s * Engine.physics_ticks_per_second):
		await physics_frame


# The water takes the middle leaves first and the rest a second later. Then the whole outlet is open.
func _ends() -> void:
	var gate := _gate()
	_run(gate, 90, 4.0, FAR)
	gate.tear()
	await _seconds(0.75)
	var flat := []
	for flap in gate.flaps:
		flat.append((flap.body.transform * Vector3(0.0, 0.0, -Gate.LENGTH)).y < 0.05)
	t.eq("the neighbours of the torn leaf lie flat first", flat, [false, false, false, true, false, true])
	await _seconds(1.0)
	for i in Gate.COUNT:
		var tip: Vector3 = gate.flaps[i].body.transform * Vector3(0.0, 0.0, -Gate.LENGTH)
		t.check("leaf %d leaves the way free" % i, tip.y < 0.05 or i == Gate.TORN)
	t.check("nothing solid is left", gate.flaps.all(func(flap) -> bool: return flap.shapes.all(func(shape) -> bool: return shape.disabled)))
	gate.free()
