# smoke: solo timeout=1500s fixed-fps=90
# PLANT --plant-over-names -> [the lamp lies on no name]
# PLANT --plant-line-stays -> [over the edge the line is gone]
# PLANT --plant-bar-stays -> [no bar of a machine in the calm]
extends SceneTree

# What stands on the screen after a win. The hanging lamp makes way for the names of the finds, stays over the arch it means
# and does not come and go. "Roll through a gate" is gone while the ball falls beside the park over open sky, and back once
# it stands on the deck. A machine that roams has no bar while it walks off, until the player hits it. The real parks.
# `--rate=60|90|120`, `--only=names|edge|bar`, `--print` for every place of the lamp.
# Evidence limit: the Warden is made to give out, the ball is set down before the arches or moves on by hand, and the
# names are measured without a picture.

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const SimClock := preload("res://src/core/sim_clock.gd")
const EdgeMarkers := preload("res://src/ui/edge_markers.gd")
const T := preload("res://tests/support/t.gd")

const NAMES := [5, 6, 4]
const FAR := [55.0, 75.0, 100.0, 130.0]
const TURNED := [-25.0, -12.0, 0.0, 12.0, 25.0]
const ROLL_MPS := 12.0
const ROLL_S := 3.0
const STRAYS_PX := 40.0
const JUMPS_PX := 8.0
# One that lasts, not a jolt of the lens.
const FRAMES := 3
const SKY := 6
const ROAMER := "rogue_skip"
const WALKS_S := 12.0

var t := T.new("after_win_signs_test")
var game
var hz := 90
var prints := false


func _initialize() -> void:
	SimClock.ticks = true
	if not t.refused:
		_run.call_deferred()


func _run() -> void:
	var only := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--rate="):
			hz = int(arg.trim_prefix("--rate="))
		elif arg.begins_with("--only="):
			only = arg.trim_prefix("--only=")
		elif arg == "--print":
			prints = true
	Engine.physics_ticks_per_second = hz
	root.size = Vector2i(1600, 900)
	game = Game.new()
	game.test_mode = true
	game.table = "park"
	root.add_child(game)
	while game.flow == null:
		await physics_frame
	game.player.source = Intent.Scripted.new()
	game.flow.press_start()
	game.flow.choose_class(1)
	if only in ["", "names"]:
		for stage: int in NAMES:
			await _names(stage)
	if only in ["", "edge"]:
		await _edge()
	if only in ["", "bar"]:
		await _bar()
	game.free()
	quit(t.verdict())


func _enter(stage: int) -> bool:
	game.flow.enter_stage(stage, Vector3.ZERO, false)
	await _pass(1.0)
	game.run.set_max_hp(100000.0)
	return t.check("stage %d: a Warden holds the park" % stage, is_instance_valid(game.flow.warden))


func _win(spot: Vector3) -> void:
	game.player.reset_to(spot, Vector3.ZERO)
	game.flow.warden.give_out()
	await _pass(2.5)
	t.check("the win opens the way out", game.flow.state_name() == "gates", game.flow.state_name())


# From several distances, the arches at several places in the picture, the ball at rest and then rolling to them.
func _names(stage: int) -> void:
	var label := "stage %d, %d Hz: " % [stage, hz]
	if not await _enter(stage):
		return
	await _win(_before(90.0))
	var marks = game.hud.edge_markers
	# What it is told in the frame is what the picture shows: later the names are placed anew for the next one.
	var drawn: Array[Rect2] = []
	var ask: Callable = marks.find_words
	marks.find_words = func() -> Array[Rect2]:
		drawn.assign(ask.call())
		var none: Array[Rect2] = []
		return none if T.plant_active("--plant-over-names") else drawn
	var seen := 0
	var beside := 0
	var over := {}
	var strays := {}
	var jumps := {}
	for far: float in FAR:
		for turned: float in TURNED:
			var place := "%.0f m, %.0f deg" % [far, turned]
			var spot := _before(far)
			game.player.reset_to(spot, Vector3.ZERO)
			await _pass(1.5)
			game.camera.snap(_onward().rotated(Vector3.UP, deg_to_rad(turned)))
			await _pass(0.6)
			var last := Vector2.INF
			var turns := 0
			var leads := Vector3.INF
			var lies := 0
			var off := 0
			for i in _ticks(ROLL_S):
				if i < hz:
					game.player.reset_to(spot, Vector3.ZERO)
				else:
					game.player.set_velocity_now(_onward() * ROLL_MPS)
				await physics_frame
				await process_frame
				var lamp := _lamp(marks)
				var names: Array[Rect2] = drawn.duplicate()
				if names.is_empty():
					continue
				var now: Vector2 = Vector2.INF if lamp.is_empty() else lamp.aside
				# Another place to lead to is another matter.
				if not lamp.is_empty() and lamp.of != leads:
					leads = lamp.of
					last = now
				turns += int(i > 0 and (now.is_finite() != last.is_finite() or now.is_finite() and now.distance_to(last) > JUMPS_PX))
				last = now
				if lamp.is_empty():
					continue
				seen += 1
				# While it slides to another place it may cross one.
				if lamp.slides:
					continue
				var box := Rect2(lamp.lamp - EdgeMarkers.lamp_room(lamp.scale) * 0.5, EdgeMarkers.lamp_room(lamp.scale))
				beside += int(lamp.aside != Vector2.ZERO)
				lies = lies + 1 if names.any(func(plate: Rect2) -> bool: return plate.intersects(box)) else 0
				if lies >= FRAMES:
					over[place] = [box, names]
				# At the side of the picture it stays in the picture.
				var room: Rect2 = marks.view_rect(marks.get_viewport_rect().size)
				var column := clampf(game.camera.cam.unproject_position(lamp.of).x, room.position.x, room.end.x)
				off = off + 1 if absf(column - lamp.lamp.x) > STRAYS_PX else 0
				if off >= FRAMES:
					strays[place] = roundi(absf(column - lamp.lamp.x))
			# Up once, and gone once near the arches.
			if turns > 2:
				jumps[place] = turns
			if prints:
				print("LAMP %s%s: aside %s, %d turns" % [label, place, last, turns])
	t.check(label + "the lamp hangs among the names", seen > hz * 8, str(seen))
	t.check(label + "and makes way for some", beside > 0 or T.plant_active("--plant-over-names"), str(beside))
	t.eq(label + "the lamp lies on no name", over, {})
	t.eq(label + "it stays over its arch", strays, {})
	t.eq(label + "it does not come and go", jumps, {})
	marks.find_words = ask


