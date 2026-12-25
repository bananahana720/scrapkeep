extends Node3D

const BossModel := preload("res://src/boss/boss_model.gd")
const GateWater := preload("res://src/presentation/gate_water.gd")
const Count := preload("res://src/combat/dam_count.gd")
const Vent := preload("res://src/combat/dam_vent.gd")
const Telegraph := preload("res://src/combat/telegraph.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const Lamp := preload("res://assets/models/world_one/dw_ground_lamp.glb")
# The part of the yard the water runs over, in x and z before the gates. It begins on the floor of the outlet behind them.
const YARD := Rect2(-42.0, -114.0, 84.0, 140.0)
# The breaking wave runs out from the gates over this much ground before the drum.
const SPLASH_FROM := 9.5
const SPLASH_M := 9.0
const SPLASH_WIDTH := 16.5
# Where the wave ends while the drum hangs before the gates.
const FOOT_Z := -12.0 - Count.RUN

# How the water of the last opening runs.
var pour := GateWater.Pour.new()

var _pool := MeshInstance3D.new()
var _shore: GateWater.Shore
var _lanes: Array[Node3D] = []
var _glass: Array[MeshInstance3D] = []
# The low splashes along the stream, one piece for each gate.
var _edges: Array[MeshInstance3D] = []
var _steam: Node3D
var _splash: Node3D
var _on: Material
var _off: Material
var _last := Vector3.INF
# The foam of the gate that opens next: metres across to its lane, how far it is there, and how white the last lamp made it.
var _stream_x := 0.0
var _stream := 0.0
var _white := 0.0
var _hurried := 0.0


func build(w, lamp: Material, iron: Material) -> void:
	_on = lamp
	_off = iron
	for lane in 3:
		var row := Node3D.new()
		add_child(row)
		_lanes.append(row)
		for k in 3:
			var light := Lamp.instantiate() as Node3D
			row.add_child(light)
			# The low chase lens skims these plates after the rider passes.
			for piece: MeshInstance3D in light.find_children("*", "MeshInstance3D", true, false):
				BossModel.colour_view(piece)
				piece.visibility_range_begin = 6.0
				piece.visibility_range_begin_margin = 1.0
			_glass.append(light.find_child("Chevron", true, false))
	var bed := func(at: Vector3) -> Vector3: return _drape(w, at, 0.18)
	_shore = GateWater.Shore.new(YARD, bed)
	_pool.mesh = GateWater.yard(YARD, bed)
	_pool.material_override = GateWater.yard_material()
	_pool.name = "YardWater"
	_pool.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_pool)
	for lane in [-1, 0, 1]:
		var edge := GateWater.edges(lane * Count.PITCH, YARD.end.y - 8.0, FOOT_Z - GateWater.STREAM_M + 2.0, func(at: Vector3) -> Vector3: return _drape(w, at, 0.1))
		edge.name = "Edges_%d" % (lane + 2)
		edge.visible = false
		add_child(edge)
		_edges.append(edge)


# Whether the yard's water covers this place while it stands there. `at` counts from the Warden's home, as YARD does.
func wets(at: Vector3) -> bool:
	return _shore != null and _shore.wets(at)


func _drape(w, at: Vector3, above: float) -> Vector3:
	at.y = w.terrain.height(w.home.x + at.x, w.home.z + at.z) + above
	return at


func pose(w, driver, base: Vector3) -> void:
	var count = driver.count
	pour.step(count.time, GateWater.runs(count), count.phase, get_physics_process_delta_time())
	_pool.visible = GateWater.flow(_pool.material_override, count, pour, base, YARD.end.y, driver.in_backwash())
	_run_stream(count, base, get_physics_process_delta_time())
	var line := Vector3(count.travel(), base.y, base.z)
	var camera := get_viewport().get_camera_3d()
	var lens := camera.global_position if camera != null else Vector3.INF
	var sight: Vector3 = w.fleet.ctx.player.shown_position() - lens if w.fleet != null and camera != null else Vector3.ZERO
	var moved := line != _last
	for i in 3:
		var strip := _lanes[i]
		strip.visible = i == 1 or count.jammed
		if not strip.visible:
			continue
		var x: float = (i - 1) * Count.PITCH if count.jammed else line.x
		for k in 3:
			var light := strip.get_child(k) as Node3D
			if moved or not is_equal_approx(light.position.x, x) or light.position.z == 0.0:
				var at := Vector3(x, 0.0, base.z - Count.LAMP_RUN + k * 7.0)
				var along := _drape(w, at + Vector3.BACK, 0) - _drape(w, at + Vector3.FORWARD, 0)
				var across := _drape(w, at + Vector3.RIGHT, 0) - _drape(w, at + Vector3.LEFT, 0)
				light.basis = Basis.looking_at(-along, along.cross(across))
				light.position = _drape(w, at, 0.28)
			# A lamp the ball has reached would stand between it and the low chase lens.
			light.visible = sight.is_zero_approx() or (light.global_position - lens).dot(sight.normalized()) > sight.length() + (0.0 if light.visible else 1.5)
			_glass[i * 3 + k].material_override = _on if k < count.lit_steps() else _off
	_last = line
	_warn_steam(w, driver.vent)
	_warn_splash(w, count, base)


