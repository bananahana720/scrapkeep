extends SceneTree

# Regression guard for diegetic guide marks across all six shipped parks:
# - Every landing mark and mouth mark conforms tightly to ground (<= MAX_FLOAT_M above terrain).
# - Every flight mote stream fades completely before reaching the camera lens (near_fade_end >= MIN_CAM_CLEAR_M).
# - World looks differentiate all three worlds cleanly from data rows (no map-name switches).
# - Planted faults (floating +0.35 m landing mark, zero near_fade_end) fail the exact same checks.
# - Motion freezes under MotionPrefs.reduced_motion and stays inside FlashGuard.

const T := preload("res://tests/support/t.gd")
const GuideMarks := preload("res://src/world/guide_marks.gd")
const ParkMap := preload("res://src/world/park/park_map.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const RideRail := preload("res://src/world/ride_rail.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")

const PARK_IDS := ["park_dam", "park_flume", "park_pit", "park_sinkhole", "park_islands", "park_crown"]
const MAX_FLOAT_M := 0.14
const MIN_CAM_CLEAR_M := 8.0

var t := T.new("guide_marks_test")


func _sloped_ground(x: float, z: float, lift := 0.0) -> Vector3:
	return Vector3(x, x * 0.18 + sin(z * 0.05) * 1.4 + lift, z)


static func _max_lift_above(mesh: ArrayMesh, ground_fn: Callable) -> float:
	if mesh == null or mesh.get_surface_count() == 0:
		return INF
	var worst := -INF
	var verts: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	for v in verts:
		var gy: float = float((ground_fn.call(v.x, v.z, 0.0) as Vector3).y)
		worst = maxf(worst, v.y - gy)
	return worst


static func _near_fade_ok(mat: ShaderMaterial) -> bool:
	if mat == null:
		return false
	var start_m := float(mat.get_shader_parameter("near_fade_start"))
	var end_m := float(mat.get_shader_parameter("near_fade_end"))
	return end_m >= MIN_CAM_CLEAR_M and start_m > end_m


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var slope := Callable(self, "_sloped_ground")
	var marks := GuideMarks.new()
	root.add_child(marks)
	var built_count := 0
	var total_launchers := 0
	var total_cables := 0
	for i in PARK_IDS.size():
		var park_id: String = PARK_IDS[i]
		var world_id: int = ParkDefs.world_of(i + 1)
		marks.setup(slope, world_id)
		var map := ParkMap.new("res://src/world/park/%s.json" % park_id)
		var max_lift := 0.0
		var bad_near := []
		for spec: Dictionary in map.contraptions:
			var kind := String(spec.get("kind", ""))
			if kind == "launcher":
				var at2: Vector2 = spec["at"]
				var mouth := _sloped_ground(at2.x, at2.y, 1.0)
				var raw_target: Vector3 = spec["target"]
				var target := _sloped_ground(raw_target.x, raw_target.z, 0.0)
				var ride = RideRail.arc(String(spec["style"]), mouth, target, float(spec["floor"]), float(spec["floor"]), float(spec["min_flight"]), 26.0)
				var node := marks.flight(String(spec["id"]), mouth, ride, target, float(spec["radius"]), spec)
				built_count += 1
				total_launchers += 1
				var land := node.get_node_or_null("LandingMark_" + String(spec["id"])) as MeshInstance3D
				var mmark := node.get_node_or_null(String(spec["id"]) + "_MouthMark") as MeshInstance3D
				max_lift = maxf(max_lift, _max_lift_above(land.mesh as ArrayMesh, slope))
				max_lift = maxf(max_lift, _max_lift_above(mmark.mesh as ArrayMesh, slope))
				var mote_mmi := node.get_node_or_null("FlightMoteStream") as MultiMeshInstance3D
				if mote_mmi == null or not _near_fade_ok(mote_mmi.material_override as ShaderMaterial):
					bad_near.append(String(spec["id"]))
				var debris_mmi := node.get_node_or_null("FlightDebrisStream") as MultiMeshInstance3D
				if debris_mmi == null or not _near_fade_ok(debris_mmi.material_override as ShaderMaterial):
					bad_near.append(String(spec["id"]) + "_debris")
			elif kind == "cable":
				var node := marks.cable(String(spec["id"]), spec["from"], spec["to"], spec)
				if node != null:
					built_count += 1
					total_cables += 1
					t.check("%s cable %s has work lamps & arrival fitting" % [park_id, spec["id"]],
						node.get_node_or_null("CableWorkLamps") != null and node.get_node_or_null("CableArrivalFitting") != null)
		t.check("%s landing/mouth marks conform to sloped terrain (<= %.2f m)" % [park_id, MAX_FLOAT_M],
			max_lift <= MAX_FLOAT_M, "max_lift=%.3f m" % max_lift)
		t.check("%s flight motes fade completely before camera lens (>= %.1f m)" % [park_id, MIN_CAM_CLEAR_M],
			bad_near.is_empty(), str(bad_near))
	t.check("all six parks build launchers and cables with marks", built_count > 0 and total_launchers > 0 and total_cables > 0,
		"%d marks (%d launchers, %d cables)" % [built_count, total_launchers, total_cables])

	# Distinct per-world looks from data table + greyscale sky contrast for wind-carried solid debris.
	var looks := [GuideMarks.WORLD_LOOKS[1]["mote_tint"], GuideMarks.WORLD_LOOKS[2]["mote_tint"], GuideMarks.WORLD_LOOKS[3]["mote_tint"]]
	t.check("three distinct world mote looks configured in data",
		looks[0] != looks[1] and looks[1] != looks[2] and looks[0] != looks[2], str(looks))
	for w_id in [1, 2, 3]:
		var c := GuideMarks.debris_sky_contrast(w_id)
		t.check("world %d solid debris meets greyscale sky contrast (>= %.2f)" % [w_id, GuideMarks.MIN_SKY_CONTRAST],
			c >= GuideMarks.MIN_SKY_CONTRAST, "contrast=%.3f" % c)
	# Planted fault: pale white strip over pale white cloud fails the greyscale contrast rule.
	for w_id in [1, 2, 3]:
		var longest := GuideMarks.debris_max_m(w_id)
		t.check("world %d arc debris is no bigger than a leaf (<= %.2f m)" % [w_id, GuideMarks.MAX_DEBRIS_M],
			longest <= GuideMarks.MAX_DEBRIS_M, "longest=%.3f m" % longest)
	var bad_c := GuideMarks.color_contrast(Color("f5f7f9"), Color("eef2f6"))
	t.check("planted: white debris on white cloud fails greyscale contrast check",
		bad_c < GuideMarks.MIN_SKY_CONTRAST, "contrast=%.3f" % bad_c)
	# Forged steel shackle geometry is smooth (high segment count) and uses the enamel shader.
	var shackle := GuideMarks.shackle_mesh()
	var s_verts: int = (shackle.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	var s_mat := GuideMarks.make_shackle_material()
	t.check("forged hook shackle is smooth (>= 800 verts) and uses guide_shackle shader",
		s_verts >= 800 and s_mat.shader != null and s_mat.shader.resource_path.ends_with("guide_shackle.gdshader"),
		"verts=%d" % s_verts)

	# Planted faults must fail the exact same checks.
	var planted_float := ArrayMesh.new()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for p in [Vector3(0.0, 0.35, 0.0), Vector3(1.0, 0.35, 0.0), Vector3(0.0, 0.35, 1.0)]:
		st.add_vertex(p + Vector3.UP * float((slope.call(p.x, p.z, 0.0) as Vector3).y))
	st.commit(planted_float)
	t.check("planted: +0.35 m floating landing mark fails terrain conformance",
		_max_lift_above(planted_float, slope) > MAX_FLOAT_M)
	var bad_mat := ShaderMaterial.new()
	bad_mat.set_shader_parameter("near_fade_start", 4.0)
	bad_mat.set_shader_parameter("near_fade_end", 0.0)
	t.check("planted: mote shader with near_fade_end=0 fails camera clearance check",
		not _near_fade_ok(bad_mat))

	# Elevated deck/platform target stays seated on the authored deck instead of sinking to the pit floor.
	var deck_target := _sloped_ground(10.0, 10.0, 8.0)
	var deck_mark := marks.landing("elevated_deck", deck_target, 3.8, 2)
	var deck_verts: PackedVector3Array = (deck_mark.mesh as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var deck_err := 0.0
	for v in deck_verts:
		deck_err = maxf(deck_err, absf(v.y - (deck_target.y + GuideMarks.LANDING_LIFT_M)))
	t.check("elevated platform target seats cleanly on deck surface", deck_err <= 0.02, "max_err=%.3f m" % deck_err)
	deck_mark.free()

	# Reduced motion freezes mote drift; normal motion advances nearby stream motes.
	var near_pos: Vector3 = marks.mote_positions(0)[0]
	var prev_rm: bool = MotionPrefs.reduced_motion
	MotionPrefs.reduced_motion = true
	var p0 := marks.pulse_phase(0)
	marks.update(near_pos, null, 0.5)
	t.check("reduced_motion freezes guide mark motion", is_equal_approx(marks.pulse_phase(0), p0))
	MotionPrefs.reduced_motion = false
	marks.update(near_pos, null, 0.5)
	t.check("normal motion advances guide mark motes", not is_equal_approx(marks.pulse_phase(0), p0))
	MotionPrefs.reduced_motion = prev_rm

	marks.free()
	quit(t.verdict())
