extends SceneTree

const Threat := preload("res://src/combat/threat_grammar.gd")
const Telegraph := preload("res://src/combat/telegraph.gd")
const GroundLight := preload("res://src/combat/ground_light.gd")
const Projectile := preload("res://src/combat/projectile.gd")
const Lobber := preload("res://src/combat/lobber.gd")
const SiltBoil := preload("res://src/combat/silt_boil.gd")
const Hazard := preload("res://src/boss/hazard.gd")
const Rules := preload("res://src/boss/boss_rules.gd")
const Arena := preload("res://src/boss/arena.gd")
const Requisition := preload("res://src/boss/requisition.gd")
const Palette := preload("res://src/core/palette.gd")
const T := preload("res://tests/support/t.gd")

# A first-timer can read when a ground hit will land (PF-16, PF-25; wave 36 unit danger). For
# the four hits that landed unread (silt boil, lobber shell, Brindle's slag, Brindle's charge)
# the pending fill is read from the ground light that draws them (combat/ground_light.gd): its
# share of the zone starts at 0, never falls, and reaches 1 on the tick the damage lands, not
# before. The zone's edge is where contains() flips, and a live hit stays full. A live ring and
# lane the mesh painter draws (in the air, or in a crowd) draw exactly as before wave 36; a live
# shell's one-tick fill is new. The shell's fill is centred on its landing and its trace is a
# thin dashed arc onto it, outlines are capped at EDGE_MAX, and a shape narrower than its
# outline draws no reversed or outside fill.
# Every check runs its own function on a broken copy, which must fail.
# --plant-short-fill holds every lit fill 10 % short of its outline.
# --plant-closed-shot-line takes the opening round the ball out of the flight dashes.

const DT := 1.0 / 90.0
const CM := 0.01


class FlatGround:
	func height(_x: float, _z: float) -> float:
		return 0.0


class Ball:
	var at := Vector3(500.0, 1.0, 500.0)

	func ball_position() -> Vector3:
		return at


var _failures := 0
var _world: Node3D
var _ground := FlatGround.new()


func _initialize() -> void:
	_world = Node3D.new()
	root.add_child(_world)


func _process(_delta: float) -> bool:
	_check_rule_controls()
	_check_silt_boil()
	_check_lobber()
	_check_slag()
	_check_charge()
	_check_live()
	_check_caps()
	_check_narrow()
	print("danger_read_grammar_test: %s" % ("PASS" if _failures == 0 else "FAIL (%d)" % _failures))
	_world.free()
	quit(0 if _failures == 0 else 1)
	return true


func _report(label: String, ok: bool, detail: String) -> void:
	if not ok:
		_failures += 1
	print("[%s] %s -> %s" % [label, detail, "PASS" if ok else "FAIL"])


# --- The fill rule ---------------------------------------------------------------------

# Shares of the room inside the outline, one per tick from commit, and the hit tick: 0 at the
# start, never falling, never past the outline, under 1 two ticks before the hit (the owners sum
# their clocks a tick at a time, so the tick before can stand at 0.99999) and 1 on it. A share
# below 0 is a fill that did not grow from the centre.
static func _fill_ok(series: Array, hit: int) -> bool:
	return _why(series, hit) == ""


static func _why(series: Array, hit: int) -> String:
	if hit < 2 or hit >= series.size():
		return "no hit tick (%d of %d)" % [hit, series.size()]
	if absf(series[0]) > 0.001:
		return "starts at %.4f" % series[0]
	for i in range(1, hit + 1):
		if series[i] < 0.0 or series[i] < series[i - 1] - 0.0001:
			return "tick %d: %.5f after %.5f" % [i, series[i], series[i - 1]]
		if series[i] > 1.0001:
			return "tick %d draws under the outline (%.4f)" % [i, series[i]]
	if not series[hit - 2] < 1.0 - 0.0001:
		return "touches the outline early (%.4f two ticks before)" % series[hit - 2]
	return "" if absf(series[hit] - 1.0) <= 0.001 else "%.4f on the hit" % series[hit]


