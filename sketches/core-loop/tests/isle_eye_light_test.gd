# smoke: fixed-fps=60 timeout=900s
extends "res://tests/isle_again_test.gd"

# "Hit here" on the Islands' Warden, in the real game with his own animation: the glass of the eye he holds out before his
# palm is lit from the cut until the blow, also while he swings round for another try. It is the only light that says so and
# his own lamps are dark meanwhile. The mark on the screen has the same place. Six real balls, straight at him and from 3 m
# beside, slow and fast, strike within a metre of it, at 60, 90 and 120 Hz.
# `-- --hz=90` runs one rate alone.
# PLANT --plant-low -> [the blow falls within a metre of the light]
# PLANT --plant-palm -> [the blow falls within a metre of the light]
# PLANT --plant-late -> [it is lit from the cut until the blow]
# PLANT --plant-stays -> [it is out from the blow on]
# PLANT --plant-two -> [no other light says so]
const BossSpot := preload("res://src/ui/boss_spot.gd")
const Tuning := preload("res://src/movement/tuning.gd")

const RAMS := [[14.0, -3.0], [14.0, 0.0], [14.0, 3.0], [28.0, -3.0], [28.0, 0.0], [28.0, 3.0]]
const LAMPS := ["ancient_light_seam0", "ancient_light_knuckle", "ancient_light_thumb", "ancient_light_lens"]
# So long before it would reach him the ball is put on its line.
const LEAD_S := 1.0
const FADES_S := 0.1
const RUN_UP_M := 88.0
const SHORT_OF_HIM_M := 12.0

var _asked := 0
var _dark := 0
var _others := 0
var _since := 0


func _go() -> void:
	t.suite = "isle_eye_light_test"
	run = Continued.new(self, "isle_eye_light")
	await run.start(5)
	game = run.game
	var rate := Engine.physics_ticks_per_second
	var rates := [60, 90, 120]
	for word in OS.get_cmdline_user_args():
		if word.begins_with("--hz="):
			rates = rates.filter(func(hz: int) -> bool: return hz == int(word.trim_prefix("--hz=")))
	t.check("the rate that is asked for exists", not rates.is_empty())
	for hz: int in rates:
		Engine.physics_ticks_per_second = hz
		for n in RAMS.size():
			# Two blows, then a new fight: the third would end it.
			if n % 2 == 0:
				if hz != rates[0] or n > 0:
					game.flow.retry_stage()
					await run.built()
				await _fight_stands()
			_case = "%d Hz, %d m/s, %+d m beside" % [hz, RAMS[n][0], RAMS[n][1]]
			await _ram(n % 2, RAMS[n][0], RAMS[n][1])
		await _missed(hz)
	Engine.physics_ticks_per_second = rate
	run.close()
	await _wait(0.1)
	quit(t.verdict())


func _light(w) -> Vector3:
	if T.plant_active("--plant-low"):
		return w.global_position + Vector3.DOWN * 8.0
	if T.plant_active("--plant-palm"):
		return w.bone_place("Palm").origin
	return BossSpot.spot_of(w)


# One tick, and whether the light is right in it: a rope is gone that he has not paid for.
func _tick(w) -> void:
	await physics_frame
	var driver = w.mount_driver
	if driver.gone.count(true) <= driver.hits:
		return
	_asked += 1
	_since += 1
	var lit: bool = w.staggered() if T.plant_active("--plant-late") else driver.view().eye_lit()
	_dark += int(not (lit and w.shows_open()))
	var rims: Array = driver.view().eye.get_children().filter(func(rim: MeshInstance3D) -> bool:
		return rim.visible and rim.material_override.get_shader_parameter("inner_light") > 0.0)
	var lamps := _lamps(w) if _since > FADES_S * Engine.physics_ticks_per_second else 0
	_others += int(not rims.is_empty() or lamps > 0 or w.find_child("CoreDischarge", true, false).visible or T.plant_active("--plant-two"))


# How many of his own lamps shine.
func _lamps(w) -> int:
	var shine := {}
	for view: MeshInstance3D in w.find_children("*", "MeshInstance3D", true, false):
		if view.mesh == null or not view.is_visible_in_tree():
			continue
		for s in view.mesh.get_surface_count():
			var paint := view.get_active_material(s) as StandardMaterial3D
			var slot: Material = view.mesh.surface_get_material(s)
			if slot != null and slot.resource_name in LAMPS and paint != null and paint.emission_enabled and paint.emission_energy_multiplier > 0.01:
				shine[slot.resource_name] = true
	return shine.size()


