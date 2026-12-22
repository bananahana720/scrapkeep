extends Node3D

const Water := preload("res://src/world/park/dam_water.gd")
const Vent := preload("res://src/combat/dam_vent.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
# The still water in the yard's hollow, level, in metres of world height. It fills from the point under the gates.
const LEVEL := -1.85
const SPRING := Vector2i(0, -60)
const REACH := Rect2i(-42, -114, 84, 128)
const CELL := 2
const SQUARE: Array[Vector2i] = [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]

var _pool := MeshInstance3D.new()
var _wash := MeshInstance3D.new()
var _surge := 0.0
var _deep := {}


func build(w) -> void:
	_pool.mesh = _still(w)
	_pool.material_override = Water.river_material(REACH.size.y, REACH.size.x, true)
	var foam := StandardMaterial3D.new()
	foam.albedo_color = Color("c7fff4")
	foam.emission_enabled = true
	foam.emission = Color("6cc6cd")
	foam.cull_mode = BaseMaterial3D.CULL_DISABLED
	foam.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	foam.distance_fade_min_distance = 1.5
	foam.distance_fade_max_distance = 4.0
	_wash.material_override = foam
	for piece in [_pool, _wash]:
		piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(piece)


# Fills the hollow as far as the ground lets it. The sheet runs a cell into the rock all round, so the shore is where
# the two really meet. UV2.x carries the depth of the water in metres, below zero inside the rock.
func _still(w) -> ArrayMesh:
	var deep := _deep
	deep.clear()
	var squares := {}
	var open: Array[Vector2i] = [SPRING]
	while not open.is_empty():
		var at: Vector2i = open.pop_back()
		if deep.has(at) or not REACH.has_point(at):
			continue
		deep[at] = LEVEL - float(w.terrain.height(w.home.x + at.x, w.home.z + at.y))
		if deep[at] <= 0.0:
			continue
		for step in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			open.append(at + step * CELL)
		for corner in SQUARE:
			squares[at - corner * CELL] = true
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	for square: Vector2i in squares:
		for k in [0, 1, 2, 0, 2, 3]:
			var at: Vector2i = square + SQUARE[k] * CELL
			if not deep.has(at):
				deep[at] = LEVEL - float(w.terrain.height(w.home.x + at.x, w.home.z + at.y))
			st.set_uv(Vector2(at - REACH.position) / Vector2(REACH.size))
			st.set_uv2(Vector2(deep[at], 0.0))
			st.add_vertex(Vector3(at.x, LEVEL, at.y))
	return st.commit()


# The still water's height over a point from home, -INF where none is drawn.
func water_height(at: Vector3) -> float:
	var cell := Vector2i(roundi(at.x / CELL), roundi(at.z / CELL)) * CELL
	return LEVEL if _pool.visible and _deep.get(cell, -1.0) > 0.0 else -INF


func _drape(w, at: Vector3, above: float) -> Vector3:
	at.y = w.terrain.height(w.home.x + at.x, w.home.z + at.z) + above
	return at


# A toothed ring of foam laid on the actual ground.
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


func follow_settings() -> void:
	Water.follow_settings(_pool.material_override)
	(_wash.material_override as StandardMaterial3D).emission_energy_multiplier = FlashGuard.emit(1.0)


# The steam leaves its mark outward in the instant it blows.
func erupt(w, at: Vector3) -> void:
	_surge = 0.42
	_wash.mesh = _rim(w, to_local(at), Vector2.ONE * Vent.RADIUS)


func pose(driver) -> void:
	_pool.visible = driver.count.phase > 1
	_surge = maxf(0.0, _surge - get_physics_process_delta_time())
	_wash.visible = _surge > 0.0
	if _wash.visible:
		_wash.position.y = sin(PI * _surge / 0.42) * 2.6
