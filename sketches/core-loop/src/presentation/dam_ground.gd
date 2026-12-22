extends Node3D

const BossModel := preload("res://src/boss/boss_model.gd")
const Water := preload("res://src/world/park/dam_water.gd")
const Count := preload("res://src/combat/dam_count.gd")
const Vent := preload("res://src/combat/dam_vent.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const Lamp := preload("res://assets/models/world_one/dw_ground_lamp.glb")
const ROWS := 26
const COLS := 18

var _pool := MeshInstance3D.new()
var _lanes: Array[Node3D] = []
var _glass: Array[MeshInstance3D] = []
var _boil := MeshInstance3D.new()
var _valves: Array[MeshInstance3D] = []
var _route := -1
var _wash := MeshInstance3D.new()
var _surge := 0.0
var _lip := MeshInstance3D.new()
var _on: Material
var _off: Material
var _last := Vector3.INF
var _last_lip := Vector3.INF
var _warning := Vector3.INF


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
	for i in 2:
		var ring := MeshInstance3D.new()
		ring.material_override = lamp
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_valves.append(ring)
		add_child(ring)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in ROWS + 1:
		for j in COLS + 1:
			var uv := Vector2(float(j) / COLS, float(i) / ROWS)
			var at := Vector3((uv.x - 0.5) * 84.0, 0, -114.0 + 128.0 * uv.y)
			st.set_uv(uv)
			st.add_vertex(_drape(w, at, 0.18))
			if i and j:
				var corner := (i - 1) * (COLS + 1) + j - 1
				for k in [0, 1, COLS + 1, 1, COLS + 2, COLS + 1]:
					st.add_index(corner + k)
	st.generate_normals()
	_pool.mesh = st.commit()
	_pool.material_override = Water.river_material(128.0, 84.0, true)
	var warning := StandardMaterial3D.new()
	warning.albedo_color = Color("ff562c")
	warning.emission_enabled = true
	warning.emission = Color("ff562c")
	warning.emission_energy_multiplier = FlashGuard.emit(1.0)
	warning.cull_mode = BaseMaterial3D.CULL_DISABLED
	# The rim follows a steep bank at the yard edge. Keep the rear
	# arc out of the lens when the camera crosses the slope.
	warning.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	warning.distance_fade_min_distance = 1.5
	warning.distance_fade_max_distance = 4.0
	var foam := warning.duplicate() as StandardMaterial3D
	foam.albedo_color = Color("c7fff4")
	foam.emission = Color("6cc6cd")
	_wash.material_override = foam
	_boil.hide()
	_boil.material_override = warning
	_lip.material_override = warning
	for piece in [_pool, _boil, _lip, _wash]:
		piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(piece)


func _drape(w, at: Vector3, above: float) -> Vector3:
	at.y = w.terrain.height(w.home.x + at.x, w.home.z + at.z) + above
	return at


# Project the rim and its inward teeth onto the actual ground. No standing
# billboard, and no pole of steam to hide the approaching drum.
func _rim(w, centre: Vector3, size: Vector2) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 48:
		var corners := []
		for j in [i, i + 1]:
			var a := TAU * float(j) / 48.0
			var edge := Vector3(size.x * cos(a), 0.0, size.y * sin(a))
			corners.append(_drape(w, centre + edge, 0.36))
			corners.append(_drape(w, centre + edge * (0.68 if j % 6 == 0 else 0.93), 0.36))
		for k in [0, 1, 2, 2, 1, 3]:
			st.add_vertex(corners[k])
	st.generate_normals()
	return st.commit()


func pose(w, driver, base: Vector3) -> void:
	if _route != driver.approach:
		_route = driver.approach
		var points: Array = driver.plate_targets(w)
		for i in _valves.size():
			var ring := _valves[i]
			ring.visible = i < points.size()
			if ring.visible:
				var size := Vector2(24, 13)
				if points[i].what != "ramp":
					size = Vector2.ONE * (driver.BANK_RADIUS if points[i].what == "bank" else driver.BOWL_RADIUS)
				ring.mesh = _rim(w, to_local(points[i].at), size)
	var count = driver.count
	_pool.visible = count.phase > 1 or driver.in_backwash()
	var line := Vector3(count.travel(), base.y, base.z)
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
			_glass[i * 3 + k].material_override = _on if k < count.lit_steps() else _off
	_lip.visible = count.phase > 1 and count.time >= 0.0 and not count.live()
	if _lip.visible and base != _last_lip:
		_last_lip = base
		_lip.mesh = _rim(w, base + Vector3.BACK * 5.0, Vector2(8.25, 4.5))
	_last = line
	var vent = driver.vent
	# The fixed, toothed mark erupts outward at the instant of impact.
	if _boil.visible and vent.remaining <= 0.0:
		_surge = 0.42
		_wash.mesh = _boil.mesh
		_wash.position = Vector3.ZERO
	_surge = maxf(0.0, _surge - get_physics_process_delta_time())
	_wash.visible = _surge > 0.0
	if _wash.visible:
		_wash.position.y = sin(PI * _surge / 0.42) * 2.6
	_boil.visible = vent.remaining > 0.0
	if _boil.visible and _warning != vent.centre:
		_warning = vent.centre
		_boil.mesh = _rim(w, to_local(_warning), Vector2.ONE * Vent.RADIUS)
