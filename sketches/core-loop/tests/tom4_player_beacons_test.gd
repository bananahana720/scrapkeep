extends SceneTree

const T := preload("res://tests/support/t.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const GlideSail := preload("res://src/movement/glide_sail.gd")
const Augments := preload("res://src/movement/augments.gd")
const Beacon := preload("res://src/core/beacon.gd")
const VictoryLap := preload("res://src/world/victory_lap.gd")
const CraterScenery := preload("res://src/presentation/crater_scenery.gd")
const Device := preload("res://src/world/device.gd")
const Fabricators := preload("res://src/build/fabricators.gd")
const TierMark := preload("res://src/build/tier_mark.gd")
const ArmourMarks := preload("res://src/presentation/armour_marks.gd")
const BoomTender := preload("res://src/combat/boom_tender.gd")
const Palette := preload("res://src/core/palette.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const ItemGen := preload("res://src/build/item_gen.gd")

var _t := T.new("tom4_player_beacons_test")
var _ran := false


func _process(_delta: float) -> bool:
	if _ran:
		return false
	_ran = true
	_check_player_augments()
	_check_beacon_craft()
	_check_victory_lap_craft()
	_check_stations_and_marks_craft()
	_reset_all()
	quit(_t.verdict())
	return true


static func _tri_count(mesh: Mesh) -> int:
	if mesh == null:
		return 0
	var total := 0
	for s in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(s)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var idx = arrays[Mesh.ARRAY_INDEX]
		total += (idx.size() if idx != null else verts.size()) / 3
	return total


static func _is_raw_primitive(mesh: Mesh) -> bool:
	return mesh is BoxMesh or mesh is CylinderMesh or mesh is SphereMesh or mesh is TorusMesh or mesh is PrismMesh


static func _visible_raw_primitives(node: Node) -> Array[String]:
	var bad: Array[String] = []
	for mi: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		if mi.transparency >= 0.99 or not mi.visible:
			continue
		if _is_raw_primitive(mi.mesh):
			bad.append("%s:%s" % [mi.name, mi.mesh.get_class()])
	return bad


func _is_sail_hidden_when_closed(sail: Node3D) -> bool:
	return not sail.visible


func _check_player_augments() -> void:
	var sail := GlideSail.new()
	var cloth_l := sail.find_child("SailL", true, false).get_node_or_null("SailCloth") as MeshInstance3D
	var rig_l := sail.find_child("SailL", true, false).get_node_or_null("SailRig") as MeshInstance3D
	var cloth_r := sail.find_child("SailR", true, false).get_node_or_null("SailCloth") as MeshInstance3D
	var rig_r := sail.find_child("SailR", true, false).get_node_or_null("SailRig") as MeshInstance3D
	var draws := sail.find_children("*", "MeshInstance3D", true, false).size()
	var mast := PlayerBall._build_coiled_mast_mesh(Augments.MOUNT_OFFSET)
	var coils := PlayerBall._build_insulator_coils_mesh(Augments.MOUNT_OFFSET)
	var plate := PlayerBall._build_pylon_plate_mesh()

	_t.check("glide sail has two mirrored crafted ArrayMesh wings with at most 4 draws",
		cloth_l != null and rig_l != null and cloth_r != null and rig_r != null
		and cloth_l.mesh is ArrayMesh and cloth_r.mesh is ArrayMesh
		and rig_l.mesh is ArrayMesh and rig_r.mesh is ArrayMesh
		and draws <= 4 and _tri_count(cloth_l.mesh) == _tri_count(cloth_r.mesh)
		and is_equal_approx(cloth_l.mesh.get_aabb().end.x, -cloth_r.mesh.get_aabb().position.x),
		"draws=%d L_tris=%d R_tris=%d" % [draws, _tri_count(cloth_l.mesh), _tri_count(cloth_r.mesh)])
	var box_r: AABB = cloth_r.mesh.get_aabb()
	var box_l: AABB = cloth_l.mesh.get_aabb()
	_t.check("glide sail wings stay at most 2.4 m wide each, rise to tip, sweep back, and taper to a point",
		GlideSail.WING_LEN <= 2.40 and box_r.size.x <= 2.45 and box_l.size.x <= 2.45
		and GlideSail.TIP_RISE > 0.0 and GlideSail.TIP_SWEEP > 0.5 and GlideSail.CHORD_TIP <= 0.12,
		"len=%.2f box_r.x=%.2f rise=%.2f sweep=%.2f tip=%.2f" % [GlideSail.WING_LEN, box_r.size.x, GlideSail.TIP_RISE, GlideSail.TIP_SWEEP, GlideSail.CHORD_TIP])
	sail.update_sail(false, 0.0, 0.05)
	var closed_ok := _is_sail_hidden_when_closed(sail)
	sail.visible = true
	var planted_rejected := not _is_sail_hidden_when_closed(sail)
	sail.update_sail(false, 0.0, 0.05)
	_t.check("glide sail draws nothing when closed (planted visible-while-closed fault rejected)",
		closed_ok and planted_rejected,
		"closed_ok=%s planted_rejected=%s" % [str(closed_ok), str(planted_rejected)])
	_t.check("mounted pylon uses crafted coiled insulator mast and octagonal plate",
		mast is ArrayMesh and coils is ArrayMesh and plate is ArrayMesh
		and _tri_count(mast) >= 40 and _tri_count(coils) >= 120 and _tri_count(plate) >= 40,
		"mast=%d coils=%d plate=%d tris" % [_tri_count(mast), _tri_count(coils), _tri_count(plate)])

	var raw_fin := BoxMesh.new()
	raw_fin.size = Vector3(2.6, 0.12, 1.5)
	_t.check("planted trap: raw BoxMesh glide fin rejected by craft predicate",
		_is_raw_primitive(raw_fin) and not _is_raw_primitive(cloth_r.mesh),
		"raw=%s crafted=%s" % [raw_fin.get_class(), cloth_r.mesh.get_class()])
	sail.free()


func _check_beacon_craft() -> void:
	var b := Beacon.new()
	b.authored = false
	root.add_child(b)
	b.setup()
	b.place(Vector3.ZERO, 20.0, 24.0)

	var bad := _visible_raw_primitives(b)
	_t.check("unauthored beacon renders zero visible raw primitives", bad.is_empty(), str(bad))
	var spire := b.get_node_or_null("SignalSpire") as MeshInstance3D
	var core := b.get_node_or_null("FresnelCore") as MeshInstance3D
	var cage := b.get_node_or_null("FresnelCage") as MeshInstance3D
	var collar := b.get_node_or_null("ReadinessCollar") as MeshInstance3D
	var ring := b.get_node_or_null("ReadinessRing") as MeshInstance3D
	_t.check("beacon builds signal spire, caged Fresnel core, readiness collar, and ring",
		spire != null and spire.mesh is ArrayMesh
		and core != null and core.mesh is ArrayMesh
		and cage != null and cage.mesh is ArrayMesh
		and collar != null and collar.mesh is ArrayMesh
		and ring != null and ring.mesh is ArrayMesh,
		"spire=%s core=%s cage=%s collar=%s ring=%s" % [spire != null, core != null, cage != null, collar != null, ring != null])

	var prev_rm := MotionPrefs.reduced_motion
	MotionPrefs.reduced_motion = false
	var yaw0 := collar.rotation.y
	b._process(0.25)
	var yaw1 := collar.rotation.y
	MotionPrefs.reduced_motion = true
	b._process(0.25)
	var yaw2 := collar.rotation.y
	MotionPrefs.reduced_motion = prev_rm
	_t.check("readiness collar spins normally and freezes under MotionPrefs.reduced_motion",
		absf(yaw1 - yaw0) > 0.05 and is_equal_approx(yaw2, yaw1),
		"yaw0=%.3f yaw1=%.3f yaw2=%.3f" % [yaw0, yaw1, yaw2])

	var raw_bulb := SphereMesh.new()
	_t.check("planted trap: raw SphereMesh beacon bulb rejected",
		_is_raw_primitive(raw_bulb) and not _is_raw_primitive(core.mesh),
		"raw=%s crafted=%s" % [raw_bulb.get_class(), core.mesh.get_class()])

	b.free()


func _check_victory_lap_craft() -> void:
	var vent: Node3D = (load(CraterScenery.VENT) as PackedScene).instantiate()
	var meshes: Array = vent.find_children("*", "MeshInstance3D", true, false).map(
		func(view: MeshInstance3D) -> Mesh: return view.mesh)
	var tris := 0
	for mesh: Mesh in meshes:
		tris += _tri_count(mesh)
	var flare := VictoryLap._star_flare_mesh()
	_t.check("victory lap vent and star-burst flare are crafted ArrayMeshes",
		not meshes.is_empty() and meshes.all(func(mesh: Mesh) -> bool: return mesh is ArrayMesh)
		and tris >= 2000 and flare is ArrayMesh and _tri_count(flare) >= 48,
		"vent=%d in %d meshes, flare=%d tris" % [tris, meshes.size(), _tri_count(flare)])
	var raw_torus := TorusMesh.new()
	_t.check("planted trap: raw TorusMesh vent ring rejected",
		_is_raw_primitive(raw_torus) and not meshes.any(func(mesh: Mesh) -> bool: return _is_raw_primitive(mesh)),
		"raw=%s crafted=%d meshes" % [raw_torus.get_class(), meshes.size()])
	vent.free()


func _check_stations_and_marks_craft() -> void:
	var dev := Device.new()
	root.add_child(dev)
	var b_node := dev.box(Vector3(1.6, 1.2, 1.4), Vector3.ZERO, Palette.solid(Palette.SAND)) as MeshInstance3D
	var c_node := dev.cylinder(0.4, 2.2, Vector3(3.0, 0.0, 0.0), Palette.solid(Palette.COPPER))
	var r_node := dev.ground_ring(4.0, Palette.AMBER)
	_t.check("device box, cylinder, and ground_ring render zero raw primitives",
		_visible_raw_primitives(dev).is_empty()
		and b_node.mesh is ArrayMesh and c_node.mesh is ArrayMesh and r_node.get_child_count() == 20,
		str(_visible_raw_primitives(dev)))
	dev.free()

	var chev := Fabricators._crafted_chevron_mesh()
	_t.check("fabricator chevrons are crafted ArrayMeshes", chev is ArrayMesh and _tri_count(chev) >= 40,
		"chev=%d tris" % _tri_count(chev))
	for shape: String in Fabricators.TOPPER_SHAPES.values():
		var plate: Mesh = Fabricators.SignMeshes.plate(shape, Fabricators.TOPPER_M)
		_t.check("fabricator sign %s is cut from plate, with edges" % shape,
			plate is ArrayMesh and _tri_count(plate) >= 40, "%d tris" % _tri_count(plate))

	var mat := Palette.solid(Palette.AMBER)
	for rarity in ItemGen.RARITIES:
		var m := TierMark.mark(rarity, mat)
		_t.check("tier mark %s renders zero visible raw primitives" % rarity,
			_visible_raw_primitives(m).is_empty(), str(_visible_raw_primitives(m)))
		m.free()
		var f := TierMark.foot(rarity, mat)
		if f != null:
			_t.check("tier foot %s renders zero visible raw primitives" % rarity,
				_visible_raw_primitives(f).is_empty(), str(_visible_raw_primitives(f)))
			f.free()

	var badge := ArmourMarks.icon_mesh()
	var badge_arrays := badge.surface_get_arrays(0)
	_t.check("armour badge is crafted beveled ArrayMesh with UVs for rivet shader",
		badge is ArrayMesh and _tri_count(badge) >= 36 and badge_arrays[Mesh.ARRAY_TEX_UV] != null,
		"tris=%d" % _tri_count(badge))

	var lamp := BoomTender._crafted_lamp_mesh()
	var lamp_arrays := lamp.surface_get_arrays(0)
	var fallback_float := BoomTender._crafted_fallback_float()
	_t.check("boom tender buoy lamp and fallback float are crafted ArrayMeshes with vertex colors",
		lamp is ArrayMesh and fallback_float is ArrayMesh
		and _tri_count(lamp) >= 40 and lamp_arrays[Mesh.ARRAY_COLOR] != null,
		"lamp=%d float=%d tris" % [_tri_count(lamp), _tri_count(fallback_float)])


func _reset_all() -> void:
	Beacon.reset_for_tests()
	Device.reset_for_tests()
	Fabricators.reset_for_tests()
	TierMark.reset_for_tests()
	ArmourMarks.reset_for_tests()
	BoomTender.reset_for_tests()
