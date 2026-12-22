extends Node3D

# How the very old hole looks: its floor and walls in the World 1 scans, the broken rock that rings
# it, the land and sky past that, and the vent. old_hole.gd owns the shape and all that can be
# touched; nothing here collides.

const Shape := preload("res://src/world/old_hole_shape.gd")
const WorldSurface := preload("res://src/presentation/world_surface.gd")
const FarLand := preload("res://src/presentation/far_land.gd")
const Spillway := preload("res://src/presentation/spillway_scenery.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")

const NAME := "Dressing"
const MAP := "hole"
const VENT := "res://assets/models/crater/vent.glb"
const DEBRIS := "res://assets/models/crater/vent_debris.glb"
const GROUND := "res://assets/shaders/crater_ground.gdshader"
const STEAM := "res://assets/shaders/crater_steam.gdshader"
const EMBERS := "res://assets/shaders/crater_embers.gdshader"
const GLOW := "res://assets/shaders/crater_glow.gdshader"
const RUBBLE := "res://assets/models/rubble/w1_%s.glb"
const RIM := "res://assets/crater/rim.res"
const ROCK := "res://assets/park/cliff_rock.gdshader"

const PIECES := ["block_a", "block_b", "block_c", "block_d", "stone_a", "stone_b", "stone_c", "stone_d",
	"scree_a", "scree_b", "scree_c", "spire_a", "spire_b", "spire_c"]
const THROAT_R := 9.0
const SEED := 1122

var _surface: WorldSurface
var _pieces := {}
var _batches := {}
var _plumes: Array[ShaderMaterial] = []
var _smoke: GPUParticles3D
var _crater
var _player


# The shaders no park has compiled, and every file the hole is drawn from, for whoever means to
# have them in hand before the ride.
static func shaders() -> Array[String]:
	return [GROUND, ROCK, STEAM, GLOW, EMBERS, FarLand.LAND]


static func files() -> Array[String]:
	var paths: Array[String] = [RIM, VENT, DEBRIS]
	for piece in PIECES:
		paths.append(RUBBLE % piece)
	paths.append_array(FarLand.files(MAP))
	return paths


static func dress(crater: Node3D, environment: Environment, player) -> Node3D:
	var had := crater.get_node_or_null(NAME)
	if had != null:
		return had
	var scenery: Node3D = new()
	scenery.name = NAME
	scenery._player = player
	scenery._crater = crater
	crater.add_child(scenery)
	scenery._build(environment)
	return scenery


# The ending's pictures load their own scans between the hole being dressed and being ridden, and
# clear them when they go: the hole takes the card again as the ride starts.
static func take_surface(ride: Node) -> void:
	var scenery := ride.find_child(NAME, true, false)
	if scenery != null:
		scenery._surface.activate()


func holds_surface() -> bool:
	return _surface.is_active()


func _build(environment: Environment) -> void:
	_surface = WorldSurface.new()
	_surface.load_park(MAP, [])
	_surface.activate()
	var paint := ShaderMaterial.new()
	paint.shader = load(GROUND)
	paint.set_shader_parameter("throat", Vector3(Shape.VENT_AT.x, Shape.VENT_AT.y, THROAT_R))
	paint.set_shader_parameter("rim_r", Shape.RIM_R)
	paint.set_shader_parameter("tread_line", _crater.track_line())
	_dress_props()
	_build_rim(paint)
	_build_stones()
	_hang_batches()
	_build_vent()
	_build_steam()
	FarLand.stand(self, MAP, environment)


func _process(_delta: float) -> void:
	for paint in _plumes:
		paint.set_shader_parameter("ball", _player.shown_position())
	_smoke.visible = _crater.way_home_shown()


func _exit_tree() -> void:
	if _surface != null:
		_surface.release()


