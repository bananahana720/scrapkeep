extends Node3D

const GraphicsPreset := preload("res://src/presentation/graphics_preset.gd")
const Palette := preload("res://src/core/palette.gd")
const Rock := preload("res://src/presentation/rim_cut.gdshader")
const Horizon := preload("res://src/presentation/rim_horizon.gdshader")
const Spill := preload("res://src/presentation/rim_spill.gdshader")
const SunDust := preload("res://src/presentation/rim_sun.gdshader")
const SECTIONS := ["rim_cut", "rim_upper", "rim_lower", "rim_drive", "rim_horizon", "rim_undercut", "rim_haul", "rim_vault"]
const THROW_M := 5.0
const ROD_M := 14.0
const SKIP_SPEED := 15.0
const TURN_RATE := 1.65

var _drive: Skeleton3D
var _crank: int
var _rod: int
var _crosshead: int
var _rail: Curve3D
var _skips: MultiMesh
var _lead_skip: Node3D
var _exhaust: ShaderMaterial


# All the static spill volumes share a draw. Their transforms stay in the cut's
# local frame so a park can be prepared before it enters the tree.
class LightPools extends MultiMeshInstance3D:
	var volumes: Array[Transform3D] = []
	var _tints := PackedColorArray()

	func add_pool(at: Vector3, colour: Color, energy: float, reach := 38.0) -> void:
		volumes.append(Transform3D(Basis.from_scale(Vector3.ONE * reach), at))
		var tone := colour.srgb_to_linear()
		tone.a = energy
		_tints.append(tone)

	func move_pool(i: int, at: Vector3) -> void:
		volumes[i].origin = at
		multimesh.set_instance_transform(i, volumes[i])

	func build(globe: Mesh) -> void:
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.use_custom_data = true
		batch.mesh = globe
		batch.instance_count = volumes.size()
		for i in volumes.size():
			batch.set_instance_transform(i, volumes[i])
			batch.set_instance_custom_data(i, _tints[i])
		multimesh = batch
		cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		visibility_range_end = 400.0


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
	_work_lights(cut, sites)
	_skylights(cut, sites)
	cut._connect_pump(drive_advanced)


static func rail_loop(pins: Array[Node], lift_y := 0.0) -> Curve3D:
	var curve := Curve3D.new()
	pins.sort_custom(func(a, b): return String(a.name) < String(b.name))
	var points := PackedVector3Array()
	# The gallery is authored in the cut's local frame. Parks may be built off-tree.
	for pin: Node3D in pins:
		points.append(pin.position + Vector3.UP * lift_y)
	# The rail is a closed Catmull-Rom spline. Convert the tangents to cubic Bezier handles.
	for i in points.size() + 1:
		var handle := (points[(i + 1) % points.size()] - points[i - 1]) / 6.0
		curve.add_point(points[i % points.size()], -handle, handle)
	return curve


func _hang_skips(bucket: MeshInstance3D, iron: Material) -> void:
	_rail = rail_loop(find_children("HaulPin_*", "Node3D", true, false))
	_skips = MultiMesh.new()
	_skips.transform_format = MultiMesh.TRANSFORM_3D
	_skips.mesh = bucket.mesh
	_skips.instance_count = 4
	_lead_skip = Node3D.new()
	_lead_skip.name = "LeadSkip"
	add_child(_lead_skip)
	var train := MultiMeshInstance3D.new()
	train.name = "OreTrain"
	train.multimesh = _skips
	train.material_override = iron
	train.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(train)
	GraphicsPreset.register_scenery(train)
	bucket.free()


func _connect_pump(drive_advanced: Signal) -> void:
	var pump := find_child("CrankPump", true, false) as MeshInstance3D
	_drive = pump.get_node(pump.skeleton)
	_crank = _drive.find_bone("WheelCrank")
	_rod = _drive.find_bone("ConnectingRod")
	_crosshead = _drive.find_bone("Crosshead")
	_turn(0.0)
	drive_advanced.connect(_turn)


func bind_plume(key: String, material: ShaderMaterial) -> void:
	if key == "crew:undercut_lamps":
		# The crew marker keeps its own distance fade and leaves when the home breaks.
		_exhaust = material
		_exhaust.shader = preload("res://src/presentation/rim_exhaust.gdshader")


