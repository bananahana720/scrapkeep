extends RefCounted

const CrewLook := preload("res://src/presentation/crew_look.gd")
const MachineBody := preload("res://src/presentation/machine_body.gd")
const Palette := preload("res://src/core/palette.gd")
const CraftMeshes := preload("res://src/core/craft_prop_meshes.gd")
const EnemyMotion := preload("res://src/presentation/enemy_motion.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")


const CLIP_PATH := "res://assets/models/ally_husk/ally_husk_clip.glb"
const TAG_PATH := "res://assets/models/ally_husk/ally_husk_tag.glb"
const MAST_PATH := "res://assets/models/ally_husk/ally_husk_mast.glb"
const LEAD_PATH := "res://assets/models/ally_husk/ally_husk_lead.glb"
const WRECK_PATH := "res://assets/models/ally_husk/ally_husk_wreck.glb"
const SHACKLE_PATH := "res://assets/models/ally_husk/ally_clamp_shackle.glb"

static var _shackle_scene: PackedScene


static func _dress_painted(mat: StandardMaterial3D, tile := 1.8) -> StandardMaterial3D:
	mat.albedo_texture = Palette.painted_texture()
	mat.uv1_triplanar = true
	mat.uv1_scale = Vector3.ONE / maxf(tile, 0.25)
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return mat


static func reset_for_tests() -> void:
	_shackle_scene = null


static func instantiate_shackle() -> Node3D:
	if _shackle_scene == null and ResourceLoader.exists(SHACKLE_PATH):
		_shackle_scene = ResourceLoader.load(SHACKLE_PATH) as PackedScene
	if _shackle_scene != null:
		var inst := _shackle_scene.instantiate() as Node3D
		for mi in inst.find_children("*", "MeshInstance3D", true, false):
			var m := (mi as MeshInstance3D).mesh
			if m != null and m.get_surface_count() > 0:
				var mat0 := m.surface_get_material(0) as StandardMaterial3D
				if mat0 != null:
					mat0.vertex_color_use_as_albedo = true
					mat0.metallic = 0.45
					mat0.roughness = 0.38
		return inst
	return null

const ENEMY_CHASSIS := {
	"chaser": "res://assets/models/world_one/enemy_chaser.glb",
	"plated_brute": "res://assets/models/world_one/enemy_plated_brute.glb",
	"lobber": "res://assets/models/world_one/enemy_lobber.glb",
	"boom_tender": "res://assets/models/world_one/enemy_boom_tender.glb",
}

const ANCHORS := {
	"chaser": {
		"body_y": 1.50, "forward_z": -1.0,
		"clip_l": Vector3(-0.82, 0.56, 0.04), "clip_l_rot": Vector3(0.0, 75.0, 10.0),
		"clip_r": Vector3(0.82, 0.56, 0.04), "clip_r_rot": Vector3(0.0, -75.0, -10.0),
		"tag": Vector3(0.0, 0.88, -0.46), "tag_rot": Vector3(12.0, 0.0, 0.0),
		"mast": Vector3(0.0, 1.16, 0.34), "mast_rot": Vector3(0.0, 0.0, 0.0),
	},
	"plated_brute": {
		"body_y": 1.10, "forward_z": 1.0,
		"clip_l": Vector3(-1.42, 0.88, 0.10), "clip_l_rot": Vector3(0.0, 105.0, 10.0),
		"clip_r": Vector3(1.42, 0.88, 0.10), "clip_r_rot": Vector3(0.0, -105.0, -10.0),
		"tag": Vector3(0.0, 1.08, 1.16), "tag_rot": Vector3(-10.0, 180.0, 0.0),
		"mast": Vector3(0.0, 1.10, -0.35), "mast_rot": Vector3(0.0, 180.0, 0.0),
	},
	"lobber": {
		"body_y": 2.00, "forward_z": 1.0,
		"clip_l": Vector3(-1.12, 1.28, -0.10), "clip_l_rot": Vector3(0.0, 95.0, 8.0),
		"clip_r": Vector3(1.12, 1.28, -0.10), "clip_r_rot": Vector3(0.0, -95.0, -8.0),
		"tag": Vector3(0.0, 0.52, 0.84), "tag_rot": Vector3(-14.0, 180.0, 0.0),
		"mast": Vector3(0.86, 1.48, -0.82), "mast_rot": Vector3(0.0, 165.0, -8.0),
	},
	"boom_tender": {
		"body_y": 0.0, "forward_z": -1.0,
		"clip_l": Vector3(-1.14, 1.02, -0.20), "clip_l_rot": Vector3(0.0, 82.0, 8.0),
		"clip_r": Vector3(1.14, 1.02, -0.20), "clip_r_rot": Vector3(0.0, -82.0, -8.0),
		"tag": Vector3(0.0, 1.18, -1.26), "tag_rot": Vector3(12.0, 0.0, 0.0),
		"mast": Vector3(0.0, 1.56, 0.82), "mast_rot": Vector3(0.0, 0.0, 0.0),
	},
}

const ZONE_PRIORITY := 36
const ZONE_LIFT := 0.18
const AMBER_HEX := "e5a044"


static func attach_crew_look(host: Node3D, kind: String, body_radius: float, half_height: float) -> CrewLook:
	var flies := CrewLook.new()
	host.add_child(flies)
	flies.fit(attach_own_body(host, kind, body_radius, half_height), half_height, body_radius)
	return flies


