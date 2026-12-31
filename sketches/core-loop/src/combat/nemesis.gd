extends RefCounted

const Palette := preload("res://src/core/palette.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const EliteAffixes := preload("res://src/combat/elite_affixes.gd")

const AXES := ["range", "spread", "fuse", "cc", "air", "plating"]
const AXIS_COLORS := {
	"plating": Palette.BRASS,
	"spread": Palette.COPPER,
	"fuse": Palette.HAZARD,
	"range": Palette.ARC,
	"cc": Palette.AMBER,
	"air": Palette.VERDIGRIS,
}


static func reset_for_tests() -> void:
	pass


static func axis_color(axis: String) -> Color:
	return AXIS_COLORS.get(axis, Palette.HAZARD)


static func axis_crest_mesh(axis: String) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var prongs := 3 if axis in ["plating", "cc"] else (4 if axis in ["spread", "fuse"] else 2)
	var r_base := 0.48
	for i in prongs:
		var a := TAU * float(i) / float(prongs)
		var base := Vector3(cos(a) * r_base, 0.0, sin(a) * r_base)
		var tip := Vector3(cos(a) * (r_base + 0.34), 0.72, sin(a) * (r_base + 0.34))
		EliteAffixes.add_blade(st, base, tip, 0.13, 0.08)
	EliteAffixes.add_blade(st, Vector3(0.0, -0.08, 0.0), Vector3(0.0, 0.96, 0.0), 0.16, 0.12)
	return st.commit()


static func attach_nemesis_signifier(parent: Node3D, class_id: String, radius := 1.4, half_height := 1.5, flash_guarded := false) -> Node3D:
	if parent == null:
		return null
	var existing := parent.get_node_or_null("NemesisSignifier") as Node3D
	if existing != null:
		parent.remove_child(existing)
		existing.queue_free()
	var axes := of(class_id)
	var axis := String(axes[0]) if not axes.is_empty() else "fuse"
	var col := axis_color(axis)
	var rig := Node3D.new()
	rig.name = "NemesisSignifier"
	rig.set_meta("nemesis_axis", axis)
	rig.set_meta("nemesis_class", class_id)
	var crest := MeshInstance3D.new()
	crest.name = "NemesisCrest"
	crest.mesh = axis_crest_mesh(axis)
	var crest_e := lerpf(1.1, 2.4, EliteAffixes.FLASH_SPIKE_SHARE) if flash_guarded else 2.4
	crest.material_override = Palette.solid(col, crest_e, false)
	crest.position = Vector3(0.0, half_height + 1.05, 0.0)
	crest.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rig.add_child(crest)
	var aura := MeshInstance3D.new()
	aura.name = "NemesisAura"
	aura.mesh = EliteAffixes.aura_ring_mesh(radius + 0.55)
	var aura_e := lerpf(0.8, 1.9, EliteAffixes.FLASH_SPIKE_SHARE) if flash_guarded else 1.9
	var aura_mat := Palette.solid(col, aura_e, false)
	aura_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	aura_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	aura_mat.albedo_color = Color(col.r, col.g, col.b, 0.72 * EliteAffixes.FLASH_ALPHA_SHARE if flash_guarded else 0.72)
	aura.material_override = aura_mat
	aura.position = Vector3(0.0, -half_height + 0.12, 0.0)
	aura.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rig.add_child(aura)
	parent.add_child(rig)
	return rig


static func step_nemesis_signifier(rig: Node3D, delta: float, calm := false) -> void:
	if rig == null or not is_instance_valid(rig):
		return
	var reduced := calm or MotionPrefs.reduced_motion
	var crest := rig.get_node_or_null("NemesisCrest") as MeshInstance3D
	var aura := rig.get_node_or_null("NemesisAura") as MeshInstance3D
	if crest != null and not reduced:
		crest.rotate_y(delta * 1.9)
	if aura != null and not reduced:
		aura.rotate_y(-delta * 1.1)

const PILOT := {
	"pylon_engineer": ["plating"],
	"runner_gunner": ["spread"],
	"demolitions_caster": ["fuse"],
	"tarn": ["range"],
	"tally": ["cc", "plating"],
	"remembered_cannon": ["fuse"],
	"line_splicer": ["range", "cc"],
}

const KIND_AXES := {
	"plated_brute": ["plating"],
	"deflector": ["plating"],
	"swarm_remnant": ["spread", "fuse"],
	"lamp_swarm": ["spread"],
	"dispatcher": ["spread"],
	"chaser": ["fuse"],
	"burrower": ["fuse"],
	"kite_drone": ["fuse", "spread", "air"],
	"winch_drone": ["range"],
	"lobber": ["range"],
	"line_cutter": ["range"],
	"catch_trap": ["cc"],
	"mag_trapper": ["cc"],
	"anchor_crew": ["cc"],
	"netcaster": ["air", "cc"],
	"drill_crew": ["range"],
	"prop_crew": ["plating"],
	"pit_jaw": ["cc"],
	"ballast_heavy": ["plating"],
	"gap_net": ["air"],
}

const PACK_WEIGHT := 1.5
const OFFER_WEIGHT := 1.5
const FROM_WORLD := 2


static func of(class_id: String) -> Array:
	return PILOT.get(class_id, [])


static func pack_presses(class_id: String, kinds: Array) -> bool:
	var axes := of(class_id)
	if axes.is_empty():
		return false
	for kind in kinds:
		for axis in _axes(String(kind)):
			if axis in axes:
				return true
	return false


static func answers(class_id: String, tags: Array) -> bool:
	var axes := of(class_id)
	for tag in tags:
		if String(tag) in axes:
			return true
	return false


static func _axes(kind: String) -> Array:
	if OS.get_environment("OLD_CROWDS") != "":
		if kind in ["drill_crew", "prop_crew", "pit_jaw", "ballast_heavy", "gap_net"]:
			return []
		if kind == "kite_drone":
			return ["fuse", "range", "air"]
	return KIND_AXES.get(kind, [])
