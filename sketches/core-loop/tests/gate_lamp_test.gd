# smoke: fixed-fps=90 timeout=600s (six parks, one won fight each, the first at three clocks)
extends SceneTree

# After a won fight the goal line asks for a gate, and the amber goal lamp has to say where one is. In every park,
# from the moment the line asks and wherever the ball lies round the fight's place, looking at the gates or away
# from them: one gate has the lamp and keeps it. In the picture the lamp hangs over that gate's arch, on the yard
# mast or on the screen; outside the picture an arrow with the arch on its lamp points to it. The mast stands beside
# the arch, out of every way through.
# PLANT --plant-top    -> [the lamp hangs over the arch]
# PLANT --plant-mouth  -> [the mast stands clear of every way through]

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")

const RATES := {1: [60, 90, 120], 2: [90], 3: [90], 4: [90], 5: [90], 6: [90]}
# Seconds the line may ask before the lamp is there.
const LATE_S := 0.3
const RINGS := [15.0, 40.0]
const SPOTS := 4
# How far beside the middle of the arch the lamp may hang, in metres and in pixels.
const OVER_M := 1.5
const OVER_PX := 45.0
# Within this the gate and its name fill the picture by themselves.
const CLOSE_M := 48.0
const SETTLE_S := 0.5
const HALF_ARCH := 4.0
const FOOT := 1.0

var _t := T.new("gate_lamp_test")
var _game
var _source := Intent.Scripted.new()


func _initialize() -> void:
	if not _t.refused:
		_run.call_deferred()


func _run() -> void:
	_game = Game.new()
	_game.test_mode = true
	_game.table = Game.LAUNCH_TABLE
	root.size = Vector2i(1920, 1080)
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	_game.ctx.calm = true
	_game.player.source = _source
	_game.flow.press_start()
	_game.flow.choose_class(0)
	_game.flow.force_warden = true
	await _ticks(3)
	for stage: int in RATES:
		for hz: int in RATES[stage]:
			Engine.physics_ticks_per_second = hz
			await _park(stage, hz)
	Engine.physics_ticks_per_second = 60
	quit(_t.verdict())


func _park(stage: int, hz: int) -> void:
	_game.flow.enter_stage(stage, Vector3.ZERO, false)
	for i in 1200:
		if _game.run.stage == stage and _game.ctx.terrain.is_ready(stage) and is_instance_valid(_game.flow.warden):
			break
		await physics_frame
	await _ticks(20)
	var label := "%s %d Hz" % [_game.ctx.terrain.map().title, hz]
	var warden = _game.flow.warden
	if not _t.check("%s: a Warden stands" % label, is_instance_valid(warden)):
		return
	var home: Vector3 = warden.global_position
	_put(home + Vector3(RINGS[0], 0.0, 0.0), home)
	await _ticks(20)
	warden.give_out()
	for i in 3 * hz:
		if not _game.flow.sealed:
			break
		await physics_frame
	if not _t.eq("%s: the fight is won" % label, _game.flow.state_name(), "gates"):
		return
	# As soon as the line asks.
	var asked := -1
	var there := -1
	for i in 5 * hz:
		await physics_frame
		if _game.flow.state_name() != "gates":
			break
		if asked < 0 and _marks().objective_id == "roll_gate":
			asked = i
		if asked >= 0 and _lamp_shown():
			there = i
			break
	_t.check("%s: the lamp is there when the line asks" % label, asked >= 0 and there >= 0 and float(there - asked) / hz <= LATE_S,
		"after %.2f s" % (float(there - asked) / hz) if there >= 0 else "never")
	for i in 4 * hz:
		if _game.build.gates.visible:
			break
		await physics_frame
	if hz != 90:
		return
	var offers: Array = _game.build.gates.offers.duplicate()
	_foot(label, offers)
	var first := Vector3.INF
	var missing: Array[String] = []
	var astray: Array[String] = []
	var hops: Array[String] = []
	var seen := {"mast": 0, "lamp": 0, "arrow": 0}
	var middle: Vector3 = offers[offers.size() >> 1]["at"]
	for ring: float in RINGS:
		for k in SPOTS:
			var way := Vector3(cos(TAU * k / SPOTS), 0.0, sin(TAU * k / SPOTS))
			var spot := home + way * ring
			for look: Vector3 in [middle, spot * 2.0 - middle]:
				_put(spot, look)
				await _ticks(roundi(SETTLE_S * hz))
				if _game.flow.state_name() != "gates":
					break
				await process_frame
				var place := "%.0f m, %.0f deg, looking %s" % [ring, rad_to_deg(TAU * k / SPOTS), "there" if look == middle else "away"]
				var mark := _read(offers)
				if mark.is_empty():
					missing.append(place)
					continue
				seen[mark.by] += 1
				if mark.wrong != "":
					astray.append("%s: %s" % [place, mark.wrong])
				if first == Vector3.INF:
					first = mark.gate
				elif not first.is_equal_approx(mark.gate):
					hops.append(place)
	_t.check("%s: from everywhere round the fight something shows where a gate is" % label, missing.is_empty(), str(missing))
	_t.check("%s: the lamp hangs over the arch, or its arrow carries the arch" % label, astray.is_empty(), str(astray))
	_t.check("%s: the lamp keeps its gate" % label, first.is_finite() and hops.is_empty(), str(hops))
	print("%s: %s" % [label, seen])