func _turn(seconds: float) -> void:
	# The mount's Y axis is the axle. The rod stays rigid as the piston travels down Z.
	var crank := Quaternion(Vector3.UP, seconds * TURN_RATE)
	var pin := crank * (Vector3.RIGHT * THROW_M)
	var rod := Quaternion(Vector3.UP, asin(-pin.x / ROD_M))
	_drive.set_bone_pose_rotation(_crank, crank)
	_drive.set_bone_pose_position(_rod, pin)
	_drive.set_bone_pose_rotation(_rod, rod)
	_drive.set_bone_pose_position(_crosshead, pin + rod * (Vector3.BACK * ROD_M))
	if _exhaust != null:
		_exhaust.set_shader_parameter("stroke", seconds * TURN_RATE)
	var length := _rail.get_baked_length()
	for i in _skips.instance_count:
		var distance := fposmod(i * length / _skips.instance_count + seconds * SKIP_SPEED, length)
		var pose := _rail.sample_baked_with_rotation(distance, true)
		# The rail is unbanked. Keep both wheels down through the return curve.
		pose.basis = Basis.looking_at(-pose.basis.z, Vector3.UP)
		_skips.set_instance_transform(i, pose)
		if i == 0:
			_lead_skip.transform = pose


# Project the lamp pools onto cinder without pairing new lights with combat particles.
static func spill_mesh(soft_near_m := 0.0) -> SphereMesh:
	var projection := ShaderMaterial.new()
	projection.shader = Spill
	projection.set_shader_parameter("soft_near_m", soft_near_m)
	projection.set_shader_parameter("grit", load("res://assets/textures/pbr/nb3_w2_cinder_slag_albedo.png"))
	projection.set_shader_parameter("cracks", load("res://assets/textures/pbr/nb3_w2_cinder_slag_normal.png"))
	var globe := SphereMesh.new()
	# Put a ring on the equator so the shader can close the top at the bulb.
	# The shortest chord still clears the unit falloff between facets.
	globe.radius = 1.09
	globe.height = 2.18
	globe.radial_segments = 10
	globe.rings = 5
	globe.material = projection
	return globe


static func _above_ground(cut: Node3D, sites, local_pos: Vector3, pad := 0.5) -> bool:
	var wp := cut.to_global(local_pos)
	return wp.y >= sites.height(Vector2(wp.x, wp.z)) + pad


static func _work_lights(cut: Node3D, sites) -> void:
	var globe := spill_mesh()
	var pools := LightPools.new()
	pools.name = "WorkLights"
	for socket: Node3D in cut.find_children("Flood_*", "Node3D", true, false):
		if _above_ground(cut, sites, socket.position):
			pools.add_pool(socket.position, Palette.SODIUM, 4.6)
	if _above_ground(cut, sites, Vector3(5, -9, 101)):
		pools.add_pool(Vector3(5, -9, 101), Color("ffd19a"), 4.8)
	for key in ["DriveLight", "DriveSpill"]:
		var s: Node3D = cut.find_child(key, true, false)
		if s != null and _above_ground(cut, sites, s.position):
			pools.add_pool(s.position, Color("279dff"), 3.6)
	# Alternate work light and insulator spill down the bank, skipping sockets buried in the rim walls.
	for key in ["Tap_52", "Tap_101", "Tap_161"]:
		var s: Node3D = cut.find_child(key, true, false)
		if s != null and _above_ground(cut, sites, s.position):
			pools.add_pool(s.position, Color("48baff"), 7.2, 24.0)
	for key in ["Sconce_82", "Sconce_116", "Sconce_193"]:
		var s: Node3D = cut.find_child(key, true, false)
		if s != null and _above_ground(cut, sites, s.position):
			pools.add_pool(s.position, Palette.SODIUM, 8.4, 31.0)
	# The near hangers throw light obliquely across the landing and the bend.
	for spec in [["HaulLamp_08", 27.0, 54.0], ["HaulLamp_24", 22.0, 48.0], ["HaulLamp_40", 11.0, 44.0]]:
		var s: Node3D = cut.find_child(spec[0], true, false)
		if s != null and _above_ground(cut, sites, s.position):
			pools.add_pool(s.position, Palette.SODIUM, float(spec[1]), float(spec[2]))
	for key in ["HaulFeed_16", "HaulFeed_32"]:
		var s: Node3D = cut.find_child(key, true, false)
		if s != null and _above_ground(cut, sites, s.position):
			pools.add_pool(s.position, Color("48baff"), 15.0, 43.0)
	# The cradles rake the far floor. The broken prisms throw a colder pool beneath them.
	for socket: Node3D in cut.find_children("Cradle_*", "Node3D", true, false):
		if _above_ground(cut, sites, socket.position):
			pools.add_pool(socket.position, Palette.SODIUM, 23.0, 58.0)
	for socket: Node3D in cut.find_children("Vein_*", "Node3D", true, false):
		if _above_ground(cut, sites, socket.position):
			pools.add_pool(socket.position, Color("48cfff"), 17.0, 58.0)
	pools.build(globe)
	cut.add_child(pools)
	# Keep the moving light separate so the static buffer never needs another upload.
	var headlight := LightPools.new()
	headlight.name = "Headlight"
	headlight.add_pool(Vector3(0, 3.6, -3), Palette.SODIUM, 12.0, 39.0)
	headlight.build(globe)
	cut.get_node("LeadSkip").add_child(headlight)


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
		if view.name == &"CalciteVault":
			var stone := ShaderMaterial.new()
			stone.shader = preload("res://src/presentation/rim_vault.gdshader")
			stone.set_shader_parameter("stone", rock.get_shader_parameter("rock"))
			view.material_override = stone
			view.position.y += 28.0
		elif view.name == &"SandstoneRoof":
			view.material_override = rock
			view.position.y += 18.0
		elif view.name == &"SandstoneLower":
			view.material_override = rock
			view.position.y += 14.0
		elif String(view.name).begins_with("Sandstone"):
			view.material_override = rock
		elif view.name == &"OreSkip":
			cut._hang_skips(view, brass)
			continue
		elif view.name in [&"CrankPump", &"CutFeed", &"HaulRail", &"VaultCradles"]:
			# The pump and cable run sit entirely in the shadow of the west bank.
			view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			view.material_override = brass
		else:
			# The fixed housings share the pump's shelter under the west bank.
			view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			for surface in view.mesh.get_surface_count():
				if view.mesh.surface_get_material(surface).resource_name == "hydraulic":
					view.set_surface_override_material(surface, iron)
		GraphicsPreset.register_scenery(view)


