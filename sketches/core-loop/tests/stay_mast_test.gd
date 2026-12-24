# smoke: fixed-fps=60 (every wait is counted in physics frames; none reads the wall clock)
extends "res://tests/support/stay_rig.gd"

# The low masts of the islands' sails (src/world/stay_mast.gd): a ball goes through one exactly as if it were not there,
# at 48 m/s and slowly, and it flies apart. Its sail comes down, the step and its finds stay, a sail raised later opens on
# the ground, and a stage entered again has every mast standing. The high mast stays as it is.

const MASTS := [{"at": [312, -19], "size": [1.2, 10, 1.2]}, {"at": [262, -12], "size": [1.2, 16.5, 1.2]}]
const HIGH := {"at": [280, -5], "size": [1.6, 58, 1.6]}
const CLOTHS := [[312, -19], [280, -5], [262, -12]]
const FROM_M := 14.0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _start("stay_mast_test")
	var row: Dictionary = g.ctx.terrain.map_for(5).park.stay_rows[0]
	for i in CLOTHS.size():
		row.steps[i].piece.at = CLOTHS[i]
	for i in MASTS.size():
		for speed in [48.0, 6.0]:
			await _through(row, i, speed)
	await _sails(row)
	g.free()
	quit(t.verdict())


# The path of a ball that rolls at a mast's place.
func _roll(at: Array, speed: float) -> Array:
	await _enter(5, true)
	var from := _on_ground([at[0], at[1] - FROM_M]) + Vector3.UP * 1.2
	g.player.reset_to(from, Vector3(0, 0, speed))
	var path := []
	for i in int(1.4 * FROM_M / speed * Engine.physics_ticks_per_second):
		await physics_frame
		path.append([g.player.ball_position(), g.player.state.velocity])
	return path


func _through(row: Dictionary, index: int, speed: float) -> void:
	var at: Array = MASTS[index].at
	var id := "kite_sails_mast_%d" % (index + 1)
	row.stands = [HIGH]
	var open := await _roll(at, speed)
	row.stands = MASTS + [HIGH]
	await _enter(5, true)
	var pieces = g.ctx.destructibles
	t.eq("mast %d stands when a stage begins" % (index + 1), pieces.state_of(id), "intact")
	var path := await _roll(at, speed)
	var off := range(open.size()).map(func(i): return open[i][0].distance_to(path[i][0]))
	var slower := range(open.size()).map(func(i): return open[i][1].distance_to(path[i][1]))
	t.check("a ball at %.0f m/s goes through mast %d as if it were not there" % [speed, index + 1], off.max() < 0.01 and slower.max() < 0.05,
		"%.3f m and %.3f m/s apart" % [off.max(), slower.max()])
	var near := path.map(func(tick): return Vector2(tick[0].x - at[0], tick[0].z - at[1]).length())
	t.check("and mast %d flies apart at %.0f m/s" % [index + 1, speed], g.ctx.destructibles.state_of(id) == "shattered",
		"%.1f m from it at the nearest, from %s to %s" % [near.min(), path[0][0], path[-1][0]])


func _sails(row: Dictionary) -> void:
	row.stands = MASTS + [HIGH]
	await _enter(5, true)
	var place := _place()
	t.check("the high mast is no breakable", not g.ctx.destructibles.has_piece("kite_sails_mast_3"))
	var beside: Vector3 = _on_ground([320, -23]) + Vector3.UP * 1.2
	var hz := Engine.physics_ticks_per_second
	place.raise()
	place.raise()
	await _hold(beside, hz, 3.0, func(): return false)
	var up := float(place.find_child("Yard", true, false).global_position.y)
	g.ctx.destructibles.hit_piece("kite_sails_mast_1", "ram", 0.0, place.hit_at(), Vector3.FORWARD, 20.0)
	g.ctx.destructibles.hit_piece("kite_sails_mast_2", "ram", 0.0, place.hit_at(), Vector3.FORWARD, 20.0)
	await _hold(beside, hz, 1.5, func(): return false)
	var down := float(place.find_child("Yard", true, false).global_position.y)
	t.check("the sail of a broken mast comes down", place.fallen(0) == 1.0 and up - down > 5.0, "from %.1f to %.1f" % [up, down])
	t.eq("the one on the high mast stays up", place.fallen(1), 0.0)
	t.eq("and the steps still count", place.step, 2)
	t.check("a sail without its mast still opens when it is raised", place.raise() and place.step == 3)
	await _hold(beside, hz, 3.0, func(): return false)
	t.eq("on the ground", [place.shown(2), place.fallen(2)], [1.0, 1.0])