func _marks():
	return _game.hud.edge_markers


func _camera() -> Camera3D:
	return _game.camera.cam


func _lamp_shown() -> bool:
	return _game.world.goal_mast.seen(_camera(), 0.0) or _marks().shown().any(func(mark): return mark.has("lamp") or (mark.has("dir") and not mark.has("head")))


# Which gate the goal mark names now, by what, and what is wrong with it. Empty: nothing names one.
func _read(offers: Array) -> Dictionary:
	var cam := _camera()
	var mast = _game.world.goal_mast
	var ball: Vector3 = _game.player.shown_position()
	var held := _nearest(offers, mast.lamp_at()) if mast.visible else Vector3.INF
	for mark in _marks().shown():
		if mark.has("dir") and not mark.has("head"):
			return {"by": "arrow", "gate": held, "wrong": "" if mark.get("glyph", "") == "obj_gate" else "the arrow's lamp has no arch"}
		if mark.has("lamp") and mark.strength > 0.9:
			var best := INF
			var gate := Vector3.INF
			for offer in offers:
				var top := cam.unproject_position(offer.at + Vector3.UP * 9.0)
				var foot: Vector2 = mark.lamp + Vector2(0.0, 32.0 * mark.scale)
				if T.plant_active("--plant-top"):
					foot.y = 0.0
				# An arch above the free part of the picture has its lamp at the top of that part, in line with it.
				if top.y < foot.y and not T.plant_active("--plant-top"):
					top.y = maxf(top.y, _marks().view_rect(root.get_visible_rect().size).position.y + 64.0 * mark.scale)
				if foot.distance_to(top) < best:
					best = foot.distance_to(top)
					gate = offer.at
			return {"by": "lamp", "gate": gate, "wrong": "" if best <= OVER_PX else "the lamp hangs %.0f px from the nearest arch" % best}
	if mast.visible and mast.seen(cam, 1.0):
		var off := Vector2(mast.lamp_at().x - held.x, mast.lamp_at().z - held.z).length()
		return {"by": "mast", "gate": held, "wrong": "" if off <= OVER_M else "the mast's lamp hangs %.1f m beside the arch" % off}
	# Close by, a gate in the open picture is its own sign.
	for offer in offers:
		var at: Vector3 = offer.at + Vector3.UP * 3.5
		if held.is_finite() and offer.at.is_equal_approx(held) and ball.distance_to(at) < CLOSE_M and _marks().in_sight(cam, at):
			return {"by": "mast", "gate": held, "wrong": ""}
	return {}


func _nearest(offers: Array, to: Vector3) -> Vector3:
	var best := Vector3.INF
	for offer in offers:
		if Vector2(offer.at.x - to.x, offer.at.z - to.z).length() < Vector2(best.x - to.x, best.z - to.z).length():
			best = offer.at
	return best


func _foot(label: String, offers: Array) -> void:
	var mast = _game.world.goal_mast
	var foot: Vector3 = mast.global_position
	if T.plant_active("--plant-mouth"):
		foot = offers[0].at
	var blocked: Array[String] = []
	for offer in offers:
		var rel: Vector3 = foot - offer.at
		var beside := absf(rel.dot((offer.facing as Vector3).cross(Vector3.UP).normalized()))
		if beside < HALF_ARCH + FOOT * 0.5:
			blocked.append("%.1f m beside the middle of a gate" % beside)
	_t.check("%s: the mast stands clear of every way through" % label, mast.visible and blocked.is_empty(), str(blocked) if mast.visible else "no mast stands")
	_t.check("%s: the mast stands on the ground" % label, mast.visible and absf(foot.y - _nearest(offers, foot).y) <= 1.5,
		"%.1f m off the gate's floor" % (foot.y - _nearest(offers, foot).y))


func _put(at: Vector3, look: Vector3) -> void:
	var foot: Vector3 = _game.ctx.terrain.drop_point(at.x, at.z, 1.05)
	_game.player.reset_to(foot, Vector3.ZERO)
	_game.player.body().global_position = foot
	_game.camera.snap(((look - foot) * Vector3(1.0, 0.0, 1.0)).normalized())


func _ticks(n: int) -> void:
	for i in n:
		await physics_frame