func _check_rule_controls() -> void:
	var good := [0.0, 0.25, 0.5, 0.75, 1.0]
	var frozen := [0.0, 0.5, 0.5, 0.5, 0.5]
	var closing := [0.0, -1.0, -1.0, -1.0, 1.0]
	var early := [0.0, 0.5, 1.0, 1.0, 1.0]
	_report("planted: a frozen fill fails", _fill_ok(good, 4) and not _fill_ok(frozen, 4) and not _fill_ok(closing, 4) and not _fill_ok(early, 4),
		"a rising fill passes; one frozen at 0.5 (%s), one closing from the edge (%s) and one full early (%s) fail"
			% [_why(frozen, 4), _why(closing, 4), _why(early, 4)])


# The outline as the painter drew it (the "edge" marks of marks(d, false)), along the grow axis:
# inner faces lo and hi, outer faces out_lo and out_hi, and a lane's far cap inner face.
static func _outline(d: Dictionary) -> Dictionary:
	var c: Vector3 = d["centre"]
	var lane: bool = d["form"] == "lane"
	var side := Vector3.UP.cross(d.get("dir", Vector3.FORWARD) as Vector3).normalized()
	var mid := (float(d.get("r_in", 0.0)) + float(d.get("r_out", 0.0))) * 0.5
	var o := {"lo": 0.0, "hi": INF, "out_lo": 0.0, "out_hi": 0.0, "cap": INF}
	var band: bool = not lane and float(d["r_in"]) > 0.05
	if band:
		o["lo"] = -INF
		o["out_lo"] = INF
	for m in Threat.marks(d, false):
		if m["role"] != "edge":
			continue
		for v in m["tris"]:
			var flat := Vector3(v.x - c.x, 0.0, v.z - c.z)
			if lane:
				var along := flat.dot(d["dir"])
				var lat := absf(flat.dot(side))
				if along < float(d["length"]) - Threat.RAIL * 2.0 - 0.01:
					o["hi"] = minf(o["hi"], lat)
					o["out_hi"] = maxf(o["out_hi"], lat)
				else:
					# The far cap's inner face: the nearest edge vertex past the rails' run.
					o["cap"] = minf(o["cap"], along)
				continue
			var r := flat.length()
			if band and r < mid:
				o["lo"] = maxf(o["lo"], r)
				o["out_lo"] = minf(o["out_lo"], r)
			else:
				o["hi"] = minf(o["hi"], r)
				o["out_hi"] = maxf(o["out_hi"], r)
	return o


# The share of the zone the ground light has filled.
static func _lit(node: Node3D) -> float:
	var light: GeometryInstance3D = node.light()
	var fill: Vector4 = light.get_instance_shader_parameter("fill")
	if T.plant_active("--plant-short-fill"):
		return fill.x * 0.9
	return fill.x


# A driven telegraph's fill: the stripe_motion mesh must carry the drive tag the shader clips by
# (RADIAL or LANE) and the extent is that mesh's own range cut by the clip set on the instance.
static func _driven_fill(node: Node3D) -> Dictionary:
	var info: Dictionary = node.painter().drawn_layers().get("stripe_motion", {})
	if info.is_empty():
		return {"tag": false}
	var d: Dictionary = node.descriptor()
	var lane: bool = d["form"] == "lane"
	var tags: PackedFloat32Array = info["custom1"]
	if not _tag_ok(tags, _want_tag(d)):
		return {"tag": false}
	var mesh := _extent(d, info["vertices"])
	var clip: Vector4 = info["clip"]
	var out := {"tag": true}
	if lane:
		var hi: float = minf(mesh["hi"], clip.w)
		if hi <= 0.0:
			return out
		out.merge({"lo": 0.0, "hi": hi, "along_lo": maxf(mesh["along_lo"], clip.x), "along_hi": minf(mesh["along_hi"], clip.y)})
		return out
	var lo: float = maxf(mesh["lo"], clip.x)
	var hi2: float = minf(mesh["hi"], clip.y)
	if hi2 <= lo:
		return out
	out.merge({"lo": lo, "hi": hi2})
	return out


static func _want_tag(d: Dictionary) -> float:
	return float(Threat.Drive.LANE if d["form"] == "lane" else Threat.Drive.RADIAL)


