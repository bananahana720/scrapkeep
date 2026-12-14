extends RefCounted

const DigFx := preload("res://src/presentation/dig_fx.gd")
const GraphicsPreset := preload("res://src/presentation/graphics_preset.gd")
const Palette := preload("res://src/core/palette.gd")
const Rock := preload("res://src/presentation/rim_cut.gdshader")
const Horizon := preload("res://src/presentation/rim_horizon.gdshader")
const SunDust := preload("res://src/presentation/rim_sun.gdshader")
const SECTIONS := ["rim_cut", "rim_upper", "rim_lower", "rim_drive", "rim_horizon"]


static func place(parent: Node3D, sites, fx: DigFx) -> void:
	var cut := Node3D.new()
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
	for socket in cut.find_children("Flood_*", "Node3D", true, false):
		fx.add_fixture(socket, Palette.SODIUM, 16.0)
	fx.add_fixture(cut.find_child("DriveLight", true, false), Color("36aaff"), 13.5)
	fx.add_fixture(cut.find_child("DriveSpill", true, false), Color("74ceff"), 7.0)
	_skylights(cut)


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
	for view: MeshInstance3D in cut.find_children("*", "MeshInstance3D", true, false):
		if view.name == &"SandstoneHorizon":
			var haze := ShaderMaterial.new()
			haze.shader = Horizon
			view.material_override = haze
			view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			continue
		if String(view.name).begins_with("Sandstone"):
			view.material_override = rock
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
