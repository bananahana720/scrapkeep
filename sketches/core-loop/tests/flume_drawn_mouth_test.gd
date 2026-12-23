# smoke: solo timeout=240s fixed-fps=90 (rolls a ball through and past the pump's horns at every tilt)
# PLANT --plant-old-space -> [what the ball goes through counts]
extends SceneTree

# What the player sees is what counts. A ball that goes through the drawn mouth of the live horn, with the winding so far
# on that one blow opens the cap, takes the horn with it, at every tilt. A ball that passes a horn without touching it
# does nothing, and a blow against a closed cap is seen, heard and felt.
# `--plant-old-space` counts only a ball high above the floor once the horn has swung half way up.
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const Booms := preload("res://src/combat/flume_booms.gd")
const T := preload("res://tests/support/t.gd")
# The horn's own measures: rim and end of the bell, how far behind its middle and how wide, in the drum's metres.
const RIM := Vector2(-1.9, 4.6)
const NECK := Vector2(1.5, 3.3)
const BALL := 1.0
var t := T.new("flume_drawn_mouth_test")
var hz := Engine.physics_ticks_per_second
var game
var w
var driver
var struck := 0


class OldSpace extends "res://src/combat/flume_booms.gd":
	func touches(index: int, ball: Vector3, spare: float) -> bool:
		return (tip <= 0.5 or ball.y >= 2.5) and super.touches(index, ball, spare)


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for tick in n:
		await physics_frame
		game.run.hp = game.run.max_hp


func _run() -> void:
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	game.ctx.calm = true
	game.flow.force_warden = true
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(1)
	await _frames(3)
	game.events.enemy_struck.connect(func(enemy: Node3D, kind: String, _force: float) -> void:
		struck += int(is_instance_valid(w) and enemy == w and kind == "ram"))
	for speed: float in [25.0, 33.0, 41.0]:
		for tip: float in [0.0, 0.5, 0.7, 1.0]:
			for along: bool in [false, true]:
				await _through(speed, tip, along)
	for aside: float in [4.0, 7.5]:
		await _behind(aside)
	game.free()
	await physics_frame
	quit(t.verdict())


func _begin(phase: int, winding: float) -> void:
	game.player.source.hold = {}
	game.flow.enter_stage(2, Vector3.ZERO, false)
	await _frames(6)
	w = game.flow.warden
	driver = w.mount_driver
	if "--plant-old-space" in OS.get_cmdline_user_args():
		driver.booms = OldSpace.new()
	game.ctx.spawner.strike(w, "ram", 400.0)
	await _frames(1)
	driver.swing.phase = phase
	driver.swing.return_left = 0.0
	driver.swing.lift = winding
	driver.booms.live = 0


func _tilt(tip: float) -> void:
	# The driver lets the horn sink by itself. Here it stands still.
	driver.swing.rise = 0.5 - sin(asin(1.0 - 2.0 * tip) / 3.0) + 1.0 / hz
	driver.booms.tip = tip
	driver.pressure.warning = 0.0


# How far the ball's skin is from the drawn bell. Below zero they overlap.
func _gap(index: int, ball: Vector3) -> float:
	var booms: Booms = driver.booms
	var before := (Vector3.RIGHT * cos(deg_to_rad(40.0) * booms.tip) + Vector3.UP * sin(deg_to_rad(40.0) * booms.tip)).rotated(Vector3.UP, booms.mouth_yaw(index))
	var away := ball - booms.horn_point(index)
	var back := -away.dot(before)
	var aside := (away + before * back).length()
	var wide := lerpf(RIM.y, NECK.y, clampf(inverse_lerp(RIM.x, NECK.x, back), 0.0, 1.0))
	return Vector2(maxf(0.0, maxf(RIM.x - back, back - NECK.x)), maxf(0.0, aside - wide)).length() - BALL


# Along the floor through the live horn: outwards from the pump, or across, with the mouth turned to the ball.
func _through(speed: float, tip: float, across: bool) -> void:
	var case := "%.0f m/s, tilt %.1f, %s" % [speed, tip, "across" if across else "outwards"]
	await _begin(2 if tip > 0.0 else 1, 0.8)
	_tilt(tip)
	var chunks: int = w.posture_model().chunks
	var middle: Vector3 = driver.pressure.origin
	var out := Vector3.RIGHT.rotated(Vector3.UP, driver.booms.horn_yaw(0))
	var way := out.cross(Vector3.UP) if across else out
	if across:
		driver.booms.mouth_turn[0] = Booms.yaw_of(-way) - driver.booms.horn_yaw(0)
	var mouth: Vector3 = middle + driver.booms.horn_point(0).slide(Vector3.UP)
	game.player.reset_to(mouth - way * 11.0 + Vector3.UP * 1.05, way * speed)
	game.camera.snap(way)
	var nearest := INF
	var took := -1.0
	var touched := -1.0
	for tick in roundi(hz * 24.0 / speed):
		_tilt(tip)
		await _frames(1)
		if not is_instance_valid(w):
			break
		var gap := _gap(0, game.player.shown_position() - middle) if driver.booms.standing[0] else INF
		nearest = minf(nearest, gap)
		if gap < 0.0 and touched < 0.0:
			touched = tick / float(hz)
		if took < 0.0 and w.posture_model().chunks < chunks:
			took = tick / float(hz)
	print("  %s: nearest %.2f m, touched after %.2f s, horn off after %.2f s" % [case, nearest, touched, took])
	t.check(case + ": the ball goes through the horn", nearest < 0.0 or took >= 0.0, "%.2f m" % nearest)
	t.check("what the ball goes through counts", took >= 0.0, case)
	t.check(case + ": in the same moment", took >= 0.0 and (touched < 0.0 or absf(took - touched) < 0.06), "%.2f s after %.2f s" % [took, touched])
	t.eq(case + ": one horn and no more", w.posture_model().chunks, chunks - 1)


# Past the back of a closed horn, on the wall's side of it.
func _behind(aside: float) -> void:
	var case := "%.1f m behind a closed horn" % aside
	await _begin(1, 0.0)
	_tilt(0.0)
	var middle: Vector3 = driver.pressure.origin
	var out := Vector3.RIGHT.rotated(Vector3.UP, driver.booms.horn_yaw(0))
	var way := out.cross(Vector3.UP)
	var by: Vector3 = middle + driver.booms.horn_point(0).slide(Vector3.UP) + out * (aside - 4.0)
	game.player.reset_to(by - way * 12.0 + Vector3.UP * 1.05, way * 26.0)
	game.camera.snap(way)
	struck = 0
	var nearest := INF
	for tick in roundi(hz * 0.9):
		driver.pressure.warning = 0.0
		await _frames(1)
		nearest = minf(nearest, _gap(0, game.player.shown_position() - middle))
	print("  %s: nearest %.2f m, winding %.2f, blows felt %d" % [case, nearest, driver.swing.lift, struck])
	if nearest > 0.3:
		t.near(case + ": passing by does nothing", driver.swing.lift, 0.0, 0.001)
		t.eq(case + ": and nothing is felt", struck, 0)
	else:
		t.near(case + ": a touch winds one notch", driver.swing.lift, driver.Swing.RAM, 0.001)
		t.eq(case + ": and it is felt", struck, 1)
	t.check(case + ": is a case of its own", nearest > 0.3 if aside > 6.0 else nearest < 0.0, "%.2f m" % nearest)
