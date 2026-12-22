extends Node3D
# The very old hole the ending lands in: the bowl, what was left beside the vent, and the way home
# that lights once the player has been thrown high enough to see it. Nothing here is a machine, and
# nothing but the ground can be touched.

const FlashGuard := preload("res://src/core/flash_guard.gd")
const Palette := preload("res://src/core/palette.gd")
const Shape := preload("res://src/world/old_hole_shape.gd")
const ParkRecipes := preload("res://src/world/park/park_recipes.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const WasherMesh := preload("res://src/core/washer_mesh.gd")

const CAMP := "res://assets/models/camp/"
# tools/blender/crater/props.py: the lamps, the gate and the tin. Their "_glass" meshes are lit here.
const PROP := "res://assets/models/crater/%s.glb"

const LINE_TO := 92.0
const HOME_AT := Vector2(0.0, Shape.RIM_R - 2.0)
const CAMP_AT := Vector2(0.0, Shape.RIM_R + 22.0)
const LAMPS := 7
const LAMP_FROM := 46.0
const LAMP_GAP := 6.5
const LAMP_LIGHT_SECONDS := 0.28

const TIN_AT := Shape.VENT_AT + Vector2(-13.0, 3.0)
const TRACK_FROM := Vector2(-96.0, -30.0)
const TIN_SCALE := 1.7
const TRACK_POINTS := 12
const WASHER_AT := Vector2(30.0, -14.0)
const WASHER_ORBIT := 13.0
const WASHER_SPEED := 4.0
const WASHER_R := 0.8

var body: StaticBody3D
var _way_home: Node3D
var _lamps: Array[StandardMaterial3D] = []
var _washer: Node3D
var _washer_turn := 0.0
var _open_for := -1.0
var _clock := 0.0


func build() -> bool:
	name = "OldHole"
	_build_ground()
	_build_lines()
	_build_tin()
	_build_washer()
	_build_way_home()
	return body != null


func home_point() -> Vector3:
	return Shape.floor_point(HOME_AT.x, HOME_AT.y) + Vector3.UP


func camp_point() -> Vector3:
	return Shape.floor_point(CAMP_AT.x, CAMP_AT.y)


func way_home_shown() -> bool:
	return _way_home.visible


func open_way_home() -> void:
	if _open_for >= 0.0:
		return
	_open_for = 0.0
	_way_home.visible = true


func animate(delta: float) -> void:
	_clock += delta
	_roll_washer(delta)
	if _open_for < 0.0:
		return
	_open_for += delta
	var still: bool = MotionPrefs.reduced_motion
	# The lamps come on one pair after another up the slope, which is the direction to go.
	for k in _lamps.size():
		var lit := 1.0 if still else clampf(_open_for / LAMP_LIGHT_SECONDS - float(k / 2), 0.0, 1.0)
		FlashGuard.set_emission(_lamps[k], minf(2.2 * lit, 1.0), 2.2 * lit)


# The solid bowl. presentation/crater_scenery.gd draws it.
func _build_ground() -> void:
	var side := int(Shape.HALF * 2.0 / Shape.STEP) + 1
	var heights := PackedFloat32Array()
	heights.resize(side * side)
	for j in side:
		for i in side:
			heights[j * side + i] = Shape.height(-Shape.HALF + i * Shape.STEP, -Shape.HALF + j * Shape.STEP)
	body = StaticBody3D.new()
	body.name = "Collider"
	body.collision_layer = 0
	body.collision_mask = 0
	body.set_collision_layer_value(ParkRecipes.WORLD_LAYER, true)
	add_child(body)
	var shape := HeightMapShape3D.new()
	shape.map_width = side
	shape.map_depth = side
	shape.map_data = heights
	var collider := CollisionShape3D.new()
	collider.shape = shape
	collider.scale = Vector3(Shape.STEP, 1.0, Shape.STEP)
	body.add_child(collider)


# The lines worth finding: a lamp where each ridge line runs out under the rim.
func _build_lines() -> void:
	var glass := _glow(Color(1.0, 0.72, 0.34), 2.0)
	for k in 4:
		var ridge := TAU * (k + 0.5) / 4.0
		var lamp := _prop(self, "ridge_lamp", glass)
		lamp.position = Shape.floor_point(sin(ridge) * (LINE_TO + 3.0), cos(ridge) * (LINE_TO + 3.0))
		lamp.rotation.y = ridge


# One modelled prop, stood in holder with its glass in the given paint.
func _prop(holder: Node3D, piece: String, glass: Material = null) -> Node3D:
	var view := (load(PROP % piece) as PackedScene).instantiate() as Node3D
	holder.add_child(view)
	for part: MeshInstance3D in view.find_children("*_glass", "MeshInstance3D", true, false):
		part.material_override = glass
	return view


# A model used as scenery: nothing in it collides or throws a shadow.
func _place(holder: Node3D, path: String) -> Node3D:
	var packed := load(path) as PackedScene
	if packed == null:
		return null
	var piece := packed.instantiate() as Node3D
	holder.add_child(piece)
	for solid: CollisionObject3D in piece.find_children("*", "CollisionObject3D", true, false):
		solid.collision_layer = 0
		solid.collision_mask = 0
	for mesh: GeometryInstance3D in piece.find_children("*", "GeometryInstance3D", true, false):
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Camp models name their surfaces by role; unpainted they are white.
	for view: MeshInstance3D in piece.find_children("*", "MeshInstance3D", true, false):
		if view.mesh == null or String(view.name).ends_with("-col"):
			view.visible = false
			continue
		for i in view.mesh.get_surface_count():
			var original := view.mesh.surface_get_material(i)
			var slot := String(original.resource_name) if original != null else ""
			if Palette.SLOT_TABLE.row(slot).get("kind", "") == "resource":
				view.set_surface_override_material(i, Palette.slot_material(slot))
	return piece


# The one line of tread from high on the far wall down to the tin, with no line leaving it, as
# points on the plan. The ground is printed with it by presentation/crater_scenery.gd.
func track_line() -> PackedVector2Array:
	var line := PackedVector2Array()
	for k in TRACK_POINTS:
		line.append(TRACK_FROM.bezier_interpolate(Vector2(-66.0, 26.0), Vector2(-42.0, 40.0), TIN_AT,
				float(k) / (TRACK_POINTS - 1)))
	return line


func _build_tin() -> void:
	var tin := _prop(self, "lunch_tin")
	tin.name = "LunchTin"
	tin.position = Shape.floor_point(TIN_AT.x, TIN_AT.y) + Vector3.UP * 0.1
	tin.basis = Basis(Quaternion(Vector3.UP, Shape.normal(TIN_AT.x, TIN_AT.y))) * Basis(Vector3.UP, deg_to_rad(38.0))
	# Sized to be read from a rolling ball, not from a hand.
	tin.basis = tin.basis.scaled_local(Vector3.ONE * TIN_SCALE)


func _build_washer() -> void:
	_washer = Node3D.new()
	_washer.name = "Washer"
	add_child(_washer)
	var ring := MeshInstance3D.new()
	ring.mesh = WasherMesh.build(WASHER_R * 0.42, WASHER_R, WASHER_R * 0.3)
	# It lies flat; stood on its edge it rolls about the holder's X.
	ring.rotation.z = PI * 0.5
	_washer.add_child(ring)
	_roll_washer(0.0)


func _roll_washer(delta: float) -> void:
	_washer_turn = fposmod(_washer_turn + delta * WASHER_SPEED / WASHER_ORBIT, TAU)
	var at := WASHER_AT + Vector2(sin(_washer_turn), cos(_washer_turn)) * WASHER_ORBIT
	_washer.position = Shape.floor_point(at.x, at.y) + Vector3.UP * WASHER_R
	var spin := Basis(Vector3.RIGHT, _clock * WASHER_SPEED / WASHER_R)
	_washer.basis = Basis(Vector3.UP, _washer_turn + PI * 0.5) * spin


# Lamps up the slope, a lit gate on the rim, and past it the fire with the kettle on.
func _build_way_home() -> void:
	_way_home = Node3D.new()
	_way_home.name = "WayHome"
	_way_home.visible = false
	add_child(_way_home)
	for k in LAMPS * 2:
		var side := -1.0 if k % 2 == 0 else 1.0
		var z := LAMP_FROM + (k / 2) * (HOME_AT.y - LAMP_FROM) / LAMPS
		var glass := _glow(Color(1.0, 0.66, 0.26), 0.0)
		_lamps.append(glass)
		var lamp := _prop(_way_home, "way_lamp", glass)
		lamp.position = Shape.floor_point(side * LAMP_GAP, z)
		# The lantern's arm reaches in over the track.
		lamp.rotation.y = 0.0 if side < 0.0 else PI
	_build_gate()
	_build_camp()


func _build_gate() -> void:
	var gate := _prop(_way_home, "gate", _glow(Color(1.0, 0.70, 0.30), 2.4))
	gate.name = "Gate"
	gate.position = Shape.floor_point(0.0, Shape.RIM_R)


func _build_camp() -> void:
	var camp := Node3D.new()
	camp.name = "Camp"
	_way_home.add_child(camp)
	camp.position = Shape.floor_point(CAMP_AT.x, CAMP_AT.y)
	for row in [["camp_fire_pit", Vector3.ZERO, 0.0, 2.2], ["camp_tarp", Vector3(-11.0, 0.0, 3.0), 2.6, 1.8],
			["camp_bench", Vector3(7.0, 0.0, 1.0), -1.4, 2.0], ["camp_lamp_post", Vector3(11.0, 0.0, -4.0), 3.6, 2.0],
			["camp_lamp_post", Vector3(-6.0, 0.0, -6.0), 0.6, 1.8]]:
		var piece := _place(camp, CAMP + String(row[0]) + ".glb")
		if piece == null:
			continue
		piece.position = row[1]
		piece.rotation.y = row[2]
		piece.scale = Vector3.ONE * float(row[3])


func _glow(colour: Color, energy: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = colour
	if colour.a < 1.0:
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.emission_enabled = true
	material.emission = Color(colour.r, colour.g, colour.b)
	FlashGuard.set_emission(material, minf(energy, 1.0), energy)
	return material
