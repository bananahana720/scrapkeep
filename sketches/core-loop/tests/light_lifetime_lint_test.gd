# smoke: solo (boots alpha and walks stages, the first boss, the Dig and two Waking entries)
# PLANT --plant-lost-light -> [Waking light survives exit]
# PLANT --plant-old-look -> [the Dig is lit by its own row: sky, colour and strength]: the look of the park is never applied
# PLANT --plant-wrong-sky -> [the Dig wears its own sky]
extends SceneTree
# guards: src/presentation/world_look.gd _on_stage_entered
# guards: src/presentation/park_scenes.gd reset_cache attach_for_map

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const T := preload("res://tests/support/t.gd")
const WorldLook := preload("res://src/presentation/world_look.gd")
const Preset := preload("res://src/presentation/graphics_preset.gd")
const Harness := preload("res://tests/doubles/module_harness.gd")

# The stage-freed light rule (wave 9 cage light, wave 11 cache light, SEEDS:113): a Light3D freed
# with a node a stage change frees made Godot 4.7.2 Forward+ segfault on the next boss entry, GPU
# only, so the headless gate never saw the crash. This lint walks the real flow headless and records
# every Light3D in the tree before each transition; after the transition each one must still exist,
# unless its name is in ALLOWED. A planted light under a node the walk frees proves the detector.
# Allowed: lights whose owner is a menu screen that is closed, never a stage or a boss.
const ALLOWED := {
	# The class card's preview stage closes with the class select screen, before any stage.
	"PreviewSun": "class_preview.gd: the class select screen's own directional key",
	"PreviewRim": "class_preview.gd: the class select screen's own directional rim",
}
const PLANTED := "LintPlantedLight"
const SETTLE_FRAMES := 30

var _t := T.new("light_lifetime_lint_test")
var _game
var _seen := {}


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


func _record() -> void:
	for light: Light3D in root.find_children("*", "Light3D", true, false):
		_seen[light.get_instance_id()] = {"name": String(light.name), "path": String(light.get_path())}


func _check(label: String) -> Array:
	await _frames(SETTLE_FRAMES)
	var freed := []
	for id in _seen:
		if instance_from_id(id) == null and not ALLOWED.has(_seen[id].name):
			freed.append(_seen[id].path)
	for id in _seen.keys():
		if instance_from_id(id) == null:
			_seen.erase(id)
	_record()
	var planted := freed.filter(func(path: String) -> bool: return path.contains(PLANTED))
	var real := freed.filter(func(path: String) -> bool: return not path.contains(PLANTED))
	_t.check(label + ": no light freed with its node", real.is_empty(), ", ".join(real))
	return planted


# A per-instance light under a node the next transition frees, as the Warden's cool fill was.
func _plant(parent: Node) -> void:
	var host := Node3D.new()
	host.name = PLANTED + "Host"
	parent.add_child(host)
	var light := OmniLight3D.new()
	light.name = PLANTED
	host.add_child(light)
	_seen[light.get_instance_id()] = {"name": PLANTED, "path": String(light.get_path())}
	host.queue_free.call_deferred()


