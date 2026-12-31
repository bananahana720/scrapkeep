# smoke: fixed-fps=60 timeout=300s
extends "res://tests/island_moorings_test.gd"

# A rope is cut from a cable's flight. Nobody jumps through it from the winch at its foot, however high he can jump.
# The rope that holds says so: it creaks, and a shiver runs up it to where it can be cut. The ball feels nothing of it.
# PLANT --plant-low -> [60 Hz, rope 2: a standing jump off the lid cuts no rope]
# PLANT --plant-high-floor -> [60 Hz: the lowest flight still cuts]
# PLANT --plant-dumb -> [60 Hz, rope 2: a standing jump off the lid is answered, never twice in a second], [60 Hz, rope 2: the rope creaks]
# PLANT --plant-often -> [60 Hz, rope 2: a standing jump off the lid is answered, never twice in a second]
# PLANT --plant-shove -> [60 Hz, rope 2: the ball keeps its speed]
# PLANT --plant-wide -> [60 Hz, rope 2: the shiver is small]
# PLANT --plant-restless -> [60 Hz, rope 2, reduced motion: with reduced motion nothing shivers]
const Winch := preload("res://src/combat/island_winch.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const SHIMS := 1.1
# Where a ball stands in the middle of the lid, and near its edge.
const LID_M := Winch.TOP + 0.3 + Tuning.RADIUS
const EDGE_M := Winch.TOP + 0.08 + Tuning.RADIUS
# The lowest flight of the 73 on record that met a rope: off the roost's cable, a tick before it is inside the rope.
const LOW_AT := Vector3(-106.33, 76.91, 421.18)
const LOW_V := Vector3(19.8, -6.0, 30.3)
# name, jumps, speed over the lid, jump speed
const HOPS := [["a standing jump", 1, 0.0, 1.0], ["a double jump", 2, 0.0, 1.0], ["a double jump with a run-up", 2, 20.0, 1.0],
		["three jumps on Spring Shims", 3, 0.0, SHIMS], ["three jumps on Spring Shims with a run-up", 3, 20.0, SHIMS]]


# The ground can be moved under the fight once it is built. That is what the planted faults do.
class Ground extends Bowl:
	var lower := 0.0

	func height(x: float, z: float) -> float:
		return super(x, z) - lower


func _run() -> void:
	t.suite = "isle_lid_test"
	physics_interpolation = false
	var rate := Engine.physics_ticks_per_second
	for hz in [60, 90, 120]:
		Engine.physics_ticks_per_second = hz
		await _pass(hz)
	Engine.physics_ticks_per_second = rate
	t.eq("nothing went wrong on the way", _log.errors, [] as Array[String])
	OS.remove_logger(_log)
	quit(t.verdict())


func _pass(hz: int) -> void:
	var world := Node3D.new()
	root.add_child(world)
	var deck := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(800, 2, 800)
	shape.shape = box
	deck.add_child(shape)
	world.add_child(deck)
	deck.position = Vector3(0, 45, 520)
	var events := Events.new()
	var player := Player.new()
	var tuning := Tuning.new()
	world.add_child(events)
	world.add_child(player)
	player.source = Intent.Scripted.new()
	player.setup(tuning, events, Vector3(0, 47, 450))
	player.kit.open_sky = true
	var ground := Ground.new()
	var hand := Warden.new()
	world.add_child(hand)
	hand.setup(player, ground, world, Callable(), 1.0, {"stage": 5, "family": "mind",
			"park_landmark": true, "harpoon_anchor": true, "mounting": "under_island", "anchor": [0, 66, 520]})
	hand.fleet = Fleet.new()
	hand.fleet.ctx.flow = Flow.new()
	var game := Game.new()
	world.add_child(game)
	hand.fleet.ctx.root = game
	await physics_frame
	await physics_frame
	var driver = hand.mount_driver
	if T.plant_active("--plant-low"):
		ground.lower = Islands.OFF_THE_DECK - 7.0
	if T.plant_active("--plant-high-floor"):
		ground.lower = -15.0
	if T.plant_active("--plant-dumb"):
		ground.lower = -8.0
	if T.plant_active("--plant-often"):
		driver.answer_every_s = 0.0
	for i in [1, 2]:
		if T.plant_active("--plant-wide"):
			hand.get_node("Moorings/Braid%d/Cords" % (i + 1)).shiver_m = 5.0
		await _answers(i, player, driver, game.presentation.audio, hz)
		MotionPrefs.reduced_motion = not T.plant_active("--plant-restless")
		await _answers(i, player, driver, game.presentation.audio, hz, true)
		MotionPrefs.reduced_motion = false
		for row: Array in HOPS:
			await _hop(i, row, player, tuning, driver, hz)
	player.reset_to(LOW_AT, LOW_V)
	for tick in roundi(hz * 0.5):
		await physics_frame
	t.check("%d Hz: the lowest flight still cuts" % hz, driver.gone[2] and driver.cuts() == 1, str(driver.gone))
	hand.fleet.ctx.flow.free()
	hand.fleet.heard.free()
	world.free()


# Off the lid towards the mountain, where the rope goes. Each further jump comes at the top of the one before.
func _hop(i: int, row: Array, player: Player, tuning: Tuning, driver, hz: int) -> void:
	tuning.set_mod("jump_speed", row[3])
	var foot: Vector3 = Islands.FEET[i]
	var way: Vector3 = (Islands.TOPS[i] - foot).slide(Vector3.UP).normalized()
	var ran: bool = row[2] > 0.0
	player.reset_to(foot - way * (9.0 if ran else 0.0) + Vector3.UP * (EDGE_M if ran else LID_M), way * row[2])
	for tick in roundi(hz * (0.1 if ran else 0.4)):
		await physics_frame
	var stood := player.shown_position().y - foot.y
	var firm: bool = player.state.grounded
	var left: int = row[1]
	var top := 0.0
	var inside := 0.0
	var knocks: int = driver.knocks
	var answered: Array[int] = []
	for tick in hz * 3:
		if left > 0 and (left == row[1] or player.state.velocity.y <= 0.0):
			if left < row[1] and row[1] - left >= 2:
				player.bank_air_jump()
			player.source.press = {"jump_pressed": true}
			left -= 1
			await physics_frame
		await physics_frame
		if driver.knocks > knocks + answered.size():
			answered.append(Engine.get_physics_frames())
		var at := player.shown_position()
		top = maxf(top, at.y - foot.y)
		if at.distance_to(driver.rope_middle(i, at.y)) <= Islands.BRAID + Tuning.RADIUS:
			inside = maxf(inside, at.y - foot.y)
		if left == 0 and player.state.velocity.y < 0.0:
			break
	var what := "%d Hz, rope %d: %s off the lid" % [hz, i + 1, row[0]]
	t.check(what + " starts on the lid and is in the rope over 7 m", firm and stood > Winch.TOP and inside > 7.5, "on the lid %s, from %.1f m to %.1f m, in the rope to %.1f m" % [firm, stood, top, inside])
	t.check(what + " cuts no rope", driver.cuts() == 0, str(driver.gone))
	var pause := INF
	for k in range(1, answered.size()):
		pause = minf(pause, float(answered[k] - answered[k - 1]) / hz)
	t.check(what + " is answered, never twice in a second", not answered.is_empty() and pause > 0.98, "%d times, %.2f s apart" % [answered.size(), pause])
	driver.gone.fill(false)
	tuning.clear_mods()
	await _rest(player, hz)


# Away from every rope, until the last answer is over.
func _rest(player: Player, hz: int) -> void:
	player.reset_to(Vector3(0, 47, 450))
	for tick in roundi(hz * 1.3):
		await physics_frame


func _answers(i: int, player: Player, driver, ear: Ear, hz: int, calm := false) -> void:
	var paint: ShaderMaterial = driver.view().get_node("Braid%d/Cords" % (i + 1)).material_override
	var widest := 0.0
	var foot: Vector3 = Islands.FEET[i]
	var way: Vector3 = (Islands.TOPS[i] - foot).slide(Vector3.UP).normalized()
	player.reset_to(foot - way * 9.0 + Vector3.UP * EDGE_M, way * 12.0)
	for tick in roundi(hz * 0.1):
		await physics_frame
	player.source.press = {"jump_pressed": true}
	ear.heard.clear()
	var before: int = driver.knocks
	var was := player.state.velocity
	var turned := 0.0
	var seen: Array[float] = []
	for tick in roundi(hz * 1.7):
		await physics_frame
		var v := player.state.velocity
		var thrown = paint.get_shader_parameter("shiver")
		if thrown != null:
			widest = maxf(widest, Vector3(thrown.x, thrown.y, thrown.z).length())
		if driver.knocks > before and seen.is_empty() and T.plant_active("--plant-shove"):
			player.set_velocity_now(v * Vector3(0.8, 1.0, 0.8))
		var far: float = driver.view().shiver_at(i)
		if far >= 0.0:
			if seen.size() < 4 and not player.state.grounded:
				turned = maxf(turned, (v - was).slide(Vector3.UP).length())
			seen.append(far)
		was = v
	var what := "%d Hz, rope %d%s: " % [hz, i + 1, ", reduced motion" if calm else ""]
	var creaks := ear.heard.filter(func(row: Array) -> bool: return row[0] == "guard_creak").size()
	t.check(what + "the rope creaks", creaks == driver.knocks - before and creaks > 0, "%d creaks" % creaks)
	if calm:
		t.check(what + "with reduced motion nothing shivers", seen.is_empty() and widest < 0.001, "%.2f m" % widest)
		await _rest(player, hz)
		return
	t.check(what + "the shiver is small", widest > 1.0 and widest < 1.501, "%.2f m" % widest)
	var rises := seen.size() > 4
	for k in range(1, seen.size()):
		rises = rises and seen[k] > seen[k - 1]
	var length: float = foot.distance_to(Islands.TOPS[i])
	var ends: float = 0.0 if seen.is_empty() else lerpf(foot.y, Islands.TOPS[i].y, minf(1.0, seen[-1] / length)) - foot.y
	t.check(what + "a shiver runs up it, past the height it is cut at", rises and ends > LOW_AT.y - foot.y, "from %.0f m to %.0f m up" % [seen[0] if not seen.is_empty() else 0.0, ends])
	t.check(what + "the ball keeps its speed", not seen.is_empty() and turned < 0.3, "%.2f m/s in a tick" % turned)
	await _rest(player, hz)
