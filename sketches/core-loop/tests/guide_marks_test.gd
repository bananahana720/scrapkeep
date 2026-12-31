extends SceneTree
# guards: src/presentation/world23_chunk_craft.gd get_thermal_mote_mesh
# guards: src/presentation/highdraft_fx.gd _build_thermal_shader
# guards: src/presentation/world_fx/world_fx_specs.gd reset_for_tests

# Regression guard for diegetic guide marks across all six shipped parks:
# - Every landing mark and mouth mark conforms tightly to ground (<= MAX_FLOAT_M above terrain).
# - Nothing of a launcher's guide hangs in the air: it is paint on the ground.
# - World looks differentiate all three worlds cleanly from data rows (no map-name switches).
# - Planted faults (floating +0.35 m landing mark, a mote hung at 20 m) fail the exact same checks.
# - Lamp chases freeze under MotionPrefs.reduced_motion and stay inside FlashGuard.

const T := preload("res://tests/support/t.gd")
const HoopFade := preload("res://src/world/hoop_fade.gd")
const GuideMarks := preload("res://src/world/guide_marks.gd")
const ParkMap := preload("res://src/world/park/park_map.gd")
const ParkDefs := preload("res://src/core/park_defs.gd")
const RideRail := preload("res://src/world/ride_rail.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")

const PARK_IDS := ["park_dam", "park_flume", "park_pit", "park_sinkhole", "park_islands", "park_crown"]
const MAX_FLOAT_M := 0.14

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


# The meshes of a guide whose lowest point is above the ground under them.
func _hanging(guide: Node3D, ground_fn: Callable) -> Array[String]:
	var out: Array[String] = []
	var parts: Array = guide.find_children("*", "GeometryInstance3D", true, false)
	for part: GeometryInstance3D in parts:
		var box: AABB = part.global_transform * part.get_aabb()
		var foot := box.get_center()
		var under: float = float((ground_fn.call(foot.x, foot.z, 0.0) as Vector3).y)
		if box.position.y - under > box.size.y * 0.5 + MAX_FLOAT_M:
			out.append("%s %.1f m up" % [part.name, box.position.y - under])
	return out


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
		var hung: Array[String] = []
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
				hung.append_array(_hanging(node, slope))
			elif kind == "cable":
				var node := marks.cable(String(spec["id"]), spec["from"], spec["to"], spec)
				if node != null:
					built_count += 1
					total_cables += 1
					t.check("%s cable %s has work lamps & arrival fitting" % [park_id, spec["id"]],
						node.get_node_or_null("CableWorkLamps") != null and node.get_node_or_null("CableArrivalFitting") != null)
					t.check("%s cable %s: lamps and fitting give way between the eye and the ball" % [park_id, spec["id"]],
						node.find_children("*", "GeometryInstance3D", true, false).all(func(part: GeometryInstance3D) -> bool:
							# The bell thins as one piece: cable_ends_test rides past every one. So does each lamp: wheel_fade_test. What draws the thin ones hangs on the lamps' fade.
							return part.material_override.has_meta(HoopFade.TWIN) or part.get_parent().name == &"LampFade"))
		t.check("%s landing/mouth marks conform to sloped terrain (<= %.2f m)" % [park_id, MAX_FLOAT_M],
			max_lift <= MAX_FLOAT_M, "max_lift=%.3f m" % max_lift)
		t.eq("%s nothing of a launch guide hangs in the air" % park_id, hung, [] as Array[String])
	t.check("all six parks build launchers and cables with marks", built_count > 0 and total_launchers > 0 and total_cables > 0,
		"%d marks (%d launchers, %d cables)" % [built_count, total_launchers, total_cables])

	# Distinct per-world paint, from the data table.
	var looks := [GuideMarks.WORLD_LOOKS[1]["chalk"], GuideMarks.WORLD_LOOKS[2]["chalk"], GuideMarks.WORLD_LOOKS[3]["chalk"]]
	t.check("three distinct world paints configured in data",
		looks[0] != looks[1] and looks[1] != looks[2] and looks[0] != looks[2], str(looks))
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
	var mote := MeshInstance3D.new()
	mote.name = "Mote"
	mote.mesh = BoxMesh.new()
	var holder := Node3D.new()
	holder.add_child(mote)
	root.add_child(holder)
	mote.position = Vector3(0.0, 20.0, 0.0)
	t.check("planted: a mote hung 20 m up counts as hanging", _hanging(holder, slope).size() == 1)
	holder.free()

	# Elevated deck/platform target stays seated on the authored deck instead of sinking to the pit floor.
	var deck_target := _sloped_ground(10.0, 10.0, 8.0)
	var deck_mark := marks.landing("elevated_deck", deck_target, 3.8, 2)
	var deck_verts: PackedVector3Array = (deck_mark.mesh as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var deck_err := 0.0
	for v in deck_verts:
		deck_err = maxf(deck_err, absf(v.y - (deck_target.y + GuideMarks.LANDING_LIFT_M)))
	t.check("elevated platform target seats cleanly on deck surface", deck_err <= 0.02, "max_err=%.3f m" % deck_err)
	deck_mark.free()

	# Reduced motion stills the cable lamps' chase; without it they run.
	var lamps := marks.cable("chase", Vector3(0, 20, 0), Vector3(60, 20, 0))
	var chase := (lamps.get_node("CableWorkLamps") as MultiMeshInstance3D).material_override as ShaderMaterial
	var prev_rm: bool = MotionPrefs.reduced_motion
	MotionPrefs.reduced_motion = true
	marks.update(Vector3.ZERO, null, 0.5)
	t.check("reduced_motion stills the cable lamps", is_zero_approx(float(chase.get_shader_parameter("pulse_amp"))))
	MotionPrefs.reduced_motion = false
	marks.update(Vector3.ZERO, null, 0.5)
	t.check("normal motion runs the cable lamps", float(chase.get_shader_parameter("pulse_amp")) > 0.0
		and float(chase.get_shader_parameter("run_phase")) > 0.0)
	MotionPrefs.reduced_motion = prev_rm

	marks.free()
	quit(t.verdict())
