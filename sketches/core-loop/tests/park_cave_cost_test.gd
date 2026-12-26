# smoke: solo timeout=600s fixed-fps=90
extends "res://tests/park_cave_sides_test.gd"

# Lowering the lid of a cave-in is cheap: one body goes down, no solid of it is set again inside its body, and the far
# machines are told the new ground a few times, not every tick. The lid passes none of its own speed on to a ball on it.
# PLANT --plant-shapes -> [no solid is set again]: every solid of the lid is moved by itself, as it was once
# PLANT --plant-told -> [told the ground]: every tick tells the machines
# PLANT --plant-push -> [passes on no speed]: the lid says that it moves

const HZ := 90
const TOLD_AT_MOST := 12
# On this slope a ball left alone starts to roll. It must do so alike on a lid that stands and on one that sinks.
const ROLLS_ALIKE := 0.5


func _run() -> void:
	t = T.new("park_cave_cost_test")
	_build_park()
	_add_ball()
	Engine.physics_ticks_per_second = HZ
	var solids := _solids()
	var ticks := int(FILL_S * HZ)
	_rest()
	for tick in ticks:
		await physics_frame
	var still: Vector3 = ball.body().linear_velocity
	# As the game does while the event still warns.
	EventGround.ready_roof(roof)
	for tick in HZ:
		await physics_frame
	_rest()
	var moved := 0
	var told := {}
	for tick in ticks:
		var drop := DEPTH_M * (tick + 1) / ticks
		_lower(drop)
		for solid: CollisionShape3D in solids:
			moved += int(solid.position != solids[solid])
		var said: float = w.terrain.roof_offsets(1)[0]
		if T.plant_active("--plant-told"):
			said = -drop
		told[said] = true
		await physics_frame
	t.eq("no solid is set again inside its body while the lid sinks", moved, 0)
	t.check("the far machines are told the ground at most %d times" % TOLD_AT_MOST, told.size() <= TOLD_AT_MOST, "%d times in %d ticks" % [told.size(), ticks])
	t.near("the last time they are told the whole depth", float(told.keys()[-1]), -DEPTH_M)
	var sunk: Vector3 = ball.body().linear_velocity
	var apart := Vector2(sunk.x - still.x, sunk.z - still.z).length()
	t.check("a sinking lid passes on no speed to the ball on it", apart < ROLLS_ALIKE, "%s on a lid that stands, %s on one that sinks" % [still.snappedf(0.01), sunk.snappedf(0.01)])
	var end := ball.ball_position()
	t.near("the ball went down with it", end.y - tuning.RADIUS, _ground(Vector2(end.x, end.z)), 0.1)
	ball.free()
	w.free()
	quit(t.verdict())


func _rest() -> void:
	ball.reset_to(Vector3(CENTRE.x, _ground(CENTRE) + tuning.RADIUS + 0.02, CENTRE.y), Vector3.ZERO)


func _solids() -> Dictionary:
	var out := {}
	for body: Node in [roof.body, roof.lid]:
		for child in body.get_children():
			if child is CollisionShape3D:
				out[child] = child.position
	return out


func _lower(drop: float) -> void:
	EventGround.lower_roof(roof, drop)
	if T.plant_active("--plant-shapes"):
		roof.lid.position = Vector3.ZERO
		for solid: CollisionShape3D in roof.lid.get_children():
			if not solid.has_meta("home"):
				solid.set_meta("home", solid.position)
			solid.position = solid.get_meta("home") + Vector3.DOWN * drop
	if T.plant_active("--plant-push"):
		roof.lid.constant_linear_velocity = Vector3(3.0, 0.0, 0.0)