func _cut_now(rope: int) -> void:
	var w = game.flow.warden
	t.check(_named("it is dark before the rope is cut"), not w.mount_driver.view().eye_lit() and not w.shows_open())
	t.check(_named("his own lamps shine before it"), _lamps(w) > 0)
	_asked = 0
	_dark = 0
	_others = 0
	_since = 0
	game.run.hp = game.run.max_hp
	game.player.reset_to(Islands.slice_at(rope, 90.0) - Vector3.BACK * 14.0, Vector3.BACK * 30.0)
	for i in 2 * Engine.physics_ticks_per_second:
		await _tick(w)
		if w.mount_driver.gone[rope]:
			break
	t.check(_named("the rope is cut"), w.mount_driver.gone[rope])


func _ready_for_the_ball(w) -> Dictionary:
	# He comes down for a ball that rolls. Before he is there it is taken back, and he stands still until it comes again.
	var driver = w.mount_driver
	var far := Vector3(0, _floor(0, 520.0 - RUN_UP_M) + Tuning.RADIUS * 1.05, 520.0 - RUN_UP_M)
	game.player.reset_to(far, Vector3.BACK * 28.0)
	for i in 5 * Engine.physics_ticks_per_second:
		await _tick(w)
		if driver.meets().at.is_finite() and (driver.meets().at - game.player.shown_position()).slide(Vector3.UP).length() < SHORT_OF_HIM_M:
			break
	far = game.player.shown_position() - driver.meets().way * RUN_UP_M
	game.player.reset_to(Vector3(far.x, _floor(far.x, far.z) + Tuning.RADIUS * 1.05, far.z), driver.meets().way * 28.0)
	for i in 2 * Engine.physics_ticks_per_second:
		if driver.stands_ready():
			break
		await _tick(w)
	return driver.meets()


func _ram(rope: int, speed: float, beside: float) -> void:
	await _cut_now(rope)
	var w = game.flow.warden
	var driver = w.mount_driver
	var before: int = driver.hits
	var wait := await _ready_for_the_ball(w)
	if driver.hits > before:
		t.check(_named("he waits before he is struck"), false)
		return
	var at: Vector3 = wait.at - wait.way * speed * LEAD_S + wait.way.cross(Vector3.UP) * beside
	at.y = _floor(at.x, at.z) + Tuning.RADIUS * 1.05
	game.player.reset_to(at, wait.way * speed)
	var light := Vector3.INF
	var struck := Vector3.INF
	for i in 3 * Engine.physics_ticks_per_second:
		light = _light(w)
		struck = w.nearest_point(game.player.shown_position())
		await _tick(w)
		if driver.hits > before:
			break
	t.eq(_named("he is struck once"), driver.hits, before + 1)
	t.check(_named("the blow falls within a metre of the light"), light.distance_to(struck) <= 1.0, "%.2f m" % light.distance_to(struck))
	t.check(_named("it is lit from the cut until the blow"), _dark == 0 and _asked > Engine.physics_ticks_per_second, "dark in %d of %d ticks" % [_dark, _asked])
	t.eq(_named("no other light says so"), _others, 0)
	print("%s: light %.2f m from the blow, %d ticks lit" % [_case, light.distance_to(struck), _asked - _dark])
	var after := 0
	for i in 2 * Engine.physics_ticks_per_second:
		await physics_frame
		after += int(driver.view().eye_lit() or w.shows_open() or T.plant_active("--plant-stays"))
	t.eq(_named("it is out from the blow on"), after, 0)
	# Until he hangs again.
	await _wait(1.0)


# Nobody comes: he swings up and through and comes down again.
func _missed(hz: int) -> void:
	_case = "%d Hz, missed" % hz
	game.flow.retry_stage()
	await run.built()
	await _fight_stands()
	await _cut_now(0)
	var w = game.flow.warden
	game.player.reset_to(Vector3(-60, _floor(-60, 430) + 1.0, 430))
	for i in 9 * hz:
		await _tick(w)
	t.eq(_named("he can still be struck"), w.mount_driver.hits, 0)
	t.eq(_named("it stays lit, and no other does"), [_dark, _others], [0, 0])
