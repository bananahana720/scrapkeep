extends SceneTree

const HeroAssets := preload("res://src/presentation/hero_assets.gd")
const CarrierBank := preload("res://src/presentation/carrier_bank.gd")
const Cosmetics := preload("res://src/core/cosmetics.gd")
const T := preload("res://tests/support/t.gd")

const PILOTS := ["pylon_engineer", "runner_gunner", "demolitions_caster", "tarn", "tally", "remembered_cannon"]
const CLASSES := [1, 2, 3, 4, 5]
const DT := 1.0 / 60.0
const FRAMES := 40
const SLACK := 0.002
const YAWS := 16
const REFINE_FROM := 0.95
const YAW_SPAN := 11.25
const YAW_STEP := 2.25
const AIM_SPAN := 45.0
const AIM_STEP := 7.5
const VARIANTS := ["shell_sable_felt", "shell_rivet_calibrated", "shell_kest_roost", "shell_tarn_redjaw_teeth",
	"shell_tally_abacus", "shell_cannon_choir"]
const TOL := 0.003
const POD_YAW := 0.7
const AIMS := [0.0, PI * 0.5, PI, -PI * 0.5]
const LIST_FROM := 0.9
const GAP := 20.0
const WALLS := {
	"vertical wall": Vector3(1.0, 0.0, 0.0),
	"wall 30 degrees off vertical": Vector3(0.8660254, 0.5, 0.0),
}

const KNOWN_BAKED := {
}

