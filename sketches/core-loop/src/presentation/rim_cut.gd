extends Node3D

const GraphicsPreset := preload("res://src/presentation/graphics_preset.gd")
const Palette := preload("res://src/core/palette.gd")
const Rock := preload("res://src/presentation/rim_cut.gdshader")
const Horizon := preload("res://src/presentation/rim_horizon.gdshader")
const Spill := preload("res://src/presentation/rim_spill.gdshader")
const SunDust := preload("res://src/presentation/rim_sun.gdshader")
const SECTIONS := ["rim_cut", "rim_upper", "rim_lower", "rim_drive", "rim_horizon", "rim_undercut"]
const THROW_M := 5.0
const ROD_M := 14.0

var _drive: Skeleton3D
var _crank: int
var _rod: int
var _crosshead: int


static func place(parent: Node3D, sites, drive_advanced: Signal) -> void:
	var cut := new()
	cut.name = "RimCut"
	for section in SECTIONS:
		var scene := load("res://assets/models/dig/%s.glb" % section) as PackedScene
		if scene == null:
			cut.free()
			return
		cut.add_child(scene.instantiate())
	var spawn: Vector2 = sites.map.spawn
	var heading: Vector3 = sites.map.heading
	cut.position = Vector3(spawn.x, sites.height(spawn), spawn.y)
	cut.rotation.y = atan2(heading.x, heading.z)
	parent.add_child(cut)
	_finish_surfaces(cut)
	_work_lights(cut)
	_skylights(cut)
	cut._connect_pump(drive_advanced)


func _connect_pump(drive_advanced: Signal) -> void:
	var pump := find_child("CrankPump", true, false) as MeshInstance3D
	_drive = pump.get_node(pump.skeleton)
	_crank = _drive.find_bone("WheelCrank")
	_rod = _drive.find_bone("ConnectingRod")
	_crosshead = _drive.find_bone("Crosshead")
	_turn(0.0)
	drive_advanced.connect(_turn)


func _turn(seconds: float) -> void:
	# The mount's Y axis is the axle. The rod stays rigid as the piston travels down Z.
	var crank := Quaternion(Vector3.UP, seconds * 1.65)
	var pin := crank * (Vector3.RIGHT * THROW_M)
	var rod := Quaternion(Vector3.UP, asin(-pin.x / ROD_M))
	_drive.set_bone_pose_rotation(_crank, crank)
	_drive.set_bone_pose_position(_rod, pin)
	_drive.set_bone_pose_rotation(_rod, rod)
	_drive.set_bone_pose_position(_crosshead, pin + rod * (Vector3.BACK * ROD_M))


# The bulbs are static. The rock carries their light in UV, and the road takes a
# depth-clipped projection so no extra light gets paired with combat particles.
static func _work_lights(cut: Node3D) -> void:
	var projection := ShaderMaterial.new()
	projection.shader = Spill
	projection.set_shader_parameter("grit", load("res://assets/textures/pbr/nb3_w2_cinder_slag_albedo.png"))
	projection.set_shader_parameter("cracks", load("res://assets/textures/pbr/nb3_w2_cinder_slag_normal.png"))
	var globe := SphereMesh.new()
	# The shell encloses the full falloff even between the facets of the sphere.
	globe.radius = 1.03
	globe.height = 2.06
	globe.radial_segments = 16
	globe.rings = 8
	globe.material = projection
	for socket in cut.find_children("Flood_*", "Node3D", true, false):
		_glow(socket, globe, Palette.SODIUM, 4.6)
	var bounce := Node3D.new()
	bounce.name = "RiftLight"
	bounce.position = Vector3(5, -9, 101)
	cut.add_child(bounce)
	_glow(bounce, globe, Color("ffd19a"), 4.8)
	for key in ["DriveLight", "DriveSpill"]:
		var socket := cut.find_child(key, true, false) as Node3D
		_glow(socket, globe, Color("279dff"), 3.6)
	# Alternate work light and insulator spill down the bank, leaving dark gaps between pools.
	for key in ["Tap_52", "Tap_101", "Tap_161"]:
		_glow(cut.find_child(key, true, false), globe, Color("48baff"), 7.2, 24.0)
	for key in ["Sconce_82", "Sconce_116", "Sconce_193"]:
		_glow(cut.find_child(key, true, false), globe, Palette.SODIUM, 8.4, 31.0)


static func _glow(socket: Node3D, mesh: Mesh, colour: Color, energy: float, reach := 38.0) -> void:
	var glow := MeshInstance3D.new()
	glow.name = "Pool"
	glow.mesh = mesh
	glow.scale = Vector3.ONE * reach
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	glow.visibility_range_end = 245.0
	socket.add_child(glow)
	var tone := colour.srgb_to_linear()
	glow.set_instance_shader_parameter("tint", Vector4(tone.r, tone.g, tone.b, energy))


static func _finish_surfaces(cut: Node3D) -> void:
	var rock := ShaderMaterial.new()
	rock.shader = Rock
	rock.set_shader_parameter("rock", load("res://assets/textures/pbr/nb3_w2_basalt_strata_albedo.png"))
	rock.set_shader_parameter("grit", load("res://assets/textures/pbr/nb3_w2_cinder_slag_albedo.png"))
	var iron := StandardMaterial3D.new()
	iron.vertex_color_use_as_albedo = true
	iron.metallic = .36
	iron.roughness = .55
	iron.uv1_triplanar = true
	iron.uv1_scale = Vector3.ONE / 5.5
	iron.normal_enabled = true
	iron.normal_texture = load("res://assets/textures/pbr/nb3_w2_quarry_iron_normal.png")
	iron.normal_scale = .7
	var brass := ShaderMaterial.new()
	brass.shader = preload("res://src/presentation/rim_pump.gdshader")
	brass.set_shader_parameter("iron", iron.normal_texture)
	for view: MeshInstance3D in cut.find_children("*", "MeshInstance3D", true, false):
		if view.name == &"SandstoneHorizon":
			var haze := ShaderMaterial.new()
			haze.shader = Horizon
			view.material_override = haze
			view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			continue
		if String(view.name).begins_with("Sandstone"):
			view.material_override = rock
		elif view.name in [&"CrankPump", &"CutFeed"]:
			# The pump and cable run sit entirely in the shadow of the west bank.
			view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			view.material_override = brass
		else:
			for surface in view.mesh.get_surface_count():
				if view.mesh.surface_get_material(surface).resource_name == "hydraulic":
					view.set_surface_override_material(surface, iron)
		GraphicsPreset.register_scenery(view)


static func _skylights(cut: Node3D) -> void:
	var volume := BoxMesh.new()
	volume.size = Vector3.ONE * 2.0
	var dust := ShaderMaterial.new()
	dust.shader = SunDust
	volume.material = dust
	var slant := Basis(Quaternion(Vector3.UP, Vector3(-.39, .88, .27).normalized()))
	# Centres follow the roof faults in the model's downhill frame.
	for rift: Vector3 in [Vector3(-6, 4, 37), Vector3(11, -10, 106), Vector3(-9, -21, 166)]:
		var shaft := MeshInstance3D.new()
		shaft.name = "DustShaft"
		shaft.mesh = volume
		shaft.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		shaft.transform = Transform3D(slant.scaled_local(Vector3(10, 29, 6)), rift)
		shaft.visibility_range_end = 250.0
		cut.add_child(shaft)
