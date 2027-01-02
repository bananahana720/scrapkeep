# Read-only audit tool: finds drawn solid objects in park_islands (stage 5) and
# park_crown (stage 6) whose lowest point lies more than 0.5 m above the solid
# ground/collider below them, grouped by kind for human/lead triage.
#
# Run:
#   godot --headless --path sketches/core-loop -s res://tools/find_floating_things.gd -- [--park=5,6] [--gap=0.5] [--out=/tmp/floating_report.json]
extends SceneTree

const Game := preload("res://src/game.gd")
const Intent := preload("res://src/movement/intent.gd")

const SKIP_SUBSTRINGS := [
	"Sky", "Cloud", "FarLand", "Horizon", "Terrain", "SurfaceWater", "NetDeck",
	"SkyNet", "NetTiles", "Wind", "Wake", "Streak", "Spray", "Foam", "Particle",
	"FX", "Fx", "Mist", "Haze", "Fog", "Smoke", "Plume", "Steam", "Spark", "Glow",
	"Thermal", "Updraft", "Gust", "AirColumn", "Ring", "Cable", "Rope", "Tether",
	"Wire", "Stay", "Guy", "Lacing", "Lashing", "Yarn", "Thread", "Cord", "Strap",
	"Sling", "Sail", "Cloth", "Banner", "Flag", "Pennant", "Veil", "Skirt",
	"Runner", "Glider", "Ship", "Dropship", "Barge", "Ferry", "Gondola", "Carrier",
	"Bucket", "Bird", "Flock", "Gull", "Kite", "Balloon", "SalvageFlight",
	"IsleRig", "IsleCrown", "landmark_sky_island", "HangingMesa", "DistantMesa",
	"ShiprockDike", "ValleyDress", "LookoutGlass", "BlinkingRadioLamp", "Halo",
	"Sheen", "Glaze", "Stain", "Dye", "Decal", "Patch", "Shadow", "Marker", "Cue",
	"Aim", "Arrow", "Chevron", "Compass", "BeaconRay", "Light", "Collision",
	"Tip_", "Lid_", "Warp", "Hatch", "Harvester", "Player", "Ball", "Enemy",
	"Warden", "Bot", "Turret", "Drone", "Runner_", "Line", "Strip", "Fringe",
	"Scarf", "Tassel", "Drop", "Beam", "Ray", "Cone", "Volume", "Debug", "Gizmo",
	"Bounds", "Trigger", "Area", "Hitbox", "Hurtbox", "GuideMarks", "ArcGuide",
	"LandingMark", "GrappleBiteCollar", "ShackleRing", "ZipAnchorMast",
	"Litter_", "OreBucket", "DialStateBeacon", "tramway_Car",
]

const SKIP_EXACT := ["WorldEnvironment", "Ground", "Floor", "Deck"]

var _gap_threshold := 0.5
var _stages := [5, 6]
var _out_path := ""


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--gap="):
			_gap_threshold = float(arg.trim_prefix("--gap="))
		elif arg.begins_with("--park="):
			_stages.clear()
			for part in arg.trim_prefix("--park=").split(","):
				_stages.append(int(part))
		elif arg.begins_with("--out="):
			_out_path = arg.trim_prefix("--out=")
	_run.call_deferred()


func _run() -> void:
	var g := Game.new()
	g.test_mode = true
	g.table = "park"
	root.add_child(g)
	while g.flow == null:
		await process_frame
	g.player.source = Intent.Scripted.new()
	g.flow.press_start()
	g.flow.choose_class(0)
	g.ctx.calm = true

	var report := {"gap_threshold_m": _gap_threshold, "stages": {}}
	for stage in _stages:
		print("=== SCAN STAGE %d ===" % stage)
		g.flow.enter_stage(stage, Vector3.ZERO, false)
		await _wait_fully_built(g, stage)
		var stage_root: Node3D = g.ctx.terrain.geometry_root(stage)
		var res := _scan_stage(g, stage, stage_root)
		report["stages"][str(stage)] = res
		print("STAGE %d (%s): scanned=%d floating_instances=%d floating_kinds=%d" % [
			stage, res["park_id"], res["scanned_instances"], res["floating_count"], res["kinds"].size()
		])
		for k in res["kinds"]:
			var samples_str := ""
			for s in k["samples"].slice(0, 4):
				samples_str += " %s(gap=%.2f,below=%.2f:%s)" % [str(s["pos"]), s["gap"], s["below_y"], s["below_what"]]
			print("  KIND %-40s count=%3d max_gap=%6.2f src=%s |%s" % [
				k["kind"], k["count"], k["max_gap"], k["source"], samples_str
			])

	if not _out_path.is_empty():
		var f := FileAccess.open(_out_path, FileAccess.WRITE)
		if f != null:
			f.store_string(JSON.stringify(report, "  "))
			f.close()
			print("WROTE ", _out_path)

	g.queue_free()
	await physics_frame
	quit(0)


