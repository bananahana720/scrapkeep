extends SceneTree

const UndrawnPlaces := preload("res://tools/qa/undrawn_places.gd")
const Game := preload("res://src/game.gd")
const CampLayout := preload("res://src/world/camp_layout.gd")
const ParkRecipes := preload("res://src/world/park/park_recipes.gd")
const T := preload("res://tests/support/t.gd")

# Invisible walls found by tools/qa/collision_sweep.gd (30 Oct, Andrew's first sitting):
#   - a tree in Camp is solid where its trunks are drawn and not round its crown: a box round the whole tree once took
#     the crown down to the ground, 8.4 x 6.6 m round a 1.2 m trunk;
#   - a waisted anchor post (hoodoo a, size 10) splits its upper column, so no one hull spans the narrow neck under the cap.
# Ungrounded rests found by tools/spot_sweep.gd (ruling aa), each rolled out of from every side with --leave=1:
#   - the dam's river-canyon crevice (red team greedy, w29): the lobber ledge stopped one 2 m grid step short of the
#     west cliff, leaving a V slot the ball hung in (14 of 16 roll-outs, a jump did not free it). A ground row
#     (lobber_ledge_cliff_fill) now raises that step to the ledge's height.

# [stage, x, y, z] of each spot, y above the surface to drop onto.
const HUNG_SPOTS := [[1, -199.5, 30.0, 445.0]]
const WALL_FILTER := "--owner=Park_QAWall_Near"

var _t := T.new("invisible_walls_test")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var game = Game.new()
	game.test_mode = true
	root.add_child(game)
	while game.flow == null:
		await process_frame
	var hub = game.camp_hub
	hub.ensure_built()
	# The old cottonwood by the table is solid where its two trunks are drawn, and nowhere round them.
	var space: PhysicsDirectSpaceState3D = hub.root.get_world_3d().direct_space_state
	await physics_frame
	var tree: Array = CampLayout.OLD_TREE
	var stands := Transform3D(Basis(Vector3.UP, deg_to_rad(tree[3])).scaled(Vector3.ONE * float(tree[4])), Vector3(tree[1], hub.plaza_top(Vector2(tree[1], tree[2])), tree[2]))
	var hits := func(at: Vector3) -> bool:
		var ask := PhysicsPointQueryParameters3D.new()
		ask.position = hub.root.to_global(at)
		return not space.intersect_point(ask).is_empty()
	for trunk: Array in CampLayout.TRUNKS:
		var foot: Vector3 = trunk[0]
		_t.check("a trunk stops the ball", hits.call(stands * (foot + Vector3.UP * 1.5)))
	var loose := 0
	for k in 24:
		var around := Vector3(cos(k * TAU / 24.0), 0.0, sin(k * TAU / 24.0)) * 2.1
		loose += int(hits.call(stands * (around + Vector3.UP * 1.5)))
	_t.eq("nothing unseen stands round the trunks", loose, 0)
	var jukebox: Node3D = hub.piece("moss_jukebox")
	var cabinet := AABB()
	for view: MeshInstance3D in jukebox.find_children("*", "MeshInstance3D", true, false):
		cabinet = cabinet.merge(jukebox.global_transform.affine_inverse() * view.global_transform * view.get_aabb()) if cabinet.has_volume() else jukebox.global_transform.affine_inverse() * view.global_transform * view.get_aabb()
	var box_top := -INF
	for shape: CollisionShape3D in jukebox.find_children("*", "CollisionShape3D", true, false):
		var box := jukebox.global_transform.affine_inverse() * shape.global_transform * shape.shape.get_debug_mesh().get_aabb()
		box_top = maxf(box_top, box.end.y)
	_t.check("the jukebox cabinet is solid as high as a ball is, and not above what is drawn (%.2f m, drawn to %.2f m)" % [box_top, cabinet.end.y],
		box_top > 1.4 and box_top < cabinet.end.y + 0.1)

	var row := {"id": "hoodoo_1", "recipe": "anchor_hoodoo", "size": [283, 10, 273]}
	var fit := ParkRecipes.anchor_fit_boxes(row)
	var upper := fit.filter(func(b): return float(b["h"][0]) >= 2.0)
	_t.check("hoodoo a at size 10 splits its upper column (%d bands)" % upper.size(), upper.size() >= 2)
	var widest := 0.0
	var narrowest := INF
	for b: Dictionary in upper:
		var area := (float(b["x"][1]) - float(b["x"][0])) * (float(b["z"][1]) - float(b["z"][0]))
		widest = maxf(widest, area)
		narrowest = minf(narrowest, area)
	_t.check("its neck band is under half the widest band's footprint (%.1f of %.1f m2)" % [narrowest, widest], narrowest < 0.5 * widest)
	var hulls := ParkRecipes.anchor_hulls(row, fit)
	_t.eq("one hull per band", hulls.size(), fit.size())
	game.free()
	_cluster_samples()
	_wall_sweep()
	for spot: Array in HUNG_SPOTS:
		_roll_out(spot)
	quit(_t.verdict())


