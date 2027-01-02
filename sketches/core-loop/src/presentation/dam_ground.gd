extends Node3D

const PaintAhead := preload("res://src/core/paint_ahead.gd")
const BossModel := preload("res://src/boss/boss_model.gd")
const GateWater := preload("res://src/presentation/gate_water.gd")
const Count := preload("res://src/combat/dam_count.gd")
const Vent := preload("res://src/combat/dam_vent.gd")
const Telegraph := preload("res://src/combat/telegraph.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const Lamp := preload("res://assets/models/world_one/dw_ground_lamp.glb")
# The part of the yard the water runs over, in x and z before the gates. It begins on the floor of the outlet behind them.
const YARD := Rect2(-42.0, -114.0, 84.0, 140.0)

const GROUP := &"yard_water"

# How the water of the last opening runs.
var pour := GateWater.Pour.new()

var _full := false
var _bed := Callable()
var _pool := MeshInstance3D.new()
var _lanes: Array[Node3D] = []
var _glass: Array[MeshInstance3D] = []
var _steam: Node3D
var _splash: Node3D
var _timber: Telegraph
var _on: Material
var _off: Material
var _last := Vector3.INF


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
			PaintAhead.on(_glass[-1], _on)
			PaintAhead.on(_glass[-1], _off)
	add_to_group(GROUP)
	_bed = func(at: Vector3) -> Vector3: return _drape(w, at, 0.18)
	_pool.mesh = GateWater.yard(YARD, _bed)
	_pool.material_override = GateWater.yard_material()
	_pool.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_pool)


func _drape(w, at: Vector3, above: float) -> Vector3:
	at.y = w.terrain.height(w.home.x + at.x, w.home.z + at.z) + above
	return at


func pose(w, driver, base: Vector3, dt: float) -> void:
	var count = driver.count
	pour.step(count.time, GateWater.runs(count), count.phase, dt)
	_pool.visible = GateWater.flow(_pool.material_override, count, pour, base, YARD.end.y, driver.in_backwash())
	_full = GateWater.stands(count, driver.in_backwash())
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
	var ground: Object = w.terrain
	var rolls: bool = driver.timber
	var clock: float = count.time
	_warn_timber(ground, rolls, clock, base)


# Whether the whole yard is under water. A lane that only runs with it for a moment does not count.
func is_full() -> bool:
	return _full and _pool.visible


# Whether a place of the world is under water when the yard is.
func floods_at(at: Vector3) -> bool:
	var here := to_local(at)
	return YARD.has_point(Vector2(here.x, here.z)) and GateWater.deep_m(YARD, _bed, here.x, here.z) > 0.0


# The fight is won: the lamps and marks go, and the water leaves the yard from the gates on, `u` from 0 to 1.
func run_off(u: float) -> void:
	for mark: Node3D in get_children():
		mark.visible = mark == _pool and _pool.visible and u < 1.0
	_pool.material_override.set_shader_parameter("lands", Vector3(-1e4, 0.0, 1.0))
	_pool.material_override.set_shader_parameter("tail", lerpf(-5.0, YARD.size.y, u))


# Both blows of the winch are said in the danger light every other attack uses, so its bars
# fill to the hit here too.
func _warn_steam(w, vent) -> void:
	if vent.remaining <= 0.0:
		_steam = _land(_steam)
		return
	if _steam == null or _steam.center.x != vent.centre.x or _steam.center.z != vent.centre.z:
		_drop(_steam)
		_steam = Telegraph.ring(self, w.terrain, Threat.Type.INSTANT, vent.centre, Vent.RADIUS, Vent.HEIGHT)
		_steam.struck_by = "warden"
	_steam.set_progress(1.0 - vent.remaining / Vent.WARNING)


# What whistled is called off: its mark goes without a blow.
func call_off() -> void:
	_drop(_steam)
	_steam = null


func _warn_splash(w, count, base: Vector3) -> void:
	if count.live():
		_splash = _land(_splash)
		return
	if count.phase < 2 or count.time < 0.0:
		_drop(_splash)
		_splash = null
		return
	var from := to_global(base + Vector3.BACK * Count.SPLASH_FROM)
	if _splash == null or _splash.center.x != from.x or _splash.center.z != from.z:
		_drop(_splash)
		_splash = Telegraph.lane(self, w.terrain, Threat.Type.INSTANT, from, Vector3.FORWARD, Count.SPLASH_M, Count.SPLASH_WIDTH, Vent.HEIGHT)
		_splash.struck_by = "warden"
	_splash.set_progress(count.time / Count.COUNT)


# The timber comes down with the wave and rolls on where that ends. Its mark fills until it strikes, then shows where it is.
func _warn_timber(ground: Object, rolls: bool, time: float, base: Vector3) -> void:
	if not rolls or time < 0.0 or time >= Count.COUNT + Count.TIMBER_TIME:
		_drop(_timber)
		_timber = null
		return
	var from := to_global(base + Vector3.BACK * Count.TIMBER_FROM)
	if _timber == null or _timber.center.x != from.x or _timber.center.z != from.z:
		_drop(_timber)
		_timber = Telegraph.lane(self, ground, Threat.Type.LANE, from, Vector3.FORWARD, Count.TIMBER_ROLLS_M, Count.TIMBER_WIDTH, Count.TIMBER_HEIGHT)
		_timber.struck_by = "warden"
	_timber.set_progress(time / Count.timber_lands())
	# Its bars run ahead of it from the start, as those of every body that comes along a lane.
	_timber.run_body(maxf(0.0, Count.TIMBER_FROM - Count.timber_at(time)), Count.TIMBER_REACH)


func _land(mark: Node3D) -> Node3D:
	if mark != null:
		mark.set_progress(1.0)
	_drop(mark)
	return null


func _drop(mark: Node3D) -> void:
	if mark != null:
		mark.queue_free()