## The body that the machine had, as it stood, with its lamps out.
static func attach_own_body(host: Node3D, kind: String, body_radius: float, half_height: float) -> Node3D:
	if MachineBody.built(kind):
		var stood: MachineBody = MachineBody.stand(kind, host, 0.0)
		stood.go_dark()
		return stood
	var body: Node3D
	for world: String in ["world_one", "world_two", "world_three"]:
		var path := "res://assets/models/%s/enemy_%s.glb" % [world, kind]
		if ResourceLoader.exists(path):
			var packed: PackedScene = load(path)
			body = packed.instantiate()
			break
	if body == null:
		body = _build_chassis(kind, body_radius, half_height)
	var anchor: Dictionary = ANCHORS.get(kind, _fallback_anchor(body_radius, half_height))
	var high: float = anchor["body_y"]
	body.position.y = high
	if float(anchor["forward_z"]) > 0.0:
		body.rotation.y = PI
	host.add_child(body)
	return body


static func attach_husk_look(host: Node3D, kind: String, body_radius := 1.0, half_height := 1.5, elite := false) -> Dictionary:
	var visual := Node3D.new()
	visual.name = "AllyHuskLook"
	host.add_child(visual)

	var anchor: Dictionary = ANCHORS.get(kind, _fallback_anchor(body_radius, half_height))
	var chassis_root := Node3D.new()
	chassis_root.name = "ChassisRoot"
	chassis_root.position = Vector3(0.0, float(anchor["body_y"]), 0.0)
	if float(anchor["forward_z"]) > 0.0:
		chassis_root.rotation.y = PI
	if elite:
		chassis_root.scale = Vector3.ONE * 1.12
	visual.add_child(chassis_root)

	var body_node := _build_chassis(kind, body_radius, half_height)
	body_node.name = "HuskChassis"
	chassis_root.add_child(body_node)

	var amber_mats: Array = []
	var clip_l := _instantiate_overlay(CLIP_PATH, "ClipL", amber_mats)
	var clip_r := _instantiate_overlay(CLIP_PATH, "ClipR", amber_mats)
	var tag := _instantiate_overlay(TAG_PATH, "WorkOrderTag", amber_mats)
	var mast := _instantiate_overlay(MAST_PATH, "ClipMast", amber_mats)

	clip_l.position = anchor["clip_l"]
	clip_l.rotation_degrees = anchor["clip_l_rot"]
	clip_r.position = anchor["clip_r"]
	clip_r.rotation_degrees = anchor["clip_r_rot"]
	tag.position = anchor["tag"]
	tag.rotation_degrees = anchor["tag_rot"]
	mast.position = anchor["mast"]
	mast.rotation_degrees = anchor["mast_rot"]

	chassis_root.add_child(clip_l)
	chassis_root.add_child(clip_r)
	chassis_root.add_child(tag)
	chassis_root.add_child(mast)

	var lead_l := _bridge_lead(chassis_root, clip_l, mast, "socket_clip_feed_l", "JumperLeadL", amber_mats)
	var lead_r := _bridge_lead(chassis_root, clip_r, mast, "socket_clip_feed_r", "JumperLeadR", amber_mats)

	var foot_ring := _build_footprint_ring(maxf(1.35, body_radius * 1.45), amber_mats)
	foot_ring.name = "AllyFootprintRing"
	visual.add_child(foot_ring)

	var tick_pips := _build_tick_pips(tag)

	return {
		"root": visual,
		"chassis": chassis_root,
		"clip_l": clip_l,
		"clip_r": clip_r,
		"tag": tag,
		"mast": mast,
		"lead_l": lead_l,
		"lead_r": lead_r,
		"footprint": foot_ring,
		"amber_mats": amber_mats,
		"tick_pips": tick_pips,
		"base_y": float(anchor["body_y"]),
		"base_yaw": PI if float(anchor["forward_z"]) > 0.0 else 0.0,
		"pulse_clock": 0.0,
	}


static func update_husk_look(look: Dictionary, shift_fraction: float, overclocked: bool, delta: float) -> void:
	if look.is_empty():
		return
	var root = look.get("root")
	if root == null or not is_instance_valid(root):
		return
	var motion_on := EnemyMotion.motion_scale > 0.0 and not MotionPrefs.reduced_motion
	var rate := FlashGuard.rate(10.0 if overclocked else 4.0)
	look["pulse_clock"] = float(look.get("pulse_clock", 0.0)) + delta * rate
	var pulse := 0.5 + 0.5 * sin(float(look["pulse_clock"]))
	var rest_energy := 2.6 if overclocked else 1.55
	var peak_energy := 3.7 if overclocked else 1.90
	var energy := lerpf(rest_energy, FlashGuard.spike(rest_energy, peak_energy), pulse)
	for mat in look.get("amber_mats", []):
		if mat is StandardMaterial3D:
			var sm := mat as StandardMaterial3D
			sm.albedo_color = Palette.AMBER
			sm.emission = Palette.AMBER
			sm.emission_energy_multiplier = energy
	var chassis = look.get("chassis")
	if chassis != null and is_instance_valid(chassis):
		var target_pitch := deg_to_rad(-9.0) if overclocked else 0.0
		var breath := sin(float(look["pulse_clock"]) * 0.65) * 0.03 * EnemyMotion.motion_scale if motion_on else 0.0
		var target_y := float(look.get("base_y", 1.0)) - (0.14 if overclocked else 0.0) + breath
		chassis.rotation.x = lerpf(chassis.rotation.x, target_pitch, minf(1.0, delta * 12.0))
		chassis.position.y = lerpf(chassis.position.y, target_y, minf(1.0, delta * 12.0))
	var pips: Array = look.get("tick_pips", [])
	for i in pips.size():
		var pip = pips[i]
		if pip != null and is_instance_valid(pip):
			var threshold := float(i) / float(maxi(1, pips.size()))
			pip.visible = shift_fraction > threshold