func _run() -> void:
	seed(280928)
	_game = Game.new()
	_game.name = "Game"
	_game.test_mode = true
	_game.table = "park"
	root.add_child(_game)
	while _game.flow == null:
		await physics_frame
	await process_frame
	_record()
	_game.ctx.calm = true
	_game.flow.force_warden = true
	_game.flow.press_start()
	await _frames(SETTLE_FRAMES)
	await _check("title to class select")
	_game.flow.choose_class(1)
	_game.run.set_max_hp(999999.0)
	_game.player.source = Intent.Scripted.new()
	await _check("class select to stage 1")
	_t.check("stage 1 spawned its Warden", is_instance_valid(_game.flow.warden))
	var env: Environment = _game.ctx.terrain.environment
	_t.check("the game enters the Spillway row and its air on stage entry (shipped high)", Preset.current == "high" and env.volumetric_fog_enabled
		and is_equal_approx(env.volumetric_fog_density, WorldLook.ROWS[1].air.volumetric_fog_density), Preset.current)
	_plant(_game.flow.warden)
	_game.flow.enter_stage(2, Vector3.ZERO, false)
	var planted := await _check("stage 1 to stage 2 (the Warden is freed)")
	_t.check("the lint catches a light freed with its node", planted.size() == 1, str(planted))
	_game.flow.enter_boss(Vector3(18, 0, 0))
	await _check("stage 2 to the first boss")
	var before := [env.ambient_light_color, env.ambient_light_energy]
	var dig: int = _game.ctx.stages.first_of(2)
	var look := WorldLook.stage_look(dig, 2, String(_game.ctx.stages.of(dig).map), _game.ctx.terrain.map_for(dig).park, _game.flow.stage_look_id())
	_t.check("the first boss's arena does not wear the Dig's sky", not _wears(env, look), "fog %f" % env.fog_density)
	if not T.plant_active("--plant-wrong-sky"):
		_game.flow.enter_stage(dig, Vector3.ZERO, false)
	await _check("the first boss to the Dig")
	_t.check("the Dig wears its own sky", _wears(env, look), "fog %f" % env.fog_density)
	# The part of the park the ball starts in has a grade of its own over the park's row.
	var here := WorldLook.district_at(_game.ctx.terrain.map_for(dig).park, _game.player.shown_position())
	var own: Dictionary = WorldLook.environment(WorldLook.district_look(look, here), true)
	if T.plant_active("--plant-old-look"):
		env.ambient_light_color = before[0]
		env.ambient_light_energy = before[1]
	_t.check("the Dig is lit by its own row: sky, colour and strength", env.background_mode == own.background_mode
		and env.ambient_light_color.is_equal_approx(own.ambient_light_color) and is_equal_approx(env.ambient_light_energy, own.ambient_light_energy),
		"%s %.3f, its row %s %.3f, before %s %.3f" % [env.ambient_light_color, env.ambient_light_energy, own.ambient_light_color, own.ambient_light_energy,
		before[0], before[1]])
	var pool: Node = WorldLook.LampPool.find(_game.ctx.terrain.geometry_root(dig))
	var lamps: Array = pool.find_children("*", "OmniLight3D", false, false) if pool != null else []
	_t.check("the Dig's lamp pool has its fixed count", lamps.size() == look.lamps.count, "%d lamps" % lamps.size())
	_t.check("the lamp pool lights the lamps nearest the ball", lamps.any(func(l): return l.visible))
	var lit := {}
	for lamp in lamps:
		if lamp.visible:
			lit[lamp.global_position] = true
	_t.check("each pool light reaches a different fixture", lit.size() == look.lamps.count, "%d positions" % lit.size())
	_game.flow.enter_stage(dig + 1, Vector3.ZERO, false)
	await _check("Dig stage change")
	_t.check("the next stage of the Dig lights the same lamps", lamps.all(func(l): return is_instance_valid(l)) and lamps.any(func(l): return l.visible))
	await _waking_lifetime()
	_t.check("the Dig's lamps are dark in the arena", lamps.all(func(l): return is_instance_valid(l) and not l.is_visible_in_tree()))
	_t.check("the walk saw lights", _seen.size() >= 3, "%d lights" % _seen.size())
	_game.free()
	quit(_t.verdict())


# The parks share one sky picture. How thick the fog is tells them apart.
func _wears(env: Environment, look: Dictionary) -> bool:
	var row: Dictionary = WorldLook.environment(look, false)
	return env.background_mode == row.background_mode and env.sky == row.sky and is_equal_approx(env.fog_density, row.fog_density)


func _waking_lifetime() -> void:
	Harness.enter_world(_game, 2)
	await _check("Dig to the Waking")
	var mod = Harness.module(_game, 2)
	if not _t.check("Waking arena dressing builds for the lifetime walk", mod._arena_dress != null):
		return
	var lights := _waking_lights()
	_t.eq("Waking makes all 50 arena lights", lights.size(), 50)
	var ids := lights.map(func(light): return light.get_instance_id())
	mod.jump_to_phase(2)
	_t.eq("Waking floor drops", mod.phase, 2)
	await _check("Waking floor drop preserves every light")
	mod.exit_arena()
	if T.plant_active("--plant-lost-light"):
		instance_from_id(ids[0]).free()
	await _check("Waking exit preserves every light")
	for id in ids:
		var light = instance_from_id(id)
		if _t.check("Waking light survives exit", light != null, str(id)):
			_t.check("Waking light is dark outside its arena", not light.visible and is_zero_approx(light.light_energy), str(light.name))
	Preset.apply("low")
	for id in ids:
		var light = instance_from_id(id)
		if light != null:
			_t.check("preset change keeps inactive Waking light dark", not light.visible and is_zero_approx(light.light_energy), str(light.name))
	Harness.enter_world(_game, 2)
	await _check("second Waking entry")
	var reused := _waking_lights()
	_t.eq("second Waking entry has no extra lights", reused.size(), ids.size())
	for light in reused:
		_t.check("second Waking entry reuses the same light", ids.has(light.get_instance_id()), str(light.name))
		_t.check("second Waking entry relights its light", light.visible and light.light_energy > 0.0, str(light.name))
	Harness.module(_game, 2).exit_arena()
	await _check("second Waking exit")
	Preset.apply("high")


func _waking_lights() -> Array:
	return _game.find_children("*", "Light3D", true, false).filter(func(light):
		return (light.name == "ReactorBounce" or light.name == "CoreKey"
			or String(light.name).begins_with("RimPool") or String(light.name).begins_with("LampPool")))