static func _skylights(cut: Node3D, sites) -> void:
	var volume := BoxMesh.new()
	volume.size = Vector3.ONE * 2.0
	var dust := ShaderMaterial.new()
	dust.shader = SunDust
	volume.material = dust
	var slant := Basis(Quaternion(Vector3.UP, Vector3(-.39, .88, .27).normalized()))
	# Openings along the sun direction, in the model's downhill frame. Skip any buried in the rim walls.
	var raw_rifts := [Vector4(-6, 4, 37, 29), Vector4(10, -12, 103, 32), Vector4(18, -28, 160, 35),
			Vector4(-73, -28, 209, 75), Vector4(-54, -28, 228, 60)]
	var rifts: Array[Vector4] = []
	for rift: Vector4 in raw_rifts:
		if _above_ground(cut, sites, Vector3(rift.x, rift.y, rift.z), -rift.w * 0.5):
			rifts.append(rift)
	var cradles: Array[Node3D] = []
	for lamp: Node3D in cut.find_children("Cradle_*", "Node3D", true, false):
		if _above_ground(cut, sites, lamp.position):
			cradles.append(lamp)
	var shafts := MultiMesh.new()
	shafts.transform_format = MultiMesh.TRANSFORM_3D
	shafts.mesh = volume
	shafts.use_custom_data = true
	shafts.instance_count = rifts.size() + cradles.size()
	for i in rifts.size():
		var rift: Vector4 = rifts[i]
		var span := Vector3(10, rift.w, 5.5)
		shafts.set_instance_transform(i, Transform3D(slant.scaled_local(span), Vector3(rift.x, rift.y, rift.z)))
		shafts.set_instance_custom_data(i, Color.BLACK)
	# Dust under a cage flares outward from the lamp and stops at the floor.
	for i in cradles.size():
		var lamp: Node3D = cradles[i]
		var down := Vector3(.18, -1.0, -.08).normalized()
		var span := Basis(Quaternion(Vector3.DOWN, down)).scaled_local(Vector3(11, 26, 11))
		shafts.set_instance_transform(i + rifts.size(), Transform3D(span, lamp.position + down * 26.0))
		shafts.set_instance_custom_data(i + rifts.size(), Color.WHITE)
	var view := MultiMeshInstance3D.new()
	view.name = "DustShafts"
	view.multimesh = shafts
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	view.visibility_range_end = 400.0
	cut.add_child(view)

	var air := MeshInstance3D.new()
	air.name = "VaultHaze"
	var haze := ShaderMaterial.new()
	haze.shader = preload("res://src/presentation/rim_haze.gdshader")
	haze.render_priority = -16
	air.mesh = volume
	air.material_override = haze
	air.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	air.position = Vector3(-36, -31, 409)
	air.scale = Vector3(375, 126, 226)
	cut.add_child(air)