static func build_wreck_marker(parent: Node3D, at: Vector3, radius := 1.0, elite := false) -> Node3D:
	var root := Node3D.new()
	root.name = "GhostShiftWreck"
	root.position = at
	parent.add_child(root)

	var s := 1.15 if elite else 0.92
	var amber_mats: Array = []
	var wreck := _instantiate_overlay(WRECK_PATH, "WreckBody", amber_mats)
	if wreck.get_child_count() > 0:
		wreck.scale = Vector3.ONE * s
		root.add_child(wreck)
	else:
		wreck.queue_free()
		var body := MeshInstance3D.new()
		body.name = "WreckFallback"
		body.mesh = CraftMeshes.bevel_prop_box(Vector3(1.1 * s, 0.55 * s, 1.3 * s))
		body.position = Vector3(0.0, 0.28 * s, 0.0)
		body.rotation = Vector3(deg_to_rad(14.0), deg_to_rad(25.0), deg_to_rad(-18.0))
		body.material_override = _dress_painted(Palette.solid(Palette.RUST), 1.8)
		root.add_child(body)

	var ring := _build_ring_mesh(maxf(1.2, radius * 1.35), 0.10, Palette.COPPER, 0.85, 34)
	ring.name = "WreckRing"
	ring.position = Vector3(0.0, ZONE_LIFT, 0.0)
	root.add_child(ring)
	return root


static func _fallback_anchor(body_radius: float, half_height: float) -> Dictionary:
	var r := maxf(0.8, body_radius)
	var h := maxf(0.9, half_height)
	return {
		"body_y": h, "forward_z": -1.0,
		"clip_l": Vector3(-r * 0.85, h * 0.35, 0.0), "clip_l_rot": Vector3(0.0, 75.0, 10.0),
		"clip_r": Vector3(r * 0.85, h * 0.35, 0.0), "clip_r_rot": Vector3(0.0, -75.0, -10.0),
		"tag": Vector3(0.0, h * 0.55, -r * 0.55), "tag_rot": Vector3(12.0, 0.0, 0.0),
		"mast": Vector3(0.0, h * 0.82, r * 0.25), "mast_rot": Vector3(0.0, 0.0, 0.0),
	}


static func _build_chassis(kind: String, body_radius: float, half_height: float) -> Node3D:
	var path := String(ENEMY_CHASSIS.get(kind, ""))
	if path != "" and ResourceLoader.exists(path):
		var packed := load(path) as PackedScene
		if packed != null:
			var inst := packed.instantiate()
			_dress_husk_chassis(inst)
			return inst
	var fallback := Node3D.new()
	var mi := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = body_radius * 0.85
	cyl.bottom_radius = body_radius * 0.95
	cyl.height = half_height * 1.8
	mi.mesh = cyl
	mi.material_override = _dress_painted(Palette.solid(Palette.RUST), 1.8)
	fallback.add_child(mi)
	return fallback


static func _dress_husk_chassis(root: Node) -> void:
	var oxide := _dress_painted(Palette.solid(Palette.RUST), 2.0)
	var charcoal := _dress_painted(Palette.solid(Palette.CHARCOAL), 2.0)
	var steel := _dress_painted(Palette.solid(Palette.STEEL), 2.0)
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null:
			continue
		var mesh_copy: Mesh = mi.mesh.duplicate()
		var lower := String(mi.name).to_lower()
		for i in mesh_copy.get_surface_count():
			var sm := mesh_copy.surface_get_material(i)
			var slot := sm.resource_name if sm != null else ""
			if slot == "fleet_paint":
				mesh_copy.surface_set_material(i, oxide)
			elif slot == "requisition_tag" or lower.contains("bulb") or lower.contains("visor") or lower.contains("eye"):
				mesh_copy.surface_set_material(i, charcoal)
			elif lower.contains("plate") or lower.contains("slab"):
				mesh_copy.surface_set_material(i, steel)
			else:
				mesh_copy.surface_set_material(i, charcoal)
		mi.mesh = mesh_copy
		mi.material_override = null


static func _instantiate_overlay(path: String, node_name: String, amber_mats: Array) -> Node3D:
	var holder := Node3D.new()
	holder.name = node_name
	if not ResourceLoader.exists(path):
		return holder
	var packed := load(path) as PackedScene
	if packed == null:
		return holder
	var inst := packed.instantiate()
	holder.add_child(inst)
	for node in inst.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null:
			continue
		var mesh_copy: Mesh = mi.mesh.duplicate()
		for i in mesh_copy.get_surface_count():
			var orig := mesh_copy.surface_get_material(i)
			var mat: StandardMaterial3D
			var slot := orig.resource_name if orig != null else ""
			if orig is StandardMaterial3D:
				mat = (orig as StandardMaterial3D).duplicate() as StandardMaterial3D
			else:
				mat = StandardMaterial3D.new()
			if slot == "class_accent":
				mat.albedo_color = Palette.AMBER
				mat.emission_enabled = true
				mat.emission = Palette.AMBER
				mat.emission_energy_multiplier = FlashGuard.emit(1.8)
				mat.roughness = 0.35
				_dress_painted(mat, 1.4)
				amber_mats.append(mat)
			elif slot == "hydraulic":
				mat.vertex_color_use_as_albedo = true
				mat.metallic = 0.45
				mat.roughness = 0.36
			elif slot == "paint":
				mat.vertex_color_use_as_albedo = true
				mat.roughness = 0.82
			mesh_copy.surface_set_material(i, mat)
		mi.mesh = mesh_copy
	return holder