func _cluster_samples() -> void:
	# The middle sample bridges the two ends, crossing zero and a cell boundary.
	var points := PackedVector3Array([Vector3(-1, 2, 0), Vector3(1, 2, 0), Vector3(0, 2, 0), Vector3(6, 2, 0)])
	var places := UndrawnPlaces.cluster({"A": points, "B": PackedVector3Array([points[0]])}, 0.75)
	_t.eq("one connected patch, one distant patch and one different owner", places.size(), 3)
	if places.size() == 3:
		_t.eq("the connected patch spans its three samples", places[0],
			{"owner": "A", "samples": 3, "position": [0.0, 2.0, 0.0], "size": [2.0, 0.0, 0.0]})
		_t.eq("the distant patch is the single sample at x=6", places[1],
			{"owner": "A", "samples": 1, "position": [6.0, 2.0, 0.0], "size": [0.0, 0.0, 0.0]})
		_t.eq("the other owner keeps its coincident sample", places[2]["owner"], "B")


func _wall_sweep() -> void:
	var out := OS.get_user_data_dir().path_join("wall-sweep-" + Crypto.new().generate_random_bytes(12).hex_encode())
	var created := DirAccess.make_dir_absolute(out)
	if not _t.check("the wall fixture creates its own report directory", created == OK, error_string(created)):
		return
	var partial_stem := "wall_fixture-s1-partial-" + WALL_FILTER.sha256_text().left(10)
	_check_wall_reports(out, partial_stem)

	_remove_wall_reports(out, ["wall_fixture-s1", partial_stem])


func _remove_wall_reports(out: String, stems: Array) -> void:
	# Both sweeps can leave an unavailable report if the fixture fails to load.
	for stem: String in stems:
		for suffix: String in [".json", "-owners.json", "-unavailable.json", "-unavailable-owners.json"]:
			var path := out.path_join(stem + suffix)
			if FileAccess.file_exists(path):
				_t.eq("remove fixture report " + path.get_file(), DirAccess.remove_absolute(path), OK)
	_t.eq("remove the empty wall fixture directory", DirAccess.remove_absolute(out), OK)


func _check_wall_reports(out: String, partial_stem: String) -> void:
	var args := PackedStringArray(["--headless", "--fixed-fps", "90", "--path", ProjectSettings.globalize_path("res://"),
		"--script", "res://tools/qa/collision_sweep.gd", "--", "--area=wall_fixture", "--step=0.15", "--out=%s" % out])
	if OS.get_environment("PLANT") == "invisible_wall":
		args.append("--plant-wall")
	var output := []
	var code := OS.execute(OS.get_executable_path(), args, output, true)
	var path := out.path_join("wall_fixture-s1.json")
	if not _t.check("wall fixture wrote its report", code == 0 and FileAccess.file_exists(path), str(code)):
		print("\n".join(output))
		return
	var full_report := FileAccess.get_file_as_string(path)
	var report = JSON.parse_string(full_report)
	if not _t.check("the sweep sampled all three physical walls", report is Dictionary and report.get("totals", {}).get("shapes") == 3
			and report["totals"]["samples"] > 0 and report.get("places") is Array):
		return
	var counts := {}
	var invisible := 0
	var counted := 0
	for place in report["places"]:
		var owner: String = place["owner"]
		counts[owner] = int(counts.get(owner, 0)) + 1
		counted += int(place["samples"])
		if owner == "Park_QAWall_Missing" or (owner == "Park_QAWall_Matched" and args.has("--plant-wall")):
			invisible += int(place["samples"])
	_t.eq("the matching wall has no undrawn place", counts.get("Park_QAWall_Matched", 0), 0)
	_t.eq("the 0.4 m miss with a mesh within 1.5 m is one place", counts.get("Park_QAWall_Near", 0), 1)
	_t.eq("the planted invisible wall is one place", counts.get("Park_QAWall_Missing", 0), 1)
	_t.eq("the inventory accounts for every bare sample", counted, int(report["totals"]["bare"]))
	_t.eq("only the missing meshes have no geometry within 1.5 m", invisible, int(report["totals"]["invisible"]))
	args.append(WALL_FILTER)
	output.clear()
	code = OS.execute(OS.get_executable_path(), args, output, true)
	var partial_file := partial_stem + ".json"
	if _t.check("the filtered sweep has its own report", code == 0 and FileAccess.file_exists(out.path_join(partial_file))):
		var partial = JSON.parse_string(FileAccess.get_file_as_string(out.path_join(partial_file)))
		_t.eq("filtered report records its owner filter", partial["filters"], [WALL_FILTER])
		_t.eq("filtered report covers one collider", int(partial["totals"]["shapes"]), 1)
	else:
		print("\n".join(output))
	_t.check("the full map report survives a filtered sweep", FileAccess.get_file_as_string(path) == full_report)
	print("RECEIPT %s" % JSON.stringify({"places_by_owner": counts, "bare_samples": counted,
		"invisible_samples": report["totals"]["invisible"]}))

	# The game hides substituted meshes with layers=0 while keeping them in the scene tree.
	# A nonzero layer outside the rider camera's mask is equally absent from its view.
	for flag: String in ["--layer-zero-wall", "--camera-masked-wall", "--preview-wall"]:
		var control_dir := out.path_join(flag.trim_prefix("--"))
		var created := DirAccess.make_dir_absolute(control_dir)
		if not _t.check("each visibility control creates a fresh directory", created == OK, error_string(created)):
			continue
		_check_hidden_wall(control_dir, flag, int(report["totals"]["samples"]))
		_remove_wall_reports(control_dir, ["wall_fixture-s1"])