# Every vertex of a fill mesh carries the drive the shader clips it by (CUSTOM1.x).
static func _tag_ok(tags: PackedFloat32Array, want: float) -> bool:
	if tags.is_empty():
		return false
	for i in range(0, tags.size(), 4):
		if tags[i] != want:
			return false
	return true


# The range of a vertex list along the grow axis, and along a lane.
static func _extent(d: Dictionary, verts: PackedVector3Array) -> Dictionary:
	var c: Vector3 = d["centre"]
	var lane: bool = d["form"] == "lane"
	var side := Vector3.UP.cross(d.get("dir", Vector3.FORWARD) as Vector3).normalized()
	var e := {"lo": INF, "hi": -INF, "along_lo": INF, "along_hi": -INF}
	for v in verts:
		var flat := Vector3(v.x - c.x, 0.0, v.z - c.z)
		var r := absf(flat.dot(side)) if lane else flat.length()
		e["lo"] = minf(e["lo"], 0.0 if lane else r)
		e["hi"] = maxf(e["hi"], r)
		if lane:
			var along := flat.dot(d["dir"])
			e["along_lo"] = minf(e["along_lo"], along)
			e["along_hi"] = maxf(e["along_hi"], along)
	return e


# The outline's outer faces (a lane's rail centre lines) are where contains() flips, on the ground under the mark. `shift`
# moves the faces tested: the planted control passes 0.3 m, which must fail.
static func _footprint_ok(node: Node3D, o: Dictionary, shift := 0.0) -> bool:
	var d: Dictionary = node.descriptor()
	var c: Vector3 = d["centre"]
	var lane: bool = d["form"] == "lane"
	var axis: Vector3 = Vector3.UP.cross(d["dir"]).normalized() if lane else Vector3.RIGHT
	var along: Vector3 = (d["dir"] as Vector3) * float(d["length"]) * 0.5 if lane else Vector3.ZERO
	var at := func(r: float) -> Vector3: return c + along + axis * r + Vector3.UP * 0.5
	# A lane's rails straddle its edge (_edge_tris): their centre line is the damage edge.
	var hi: float = (o["hi"] + o["out_hi"]) * 0.5 + shift if lane else o["out_hi"] + shift
	var ok: bool = node.contains(at.call(hi - CM)) and not node.contains(at.call(hi + CM))
	if not lane and o["lo"] > 0.0:
		var lo: float = o["out_lo"] + shift
		ok = ok and node.contains(at.call(lo + CM)) and not node.contains(at.call(lo - CM))
	return ok


# Reports one hit: the rule on the lit series, a series stopping short of the edge as its planted
# control, and the footprint with its planted shift.
func _report_hit(label: String, node: Node3D, o: Dictionary, series: Array, hit: int) -> void:
	_report(label + " fill meets the outline on the hit tick", _fill_ok(series, hit),
		"%s; %d ticks, %.3f two ticks before, %.3f on the hit"
			% [_why(series, hit) if _why(series, hit) != "" else "rule holds", series.size(),
				series[hit - 2] if hit >= 2 else -9.0, series[hit] if hit >= 0 else -9.0])
	var short := series.map(func(share: float) -> float: return share * 0.95)
	_report("planted: " + label + " stopping short of the edge fails", not _fill_ok(short, hit), _why(short, hit))
	_report(label + " outline is the damage footprint", _footprint_ok(node, o) and not _footprint_ok(node, o, 0.3),
		"contains() flips at the outer face %.2f m; the planted face 0.3 m out does not" % o["out_hi"])


func _check_silt_boil() -> void:
	var ring: Node3D = Telegraph.ring(_world, _ground, Threat.Type.INSTANT, Vector3(0.0, 0.0, 0.0), SiltBoil.RADIUS)
	var o := _outline(ring.descriptor())
	var series := [_lit(ring)]
	var age := 0.0
	var hit := -1
	# silt_boil.gd: _ring_age += delta; set_progress(_ring_age / WARN); erupt once _ring_age >= WARN.
	while hit < 0 and series.size() < 1000:
		age += DT
		ring.set_progress(age / SiltBoil.WARN)
		series.append(_lit(ring))
		if age >= SiltBoil.WARN:
			hit = series.size() - 1
	_report_hit("silt boil", ring, o, series, hit)
	ring.free()