# Foam from the gate marks the lane that will carry, on the stream there and where water stands already. It gets whiter
# with every lamp and fades before it moves to another lane.
# With all gates open there is no lane to mark.
func _run_stream(count, base: Vector3, dt: float) -> void:
	if count.phase == 1 and count.time > 0.0:
		_hurried += GateWater.with_lamps(GateWater.STREAM_HURRIES, count.time) * dt
		_pool.material_override.set_shader_parameter("hurried_m", _hurried)
	var wanted: bool = not count.jammed and count.time > 0.0
	if _stream == 0.0:
		_stream_x = base.x
	_stream = move_toward(_stream, 1.0 if wanted and is_equal_approx(_stream_x, base.x) else 0.0, dt * 2.5)
	if wanted:
		_white = GateWater.with_lamps(GateWater.STREAM_WHITE, count.time)
	for i in 3:
		_edges[i].visible = count.phase == 1 and _stream > 0.0 and is_equal_approx(_stream_x, (i - 1) * Count.PITCH)
		_edges[i].material_override.set_shader_parameter("flow", _stream)
	var come := GateWater.stream_m(pour, YARD.end.y - base.z) if wanted else 1e4
	_pool.material_override.set_shader_parameter("stream", Vector4(_stream_x, Count.SPAN, come, _stream * _white))
	_pool.material_override.set_shader_parameter("swells", GateWater.swell(count, YARD.end.y - base.z))


# The fight is won: the lamps and marks go, and the water leaves the yard from the gates on, `u` from 0 to 1.
func run_off(u: float) -> void:
	for mark: Node3D in get_children():
		mark.visible = mark == _pool and _pool.visible and u < 1.0
	_pool.material_override.set_shader_parameter("lands", Vector3(-1e4, 0.0, 1.0))
	_pool.material_override.set_shader_parameter("stream", Vector4(0.0, 1.0, 0.0, 0.0))
	_pool.material_override.set_shader_parameter("swells", Vector2(-1e4, 0.0))
	_pool.material_override.set_shader_parameter("tail", GateWater.tail_m(u, YARD.size.y))


# Both blows of the winch are said in the danger light every other attack uses, so its bars
# fill to the hit here too.
func _warn_steam(w, vent) -> void:
	if vent.remaining <= 0.0:
		_steam = _land(_steam)
		return
	if _steam == null or _steam.center.x != vent.centre.x or _steam.center.z != vent.centre.z:
		_drop(_steam)
		_steam = Telegraph.ring(self, w.terrain, Threat.Type.INSTANT, vent.centre, Vent.RADIUS, Vent.HEIGHT)
	_steam.set_progress(1.0 - vent.remaining / Vent.WARNING)


func _warn_splash(w, count, base: Vector3) -> void:
	if count.live():
		_splash = _land(_splash)
		return
	if count.phase < 2 or count.time < 0.0:
		_drop(_splash)
		_splash = null
		return
	var from := to_global(base + Vector3.BACK * SPLASH_FROM)
	if _splash == null or _splash.center.x != from.x or _splash.center.z != from.z:
		_drop(_splash)
		_splash = Telegraph.lane(self, w.terrain, Threat.Type.INSTANT, from, Vector3.FORWARD, SPLASH_M, SPLASH_WIDTH, Vent.HEIGHT)
	_splash.set_progress(count.time / Count.COUNT)


func _land(mark: Node3D) -> Node3D:
	if mark != null:
		mark.set_progress(1.0)
	_drop(mark)
	return null


func _drop(mark: Node3D) -> void:
	if mark != null:
		mark.queue_free()