# The ground past the berm, the broken rim and what has fallen from it, as tools/wall_bake.gd
# made them. Inside the berm the ground follows the collider within less than a ball would feel.
func _build_rim(paint: Material) -> void:
	var pack: Resource = load(RIM)
	if pack == null:
		return
	var ground := MeshInstance3D.new()
	ground.name = "Ground"
	ground.mesh = pack.get_meta(&"ground")
	ground.material_override = paint
	add_child(ground)
	var rock := ShaderMaterial.new()
	rock.shader = load(ROCK)
	var meshes: Array = pack.get_meta(&"tiles")
	var places: PackedVector3Array = pack.get_meta(&"places")
	for i in meshes.size():
		var tile := MeshInstance3D.new()
		tile.name = "Rock%d" % i
		tile.mesh = meshes[i]
		tile.position = places[i]
		tile.material_override = rock
		add_child(tile)
	var fallen: Dictionary = pack.get_meta(&"fallen")
	for piece: String in fallen:
		for where: Transform3D in fallen[piece]:
			_add(piece, where)


# Loose stone on the slopes and round the vent, none of it tall enough to notice a ball going over.
func _build_stones() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED + 1
	for k in 900:
		var bearing := rng.randf() * TAU
		# They gather in the gullies, and more lie near the rim they fall from.
		bearing = lerpf(bearing, roundf(bearing / (PI * 0.5)) * PI * 0.5, rng.randf() * 0.7)
		var out := lerpf(24.0, Shape.RIM_R + 14.0, sqrt(rng.randf()))
		_lay("abcd"[rng.randi() % 4], sin(bearing) * out, cos(bearing) * out, rng.randf_range(0.14, 0.45) * (1.0 + float(rng.randf() < 0.04)), rng)
	for k in 160:
		var at := Shape.VENT_AT + Vector2.from_angle(rng.randf() * TAU) * (THROAT_R + 3.0 + 12.0 * rng.randf() * rng.randf())
		_lay("abcd"[rng.randi() % 4], at.x, at.y, rng.randf_range(0.15, 0.4), rng)


func _lay(which: String, x: float, z: float, size: float, rng: RandomNumberGenerator) -> void:
	if Vector2(x, z).distance_to(Shape.VENT_AT) < THROAT_R + 2.5:
		return
	var basis := Basis(Quaternion(Vector3.UP, Shape.normal(x, z))) * Basis(Vector3.UP, rng.randf() * TAU)
	_add("stone_" + which, Transform3D(basis.scaled_local(Vector3.ONE * size), Vector3(x, Shape.height(x, z), z)))


func _add(piece: String, where: Transform3D) -> void:
	if not _batches.has(piece):
		_batches[piece] = [] as Array[Transform3D]
	_batches[piece].append(where)


# One draw for each shape of rock.
func _hang_batches() -> void:
	for piece: String in _batches:
		var mesh := _mesh_of(RUBBLE % piece)
		if mesh == null:
			continue
		var rows: Array[Transform3D] = _batches[piece]
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.mesh = mesh
		multi.instance_count = rows.size()
		for i in rows.size():
			multi.set_instance_transform(i, rows[i])
		var view := MultiMeshInstance3D.new()
		view.name = "Rocks_" + piece
		view.multimesh = multi
		if piece.begins_with("stone"):
			view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(view)
		WorldSurface.dress(view)
	_batches.clear()


func _mesh_of(path: String) -> Mesh:
	var packed := load(path) as PackedScene
	if packed == null:
		return null
	var model := packed.instantiate()
	var views := model.find_children("*", "MeshInstance3D", true, false)
	var mesh: Mesh = null if views.is_empty() else (views[0] as MeshInstance3D).mesh
	model.free()
	return mesh


# The models old_hole.gd stood here name their surfaces for the World 1 sets.
func _dress_props() -> void:
	for view: MeshInstance3D in _crater.find_children("*", "MeshInstance3D", true, false):
		if view.mesh == null:
			continue
		for i in view.mesh.get_surface_count():
			var source := view.mesh.surface_get_material(i)
			if source != null and Spillway.W1_PBR_SETS.has(source.resource_name):
				view.set_surface_override_material(i, Spillway.w1_pbr_material(source.resource_name))


func _build_vent() -> void:
	var mouth := Shape.floor_point(Shape.VENT_AT.x, Shape.VENT_AT.y)
	for row in [["Vent", VENT], ["VentDebris", DEBRIS]]:
		var packed := load(row[1]) as PackedScene
		if packed == null:
			continue
		var model := packed.instantiate() as Node3D
		model.name = row[0]
		add_child(model)
		model.position = mouth
		for view: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
			for i in view.mesh.get_surface_count():
				var slot := view.mesh.surface_get_material(i).resource_name
				view.set_surface_override_material(i, Spillway.w1_pbr_material(slot))
	_build_fire(mouth)


