extends SceneTree

# The light in the crack of the Crown's spire: dark by itself, one climb for each tick, waiting at the foot while a
# tick is late, dark when the works are silent, and free for whoever takes it.
# PLANT --plant-own-clock -> [it waits at the foot while a tick is late]
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")
const CrackLight := preload("res://src/presentation/crack_light.gd")
const T := preload("res://tests/support/t.gd")

const VEIN := preload("res://assets/park/crown_vein.tres")
const GLASS := "res://assets/park/crown_glass.gdshaderinc"

const CROWN := 6
const STEP_S := 1.0 / 72.0

var t := T.new("crack_light_test")
var g
var light: CrackLight
var mat: ShaderMaterial


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	g = Game.new()
	g.test_mode = true
	g.table = "park"
	root.add_child(g)
	g.ctx.calm = true
	g.player.source = Intent.Scripted.new()
	g.flow.press_start()
	g.flow.choose_class(0)
	await physics_frame
	await _enter()
	var view := g.ctx.terrain.park_rows(CROWN).landmark.find_child(CrackLight.CRACK, true, false) as MeshInstance3D
	light = view.get_node_or_null("CrackLight")
	if not t.check("the Crown's crack has its light", light != null):
		quit(t.verdict())
		return
	mat = view.get_active_material(0) as ShaderMaterial
	t.check("the crack wears it", mat != null and mat == light.material)
	t.check("the shaders alone are dark", mat.shader.code.contains("uniform vec2 light = vec2(0.0);") and VEIN.shader.code.contains("uniform float glow = 0.0;")
		and VEIN.get_shader_parameter("glow") == 0.0)
	for part in ["lamp", "lamp_deep"]:
		var tint := _tint(part)
		t.check("%s is yellow-green, neither red nor cream" % part, tint.y > tint.x * 1.4 and tint.x > tint.z * 2.0, str(tint))
	for hz in [60, 90, 120]:
		_climbs(hz)
	_waits()
	_settings()
	_taken()
	await _enter()
	_step(0.1)
	t.check("a park that begins anew has its light back", _light().y > 0.0)
	g.ctx.work_tick.stop()
	_step(0.1)
	t.eq("silent works leave the crack dark", _light(), Vector2.ZERO)
	g.free()
	quit(t.verdict())


func _enter() -> void:
	g.flow.enter_stage(CROWN, Vector3.ZERO, false)
	await physics_frame
	await physics_frame


# The step of nothing makes what is drawn the same as what is done.
func _step(seconds: float) -> void:
	g.ctx.work_tick.step(seconds)
	g.ctx.work_tick.step(0.0)
	light.advance()


# Without a screen the renderer knows no defaults, so they are read as they are written.
func _tint(part: String) -> Vector3:
	var found := RegEx.create_from_string("uniform vec3 %s = vec3\\(([\\d.]+), ([\\d.]+), ([\\d.]+)\\)" % part).search((load(GLASS) as ShaderInclude).code)
	return Vector3(found.get_string(1).to_float(), found.get_string(2).to_float(), found.get_string(3).to_float()) if found != null else Vector3.ZERO


func _light() -> Vector2:
	var value = mat.get_shader_parameter("light")
	return value if value != null else Vector2.ZERO


func _climbs(hz: int) -> void:
	var tick = g.ctx.work_tick
	tick.put_off(60.0)
	_step(STEP_S)
	var struck := [0]
	var on_tick := func(_turn: int, _late: bool): struck[0] += 1
	tick.struck.connect(on_tick)
	var last := _light()
	var starts := 0
	var wrong := 0
	var highest := 0.0
	var brightest := 0.0
	for i in hz * 5:
		var ticks: int = struck[0]
		_step(1.0 / hz)
		var now := _light()
		if now.x < last.x:
			starts += 1
			wrong += int(struck[0] == ticks or last.y > 0.15)
			brightest = maxf(brightest, now.y)
		else:
			wrong += int(struck[0] != ticks or now.y > last.y)
		highest = maxf(highest, now.x)
		last = now
	tick.struck.disconnect(on_tick)
	t.check("one climb for each tick at %d Hz" % hz, starts == struck[0] and starts >= 6 and wrong == 0, "%d climbs, %d ticks, %d wrong" % [starts, struck[0], wrong])
	t.check("it is brightest at the foot and gone at the tip at %d Hz" % hz, brightest > 0.95 and highest == 1.0 and CrackLight.at(0.95).y == 0.0)


func _waits() -> void:
	var tick = g.ctx.work_tick
	var i := 0
	while not tick.holding() and i < 20000:
		_step(STEP_S)
		i += 1
	_step(0.02)
	var moved := 0.0
	for k in 20:
		_step(0.02)
		if T.plant_active("--plant-own-clock"):
			mat.set_shader_parameter("light", CrackLight.at(k * 0.03))
		moved = maxf(moved, _light().distance_to(Vector2(0.0, 1.0)))
	t.check("it waits at the foot while a tick is late", tick.holding() and moved < 0.001, "%.3f off after %d steps" % [moved, i])
	for k in 8:
		_step(0.02)
	t.check("and climbs when the works go on", not tick.holding() and _light().x > 0.05, str(_light()))


func _settings() -> void:
	g.ctx.work_tick.put_off(60.0)
	while _light().y < 0.9:
		_step(STEP_S)
	var full := _light().y
	FlashGuard.on = true
	light.advance()
	t.check("the flash setting dims it", _light().y > 0.0 and _light().y < full * 0.5, "%.2f of %.2f" % [_light().y, full])
	FlashGuard.on = false
	MotionPrefs.reduced_motion = true
	light.advance()
	t.eq("without motion the crack stays dark", _light(), Vector2.ZERO)
	MotionPrefs.reduced_motion = false


func _taken() -> void:
	_step(0.05)
	var theirs := light.take()
	t.check("who takes the crack gets it dark", theirs == mat and _light() == Vector2.ZERO and not light.is_processing())
	theirs.set_shader_parameter("light", Vector2(0.4, 1.0))
	g.ctx.work_tick.step(0.3)
	t.eq("and the tick leaves it alone", _light(), Vector2(0.4, 1.0))
