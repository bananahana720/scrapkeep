extends Node3D
## Data-driven localized FogVolume mist troughs and zero-Light3D ray-marched volumetric lamp cones.
## Mist troughs sit strictly below/outside combat eye-line in spaces with volumetric air enabled;
## lamp cones attach to Night Shift floodlights, Camp dusk lanterns, and subterranean quarry works.
## Zero Light3D nodes are ever created or freed here.

const Palette := preload("res://src/core/palette.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const CampLayout := preload("res://src/world/camp_layout.gd")
const LAMP_CONE := preload("res://assets/shaders/lamp_cone.gdshader")

const NODE := "VolumetricVolumes"
const PRESET_GROUP := &"graphics_preset_followers"
const PRESET_META := &"scrapkeep_air_preset"
const MAST_HEAD_Y := 6.45
const CONE_FADE_M := 420.0
const REDUCED_MOTION_SCALE := 0.0

## Dusk lantern cone specs aligned with Camp's hanging and gate lamps (CampLayout places).
const CAMP_LANTERN_ROWS := [
	{"place": "gate", "at": Vector3(4.5, 7.3, 1.9), "color": Color("ffc98a"), "to": Vector3(-1.0, 0.0, 5.0), "angle": 48.0},
	{"place": "gate", "at": Vector3(-4.5, 7.3, 1.9), "color": Color("ffc98a"), "to": Vector3(0.5, 0.0, 17.0), "angle": 40.0},
	{"place": "table", "at": Vector3(0.0, 4.4, 0.0), "color": Color("ffb765")},
	{"place": "cradle", "at": Vector3(0.0, 3.55, 0.0), "color": Color("ffc27a"), "to": Vector3.ZERO, "angle": 58.0},
	{"place": "moss", "at": Vector3(0.2, 2.7, 0.9), "color": Color("ffa850")},
]

## Localized FogVolume mist pockets keyed by place/map/arena role ID.
## Only authored for spaces with volumetric air enabled; positioned strictly below or outside combat eye-line.
const MIST_ROWS := {
	"park_dam": [
		{"name": "DamPlungeMist", "at": Vector3(0.0, -4.0, 455.0), "ground_offset": -3.0,
			"size": Vector3(170.0, 14.0, 150.0), "density": 0.018, "albedo": Color("c8d4dc"),
			"emission": Color("0a1016"), "edge_fade": 0.55},
		{"name": "DamIntakeMist", "at": Vector3(-210.0, -4.5, -290.0), "ground_offset": -3.5,
			"size": Vector3(140.0, 12.0, 160.0), "density": 0.015, "albedo": Color("d8ccb8"),
			"emission": Color("0c0a08"), "edge_fade": 0.55},
	],
	"park_flume": [
		{"name": "FlumeWeirMist", "at": Vector3(-160.0, -4.0, -380.0), "ground_offset": -3.0,
			"size": Vector3(150.0, 12.0, 140.0), "density": 0.017, "albedo": Color("c2dad8"),
			"emission": Color("081012"), "edge_fade": 0.55},
		{"name": "FlumeTrestleMist", "at": Vector3(120.0, -4.5, 60.0), "ground_offset": -3.5,
			"size": Vector3(160.0, 13.0, 160.0), "density": 0.015, "albedo": Color("d4dcd4"),
			"emission": Color("090c0b"), "edge_fade": 0.55},
	],
	"park_islands": [
		{"name": "IslandsUnderDeckMist", "at": Vector3(0.0, -44.0, -120.0), "snap_ground": false,
			"size": Vector3(280.0, 22.0, 260.0), "density": 0.016, "albedo": Color("eee2cf"),
			"emission": Color("100c08"), "edge_fade": 0.62},
		{"name": "IslandsBowlDrift", "at": Vector3(-40.0, -48.0, 360.0), "snap_ground": false,
			"size": Vector3(240.0, 22.0, 220.0), "density": 0.016, "albedo": Color("e4d6c4"),
			"emission": Color("0d0a08"), "edge_fade": 0.62},
	],
	"park_crown": [
		{"name": "CrownBajadaShelf", "at": Vector3(0.0, -46.0, -340.0), "snap_ground": false,
			"size": Vector3(260.0, 20.0, 240.0), "density": 0.015, "albedo": Color("d6b8a4"),
			"emission": Color("100a08"), "edge_fade": 0.62},
		{"name": "CrownForecourtMist", "at": Vector3(0.0, -48.0, 260.0), "snap_ground": false,
			"size": Vector3(240.0, 20.0, 240.0), "density": 0.015, "albedo": Color("b8acc4"),
			"emission": Color("0b0910"), "edge_fade": 0.62},
	],
	"camp": [
		{"name": "CampWestDuskMist", "at": Vector3(-115.0, -3.0, -45.0), "ground_offset": -2.0,
			"size": Vector3(95.0, 10.0, 120.0), "density": 0.018, "albedo": Color("d8baa4"),
			"emission": Color("100a08"), "edge_fade": 0.60},
		{"name": "CampEastDuskMist", "at": Vector3(115.0, -3.0, 35.0), "ground_offset": -2.0,
			"size": Vector3(95.0, 10.0, 120.0), "density": 0.018, "albedo": Color("d4b6a2"),
			"emission": Color("100a08"), "edge_fade": 0.60},
	],
	"waking": [
		{"name": "WakingPitMist", "at": Vector3(0.0, -14.0, 0.0), "snap_ground": false,
			"size": Vector3(110.0, 12.0, 110.0), "density": 0.022, "albedo": Color("48627a"),
			"emission": Color("05090f"), "edge_fade": 0.55},
	],
	"great": [
		{"name": "GreatEveningRimMist", "at": Vector3(0.0, -12.0, 0.0), "snap_ground": false,
			"size": Vector3(130.0, 12.0, 130.0), "density": 0.016, "albedo": Color("a69ab4"),
			"emission": Color("0b0a12"), "edge_fade": 0.60},
	],
}

## Zero-Light3D volumetric lamp cones keyed by place role ID (in addition to look.floods).
## Camp cones derive positions from CampLayout.PLACES and CampLamps.ROWS via build_camp_cones().
const STATIC_CONES := {
	"park_pit": [
		{"name": "PitHoistConeA", "at": Vector3(0.0, 14.0, -680.0), "ground_offset": 14.0,
			"color": Color("ffe3bf"), "density": 0.16, "top_r": 0.45, "bottom_r": 6.5, "height": 15.0},
		{"name": "PitFloorConeB", "at": Vector3(-120.0, 13.0, -210.0), "ground_offset": 13.0,
			"color": Color("ffe3bf"), "density": 0.16, "top_r": 0.40, "bottom_r": 6.0, "height": 14.0},
	],
	"park_sinkhole": [
		{"name": "SinkholeCaissonConeA", "at": Vector3(120.0, 13.0, 165.0), "ground_offset": 13.0,
			"color": Color("ffe3bf"), "density": 0.20, "top_r": 0.40, "bottom_r": 6.2, "height": 14.5},
		{"name": "SinkholeTubeConeB", "at": Vector3(-110.0, 12.0, 110.0), "ground_offset": 12.0,
			"color": Color("ffe3bf"), "density": 0.19, "top_r": 0.40, "bottom_r": 5.8, "height": 13.5},
	],
}

## Place roles that carry Camp dusk lanterns built from CampLayout + CampLamps data rows.
const CAMP_LANTERN_ROLES := {"camp": true}

static var _cone_box: ArrayMesh

var _place_id := ""
var _air_enabled := true
var _mist: Array[FogVolume] = []
var _mist_base_emission: Array[Color] = []
var _cones: Array[MeshInstance3D] = []
var _cone_base_density: Array[float] = []


static func reset_for_tests() -> void:
	_cone_box = null


static func enter(host: Node3D, place_id: String, look: Dictionary, height_fn := Callable(), origin := Vector3.ZERO) -> Node3D:
	if not is_instance_valid(host):
		return null
	var existing := host.get_node_or_null(NODE)
	if existing != null:
		host.remove_child(existing)
		existing.queue_free()
	var vols := new()
	vols.name = NODE
	vols.position = origin
	host.add_child(vols)
	vols.configure(place_id, look, height_fn)
	return vols


func _ready() -> void:
	add_to_group(PRESET_GROUP)
	add_to_group(MotionPrefs.FOLLOWERS)
	var tree := get_tree()
	if tree != null and tree.root != null:
		_air_enabled = bool(tree.root.get_meta(PRESET_META, true))


func configure(place_id: String, look: Dictionary, height_fn := Callable()) -> void:
	_clear_children()
	_place_id = place_id
	var has_air: bool = not (look.get("air", {}) as Dictionary).is_empty()
	if has_air:
		for spec: Dictionary in MIST_ROWS.get(place_id, []):
			_add_mist_volume(spec, height_fn)
	for spec: Dictionary in STATIC_CONES.get(place_id, []):
		_add_lamp_cone(spec, height_fn)
	if CAMP_LANTERN_ROLES.has(place_id):
		_add_camp_lantern_cones(height_fn)
	var floods: Dictionary = look.get("floods", {})
	if not floods.is_empty():
		_add_flood_cones(floods, height_fn)
	comfort_changed()
	sync_preset(_air_enabled)


func mist_volumes() -> Array[FogVolume]:
	return _mist


func lamp_cones() -> Array[MeshInstance3D]:
	return _cones


func sync_preset(air_enabled: bool) -> void:
	_air_enabled = air_enabled
	for volume in _mist:
		if is_instance_valid(volume):
			volume.visible = air_enabled
	for cone in _cones:
		if is_instance_valid(cone):
			cone.visible = air_enabled


func comfort_changed() -> void:
	var motion_scale := REDUCED_MOTION_SCALE if MotionPrefs.reduced_motion else 1.0
	for i in _cones.size():
		var cone := _cones[i]
		if not is_instance_valid(cone):
			continue
		var mat := cone.material_override as ShaderMaterial
		if mat != null:
			mat.set_shader_parameter("density", FlashGuard.alpha(_cone_base_density[i]))
			mat.set_shader_parameter("motion_scale", motion_scale)
	for i in _mist.size():
		var volume := _mist[i]
		if not is_instance_valid(volume):
			continue
		var fmat := volume.material as FogMaterial
		if fmat != null:
			var base: Color = _mist_base_emission[i]
			var gain := FlashGuard.alpha(1.0)
			fmat.emission = Color(base.r * gain, base.g * gain, base.b * gain, 1.0)


func _clear_children() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	_mist.clear()
	_mist_base_emission.clear()
	_cones.clear()
	_cone_base_density.clear()


func _add_mist_volume(spec: Dictionary, height_fn: Callable) -> void:
	var at: Vector3 = spec["at"]
	var size: Vector3 = spec["size"]
	if bool(spec.get("snap_ground", true)) and height_fn.is_valid():
		at = Vector3(at.x, float(height_fn.call(at.x, at.z)) + float(spec.get("ground_offset", 0.0)), at.z)
	var volume := FogVolume.new()
	volume.name = String(spec["name"])
	volume.shape = RenderingServer.FOG_VOLUME_SHAPE_ELLIPSOID
	volume.size = size
	volume.position = at
	var fmat := FogMaterial.new()
	fmat.density = float(spec["density"])
	fmat.albedo = spec["albedo"]
	var base_em: Color = spec.get("emission", Color.BLACK)
	fmat.emission = base_em
	fmat.edge_fade = float(spec.get("edge_fade", 0.55))
	volume.material = fmat
	add_child(volume)
	_mist.append(volume)
	_mist_base_emission.append(base_em)


func _add_camp_lantern_cones(height_fn: Callable) -> void:
	var idx := 0
	for row: Dictionary in CAMP_LANTERN_ROWS:
		var place_key := String(row.get("place", ""))
		if not CampLayout.PLACES.has(place_key):
			continue
		var spot: Vector2 = CampLayout.spot(place_key)
		var ground_y: float = float(height_fn.call(spot.x, spot.y)) if height_fn.is_valid() else 0.0
		var frame: Transform3D = CampLayout.pose(place_key, ground_y)
		var local_at: Vector3 = row["at"]
		var world_at: Vector3 = frame * local_at
		var height_m := maxf(3.2, local_at.y + 0.4)
		var aim_dir := Vector3.DOWN
		var bottom_r := 2.8
		if row.has("to"):
			var target: Vector3 = frame * (row["to"] as Vector3)
			var to_vec := target - world_at
			if to_vec.length() > 0.5:
				height_m = minf(16.0, to_vec.length())
				aim_dir = to_vec.normalized()
			var angle_rad := deg_to_rad(clampf(float(row.get("angle", 42.0)) * 0.5, 10.0, 34.0))
			bottom_r = clampf(height_m * tan(angle_rad) * 0.55, 2.2, 6.0)
		_spawn_cone("CampLanternCone_%s_%d" % [place_key, idx], world_at, aim_dir,
			row["color"], 0.18, 0.22, bottom_r, height_m)
		idx += 1


func _add_flood_cones(floods: Dictionary, height_fn: Callable) -> void:
	var colour: Color = (floods.get("lamps", {}) as Dictionary).get("color", Palette.SODIUM)
	var scale_f := float(floods.get("scale", 1.5))
	var head_lift := MAST_HEAD_Y * (scale_f / 1.5)
	var sites: Array = floods.get("at", [])
	for i in sites.size():
		var row: Array = sites[i]
		var wx := float(row[0])
		var wz := float(row[1])
		var yaw := deg_to_rad(float(row[2]))
		var ground_y := float(height_fn.call(wx, wz)) if height_fn.is_valid() else 0.0
		var head := Vector3(wx, ground_y + head_lift, wz)
		var forward := Vector3(sin(yaw), 0.0, cos(yaw))
		var aim := (Vector3.DOWN + forward * 0.24).normalized()
		_spawn_cone("FloodCone%d" % i, head, aim, colour, 0.24, 0.35, 5.2, head_lift + 3.0)
	var dam: Dictionary = floods.get("dam", {})
	var dam_sites: Array = dam.get("at", [])
	var dam_color: Color = dam.get("color", colour)
	var aim_z := float(dam.get("aim_z", 470.0))
	for i in dam_sites.size():
		var at: Array = dam_sites[i]
		var from := Vector3(float(at[0]), float(at[1]), float(at[2]))
		var target_x := float(at[0]) * 0.5
		var target_y := float(height_fn.call(target_x, aim_z)) if height_fn.is_valid() else 0.0
		var to_vec := Vector3(target_x, target_y, aim_z) - from
		var reach := clampf(to_vec.length(), 18.0, 145.0)
		_spawn_cone("DamFloodCone%d" % i, from, to_vec.normalized(), dam_color, 0.20, 1.4, 24.0, reach)


func _add_lamp_cone(spec: Dictionary, height_fn: Callable) -> void:
	var at: Vector3 = spec["at"]
	if bool(spec.get("snap_ground", true)) and height_fn.is_valid():
		at = Vector3(at.x, float(height_fn.call(at.x, at.z)) + float(spec.get("ground_offset", at.y)), at.z)
	var aim: Vector3 = (spec.get("aim", Vector3.DOWN) as Vector3).normalized()
	_spawn_cone(String(spec["name"]), at, aim, spec["color"], float(spec["density"]),
		float(spec.get("top_r", 0.35)), float(spec.get("bottom_r", 5.5)), float(spec.get("height", 11.0)))


func _spawn_cone(label: String, head: Vector3, aim_down: Vector3, colour: Color,
		base_density: float, top_r: float, bottom_r: float, height_m: float) -> void:
	var dir := aim_down.normalized()
	var up := -dir
	var ref := Vector3.FORWARD if absf(up.dot(Vector3.FORWARD)) < 0.95 else Vector3.RIGHT
	var right := ref.cross(up).normalized()
	var back := up.cross(right).normalized()
	var mat := ShaderMaterial.new()
	mat.shader = LAMP_CONE
	mat.set_shader_parameter("lamp_color", colour)
	mat.set_shader_parameter("density", FlashGuard.alpha(base_density))
	mat.set_shader_parameter("top_radius", top_r)
	mat.set_shader_parameter("bottom_radius", bottom_r)
	mat.set_shader_parameter("height_m", height_m)
	mat.set_shader_parameter("motion_scale", REDUCED_MOTION_SCALE if MotionPrefs.reduced_motion else 1.0)
	var view := MeshInstance3D.new()
	view.name = label
	view.mesh = _cone_mesh(bottom_r, height_m)
	view.material_override = mat
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	view.visibility_range_end = CONE_FADE_M
	view.transform = Transform3D(Basis(right, up, back), head)
	add_child(view)
	_cones.append(view)
	_cone_base_density.append(base_density)


static func _cone_mesh(bottom_r: float, height_m: float) -> ArrayMesh:
	if _cone_box == null:
		var unit := BoxMesh.new()
		unit.size = Vector3(2.0, 1.0, 2.0)
		var st := SurfaceTool.new()
		st.append_from(unit, 0, Transform3D(Basis.IDENTITY, Vector3(0.0, -0.5, 0.0)))
		_cone_box = st.commit()
	var st_scaled := SurfaceTool.new()
	st_scaled.append_from(_cone_box, 0, Transform3D(Basis.from_scale(Vector3(bottom_r, height_m, bottom_r)), Vector3.ZERO))
	return st_scaled.commit()