func _check_lobber() -> void:
	var ball := Ball.new()
	var shell: Node3D = Projectile.new()
	_world.add_child(shell)
	shell.setup(ball, _ground, _world, Callable(), Vector3(18.0, 3.0, 60.0), Vector3(0.0, 0.0, 60.0), Lobber.FLIGHT)
	var ring: Node3D = shell.ring
	var landed := [false]
	shell.exploded.connect(func(_at: Vector3, _r: float, _hit: bool): landed[0] = true)
	var o := _outline(ring.descriptor())
	var series := [_lit(ring)]
	var hit := -1
	var points := PackedVector3Array()
	var tris := PackedVector3Array()
	for m in Threat.driven_marks(ring.descriptor()):
		if m["role"] == "trace":
			points = m["points"]
			tris = m["tris"]
	while hit < 0 and series.size() < 1000:
		shell._physics_process(DT)
		series.append(_lit(ring))
		if landed[0]:
			hit = series.size() - 1
	_report_hit("lobber shell", ring, o, series, hit)
	_report("lobber shell fill centred on the landing", _centred(ring, ring.center) and not _centred(ring, ring.center + Vector3(1.0, 0.0, 0.0)),
		"the light's zone stands on the landing %s; checked against a landing 1 m off, it does not" % [ring.center])
	var end_gap := points[points.size() - 1].distance_to(ring.center) if not points.is_empty() else INF
	_report("lobber trace is a dashed arc onto the landing", _thin(tris) and end_gap <= 0.5 and points.size() >= 6,
		"%d dashes, thin ribbons %s, the last dash ends %.2f m from the landing centre" % [points.size(), _thin(tris), end_gap])
	_report("lobber trace opens round the ball, behind it too", _opens_round_the_ball(ring),
		"its dashes are flight dots, and the paint drops a flight dot inside the ball's outline")
	var square := PackedVector3Array()
	var s := Threat.DOT_SIZE
	square.append_array([Vector3(-s, -s, 0.0), Vector3(s, -s, 0.0), Vector3(s, s, 0.0), Vector3(-s, -s, 0.0), Vector3(s, s, 0.0), Vector3(-s, s, 0.0)])
	_report("planted: a square billboard fails", not _thin(square), "one DOT_SIZE square, the old trace's piece")
	ring.free()
	if is_instance_valid(shell):
		shell.free()


# A light's zone is centred on `landing`, within a centimetre.
static func _centred(node: Node3D, landing: Vector3) -> bool:
	var origin: Vector4 = node.light().get_instance_shader_parameter("origin")
	return Vector2(origin.x, origin.z).distance_to(Vector2(landing.x, landing.z)) <= CM


# Every quad (two triangles) in the trace is a thin ribbon: its long side at least three times
# its short side. An empty trace fails.
static func _thin(tris: PackedVector3Array) -> bool:
	if tris.is_empty():
		return false
	for q in range(0, tris.size() - 5, 6):
		var a := tris[q].distance_to(tris[q + 1])
		var b := tris[q + 1].distance_to(tris[q + 2])
		if maxf(a, b) < 3.0 * minf(a, b):
			return false
	return true


func _hazard_run(label: String, h: Node3D) -> void:
	var o := _outline(h.descriptor())
	var series := [_lit(h)]
	var hit := -1
	while hit < 0 and series.size() < 2000:
		h.step(DT)
		series.append(_lit(h))
		if h.is_live():
			hit = series.size() - 1
	if int(h.descriptor()["type"]) == Threat.Type.LANE and hit > 0:
		# A LANE turns to its live band (_check_live_band) on the hit tick, so its
		# pending fill is measured up to the tick before, where the warning stands at 0.99999.
		hit -= 1
		series.resize(hit + 1)
	_report_hit(label, h, o, series, hit)