static func _bridge_lead(parent: Node3D, clip: Node3D, mast: Node3D, mast_socket_name: String, lead_name: String, amber_mats: Array) -> Node3D:
	var lead := _instantiate_overlay(LEAD_PATH, lead_name, amber_mats)
	parent.add_child(lead)
	var clip_sock := clip.find_child("socket_lead", true, false) as Node3D
	var mast_sock := mast.find_child(mast_socket_name, true, false) as Node3D
	var p_start: Vector3 = clip.position
	if clip_sock != null:
		p_start = _local_in(clip_sock, parent)
	var p_end: Vector3 = mast.position + Vector3(0.0, 0.55, 0.0)
	if mast_sock != null:
		p_end = _local_in(mast_sock, parent)
	var span := p_end - p_start
	var dist := span.length()
	lead.position = p_start
	if dist > 0.05:
		var dir := span / dist
		var up := Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.96 else Vector3.RIGHT
		var basis := Basis.looking_at(dir, up)
		lead.basis = basis
		lead.scale = Vector3(1.0, 1.0, dist)
	return lead


static func _local_in(node: Node3D, ancestor: Node3D) -> Vector3:
	var xform := Transform3D.IDENTITY
	var cur: Node = node
	while cur != null and cur != ancestor:
		if cur is Node3D:
			xform = (cur as Node3D).transform * xform
		cur = cur.get_parent()
	return xform.origin


static func _build_tick_pips(tag: Node3D) -> Array:
	var pips: Array = []
	for i in 3:
		var sock := tag.find_child("socket_tick_%d" % i, true, false) as Node3D
		if sock == null:
			continue
		var pip := MeshInstance3D.new()
		pip.name = "ShiftTickPip_%d" % i
		pip.mesh = CraftMeshes.bevel_prop_box(Vector3(0.085, 0.095, 0.085))
		pip.material_override = _dress_painted(Palette.solid(Palette.AMBER, 2.2, false), 1.2)
		pip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		sock.add_child(pip)
		pips.append(pip)
	return pips


static func _build_footprint_ring(radius: float, amber_mats: Array) -> Node3D:
	var holder := Node3D.new()
	var key := _build_ring_mesh(radius, 0.16, Palette.CHARCOAL, 0.85, ZONE_PRIORITY - 2)
	key.position = Vector3(0.0, ZONE_LIFT - 0.02, 0.0)
	holder.add_child(key)
	var rim_mat := _zone_material(Palette.AMBER, 0.95, ZONE_PRIORITY - 1)
	amber_mats.append(rim_mat)
	var rim := _build_ring_mesh_with_mat(radius, 0.11, rim_mat)
	rim.position = Vector3(0.0, ZONE_LIFT, 0.0)
	holder.add_child(rim)
	return holder


static func _zone_material(col: Color, alpha: float, priority: int) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(col.r, col.g, col.b, alpha)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.render_priority = priority
	_dress_painted(mat, 2.4)
	return mat


static func _build_ring_mesh(radius: float, thickness: float, col: Color, alpha: float, priority: int) -> MeshInstance3D:
	return _build_ring_mesh_with_mat(radius, thickness, _zone_material(col, alpha, priority))


static func _build_ring_mesh_with_mat(radius: float, thickness: float, mat: Material, segs := 48) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	var r_in := maxf(0.05, radius - thickness * 0.5)
	var r_out := radius + thickness * 0.5
	for i in segs:
		var a0 := TAU * float(i) / float(segs)
		var a1 := TAU * float(i + 1) / float(segs)
		var p0 := Vector3(cos(a0) * r_in, 0.0, sin(a0) * r_in)
		var p1 := Vector3(cos(a0) * r_out, 0.0, sin(a0) * r_out)
		var p2 := Vector3(cos(a1) * r_out, 0.0, sin(a1) * r_out)
		var p3 := Vector3(cos(a1) * r_in, 0.0, sin(a1) * r_in)
		st.set_normal(Vector3.UP)
		st.add_vertex(p0)
		st.set_normal(Vector3.UP)
		st.add_vertex(p1)
		st.set_normal(Vector3.UP)
		st.add_vertex(p2)
		st.set_normal(Vector3.UP)
		st.add_vertex(p0)
		st.set_normal(Vector3.UP)
		st.add_vertex(p2)
		st.set_normal(Vector3.UP)
		st.add_vertex(p3)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