func _check_hidden_wall(out: String, flag: String, expected_samples: int) -> void:
	var args := PackedStringArray(["--headless", "--fixed-fps", "90", "--path", ProjectSettings.globalize_path("res://"),
		"--script", "res://tools/qa/collision_sweep.gd", "--", "--area=wall_fixture", "--step=0.15", "--out=%s" % out, flag])
	var output := []
	var code := OS.execute(OS.get_executable_path(), args, output, true)
	var path := out.path_join("wall_fixture-s1.json")
	if not _t.check("visibility control wrote its own report " + flag, code == 0 and FileAccess.file_exists(path), str(code)):
		print("\n".join(output))
		return
	var report = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not _t.check("visibility control measured places " + flag, report is Dictionary and report.get("places") is Array):
		return
	var owners := []
	for place in report["places"]:
		owners.append(place["owner"])
	owners.sort()
	_t.eq("rider-hidden mesh counts as a third place " + flag, owners,
		["Park_QAWall_Matched", "Park_QAWall_Missing", "Park_QAWall_Near"])
	_t.eq("same collider samples in both visibility readings", int(report["totals"]["samples"]), expected_samples)


# Rolls out of spot from 8 sides (tools/spot_sweep.gd --leave=1): no probe may hang or stick, and the drop must land.
func _roll_out(spot: Array) -> void:
	var out := OS.get_user_data_dir().path_join("invisible-walls-%d.ndjson" % OS.get_process_id())
	var at := "%s,%s,%s" % [spot[1], spot[2], spot[3]]
	var output := []
	var code := OS.execute(OS.get_executable_path(), ["--headless", "--fixed-fps", "90", "--path", ProjectSettings.globalize_path("res://"),
		"--script", "res://tools/spot_sweep.gd", "--", "--out=%s" % out, "--stages=%d" % spot[0], "--dirs=8", "--leave=1", "--at=%s" % at], output, true)
	var outcomes := {}
	var file := FileAccess.open(out, FileAccess.READ)
	while file != null and not file.eof_reached():
		var line := file.get_line()
		var row = JSON.parse_string(line) if not line.is_empty() else null
		if row is Dictionary:
			outcomes[row["outcome"]] = int(outcomes.get(row["outcome"], 0)) + 1
	file = null
	DirAccess.remove_absolute(out)
	var probes := 0
	for n in outcomes.values():
		probes += n
	var ran := code == 0 and probes == 8
	if not ran:
		print("\n".join(output))
	_t.check("stage %d (%s): the sweep ran 8 roll-outs (exit %d, %d rows)" % [spot[0], at, code, probes], ran)
	_t.check("stage %d (%s): no roll-out hangs, sticks or falls through, and one gets clear %s" % [spot[0], at, outcomes],
		not outcomes.has("hung") and not outcomes.has("stuck") and not outcomes.has("fell") and not outcomes.has("bad_start") and outcomes.has("reached"))