func _check_slag() -> void:
	var h: Node3D = Hazard.new()
	h.commit_annulus("slag_ring_a", Threat.Type.INSTANT, Vector3(0.0, 0.0, 200.0), Arena.RING_A, Rules.SLAG_REACH,
		Rules.SLAG_WARN, Rules.SLAG_LIVE)
	h.color = Palette.BRASS
	_world.add_child(h)
	_hazard_run("Brindle slag", h)
	h.free()


func _check_charge() -> void:
	var h: Node3D = Hazard.new()
	var half := Requisition.HULL.z * 0.5
	h.commit_lane("charge", Threat.Type.LANE, Vector3(0.0, 0.0, 300.0), Vector3(1.0, 0.0, 0.3), half, 40.0 + half,
		Requisition.HULL.x * 0.5 + 1.0, Requisition.HULL.y + 0.5, Rules.CHARGE_WARN, 40.0 / Rules.CHARGE_SPEED + 0.2)
	h.color = Palette.BRASS
	_world.add_child(h)
	_hazard_run("Brindle charge", h)
	h.free()


# --- A live hit draws as before wave 36 ------------------------------------------------

# The live look of a mark as its painter holds it: the stripe_motion layer's stencil class,
# render priority and alpha scale, and the solid fill's tint.
static func _live_look(node: Node3D) -> Dictionary:
	var layers: Dictionary = node.painter().drawn_layers()
	var look := {"stencil": -1, "priority": -1, "scale": 1.0, "tint": Color(0, 0, 0, 0)}
	if layers.has("stripe_motion"):
		var motion: Dictionary = layers["stripe_motion"]
		look["stencil"] = int(motion["stencil"])
		look["priority"] = int(motion["priority"])
		look["scale"] = float(motion["alpha_scale"])
	if layers.has("fill"):
		look["tint"] = layers["fill"]["tint"]
	return look


# The base 501b2821a live look, per kind: a live ring stays in the "fill" class (1) at PRIORITY
# under the scorch tint, and a live lane moves to "live" (16) at LIVE_PRIORITY with the
# LIVE_ALPHA / RUN_ALPHA scale. A live shell had no fill on base; its fill (new in wave 36)
# lives one tick (projectile.gd frees the shell on its landing tick) in the "fill" class at PRIORITY.
static func _live_ok(kind: String, look: Dictionary) -> bool:
	var scorch := Color(Palette.HAZARD.lerp(Palette.CHARCOAL, 0.4), 0.8)
	match kind:
		"ring":
			return look["stencil"] == 1 and look["priority"] == 40 and look["tint"].is_equal_approx(scorch)
		"shell":
			return look["stencil"] == 1 and look["priority"] == 40
		"lane":
			return look["stencil"] == 16 and look["priority"] == 41 and is_equal_approx(look["scale"], 0.8 / 0.35)
	return false


