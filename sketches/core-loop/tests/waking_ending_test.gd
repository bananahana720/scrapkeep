# smoke: timeout=600s
extends SceneTree

const Game := preload("res://src/game.gd")
const Harness := preload("res://tests/doubles/module_harness.gd")
const Finale := preload("res://src/boss/waking_finale.gd")
const Stage := preload("res://src/boss/waking_stage.gd")
const Floors := preload("res://src/boss/waking_floors.gd")
const T := preload("res://tests/support/t.gd")

# The last scene as the player's own camera sees it, with nobody at the controls: the ball leaves
# the last bolt to six sides, and rolls along the bank from six places. The machine stands on free
# ground, clear of the bank all round. It strikes when it and its hammer are in the picture, the
# bolts hop when some of them are, and it speaks when it is seen, or after four seconds. From the
# blow on it does not move. The view is never turned.
# --plant-old-place puts it where it used to stand: beyond the ball along the view, wall or no wall.
#
# Evidence limit: points on the screen, headless. Whether something stands before them is for the film.

const LEVEL := 0.6

var t := T.new("waking_ending_test")
var game
var boss
var waited_out := {"strike": 0, "knock": 0}
var seen_at := {"strike": 0, "knock": 0}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	game = Game.new()
	game.test_mode = true
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	for side in 6:
		await _roll_on(side, 26.0 if side % 2 == 0 else 14.0, false)
		await _roll_on(side, 24.0 if side % 2 == 1 else 12.0, true)
	t.check("most blows are seen, the rest come after four seconds", seen_at.strike >= 8 and seen_at.strike + waited_out.strike == 12, "seen %d, waited out %d" % [seen_at.strike, waited_out.strike])
	t.check("the hop of the bolts is seen, or comes after four seconds", seen_at.knock >= 8 and seen_at.knock + waited_out.knock == 12, "seen %d, waited out %d" % [seen_at.knock, waited_out.knock])
	t.check("every check was reached", t.checks == 50, "%d of 50" % t.checks)
	game.free()
	quit(t.verdict())


func _roll_on(side: int, speed: float, along_bank: bool) -> void:
	Harness.boot(game)
	Harness.enter_world(game, 2)
	boss = Harness.module(game, 2)
	boss.jump_to_phase(4)
	for i in 30:
		await physics_frame
	var f: Floors = boss.floors
	var from := f.ramp_at(Floors.RAMP_ARC) + Vector3.UP
	var way := (from * Vector3(1, 0, 1)).normalized().rotated(Vector3.UP, TAU * side / 6.0)
	if along_bank:
		from = way * 31.0
		from.y = boss.ground_height_at(boss.arena_center() + from) - boss.arena_center().y + 1.0
		way = way.cross(Vector3.UP)
	game.player.reset_to(boss.arena_center() + from, way * speed)
	game.ctx.camera.snap(way)
	boss.seat_bolt()
	var eye := root.get_camera_3d()
	var yaw: float = game.ctx.camera.yaw
	var name := "side %d, %.0f m/s%s" % [side, speed, ", along the bank" if along_bank else ""]
	var passed := {}
	var clock := 0.0
	var stood := Vector3.INF
	var strayed := 0.0
	var held_since := {}
	var rock := 0.0
	var turned := 0.0
	var heard := 0
	var blind := 0
	var told := 0
	var mark: int = game.presentation.audio.cue_log_total
	while boss.active() and boss.seating() < Finale.KNOCK + 0.5 and clock < 25.0:
		var before: float = boss.seating()
		if T.plant_active("--plant-old-place"):
			boss.stage_at = (game.player.shown_position() - boss.arena_center()) * Vector3(1, 0, 1) + way * 20.0
		await physics_frame
		clock += 1.0 / Engine.physics_ticks_per_second
		turned = maxf(turned, absf(angle_difference(yaw, game.ctx.camera.yaw)))
		var now: float = boss.seating()
		for beat: Array in [["strike", Finale.STRIKE - 0.12], ["knock", Finale.KNOCK]]:
			if now == before and before < beat[1] and before + 0.03 > beat[1]:
				if beat[0] == "strike" and held_since.get("strike", 0.0) > 0.6 and not eye.is_position_in_frustum(boss.machine_at()):
					blind += 1
					told += int(_arrow())
				held_since[beat[0]] = held_since.get(beat[0], 0.0) + 1.0 / Engine.physics_ticks_per_second
			if before < beat[1] and now >= beat[1]:
				var shown := _shown(eye, beat[0])
				passed[beat[0]] = shown
				seen_at[beat[0]] += int(shown)
				if beat[0] == "strike":
					heard = game.presentation.audio.cues_since(mark).filter(func(cue): return cue[1] == "seal_ratchet").size()
				waited_out[beat[0]] += int(not shown and held_since.get(beat[0], 0.0) >= Finale.HELD - 0.05)
		if now >= Finale.STRIKE - 0.12:
			var place: Vector3 = boss.machine_at()
			if not stood.is_finite():
				stood = place
				for i in 24:
					var out := place + Vector3.BACK.rotated(Vector3.UP, TAU * i / 24.0) * (Stage.BODY + Stage.CLEAR)
					rock = maxf(rock, boss.ground_height_at(out) - boss.ground_height_at(boss.arena_center()))
			strayed = maxf(strayed, Vector2(place.x - stood.x, place.z - stood.z).length())
	t.check("it stands clear of the bank: %s" % name, rock < LEVEL and stood.is_finite(), "the ground round it rises %.2f m" % rock)
	t.check("it stands still from the blow on: %s" % name, strayed < 0.05, "%.2f m" % strayed)
	t.check("the view is left alone: %s" % name, turned < 0.02, "%.3f rad" % turned)
	t.check("while it waits unseen the arrow tells where, and it is heard winding: %s" % name,
		told >= blind * 0.95 and heard >= int(held_since.get("strike", 0.0) * 2.0), "arrow for %d of %d ticks, %d sounds" % [told, blind, heard])
	print("RIDE %s: strike %s after %.1f s of waiting, knock %s after %.1f s, whole %.1f s, place %.0f m out" % [name, passed.get("strike"), held_since.get("strike", 0.0), passed.get("knock"), held_since.get("knock", 0.0), clock, Vector2(stood.x - boss.arena_center().x, stood.z - boss.arena_center().z).length()])


func _arrow() -> bool:
	var drawn: bool = game.hud.edge_markers.is_visible_in_tree() and game.hud.edge_markers.modulate.a > 0.5
	return drawn and game.hud.edge_markers.markers(root.get_visible_rect().size).any(func(at): return at.has("dir"))


# Asked of the camera itself, not of the rule the scene goes by.
func _shown(eye: Camera3D, beat: String) -> bool:
	if beat == "strike":
		return eye.is_position_in_frustum(boss.machine_at()) and eye.is_position_in_frustum(boss.finale_props()[0])
	var there := 0
	for at: Vector3 in boss.loose_bolts():
		there += int(eye.is_position_in_frustum(at) and at.distance_to(eye.global_position) < 34.0)
	return there >= 4