func _lamp(marks) -> Dictionary:
	for mark: Dictionary in marks.shown():
		if mark.has("lamp"):
			return mark
	return {}


func _edge() -> void:
	var label := "stage %d, %d Hz: " % [SKY, hz]
	if not await _enter(SKY):
		return
	var spot := _before(30.0)
	await _win(spot)
	t.eq(label + "on the deck the line leads to the arches", game.hud.objective_reading()["id"], "roll_gate")
	var deck: float = game.ctx.terrain.map().sky_below()
	var side := _onward().cross(Vector3.UP)
	var out := spot
	while game.ctx.terrain.height(out.x, out.z) > deck and out.distance_to(spot) < 600.0:
		out += side * 5.0
	out += side * 20.0
	# High over the deck it may still come down on it.
	game.player.reset_to(Vector3(out.x, spot.y + 25.0, out.z), Vector3.ZERO)
	await _pass(0.2)
	t.eq(label + "high in the air the line stays", game.hud.objective_reading()["id"], "roll_gate")
	game.player.reset_to(Vector3(out.x, spot.y + (25.0 if T.plant_active("--plant-line-stays") else -5.0), out.z), Vector3.ZERO)
	var said := 0
	for i in _ticks(0.6):
		await physics_frame
		await process_frame
		if i > 3 and game.hud.objective_reading()["id"] != "":
			said += 1
	t.eq(label + "over the edge the line is gone", said, 0)
	game.player.reset_to(Vector3(spot.x, spot.y + 0.3, spot.z), Vector3.ZERO)
	await _pass(1.0)
	t.eq(label + "back on the deck it leads again", game.hud.objective_reading()["id"], "roll_gate")


func _bar() -> void:
	for stage: int in [3, 5]:
		var label := "stage %d, %d Hz: " % [stage, hz]
		if not await _enter(stage):
			continue
		var spot := _before(60.0)
		game.world.rogue = game.combat.spawn_enemy(ROAMER, game.ctx.terrain.drop_point(spot.x + 14.0, spot.z, 1.5))
		var rogue = game.world.rogue
		game.player.reset_to(spot, Vector3.ZERO)
		for i in _ticks(WALKS_S):
			if _has_bar(rogue):
				break
			game.player.reset_to(spot, Vector3.ZERO)
			await physics_frame
		t.check(label + "before the win it has a bar", _has_bar(rogue))
		await _win(spot)
		var bar := 0
		for i in _ticks(WALKS_S):
			await physics_frame
			if i == 0 and T.plant_active("--plant-bar-stays"):
				game.combat.strike(rogue, "ram", 20.0)
			game.camera.snap((rogue.global_position - spot).slide(Vector3.UP).normalized())
			bar += int(_has_bar(rogue))
		t.eq(label + "no bar of a machine in the calm", bar, 0)
		game.combat.strike(rogue, "ram", 20.0)
		await _pass(0.3)
		t.check(label + "one that the player hits has its bar", _has_bar(rogue))


func _has_bar(rogue) -> bool:
	var plate = game.hud.boss_plate
	return plate != null and is_instance_valid(rogue) and plate.body() == rogue and plate.active()


func _onward() -> Vector3:
	return (game.ctx.terrain.map().gate_slots[0].facing as Vector3).slide(Vector3.UP).normalized()


func _before(far: float) -> Vector3:
	var slots: Array = game.ctx.terrain.map().gate_slots
	var at: Vector2 = slots[slots.size() >> 1].at - Vector2(_onward().x, _onward().z) * far
	return game.ctx.terrain.drop_point(at.x, at.y, game.player.tuning.RADIUS + 0.05)


func _ticks(seconds: float) -> int:
	return roundi(seconds * hz)


func _pass(seconds: float) -> void:
	for i in _ticks(seconds):
		await physics_frame