func _check_live() -> void:
	# The base live look is the haze look's; the soft looks lighten a live lane (telegraph_clear_look_test).
	var was := Threat.look()
	Threat.set_look("haze")
	# The painter's live look, on marks it still draws; the boss's slag and charge keep the light.
	GroundLight.floor_light = false
	var ring: Node3D = Telegraph.ring(_world, _ground, Threat.Type.INSTANT, Vector3(0.0, 0.0, -100.0), 4.5)
	var lane: Node3D = Telegraph.lane(_world, _ground, Threat.Type.LANE, Vector3(20.0, 0.0, -100.0), Vector3.FORWARD, 11.0, 3.0)
	var shell: Node3D = Telegraph.ring(_world, _ground, Threat.Type.PROJECTILE, Vector3(40.0, 0.0, -100.0), 3.6)
	shell.set_flight(Vector3(52.0, 2.0, -100.0), Threat.lob_bump(26.0, 1.9))
	for node in [ring, lane, shell]:
		node.set_progress(1.0)
	var slag: Node3D = Hazard.new()
	slag.commit_annulus("slag_ring_b", Threat.Type.INSTANT, Vector3(60.0, 0.0, -100.0), Arena.RING_A, Rules.SLAG_REACH, 1.0, 6.0)
	slag.color = Palette.BRASS
	_world.add_child(slag)
	slag.step(1.01)
	var looks := {"ring": _live_look(ring), "lane": _live_look(lane)}
	var ok: bool = Threat.haze() and is_equal_approx(Threat.LIVE_ALPHA, 0.8) and is_equal_approx(Threat.LIVE_SCORCH_ALPHA, 0.8) \
		and is_equal_approx(Threat.AIR_LIVE_ALPHA, 0.61) and slag.is_live()
	for kind in looks:
		ok = ok and _live_ok(kind, looks[kind])
	ok = ok and _lit(slag) == 1.0 and slag.light().visible
	_report("a live ring and lane draw as base, and a live slag stays lit full", ok, "haze %s, LIVE %.2f, scorch %.2f, air %.2f; %s" % [Threat.haze(), Threat.LIVE_ALPHA,
		Threat.LIVE_SCORCH_ALPHA, Threat.AIR_LIVE_ALPHA, looks])
	Threat.set_look(was)
	var shell_look := _live_look(shell)
	_report("a live shell's fill, one tick, new in wave 36", _live_ok("shell", shell_look) and not _live_ok("shell", looks["lane"]),
		"%s; a fill in the live lane's class fails the same check" % [shell_look])
	_check_live_band()
	# The reverted bug: a live ring whose drive moved it into the "live" class.
	var bad: Node3D = Telegraph.ring(_world, _ground, Threat.Type.INSTANT, Vector3(80.0, 0.0, -100.0), 4.5)
	bad.set_progress(1.0)
	var entry: Dictionary = Threat.drive(bad.descriptor())["stripe_motion"].duplicate()
	entry["live"] = true
	bad.painter().drive({"stripe_motion": entry})
	var bad_look := _live_look(bad)
	_report("planted: a live ring in the live class fails", not _live_ok("ring", bad_look), "%s" % [bad_look])
	GroundLight.floor_light = true
	for node in [ring, lane, shell, slag, bad]:
		node.free()


# A live lane's band, as base drew it: LIVE_LANE (0.9) of its half width, from its back end to
# its full length. `fill` is the drawn extent (_driven_fill or _hazard_fill).
static func _live_band_ok(d: Dictionary, fill: Dictionary) -> bool:
	if not fill.has("hi"):
		return false
	return absf(fill["hi"] - float(d["half_width"]) * 0.9) <= CM and absf(fill["along_hi"] - float(d["length"])) <= CM \
		and absf(fill["along_lo"] + float(d["back"])) <= CM


# On lanes as wide as Brindle's charge (5.5 m half width): a driven pack lane and the charge
# hazard itself, live. The planted control is round 2's band, to the rails' inner face and the
# cap's, which must fail the same check.
func _check_live_band() -> void:
	var half := Requisition.HULL.x * 0.5 + 1.0
	var lane: Node3D = Telegraph.lane(_world, _ground, Threat.Type.LANE, Vector3(100.0, 0.0, -100.0), Vector3.FORWARD, 40.0, half * 2.0)
	lane.set_progress(1.0)
	var lane_fill := _driven_fill(lane)
	var h: Node3D = Hazard.new()
	h.commit_lane("charge", Threat.Type.LANE, Vector3(140.0, 0.0, -100.0), Vector3(1.0, 0.0, 0.3), 7.0, 47.0, half, 5.5, 1.0, 2.0)
	h.color = Palette.BRASS
	_world.add_child(h)
	h.step(1.01)
	var extent: Vector4 = h.light().get_instance_shader_parameter("extent")
	var d: Dictionary = h.descriptor()
	var round_two := {"hi": half - Threat.RAIL, "along_lo": -float(d["back"]), "along_hi": float(d["length"]) - Threat.CAP}
	_report("a live lane's band runs as base, and the charge is lit full to its edges", lane_fill.get("tag", false)
			and _live_band_ok(lane.descriptor(), lane_fill) and not _live_band_ok(lane.descriptor(), round_two)
			and h.is_live() and _lit(h) == 1.0 and is_equal_approx(extent.y, float(d["length"])) and is_equal_approx(extent.z, half),
		"pack lane %s against %.2f m either side and the full length; charge lit %.2f over %s; round 2's band %s fails"
			% [lane_fill, half * 0.9, _lit(h), extent, round_two])
	lane.free()
	h.free()