func _wait_fully_built(g, stage: int) -> void:
	var stage_root: Node3D = g.ctx.terrain.geometry_root(stage)
	for _i in 360:
		await physics_frame
		if _i < 90:
			continue
		var rows := stage_root.get_node_or_null("ParkRows")
		var rows_ready := rows == null or not rows.has_method("is_ready") or bool(rows.is_ready())
		var c = g.world.contraptions.get(stage)
		var c_ready: bool = c == null or not c.has_method("is_built") or bool(c.is_built())
		if rows_ready and c_ready:
			for _j in 30:
				await physics_frame
			return


func _should_skip_node(node: Node, stage_root: Node) -> bool:
	var cur: Node = node
	while cur != null and cur != stage_root:
		var nm := String(cur.name)
		if nm in SKIP_EXACT:
			return true
		for pat in SKIP_SUBSTRINGS:
			if pat in nm:
				return true
		if cur is Node3D and not (cur as Node3D).visible:
			return true
		cur = cur.get_parent()
	return false


func _node_source(node: Node, stage_root: Node) -> String:
	var parts: Array[String] = []
	var cur: Node = node
	while cur != null and cur != stage_root and parts.size() < 4:
		parts.append(String(cur.name))
		cur = cur.get_parent()
	parts.reverse()
	return "/".join(parts)


func _mesh_world_aabb(mesh: Mesh, xf: Transform3D) -> AABB:
	if mesh == null:
		return AABB()
	var box := mesh.get_aabb()
	var out := AABB()
	var first := true
	for ix in 2:
		for iy in 2:
			for iz in 2:
				var corner := box.position + box.size * Vector3(ix, iy, iz)
				var p := xf * corner
				if first:
					out = AABB(p, Vector3.ZERO)
					first = false
				else:
					out = out.expand(p)
	return out


func _ray_below(space: PhysicsDirectSpaceState3D, terrain, x: float, z: float, bottom_y: float) -> Dictionary:
	var best_y := -INF
	var hit_what := "none"
	if terrain != null:
		var th := float(terrain.height(x, z))
		if th >= 0.0:
			best_y = th
			hit_what = "terrain"
	var from := Vector3(x, bottom_y + 0.35, z)
	var to := Vector3(x, -260.0, z)
	var q := PhysicsRayQueryParameters3D.create(from, to)
	q.collide_with_bodies = true
	q.collide_with_areas = false
	var hit := space.intersect_ray(q)
	if not hit.is_empty():
		var hy: float = (hit["position"] as Vector3).y
		if hy <= bottom_y + 0.35 and hy > best_y:
			best_y = hy
			var col: Node = hit.get("collider")
			hit_what = String(col.name) if col != null else "body"
	return {"y": best_y, "what": hit_what}


func _support_below(space: PhysicsDirectSpaceState3D, terrain, box: AABB) -> Dictionary:
	var cx := box.position.x + box.size.x * 0.5
	var cz := box.position.z + box.size.z * 0.5
	var bottom_y := box.position.y
	var rx := minf(box.size.x * 0.35, 3.0)
	var rz := minf(box.size.z * 0.35, 3.0)
	var pts := [
		Vector2(cx, cz),
		Vector2(cx - rx, cz - rz),
		Vector2(cx + rx, cz - rz),
		Vector2(cx - rx, cz + rz),
		Vector2(cx + rx, cz + rz),
	]
	var best_y := -INF
	var best_what := "none"
	for pt: Vector2 in pts:
		var r := _ray_below(space, terrain, pt.x, pt.y, bottom_y)
		if float(r["y"]) > best_y:
			best_y = float(r["y"])
			best_what = String(r["what"])
	return {"y": best_y, "what": best_what}