class AllyZone extends Node3D:
	const PaletteRef := preload("res://src/core/palette.gd")
	const color: Color = PaletteRef.AMBER

	var shape := "ring"
	var center := Vector3.ZERO
	var radius := 4.0
	var dir := Vector3.FORWARD
	var length := 9.0
	var width := 2.8
	var reach_up := 4.0
	var progress := 0.0
	var terrain = null

	var _fill_node: MeshInstance3D
	var _fill_mat: StandardMaterial3D


	func is_hostile() -> bool:
		return false


	func has_hazard_stripes() -> bool:
		return false


	func descriptor() -> Dictionary:
		return {
			"shape": shape,
			"color": color,
			"hostile": false,
			"stripes": false,
			"center": center,
			"radius": radius,
			"dir": dir,
			"length": length,
			"width": width,
			"reach_up": reach_up,
			"progress": progress,
		}


	func contains(point: Vector3) -> bool:
		var above := point.y - center.y
		if above > reach_up or above < -2.5:
			return false
		var flat := Vector3(point.x - center.x, 0.0, point.z - center.z)
		if shape == "ring":
			return flat.length() <= radius
		var along := flat.dot(dir)
		if along < -0.5 or along > length:
			return false
		return (flat - dir * along).length() <= width * 0.5


	func build_ring(at: Vector3, r: float, terrain_ref = null, reach := 4.0) -> void:
		shape = "ring"
		radius = r
		reach_up = reach
		terrain = terrain_ref
		center = at
		position = center + Vector3(0.0, ZONE_LIFT, 0.0)
		add_to_group("ally_zone")
		var key := _ring_mesh(radius, 0.28, PaletteRef.CHARCOAL, 0.90, ZONE_PRIORITY - 1)
		key.position.y = -0.02
		add_child(key)
		var rim := _ring_mesh(radius, 0.18, PaletteRef.AMBER, 0.96, ZONE_PRIORITY + 1)
		add_child(rim)
		_fill_mat = _mat(PaletteRef.AMBER, 0.20, ZONE_PRIORITY)
		_fill_node = _build_disc_mesh(radius, _fill_mat)
		_fill_node.scale = Vector3(0.12, 1.0, 0.12)
		add_child(_fill_node)


	func build_lane(from: Vector3, heading: Vector3, lane_length: float, lane_width: float, terrain_ref = null, reach := 4.0) -> void:
		shape = "lane"
		var flat := Vector3(heading.x, 0.0, heading.z)
		dir = flat.normalized() if flat.length_squared() > 0.0001 else Vector3.FORWARD
		length = lane_length
		width = lane_width
		reach_up = reach
		terrain = terrain_ref
		center = from
		position = center + Vector3(0.0, ZONE_LIFT, 0.0)
		basis = Basis.looking_at(dir, Vector3.UP)
		add_to_group("ally_zone")
		var hw := width * 0.5
		var key_mat := _mat(PaletteRef.CHARCOAL, 0.90, ZONE_PRIORITY - 1)
		var rim_mat := _mat(PaletteRef.AMBER, 0.96, ZONE_PRIORITY + 1)
		for sx in [-1.0, 1.0]:
			var rail_key := _quad_mesh(0.24, length, key_mat)
			rail_key.position = Vector3(sx * hw, -0.02, -length * 0.5)
			add_child(rail_key)
			var rail := _quad_mesh(0.15, length, rim_mat)
			rail.position = Vector3(sx * hw, 0.0, -length * 0.5)
			add_child(rail)
		var cap_key := _quad_mesh(width + 0.24, 0.26, key_mat)
		cap_key.position = Vector3(0.0, -0.02, -length)
		add_child(cap_key)
		var cap := _quad_mesh(width + 0.15, 0.16, rim_mat)
		cap.position = Vector3(0.0, 0.0, -length)
		add_child(cap)
		_fill_mat = _mat(PaletteRef.AMBER, 0.22, ZONE_PRIORITY)
		_fill_node = _quad_mesh(maxf(0.2, width - 0.18), length, _fill_mat)
		_fill_node.position = Vector3(0.0, -0.005, -length * 0.5)
		_fill_node.scale = Vector3(0.15, 1.0, 1.0)
		add_child(_fill_node)


	static func _mat(col: Color, alpha: float, priority: int) -> StandardMaterial3D:
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(col.r, col.g, col.b, alpha)
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.render_priority = priority
		mat.albedo_texture = PaletteRef.painted_texture()
		mat.uv1_triplanar = true
		mat.uv1_scale = Vector3.ONE / 2.4
		mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		return mat


	static func _ring_mesh(r: float, thickness: float, col: Color, alpha: float, priority: int, segs := 48) -> MeshInstance3D:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var r_in := maxf(0.05, r - thickness * 0.5)
		var r_out := r + thickness * 0.5
		for i in segs:
			var a0 := TAU * float(i) / float(segs)
			var a1 := TAU * float(i + 1) / float(segs)
			var p0 := Vector3(cos(a0) * r_in, 0.0, sin(a0) * r_in)
			var p1 := Vector3(cos(a0) * r_out, 0.0, sin(a0) * r_out)
			var p2 := Vector3(cos(a1) * r_out, 0.0, sin(a1) * r_out)
			var p3 := Vector3(cos(a1) * r_in, 0.0, sin(a1) * r_in)
			st.set_normal(Vector3.UP)
			st.add_vertex(p0)
			st.set_normal(Vector3.UP)
			st.add_vertex(p1)
			st.set_normal(Vector3.UP)
			st.add_vertex(p2)
			st.set_normal(Vector3.UP)
			st.add_vertex(p0)
			st.set_normal(Vector3.UP)
			st.add_vertex(p2)
			st.set_normal(Vector3.UP)
			st.add_vertex(p3)
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		mi.material_override = _mat(col, alpha, priority)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		return mi


	func set_progress(p: float) -> void:
		progress = clampf(p, 0.0, 1.0)
		if _fill_node == null or not is_instance_valid(_fill_node):
			return
		var fill_scale := lerpf(0.15, 0.98, progress)
		if shape == "ring":
			_fill_node.scale = Vector3(fill_scale, 1.0, fill_scale)
		else:
			_fill_node.scale = Vector3(fill_scale, 1.0, 1.0)
		if _fill_mat != null:
			_fill_mat.albedo_color = Color(PaletteRef.AMBER.r, PaletteRef.AMBER.g, PaletteRef.AMBER.b, lerpf(0.16, 0.42, progress))


	func _ground_at(at: Vector3) -> float:
		if terrain == null:
			return at.y
		if terrain.has_method("height_at"):
			return float(terrain.height_at(at))
		if terrain.has_method("height"):
			return float(terrain.height(at.x, at.z))
		return at.y


	static func _build_disc_mesh(r: float, mat: Material, segs := 40) -> MeshInstance3D:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in segs:
			var a0 := TAU * float(i) / float(segs)
			var a1 := TAU * float(i + 1) / float(segs)
			st.set_normal(Vector3.UP)
			st.add_vertex(Vector3.ZERO)
			st.set_normal(Vector3.UP)
			st.add_vertex(Vector3(cos(a0) * r, 0.0, sin(a0) * r))
			st.set_normal(Vector3.UP)
			st.add_vertex(Vector3(cos(a1) * r, 0.0, sin(a1) * r))
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		return mi


	static func _quad_mesh(w: float, l: float, mat: Material) -> MeshInstance3D:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var hw := w * 0.5
		var hl := l * 0.5
		var p0 := Vector3(-hw, 0.0, -hl)
		var p1 := Vector3(hw, 0.0, -hl)
		var p2 := Vector3(hw, 0.0, hl)
		var p3 := Vector3(-hw, 0.0, hl)
		st.set_normal(Vector3.UP)
		st.add_vertex(p0)
		st.set_normal(Vector3.UP)
		st.add_vertex(p1)
		st.set_normal(Vector3.UP)
		st.add_vertex(p2)
		st.set_normal(Vector3.UP)
		st.add_vertex(p0)
		st.set_normal(Vector3.UP)
		st.add_vertex(p2)
		st.set_normal(Vector3.UP)
		st.add_vertex(p3)
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		return mi