# --- Caps -------------------------------------------------------------------------------

static func _edge_ok(width: float) -> bool:
	return width <= Threat.EDGE_MAX + 0.0001


func _check_caps() -> void:
	var wide := Threat.edge_width({"r_out": 30.0})
	_report("outline width capped", _edge_ok(wide) and not _edge_ok(30.0 * Threat.EDGE_PER_METRE),
		"a 30 m ring's edge %.2f m (cap %.2f); the uncapped %.2f m fails" % [wide, Threat.EDGE_MAX, 30.0 * Threat.EDGE_PER_METRE])


# --- Shapes narrower than their outline ----------------------------------------------------

# A span is ordered and not negative.
static func _span_sane(span: Vector2) -> bool:
	return span.x >= 0.0 and span.y >= span.x


# Every fill and run vertex lies inside the footprint contains() tests.
static func _inside(d: Dictionary, all: Array) -> bool:
	var c: Vector3 = d["centre"]
	var lane: bool = d["form"] == "lane"
	var side := Vector3.UP.cross(d.get("dir", Vector3.FORWARD) as Vector3).normalized()
	for m in all:
		if not m["role"] in ["fill", "run"]:
			continue
		for v in m["tris"]:
			var flat := Vector3(v.x - c.x, 0.0, v.z - c.z)
			if lane:
				var along := flat.dot(d["dir"])
				if absf(flat.dot(side)) > float(d["half_width"]) + 0.001 or along < -float(d["back"]) - 0.001 or along > float(d["length"]) + 0.001:
					return false
			elif flat.length() > float(d["r_out"]) + 0.001:
				return false
	return true


func _check_narrow() -> void:
	var nodes := [
		Telegraph.lane(_world, _ground, Threat.Type.LANE, Vector3(0.0, 0.0, -400.0), Vector3.FORWARD, 12.0, 0.4),
		Telegraph.lane(_world, _ground, Threat.Type.INSTANT, Vector3(10.0, 0.0, -400.0), Vector3.FORWARD, 12.0, 0.4),
		Telegraph.ring(_world, _ground, Threat.Type.INSTANT, Vector3(20.0, 0.0, -400.0), 0.3),
	]
	var ok := true
	var rows: Array = []
	for node in nodes:
		for progress in [0.0, 0.5, 1.0]:
			node.set_progress(progress)
			var d: Dictionary = node.descriptor()
			var span := Threat.fill_span(d)
			var good: bool = _span_sane(span) and _span_sane(Threat.fill_room(d)) and _inside(d, Threat.marks(d, true))
			ok = ok and good
			if progress == 1.0:
				rows.append("%s %s span %s" % [Threat.kind(node.type), d["form"], span])
	var d0: Dictionary = nodes[2].descriptor()
	var outside := [{"role": "fill", "tris": PackedVector3Array([d0["centre"] + Vector3(0.8, 0.0, 0.0)])}]
	_report("a 0.4 m lane and a 0.3 m ring draw no reversed or outside fill", ok and not _span_sane(Vector2(0.0, -0.05)) and not _inside(d0, outside),
		"%s; a reversed span and a vertex 0.8 m out fail the same checks" % ", ".join(rows))
	for node in nodes:
		node.free()


# Headless tests compile no shader, so this reads the two halves: the trace says it is flight dots, and the paint
# opens flight dots round the ball.
func _opens_round_the_ball(ring: Node3D) -> bool:
	var traces := Threat.driven_marks(ring.descriptor()).filter(func(mark): return String(mark["role"]).begins_with("trace"))
	var code: String = (load("res://assets/shaders/telegraph_mark.gdshaderinc") as ShaderInclude).code
	if T.plant_active("--plant-closed-shot-line"):
		code = code.replace("above = off_the_ball(VERTEX, VIEW_MATRIX);", "")
	return traces.size() == 2 and traces.all(func(mark): return int(mark["c1"].x) == Threat.Drive.DOTS) \
		and "if (drive == 3) {\n\t\tabove = off_the_ball(VERTEX, VIEW_MATRIX);" in code and "lens_fade * above;" in code