var _t := T.new("baked_bracket_reach_test")
var _over := 0
var _cleared := 0
var _seen := {}
var _cache := {}
var _refined := {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for pilot in PILOTS:
		_shell(pilot, pilot, "", CLASSES)
	for variant in VARIANTS:
		var row: Dictionary = Cosmetics.row(variant)
		_shell(variant, String(row.get("pilot", "")), variant, [1])
	for key in KNOWN_BAKED:
		if not _seen.has(key):
			_cleared += 1
			_t.check("%s: cleared" % key, false, "CLEARED (listed %.4f m), now inside the limit: delete its KNOWN_BAKED row" % KNOWN_BAKED[key])
	print("baked_bracket_reach_test: %d node/class rows past %.3f m, %d allowlist rows cleared" % [_over, CarrierBank.LIMIT + SLACK, _cleared])
	quit(_t.verdict())


func _shell(label: String, pilot: String, variant: String, classes: Array) -> void:
	_cache.clear()
	_refined.clear()
	var hook := HeroAssets.new()
	var map: Dictionary = Cosmetics.asset_paths() if variant != "" else {}
	for p in PILOTS:
		map[p] = HeroAssets.SHELLS[p]
	hook.shell_assets = map
	root.add_child(hook)
	var ball := Node3D.new()
	root.add_child(ball)
	var rec: Dictionary = hook.fit_shell_into(ball, pilot, variant, 1, {})
	if not _t.check("%s fits" % label, not rec.is_empty() and (variant == "" or (ResourceLoader.exists(String(map.get(variant, ""))) and rec.variant == variant)), "pilot %s variant '%s'" % [pilot, variant]):
		ball.free()
		hook.free()
		return
	var pod: Node3D = rec.pod
	pod.rotation.y = POD_YAW
	var b := pod.global_basis
	var rigid := absf(b.x.length() - 1.0) < 1e-4 and absf(b.y.length() - 1.0) < 1e-4 and absf(b.z.length() - 1.0) < 1e-4 \
		and absf(b.x.dot(b.y)) < 1e-4 and absf(b.y.dot(b.z)) < 1e-4 and absf(b.x.dot(b.z)) < 1e-4 and b.determinant() > 0.0
	_t.check("%s pod is rigid at the ball centre" % label, pod.global_position.distance_to(ball.global_position) < 1e-4 and rigid,
		"origin %.6f m off, basis %s" % [pod.global_position.distance_to(ball.global_position), "orthonormal" if rigid else "NOT rigid"])
	for cls in classes:
		hook.set_heft_class(rec, cls, false)
		_measure(hook, pod, label, cls)
	ball.free()
	hook.free()


static func _banked(pod: Node3D, node: Node) -> bool:
	var at := node
	while at != null and at != pod:
		if at.name == "WeaponRing" or at.name == "CarrierBank" or (at.name == "Fairlead" and at.get_parent() == pod):
			return true
		at = at.get_parent()
	return false

func _pose(hook, pod: Node3D, recs: Array, label: String, yaw: float, aim: float, skip_baked: bool) -> void:
	var normal: Vector3 = WALLS[label]
	pod.rotation.y = deg_to_rad(yaw)
	_hold(hook, pod, normal, deg_to_rad(aim))
	var bank := HeroAssets.carrier_bank(pod).get_rotation_quaternion().get_angle()
	var to_pod := pod.global_transform.affine_inverse()
	var centre := pod.global_position
	for r in recs:
		var banked: bool = r["banked"]
		if not banked and skip_baked:
			continue
		var xf: Transform3D = (r["node"] as Node3D).global_transform
		var verts: PackedVector3Array = r["verts"]
		var top := -INF
		for i in verts.size():
			var w := xf * verts[i]
			var reach := (w - centre).dot(-normal)
			var p := to_pod * w
			if not banked:
				reach = _worst_yaw(p, normal)
				if (w - centre).dot(-normal) > reach + 0.0005:
					r["sane"] = false
			top = maxf(top, reach)
			if reach > (r["best"] as Array)[i]:
				(r["best"] as Array)[i] = reach
				(r["ang"] as Array)[i] = rad_to_deg(atan2(p.x, -p.z))
				(r["y"] as Array)[i] = p.y
				(r["rad"] as Array)[i] = Vector2(p.x, p.z).length()
		var wtop: Dictionary = r["wtop"]
		if banked and top > float((wtop.get(label, [-INF]))[0]):
			wtop[label] = [top, yaw, aim]
		if top > r["max"]:
			r["max"] = top
			r["yaw"] = fposmod(yaw, 360.0)
			r["aim"] = aim
			r["bank"] = rad_to_deg(bank)
			r["wall"] = label


func _refine(hook, pod: Node3D, recs: Array, pilot: String, cls: int) -> void:
	var centres := {}
	var watch: Array = []
	for r in recs:
		if r["banked"] and r["coarse"] >= REFINE_FROM:
			watch.append(r)
			for label in r["wtop"]:
				var w: Array = r["wtop"][label]
				if w[0] >= REFINE_FROM:
					centres["%s|%.3f|%.3f" % [label, w[1], w[2]]] = [label, w[1], w[2]]
	for key in centres:
		var c: Array = centres[key]
		for k in range(-roundi(YAW_SPAN / YAW_STEP), roundi(YAW_SPAN / YAW_STEP) + 1):
			for j in range(-roundi(AIM_SPAN / AIM_STEP), roundi(AIM_SPAN / AIM_STEP) + 1):
				if k != 0 or j != 0:
					_pose(hook, pod, watch, c[0], c[1] + k * YAW_STEP, c[2] + j * AIM_STEP, false)
	for r in watch:
		r["refined"] = true
		print("  refined %s class %d %-36s coarse %.4f -> %.4f m, now at yaw %.1f aim %.1f bank %.1f (%s)" % [pilot, cls, r["path"], r["coarse"], r["max"], r["yaw"], r["aim"], r["bank"], r["wall"]])


func _hold(hook, pod: Node3D, normal: Vector3, aim_yaw: float) -> void:
	var aim := Vector3(-sin(aim_yaw), 0.0, -cos(aim_yaw))
	pod.set_meta("bank_normal", normal)
	for i in FRAMES:
		hook.steer_weapon_ring(pod, aim, DT)
	for i in 2:
		HeroAssets.update_carrier_bank(pod, normal, DT)


func _measure(hook, pod: Node3D, pilot: String, cls: int) -> void:
	var recs: Array = []
	var nodes: Array = [pod]
	nodes.append_array(pod.find_children("*", "MeshInstance3D", true, false))
	for node in nodes:
		var mi := node as MeshInstance3D
		if mi == null:
			continue
		if mi.mesh == null or not mi.is_visible_in_tree() or mi.layers == 0:
			continue
		var verts := PackedVector3Array()
		if _cache.has(mi.mesh):
			verts = _cache[mi.mesh]
		else:
			for s in mi.mesh.get_surface_count():
				verts.append_array(mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX])
			_cache[mi.mesh] = verts
		var n := verts.size()
		var r := {"node": mi, "path": "(pod)" if mi == pod else String(pod.get_path_to(mi)), "mesh": mi.mesh.resource_name, "verts": verts,
			"banked": _banked(pod, mi), "max": -INF, "yaw": 0.0, "aim": 0.0, "bank": 0.0, "wtop": {}, "coarse": -INF, "wall": "", "sane": true,
			"best": [], "ang": [], "y": [], "rad": []}
		for arr in ["best", "ang", "y", "rad"]:
			(r[arr] as Array).resize(n)
		(r["best"] as Array).fill(-INF)
		recs.append(r)
	for label in WALLS:
		for yi in range(YAWS):
			for aim_yaw in AIMS:
				var skip_baked: bool = yi > 0 or aim_yaw != AIMS[0]
				_pose(hook, pod, recs, label, rad_to_deg(TAU * yi / YAWS), rad_to_deg(aim_yaw), skip_baked)
	var signature := ""
	for r in recs:
		if r["banked"]:
			signature += String(r["path"]) + ";"
	for r in recs:
		r["coarse"] = r["max"]
	if not _refined.has(signature):
		_refined[signature] = true
		_refine(hook, pod, recs, pilot, cls)
	print("--- %s, heft class %d: %d visible meshes (banked nodes posed on each wall at 16 pod yaws, baked nodes worst over any pod yaw)" % [pilot, cls, recs.size()])
	var quiet := 0
	var worst_quiet := 0.0
	for r in recs:
		var peak: float = r["max"]
		if not r["sane"]:
			_t.check("%s class %d %s: posed reach inside the closed form" % [pilot, cls, r["path"]], false, "a posed vertex reaches past the worst-yaw bound")
		if peak < LIST_FROM and peak <= CarrierBank.LIMIT + SLACK:
			quiet += 1
			worst_quiet = maxf(worst_quiet, peak)
			continue
		print("  %-64s %-24s %s max %.4f m%s%s" % [r["path"], r["mesh"], "banked" if r["banked"] else "baked ", peak,
			("  at pod yaw %.1f deg, aim %.1f deg, bank %.1f deg, %s" % [r["yaw"], r["aim"], r["bank"], r["wall"]]) if r["banked"] else "",
			"  OVER" if peak > CarrierBank.LIMIT + SLACK else ""])
		if peak > CarrierBank.LIMIT + SLACK:
			_over += 1
			for c in _clusters(r):
				print("      cluster at %+6.1f deg yaw: %d verts, max %.4f m, height %.3f to %.3f, radius up to %.3f" % [c["at"], c["n"], c["max"], c["lo"], c["hi"], c["rad"]])
			_verdict(pilot, cls, r["path"], peak)
	print("  %d quieter meshes, worst %.4f m" % [quiet, worst_quiet])
	for r in recs:
		if r["banked"]:
			_t.check("%s class %d %s: banked part inside the limit" % [pilot, cls, r["path"]], r["max"] <= CarrierBank.LIMIT + SLACK,
				"reach %.4f m" % r["max"])