func _scan_stage(g, stage: int, stage_root: Node3D) -> Dictionary:
	var space: PhysicsDirectSpaceState3D = root.world_3d.direct_space_state
	var terrain = g.ctx.terrain
	var map = terrain.map_for(stage)
	var park_id := String(map.park.get("id", "stage_%d" % stage)) if "park" in map else "stage_%d" % stage
	var scanned := 0
	var stats := {"floating": 0}
	var by_kind := {}

	var record := func(kind: String, source: String, box: AABB, inst_idx: int, node_path: String) -> void:
		if box.size.length() < 0.05 or box.size.x > 60.0 or box.size.z > 60.0:
			return
		# Skip deep underground/footing geometry.
		if box.position.y + box.size.y < 10.0:
			return
		var sup := _support_below(space, terrain, box)
		var below_y := float(sup["y"])
		var gap := 999.0 if below_y == -INF else (box.position.y - below_y)
		if gap <= _gap_threshold:
			return
		stats["floating"] = int(stats["floating"]) + 1
		if not by_kind.has(kind):
			by_kind[kind] = {"kind": kind, "source": source, "count": 0, "max_gap": 0.0, "samples": []}
		var entry: Dictionary = by_kind[kind]
		entry["count"] = int(entry["count"]) + 1
		if gap > float(entry["max_gap"]):
			entry["max_gap"] = gap
		if (entry["samples"] as Array).size() < 8:
			var center := box.position + box.size * 0.5
			(entry["samples"] as Array).append({
				"pos": [snappedf(center.x, 0.1), snappedf(box.position.y, 0.1), snappedf(center.z, 0.1)],
				"size": [snappedf(box.size.x, 0.1), snappedf(box.size.y, 0.1), snappedf(box.size.z, 0.1)],
				"gap": snappedf(gap, 0.01),
				"below_y": -999.0 if below_y == -INF else snappedf(below_y, 0.1),
				"below_what": String(sup["what"]),
				"path": node_path,
				"idx": inst_idx,
			})

	# Check ValleyDress/LaunchBeacons explicitly even though ValleyDress is skipped for clouds/dikes.
	var valley := stage_root.find_child("ValleyDress", true, false)
	if valley != null:
		for ch in valley.find_children("*", "MultiMeshInstance3D", true, false):
			var nm := String(ch.name)
			if not ("Beacon" in nm or "Lamp" in nm or "Prop" in nm or "Crate" in nm or "Rock" in nm or "Walk" in nm or "House" in nm):
				continue
			var mmi := ch as MultiMeshInstance3D
			if not mmi.visible or mmi.multimesh == null or mmi.multimesh.mesh == null:
				continue
			var pls: Array = mmi.get_meta("placements") if mmi.has_meta("placements") else []
			for i in mmi.multimesh.instance_count:
				var lxf: Transform3D = pls[i] if i < pls.size() else mmi.multimesh.get_instance_transform(i)
				var wxf := mmi.global_transform * lxf
				scanned += 1
				var box := _mesh_world_aabb(mmi.multimesh.mesh, wxf)
				record.call(nm, _node_source(mmi, stage_root), box, i, str(stage_root.get_path_to(mmi)))

	# Check SmashShow hanging veil lamps explicitly (pale discs hanging behind fin_cloths veil).
	var smash_show := stage_root.find_child("Show", true, false)
	if smash_show != null:
		for mi: MeshInstance3D in smash_show.find_children("*", "MeshInstance3D", true, false):
			if not mi.visible or mi.mesh == null:
				continue
			if mi.mesh is SphereMesh:
				scanned += 1
				var box := _mesh_world_aabb(mi.mesh, mi.global_transform)
				record.call("SmashShow/VeilLamp", _node_source(mi, stage_root), box, -1, str(stage_root.get_path_to(mi)))

	var stack: Array[Node] = [stage_root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		for ch in cur.get_children():
			stack.append(ch)
		if _should_skip_node(cur, stage_root):
			continue
		if cur is MeshInstance3D:
			var mi := cur as MeshInstance3D
			if not mi.visible or mi.mesh == null:
				continue
			scanned += 1
			var box := _mesh_world_aabb(mi.mesh, mi.global_transform)
			var parent_nm := String(mi.get_parent().name) if mi.get_parent() != null else ""
			var kind := "%s/%s" % [parent_nm, String(mi.name)]
			if String(mi.name).begins_with("Park_") or parent_nm.begins_with("Park_"):
				kind = parent_nm if parent_nm.begins_with("Park_") else String(mi.name)
			record.call(kind, _node_source(mi, stage_root), box, -1, str(stage_root.get_path_to(mi)))
		elif cur is MultiMeshInstance3D:
			var mmi := cur as MultiMeshInstance3D
			if not mmi.visible or mmi.multimesh == null or mmi.multimesh.mesh == null:
				continue
			var n := mmi.multimesh.instance_count
			var placements: Array = mmi.get_meta("placements") if mmi.has_meta("placements") else []
			var base_xf := mmi.global_transform
			var kind := String(mmi.name)
			var src := _node_source(mmi, stage_root)
			var path_s := str(stage_root.get_path_to(mmi))
			for i in n:
				var local_xf: Transform3D = placements[i] if i < placements.size() else mmi.multimesh.get_instance_transform(i)
				var wxf := base_xf * local_xf
				scanned += 1
				var box := _mesh_world_aabb(mmi.multimesh.mesh, wxf)
				if box.size.length() < 0.05:
					continue
				record.call(kind, src, box, i, path_s)

	var kinds: Array = by_kind.values()
	kinds.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["count"]) * float(a["max_gap"]) > int(b["count"]) * float(b["max_gap"]))
	return {
		"park_id": park_id,
		"scanned_instances": scanned,
		"floating_count": int(stats["floating"]),
		"kinds": kinds,
	}
