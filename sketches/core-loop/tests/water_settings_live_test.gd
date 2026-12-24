# smoke: solo fixed-fps=90 timeout=300s
extends SceneTree

# The reduced motion and reduce flashes settings, changed in the middle of a
# run, reach the Dam's water and the winch's lamps. Changed back, they give the
# old look again.

# PLANT --plant-still-river -> [the river follows the settings while the gates stand shut]
# PLANT --plant-stepped-river -> [and after the river has stopped stepping]
# PLANT --plant-old-lamps -> [the gate lamps follow the flash setting]
# PLANT --plant-bright-pump -> [no pump paint is bright enough for the flash setting to change]

const Winch := preload("res://src/presentation/dam_winch.gd")
const Pump := preload("res://src/presentation/flume_pump.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const T := preload("res://tests/support/t.gd")
# The gate lamps as they are painted, and the brightest of the winch's paints the flash setting dims.
const LAMP_GLOW := 1.05

var t := T.new("water_settings_live_test")
var game


func _initialize() -> void:
	_run.call_deferred()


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
	await physics_frame
	await physics_frame
	game.flow.enter_stage(1, Vector3.ZERO, false)
	await physics_frame
	await physics_frame
	await _river()
	await _lamps()
	await _pump()
	game.free()
	quit(t.verdict())


func _set(motion_off: bool, flashes_off: bool) -> void:
	game.set_reduced_motion(motion_off)
	game.set_reduce_flashes(flashes_off)
	for i in 3:
		await physics_frame
		await process_frame


# The rig builds no materials without a screen, so it is handed the ones it builds with one.
func _river() -> void:
	var rig = game.ctx.terrain.park_rows(1).landmark.get_node_or_null("DamRig")
	t.check("the dam has its water rig", rig != null)
	if rig == null:
		return
	await _set(false, false)
	rig._surface = rig._water_material()
	rig._edge = load(rig.REACTOR).sheet_material()
	rig._lake = MeshInstance3D.new()
	rig._lake.material_override = rig._water_material()
	rig.add_child(rig._lake)
	var river := [rig._surface, rig._edge, rig._lake.material_override]
	if T.plant_active("--plant-still-river"):
		rig.set_process(false)
	await _follows("the river follows the settings while the gates stand shut", river)
	# Opened and at rest: the rig steps no more.
	rig._surface = preload("res://src/world/park/dam_water.gd").river_material()
	rig._released = true
	rig.set_physics_process(false)
	if T.plant_active("--plant-stepped-river"):
		rig.set_process(false)
	else:
		rig.set_process(true)
	await _follows("and after the river has stopped stepping", [rig._surface, rig._edge])
	rig._released = false
	rig.set_physics_process(true)


func _follows(label: String, materials: Array) -> void:
	for row in [["nothing off", false, false, 1.0], ["motion off", true, false, 0.0], ["back", false, false, 1.0],
			["flashes off", false, true, 0.0], ["back again", false, false, 1.0]]:
		await _set(row[1], row[2])
		var seen := materials.map(func(m): return float(m.get_shader_parameter("motion")))
		t.check(label, seen.all(func(v): return v == row[3]), "%s: %s, wants %.0f" % [row[0], seen, row[3]])


func _lamps() -> void:
	var w = game.flow.warden
	var view = w.get_node_or_null("GateWinch")
	if view == null:
		view = Winch.new()
		w.add_child(view)
		w.mount_driver.bind_winch(view)
		view.build(w)
	await _set(false, false)
	game.player.reset_to(game.ctx.terrain.drop_point(-12.0, 520.0, 1.05), Vector3.ZERO)
	for i in 5 * Engine.physics_ticks_per_second:
		if game.flow.engaged():
			break
		await physics_frame
	t.check("the winch is in its fight", game.flow.engaged())
	var lamp: StandardMaterial3D = view._lamp
	var looks := []
	for flashes_off: bool in [false, true, false]:
		await _set(false, flashes_off)
		if T.plant_active("--plant-old-lamps"):
			lamp.emission_energy_multiplier = LAMP_GLOW
		looks.append(lamp.emission_energy_multiplier)
	t.check("the gate lamps follow the flash setting",
		looks[0] == LAMP_GLOW and looks[1] < looks[0] and looks[2] == looks[0],
		"off %.3f, on %.3f, off again %.3f" % looks)


# The pump's paints ask the flash setting once, when they are made. That is right only
# while none of them is brighter than the setting lets through unchanged.
func _pump() -> void:
	await _set(false, false)
	game.flow.enter_stage(2, Vector3.ZERO, false)
	for i in 8:
		await physics_frame
	var w = game.flow.warden
	var view = w.get_node_or_null("FlumePump")
	if view == null:
		view = Pump.new()
		w.add_child(view)
		view.build(w)
		w.mount_driver.bind_pump(view)
	for i in 8:
		await physics_frame
	var paints := [view._iron, view._grip, view._hot, view._danger]
	for coats: Dictionary in view._coats.values():
		paints.append_array(coats.values())
	if T.plant_active("--plant-bright-pump"):
		view._hot.emission_energy_multiplier = 1.4
	var seen := paints.filter(func(m): return m.emission_enabled).map(func(m): return m.emission_energy_multiplier)
	t.check("no pump paint is bright enough for the flash setting to change",
		not seen.is_empty() and seen.all(func(v): return v <= FlashGuard.REST_EMISSION_MAX), str(seen))
