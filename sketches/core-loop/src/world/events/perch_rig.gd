extends Node3D

const CLIFF := "res://assets/textures/pbr/nb3_w3_cloud_stone_"
const ARC_S := 2.0
const SPANS := 18
const BOLT := Color(1.45, 2.0, 2.4)
const ION := Color("75e6ff")
const ARROW_OUT_M := 10.0
const ARROW_UP_M := 6.0
const CALL_OUT_M := 13.0
const CALL_UP_M := 19.0
const CALL_DOWN_M := 7.5
const CALL_SCALE := 1.9
const BEAM_FROM_M := 26.0
const BEAM_M := 90.0
const CAGE := preload("res://assets/models/world_three/crown_perch_cage.glb")
const ARROW := preload("res://assets/models/world_three/crown_post_arrow.glb")
const LEFT := preload("res://assets/models/world_three/crown_spire_left.glb")
const RIGHT := preload("res://assets/models/world_three/crown_spire_right.glb")
const LEFT_BOLTS := preload("res://assets/models/world_three/crown_spire_left_detail1.glb")
const RIGHT_BOLTS := preload("res://assets/models/world_three/crown_spire_right_detail1.glb")

var _trail: Array[MeshInstance3D] = []
var _left := 0.0
var _lamps: Array[MeshInstance3D] = []
var _lit := paint(ION)
var _dark := paint(Color("334558"))


func setup(posts: Array[Vector3], top: Vector3) -> void:
	for foot in posts:
		var cage := _part(CAGE, self)
		cage.global_position = Vector3(foot.x, top.y - 6.0, foot.z)
		_lamps.append(cage.find_child("Lamp", true, false))
	light_post(0)
	var mesh := BoxMesh.new()
	var white := paint(BOLT)
	for i in SPANS:
		var link := MeshInstance3D.new()
		link.mesh = mesh
		link.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		link.material_override = white if i % 3 else _lit
		add_child(link)
		link.visible = false
		_trail.append(link)


func jump(a: Vector3, b: Vector3, rise: float) -> void:
	_left = ARC_S
	var last := a
	var side := (b - a).normalized().cross(Vector3.UP)
	for i in SPANS:
		var t := float(i + 1) / SPANS
		var point := a.lerp(b, t) + Vector3.UP * rise * 4.0 * t * (1.0 - t)
		if i < SPANS - 1:
			point += side * (1.6 if i % 2 else -1.6) + Vector3.UP * sin(i * 4.0) * 2.3
		var segment := point - last
		var axis := Basis.looking_at(segment, Vector3.UP)
		var link := _trail[i]
		link.global_transform = Transform3D(axis.scaled_local(Vector3(0.65, 0.65, segment.length() + 0.4)), (point + last) * 0.5)
		link.show()
		last = point


func step(delta: float) -> void:
	if _left > 0.0:
		_left -= delta
		if _left <= 0.000001:
			for link in _trail:
				link.hide()


func light_post(post: int) -> void:
	for i in _lamps.size():
		_lamps[i].material_override = _lit if i == post else _dark


static func arrows(marker: Node3D, colour: Color, count := 4, out_m := ARROW_OUT_M) -> void:
	var bulbs := paint(colour)
	for i in count:
		var arrow := _part(ARROW, marker)
		arrow.rotation.y = i * TAU / count
		arrow.position = arrow.basis.z * out_m + Vector3.UP * ARROW_UP_M
		arrow.find_child("Bulbs", true, false).material_override = bulbs


static func tint(marker: Node3D, colour: Color) -> void:
	marker.get_child(0).find_child("Bulbs", true, false).material_override.albedo_color = colour


# The arrows of a post at rest, or big and stamping down to it: 0 is the top of the stroke, 1 its end.
static func stamp(marker: Node3D, stroke: float, big: bool) -> void:
	var down := ease(clampf(stroke, 0.0, 1.0), 3.0)
	for arrow: Node3D in marker.get_children():
		var out := Vector3(arrow.position.x, 0.0, arrow.position.z).normalized()
		arrow.position = out * (CALL_OUT_M if big else ARROW_OUT_M) + Vector3.UP * (lerpf(CALL_UP_M, CALL_DOWN_M, down) if big else ARROW_UP_M)
		arrow.scale = Vector3.ONE * (CALL_SCALE if big else 1.0)


# A pillar of light over the post, seen above the stone from anywhere on the summit.
static func beam() -> MeshInstance3D:
	var pillar := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = 1.0
	mesh.bottom_radius = 1.0
	mesh.height = BEAM_M
	pillar.mesh = mesh
	pillar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pillar.material_override = paint(ION)
	pillar.material_override.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pillar.visible = false
	return pillar


# The climb landmark keeps its narrow collider until the stone opens.
# Nest the matching cut edges together, then move the same shells onto the road bodies.
func stone(side: int, center: Vector3) -> Node3D:
	var shell := _part(LEFT if side < 0 else RIGHT, self)
	_part(LEFT_BOLTS if side < 0 else RIGHT_BOLTS, shell)
	shell.scale = Vector3(0.5, 1.0, 0.5)
	shell.global_position = center + Vector3(side * 2.0, 19.0, 0.0)
	return shell


# Both halves sample the same cliff bands in world space.
static func _part(scene: PackedScene, parent: Node3D) -> Node3D:
	var piece := scene.instantiate() as Node3D
	parent.add_child(piece)
	for part: MeshInstance3D in piece.find_children("*", "MeshInstance3D", true, false):
		for i in part.mesh.get_surface_count():
			var source := part.get_active_material(i)
			var mat := source.duplicate() as BaseMaterial3D
			if source.resource_name == "stone":
				var rock := ShaderMaterial.new()
				rock.shader = load("res://assets/park/highdraft_spire.gdshader")
				part.set_surface_override_material(i, rock)
				continue
			elif source.resource_name == "strike_glass":
				mat.emission_enabled = true
				mat.emission = ION
				mat.emission_energy_multiplier = 1.0
			elif source.resource_name == "cast_bronze":
				mat.vertex_color_use_as_albedo = true
				mat.albedo_color = Color.WHITE
				mat.metallic = 0.24
				mat.roughness = 0.86
				mat.metallic_specular = 0.24
			_fade(mat)
			part.set_surface_override_material(i, mat)
	return piece


static func paint(tint: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_fade(mat)
	return mat


# Discard pixels close to the chase camera without hiding distant markers.
static func _fade(mat: BaseMaterial3D) -> void:
	mat.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_DITHER
	mat.distance_fade_min_distance = 5.0
	mat.distance_fade_max_distance = 10.0