static func create_ring_zone(parent: Node3D, at: Vector3, radius: float, terrain = null, reach := 4.0) -> AllyZone:
	var zone := AllyZone.new()
	zone.name = "AllyAmberRingZone"
	parent.add_child(zone)
	zone.build_ring(at, radius, terrain, reach)
	return zone


static func create_lane_zone(parent: Node3D, from: Vector3, heading: Vector3, lane_length: float, lane_width: float, terrain = null, reach := 4.0) -> AllyZone:
	var zone := AllyZone.new()
	zone.name = "AllyAmberLaneZone"
	parent.add_child(zone)
	zone.build_lane(from, heading, lane_length, lane_width, terrain, reach)
	return zone


static func _build_shackle_mesh(builder: Callable) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	builder.call(st)
	st.generate_tangents()
	return st.commit()


static func _add_segmented_ring(st: SurfaceTool, center: Vector3, r_in: float, r_out: float, height: float, segs: int, bevel: float) -> void:
	var r_mid := (r_in + r_out) * 0.5
	var thick := r_out - r_in
	var seg_len := TAU * r_mid / float(segs) * 1.06
	for i in segs:
		var a := TAU * (float(i) + 0.5) / float(segs)
		var xf := Transform3D(Basis(Vector3.UP, -a), center + Vector3(cos(a) * r_mid, 0.0, sin(a) * r_mid))
		CraftMeshes.bevel_box(st, Vector3.ZERO, Vector3(thick, height, seg_len), bevel, 0.85, xf)


static func clamp_collar_mesh(inner_r: float) -> ArrayMesh:
	var r_key := snappedf(inner_r, 0.05)
	return _build_shackle_mesh(func(st: SurfaceTool):
		var segs := 16
		var r_out := r_key + 0.24
		_add_segmented_ring(st, Vector3(0.0, 0.0, 0.0), r_key, r_out, 0.22, segs, 0.025)
		_add_segmented_ring(st, Vector3(0.0, 0.14, 0.0), r_key + 0.04, r_out - 0.03, 0.08, segs, 0.015)
		for i in 4:
			var a := PI * 0.25 + PI * 0.5 * float(i)
			var xf := Transform3D(Basis(Vector3.UP, -a), Vector3(cos(a) * (r_out + 0.04), 0.04, sin(a) * (r_out + 0.04)))
			CraftMeshes.bevel_box(st, Vector3.ZERO, Vector3(0.24, 0.28, 0.34), 0.03, 0.9, xf)
			CraftMeshes.bevel_cyl(st, Vector3(0.0, 0.17, 0.0), 0.055, 0.05, 0.08, 6, 0.01, 1.0, xf)
	)