# The light from below: a bed of live rock at the foot of the shaft, and the heat standing over it.
# No lamps: the crater is freed with the lap, and a freed light takes the renderer with it.
func _build_fire(mouth: Vector3) -> void:
	var bed := MeshInstance3D.new()
	bed.name = "Embers"
	var disc := PlaneMesh.new()
	disc.size = Vector2.ONE * 11.0
	bed.mesh = disc
	var paint := ShaderMaterial.new()
	paint.shader = load(EMBERS)
	paint.set_shader_parameter("motion", 0.0 if MotionPrefs.reduced_motion else 1.0)
	bed.material_override = paint
	bed.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bed.position = mouth + Vector3(0.0, -26.0, 0.0)
	add_child(bed)
	var heat := MeshInstance3D.new()
	heat.name = "Heat"
	var tube := CylinderMesh.new()
	tube.top_radius = 4.75
	tube.bottom_radius = 4.75
	tube.height = 17.0
	tube.radial_segments = 36
	tube.cap_top = false
	tube.cap_bottom = false
	heat.mesh = tube
	var haze := ShaderMaterial.new()
	haze.shader = load(GLOW)
	haze.set_shader_parameter("motion", 0.0 if MotionPrefs.reduced_motion else 1.0)
	heat.material_override = haze
	heat.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	heat.position = mouth + Vector3(0.0, -17.5, 0.0)
	add_child(heat)


# Steam that starts deep in the throat and thins as it climbs, and the camp's smoke past the rim,
# which comes on with the way home. Neither stands between the eye and the ball: the shader clears
# a window round the line to it.
func _build_steam() -> void:
	var mouth := Shape.floor_point(Shape.VENT_AT.x, Shape.VENT_AT.y)
	_plume("Steam", mouth + Vector3.DOWN * 14.0, 70, 9.0, Vector2(3.2, 5.5), 3.0, 12.0, mouth.y)
	_smoke = _plume("CampSmoke", _crater.camp_point() + Vector3.UP * 3.0, 60, 15.0, Vector2(4.0, 5.2), 0.8, 7.0, -1000.0)
	_smoke.visible = false


func _plume(label: String, from: Vector3, amount: int, seconds: float, speed: Vector2, spread_m: float,
		card_m: float, fire_y: float) -> GPUParticles3D:
	var plume := GPUParticles3D.new()
	plume.name = label
	plume.amount = amount
	plume.lifetime = seconds
	plume.preprocess = seconds
	plume.fixed_fps = 0
	plume.speed_scale = 0.0 if MotionPrefs.reduced_motion else 1.0
	plume.position = from
	plume.visibility_aabb = AABB(Vector3(-30.0, -10.0, -30.0), Vector3(60.0, 100.0, 60.0))
	var rise := ParticleProcessMaterial.new()
	rise.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	rise.emission_box_extents = Vector3(spread_m, 1.0, spread_m)
	rise.direction = Vector3.UP
	rise.spread = 8.0
	rise.initial_velocity_min = speed.x
	rise.initial_velocity_max = speed.y
	rise.gravity = Vector3(0.35, 0.0, 0.2)
	rise.angle_min = 0.0
	rise.angle_max = 360.0
	rise.angular_velocity_min = -12.0
	rise.angular_velocity_max = 12.0
	rise.scale_min = 0.8
	rise.scale_max = 1.3
	var grow := Curve.new()
	grow.add_point(Vector2(0.0, 0.35))
	grow.add_point(Vector2(1.0, 1.0))
	var grow_texture := CurveTexture.new()
	grow_texture.curve = grow
	rise.scale_curve = grow_texture
	plume.process_material = rise
	var card := QuadMesh.new()
	card.size = Vector2.ONE * card_m
	var paint := ShaderMaterial.new()
	paint.shader = load(STEAM)
	paint.set_shader_parameter("mouth_y", fire_y)
	card.material = paint
	_plumes.append(paint)
	plume.draw_pass_1 = card
	plume.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(plume)
	return plume