func _verdict(pilot: String, cls: int, path: String, peak: float) -> void:
	var key := "%s|%d|%s" % [pilot, cls, path]
	_seen[key] = true
	print("      KNOWN_BAKED row: \"%s\": %.4f," % [key, peak])
	if not KNOWN_BAKED.has(key):
		_t.check("%s class %d %s: not past the limit" % [pilot, cls, path], false, "NEW: reaches %.4f m (limit %.2f), not in KNOWN_BAKED" % [peak, CarrierBank.LIMIT])
	else:
		var known := float(KNOWN_BAKED[key])
		_t.check("%s class %d %s: no worse than the known reach" % [pilot, cls, path], peak <= known + TOL,
			"reach %.4f m, known %.4f m" % [peak, known])
		_t.check("%s class %d %s: not improved" % [pilot, cls, path], peak >= known - TOL,
			"reach %.4f m, listed %.4f m; improved: lower its KNOWN_BAKED value to %.4f" % [peak, known, peak])


static func _worst_yaw(p: Vector3, normal: Vector3) -> float:
	return Vector2(normal.x, normal.z).length() * Vector2(p.x, p.z).length() - normal.y * p.y


static func _clusters(r: Dictionary) -> Array:
	var best: Array = r["best"]
	var ang: Array = r["ang"]
	var pts: Array = []
	for i in best.size():
		if best[i] > CarrierBank.LIMIT + SLACK:
			pts.append([ang[i], i])
	pts.sort_custom(func(a, b): return a[0] < b[0])
	var groups: Array = []
	for p in pts:
		if groups.is_empty() or p[0] - groups[-1][-1][0] > GAP:
			groups.append([p])
		else:
			groups[-1].append(p)
	if groups.size() > 1 and groups[0][0][0] + 360.0 - groups[-1][-1][0] <= GAP:
		var last: Array = groups.pop_back()
		last.append_array(groups[0])
		groups[0] = last
	var out: Array = []
	for g in groups:
		var sx := 0.0
		var sy := 0.0
		var top := -INF
		var lo := INF
		var hi := -INF
		var rad := 0.0
		for p in g:
			sx += cos(deg_to_rad(p[0]))
			sy += sin(deg_to_rad(p[0]))
			top = maxf(top, best[p[1]])
			lo = minf(lo, (r["y"] as Array)[p[1]])
			hi = maxf(hi, (r["y"] as Array)[p[1]])
			rad = maxf(rad, (r["rad"] as Array)[p[1]])
		out.append({"at": rad_to_deg(atan2(sy, sx)), "n": g.size(), "max": top, "lo": lo, "hi": hi, "rad": rad})
	return out