static func clamp_jaw_mesh(inner_r: float, side_sign: float) -> ArrayMesh:
	var r_key := snappedf(inner_r, 0.05)
	return _build_shackle_mesh(func(st: SurfaceTool):
		var arc_steps := 6
		var r_mid := r_key + 0.14
		for i in arc_steps:
			var t := (float(i) + 0.5) / float(arc_steps)
			var a := lerpf(-0.62, 0.62, t) if side_sign > 0.0 else lerpf(PI - 0.62, PI + 0.62, t)
			var xf := Transform3D(Basis(Vector3.UP, -a), Vector3(cos(a) * r_mid, 0.0, sin(a) * r_mid))
			CraftMeshes.bevel_box(st, Vector3.ZERO, Vector3(0.22, 0.34, 0.42), 0.03, 0.9, xf)
		var lug_x := side_sign * (r_mid + 0.14)
		CraftMeshes.bevel_box(st, Vector3(lug_x, 0.05, 0.0), Vector3(0.26, 0.42, 0.30), 0.035, 0.9)
		CraftMeshes.bevel_cyl(st, Vector3(lug_x, 0.29, 0.0), 0.06, 0.055, 0.09, 6, 0.01, 1.0)
	)


static func distress_beacon_cage_mesh() -> ArrayMesh:
	return _build_shackle_mesh(func(st: SurfaceTool):
		CraftMeshes.bevel_cyl(st, Vector3(0.0, -0.34, 0.0), 0.38, 0.44, 0.18, 8, 0.025, 0.9)
		CraftMeshes.bevel_cyl(st, Vector3(0.0, 0.34, 0.0), 0.42, 0.30, 0.18, 8, 0.025, 0.9)
		_add_segmented_ring(st, Vector3(0.0, 0.0, 0.0), 0.38, 0.46, 0.10, 8, 0.015)
		for i in 4:
			var a := PI * 0.25 + PI * 0.5 * float(i)
			var xf := Transform3D(Basis(Vector3.UP, -a), Vector3(cos(a) * 0.40, 0.0, sin(a) * 0.40))
			CraftMeshes.bevel_box(st, Vector3.ZERO, Vector3(0.09, 0.68, 0.11), 0.018, 1.0, xf)
	)


static func distress_beacon_core_mesh() -> ArrayMesh:
	return _build_shackle_mesh(func(st: SurfaceTool):
		CraftMeshes.bevel_cyl(st, Vector3.ZERO, 0.26, 0.26, 0.52, 8, 0.05, 1.0)
	)


static func tether_conduit_mesh() -> ArrayMesh:
	return _build_shackle_mesh(func(st: SurfaceTool):
		var rot := Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3.ZERO)
		CraftMeshes.bevel_cyl(st, Vector3.ZERO, 0.085, 0.085, 1.0, 6, 0.015, 1.0, rot)
		for z in [-0.36, 0.0, 0.36]:
			var collar_xf := Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0.0, 0.0, z))
			CraftMeshes.bevel_cyl(st, Vector3.ZERO, 0.135, 0.135, 0.08, 6, 0.015, 1.0, collar_xf)
	)


static func build_takeover_shackle(host: Node3D, body_radius: float, half_height: float, color: Color, warn_seconds: float) -> Node3D:
	var root_vis := Node3D.new()
	root_vis.name = "MindTakeoverTelegraph"
	root_vis.set_meta("color", color)
	root_vis.set_meta("warn_seconds", warn_seconds)
	root_vis.set_meta("strain", 0.0)
	root_vis.set_meta("base_node_y", half_height + 1.4)

	var inner_r := maxf(1.2, body_radius * 1.38)
	var steel_mat := CraftMeshes.weathered_material(Palette.CHARCOAL.lerp(Palette.STEEL, 0.35), 0.58, 0.45, 0.0, "clamp_steel", true)
	var band_mat := _dress_painted(CraftMeshes.weathered_material(color, 0.42, 0.28, 1.35, "clamp_band", false), 1.8)
	var core_mat := StandardMaterial3D.new()
	core_mat.resource_name = "distress_core"
	core_mat.albedo_color = color
	core_mat.emission_enabled = true
	core_mat.emission = color
	core_mat.emission_energy_multiplier = FlashGuard.emit(2.2)
	core_mat.roughness = 0.25
	_dress_painted(core_mat, 1.4)

	var ring := MeshInstance3D.new()
	ring.name = "TakeoverRing"
	ring.mesh = clamp_collar_mesh(inner_r)
	ring.material_override = band_mat
	ring.position = Vector3(0.0, 0.24, 0.0)
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root_vis.add_child(ring)

	for side in [["ClampJawL", -1.0], ["ClampJawR", 1.0]]:
		var jaw := MeshInstance3D.new()
		jaw.name = String(side[0])
		jaw.mesh = clamp_jaw_mesh(inner_r, float(side[1]))
		jaw.material_override = steel_mat
		jaw.position = Vector3(0.0, 0.62, 0.0)
		jaw.set_meta("side", float(side[1]))
		jaw.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ring.add_child(jaw)
		var shackle := instantiate_shackle()
		if shackle != null:
			shackle.name = "ClampShackleMesh"
			shackle.position = Vector3(float(side[1]) * (inner_r + 0.16), -0.32, 0.0)
			shackle.rotation.y = 0.0 if float(side[1]) > 0.0 else PI
			jaw.add_child(shackle)

	var beacon := MeshInstance3D.new()
	beacon.name = "TakeoverNode"
	beacon.mesh = distress_beacon_cage_mesh()
	beacon.material_override = steel_mat
	beacon.position = Vector3(0.0, half_height + 1.4, 0.0)
	beacon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root_vis.add_child(beacon)

	var core := MeshInstance3D.new()
	core.name = "BeaconCore"
	core.mesh = distress_beacon_core_mesh()
	core.material_override = core_mat
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	beacon.add_child(core)

	var tether := MeshInstance3D.new()
	tether.name = "TakeoverTether"
	tether.mesh = tether_conduit_mesh()
	tether.material_override = band_mat
	tether.top_level = true
	tether.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root_vis.add_child(tether)

	host.add_child(root_vis)
	return root_vis


static func update_takeover_shackle(root_vis: Node3D, progress: float, approach_strain: float, clock: float) -> void:
	if root_vis == null or not is_instance_valid(root_vis):
		return
	var p := clampf(progress, 0.0, 1.0)
	var strain := clampf(approach_strain, 0.0, 1.0)
	root_vis.set_meta("strain", strain)
	var motion_on := EnemyMotion.motion_scale > 0.0 and not MotionPrefs.reduced_motion
	var pulse_hz := FlashGuard.rate(lerpf(3.2, 8.5, maxf(p, strain)))
	var pulse := 0.5 + 0.5 * sin(clock * TAU * pulse_hz)

	var ring := root_vis.get_node_or_null("TakeoverRing") as MeshInstance3D
	if ring != null:
		var s := lerpf(1.32, 0.82, p)
		var jitter := sin(clock * 42.0) * 0.045 * strain * EnemyMotion.motion_scale if motion_on else 0.0
		ring.scale = Vector3(s + jitter, 1.0, s - jitter * 0.7)
		ring.rotation.y = (clock * 0.55 + sin(clock * 28.0) * 0.08 * strain) * EnemyMotion.motion_scale if motion_on else 0.0
		for jaw_name in ["ClampJawL", "ClampJawR"]:
			var jaw := ring.get_node_or_null(jaw_name) as MeshInstance3D
			if jaw != null:
				var side := float(jaw.get_meta("side", 1.0))
				var spread := (0.04 + 0.28 * strain) + (absf(sin(clock * 36.0)) * 0.06 * strain if motion_on else 0.0)
				jaw.position.x = side * spread
				jaw.rotation.z = -side * (0.05 + 0.16 * strain) if motion_on else -side * 0.05 * strain

	var beacon := root_vis.get_node_or_null("TakeoverNode") as MeshInstance3D
	if beacon != null:
		var base_y := float(root_vis.get_meta("base_node_y", beacon.position.y))
		var bob := sin(clock * 5.2) * (0.08 + 0.08 * strain) * EnemyMotion.motion_scale if motion_on else 0.0
		beacon.position.y = base_y + bob
		if motion_on:
			beacon.rotation.y = clock * lerpf(1.2, 3.6, strain)
		var b_scale := 1.0 + 0.22 * p + 0.12 * strain * pulse
		beacon.scale = Vector3.ONE * b_scale
		var core := beacon.get_node_or_null("BeaconCore") as MeshInstance3D
		if core != null and core.material_override is StandardMaterial3D:
			var sm := core.material_override as StandardMaterial3D
			var rest_e := 1.6 + 0.6 * p
			var peak_e := 2.8 + 1.4 * maxf(p, strain)
			sm.emission_energy_multiplier = lerpf(rest_e, FlashGuard.spike(rest_e, peak_e), pulse)


static func spawn_clamp_burst(parent: Node3D, at: Vector3, body_radius: float, half_height: float) -> Node3D:
	if parent == null or not is_instance_valid(parent):
		return null
	var burst := Node3D.new()
	burst.name = "ClampBurstFx"
	burst.position = at
	parent.add_child(burst)
	var inner_r := maxf(1.2, body_radius * 1.38)
	var steel_mat := CraftMeshes.weathered_material(Palette.BRASS.lerp(Palette.STEEL, 0.45), 0.48, 0.55, 0.35, "clamp_burst", false)
	var motion_on := EnemyMotion.motion_scale > 0.0 and not MotionPrefs.reduced_motion
	var dur := 0.42 if motion_on else 0.18
	var tw := burst.create_tween()
	tw.set_parallel(true)
	for side in [["BurstJawL", -1.0], ["BurstJawR", 1.0]]:
		var jaw := MeshInstance3D.new()
		jaw.name = String(side[0])
		jaw.mesh = clamp_jaw_mesh(inner_r, float(side[1]))
		jaw.material_override = steel_mat
		jaw.position = Vector3(0.0, 0.85, 0.0)
		jaw.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		burst.add_child(jaw)
		var sgn := float(side[1])
		var out_dist := 2.8 if motion_on else 1.1
		tw.tween_property(jaw, "position", Vector3(sgn * out_dist, 1.55 if motion_on else 1.0, 0.0), dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		if motion_on:
			tw.tween_property(jaw, "rotation", Vector3(0.4 * sgn, 0.8 * sgn, -1.35 * sgn), dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(jaw, "scale", Vector3.ONE * 0.08, dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	var cap := MeshInstance3D.new()
	cap.name = "BurstBeaconCap"
	cap.mesh = distress_beacon_core_mesh()
	cap.material_override = Palette.solid(Palette.AMBER, FlashGuard.spike(1.4, 2.8))
	cap.position = Vector3(0.0, half_height + 1.4, 0.0)
	cap.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	burst.add_child(cap)
	tw.tween_property(cap, "position:y", half_height + (2.9 if motion_on else 1.8), dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(cap, "scale", Vector3.ONE * 0.05, dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(burst.queue_free)
	return burst
