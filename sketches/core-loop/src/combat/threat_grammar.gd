extends RefCounted

const Palette := preload("res://src/core/palette.gd")
const EventKinds := preload("res://src/core/event_kinds.gd")
const Density := preload("res://src/presentation/density.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const EnemyMotion := preload("res://src/presentation/enemy_motion.gd")
const TelegraphRecord := preload("res://src/combat/telegraph_record.gd")
const GroundMark := preload("res://src/combat/ground_mark.gd")
const BatchPool := preload("res://src/combat/threat_batch_pool.gd")

enum Type { INSTANT, WAVE, PROJECTILE, LANE }

const UNSET := -1
const KINDS := ["threat_instant", "threat_wave", "threat_projectile", "threat_lane"]
const GROUP := "threat"

const PRIORITY := 40
const LIVE_PRIORITY := PRIORITY + 1
const LINE_UNDER_PRIORITY := PRIORITY - 1
const LINE_PRIORITY := PRIORITY + 2
const SEGMENTS := 48
const AREA_ALPHA := 0.1
const HOSTILE_AREA_ALPHA := 0.13
const EDGE_ALPHA := 0.95
const OUTLINE_ALPHA := 0.5
const FILL_ALPHA := 0.35
const SWEPT_ALPHA := 0.11
const RUN_ALPHA := 0.35
const LIVE_ALPHA := 0.8
const FLASH_ALPHA := 0.9
const FLASH_SECONDS := 0.22
const CRACK_SECONDS := 0.5
const CRACK_SORT := -1000.0
const CRACK_HOLD := 0.2
const CRACK_ALPHA := 0.95
const CRACK_HALF := 0.07
const CRACK_RING_HALF := 0.06
const CRACK_STEP := 2.2
const CRACK_MIN := 6
const CRACK_MAX := 28
const CRACK_LENGTH := 0.18
const CRACK_SHORT := 0.5
const CRACK_LONG := 1.2
const CRACK_JAG := 0.3
const CRACK_RING_JAG := 0.12
const SPLIT_STEP := 0.75
const SPLIT_JAG := 0.42
const SPLIT_HALF := 0.13
const SPLIT_EDGE := 0.03
const DUST_SECONDS := 0.35
const DUST_ALPHA := 0.75
const DUST_SIZE := 0.45
const DUST_KICK := 1.1
const DUST_SWELL := 0.8
const DUST_TONE := Color(0.902, 0.871, 0.792)
const EDGE_MIN := 0.13
const EDGE_PER_METRE := 0.014
const EDGE_MAX := 0.22
const TRACE_DASH := 0.7
const TRACE_HALF := 0.07
const RAIL := 0.25
const AIM_STEP := 2.5
const CAP := RAIL * 2.0
const DASH_HALF := RAIL * 1.4
const SHELL_EDGE := 0.6
const LIVE_LANE := 0.9
const UNDERLAY := 0.35
const HOSTILE_UNDERLAY := 0.12
const FINE_EDGE := 0.15
const FINE_UNDERLAY := 0.045
const FINE_RAIL_HALF := 0.026
const FINE_TOOTH := 0.32
const FINE_RANGE := 55.0
const UNDERLAY_ALPHA := 1.0
const TOOTH_STEP := 2.6
const TOOTH_MIN := 8
const TOOTH_MAX := 28
const TOOTH_DEPTH_MIN := 0.48
const TOOTH_DEPTH_MAX := 0.95
const TOOTH_HALF_RATIO := 0.52
const DEFAULT_PROTO := "A"
static var visual_proto := DEFAULT_PROTO
const WAVE_EDGE := 1.0
const DASH := 2.2
const OWN_DASH := 1.0
const HOSTILE_WAVE_DASH := 3.8
const CHEVRON_HALF := 1.6
const CHEVRON_DEPTH := 1.3
const CHEVRON_LINE := 0.2
const RADIAL_CHEVRONS := 8
const SWEEP_CHEVRONS := [0.3, 0.6, 0.9]
const PULL_CHEVRONS := [0.3, 0.55, 0.8]
const BAND_ALPHA := 0.06
const BAND_TOP := 0.12
const BRACKET_OPEN := 1.6
const DOT_SPACING := 1.6
const DOT_SIZE := 0.22
const TRACE_ALPHA := 0.85
const LANE_STEP := 2.0
const STRIPE_PITCH := 0.5
const POST_SPACING := 4.0
const POST_HALF := 0.06
const POST_ALPHA := 0.15
const SPIKE_HALF := 0.22
const SPIKE_ALPHA := 0.45
const SHELL_AREA_ALPHA := 0.24
const LENS_CLEAR := 1.0
const LENS_FULL := 3.0
const RAIL_ALPHA := 0.7
const OWNER_STEP := PI / 6.0
const OWNER_SPACING := 4.0

const HAZE_FILL := 1.15
const LIVE_SCORCH := 0.4
const LIVE_SCORCH_ALPHA := 0.8
const AIR_LIVE_ALPHA := 0.61
const LIVE_PULSE_SECONDS := 1.6
const LIVE_PULSE_MIX := 0.35
const TELEGRAPH_FLAG := "telegraph"
const LOOKS := ["classic", "haze", "clear", "edges", "tape", "lamp"]
# Red light thrown on the floor: one hard line, bars that fill up to the hit, nothing standing up from it.
# Handed to the shader in place of an inner lane edge: draw the bars as arrowheads.
const ARROW_BARS := -2.0
const LAMP_RAIL := 0.11
const LAMP_STRIPE_PITCH := 0.72
const TAPE_SHADE := 0.70
const TAPE_SHARE := 0.24
const CLEAR_RAIL_HALF := 0.04
const CLEAR_RAIL_ALPHA := 0.22
const CLEAR_POST_ALPHA := 0.08
const CLEAR_SPIKE_ALPHA := 0.24
const CLEAR_BAND_TOP_ALPHA := 0.26
const CLEAR_LIVE_ALPHA := 0.34
const EDGES_FILL := 0.5
const FENCE_CLEAR := 4.5
const FENCE_FULL := 8.5
const DEPTH_PULL := 0.3


static func haze() -> bool:
	return Painter.haze_on()


static func set_haze(on: bool) -> void:
	Painter._look = "haze" if on else "classic"


static func look() -> String:
	return Painter.look_now()


static func set_look(name: String) -> void:
	Painter._look = name if name in LOOKS else "haze"


static func reset_for_tests() -> void:
	visual_proto = DEFAULT_PROTO
	Painter._look = ""
	Painter._held_looks.clear()
	Painter._materials.clear()
	Painter.materials_built = 0
	Painter._warmed = false
	Painter.batching_enabled = true
	if is_instance_valid(Painter._batch_pool):
		if Painter._batch_pool.is_inside_tree():
			Painter._batch_pool.get_parent().remove_child(Painter._batch_pool)
		Painter._batch_pool.free()
	Painter._batch_pool = null
	_unit_cos.clear()
	_unit_sin.clear()


static func underlay_width() -> float:
	match visual_proto:
		"before":
			return UNDERLAY
		"washed_control":
			return 0.0
		"B", "C":
			return 0.50
		_:
			return HOSTILE_UNDERLAY


static func hostile_area_alpha() -> float:
	match visual_proto:
		"before":
			return AREA_ALPHA
		"washed_control":
			return 0.06
		"B":
			return 0.28
		"C":
			return 0.20
		_:
			return HOSTILE_AREA_ALPHA


static func hostile_edge_alpha() -> float:
	return 0.42 if visual_proto == "washed_control" else EDGE_ALPHA


static func striped() -> bool:
	return Painter.striped_on()


static func lamp() -> bool:
	return Painter.lamp_on()


static func lane_rail(d: Dictionary) -> float:
	if lamp() and stance(d["tone"]) == "hostile":
		return LAMP_RAIL
	return FINE_EDGE * 0.5 if d.has("fine_lines") else RAIL


static func soft() -> bool:
	return Painter.soft_on()


static func follow_row(tuning) -> void:
	var row: String = tuning.option(Tuning.TELEGRAPH_KEY)
	if row != look():
		set_look(row)
		Painter._warmed = false


const STATIC_LAYERS := ["under", "stripe", "base", "fill", "fence"]
const TINTED_LAYERS := ["fill", "crack", "dust"]
const MOTION_LAYERS := ["motion_under", "stripe_motion", "motion"]
const ALL_BUILD_LAYERS := ["under", "stripe", "base", "fill", "fence", "motion_under", "stripe_motion", "motion"]
const DRIVEN_LAYERS := ["stripe", "stripe_motion", "motion", "motion_under"]

enum Drive { PASS, RADIAL, LANE, DOTS, CHEVRON, CURTAIN }
const FAR := 1.0e9
const CURTAIN_STEPS := 24
const FILL_STENCIL := {"fill": 1, "area": 2, "swept": 4, "run": 8, "live": 16, "reach": 32, "crowd": 64}
const FILL_SORT := {"area": -6000.0, "reach": -5000.0, "fill": -4000.0, "run": -3000.0, "swept": -2000.0, "live": -1000.0}


const STANCE_HOSTILE := "hostile"
const STANCE_NEUTRAL := "neutral"
const STANCE_OWNED := "owned"
const STANCE_UNKNOWN := "unknown"
const HOSTILE_TONES := [Palette.HAZARD]
const NEUTRAL_TONES := [Palette.SAND]
const OWNED_TONES := [
	Palette.AMBER,
	Palette.ARC,
	Palette.COPPER,
	Palette.RUST,
	Palette.LEDGER,
	Palette.ANCIENT,
	Palette.COBALT,
	Color("ff7a29"),
	Color(0.78, 1.0, 0.62),
]


static func _tone_in(tone: Color, tones: Array) -> bool:
	var rgb := Color(tone.r, tone.g, tone.b, 1.0)
	for entry in tones:
		var candidate: Color = entry
		if rgb.is_equal_approx(Color(candidate.r, candidate.g, candidate.b, 1.0)):
			return true
	return false


static func known_tone(tone: Color) -> bool:
	return _tone_in(tone, HOSTILE_TONES) or _tone_in(tone, NEUTRAL_TONES) or _tone_in(tone, OWNED_TONES)


static func stance(tone: Color) -> String:
	if _tone_in(tone, HOSTILE_TONES):
		return STANCE_HOSTILE
	if _tone_in(tone, NEUTRAL_TONES):
		return STANCE_NEUTRAL
	if _tone_in(tone, OWNED_TONES):
		return STANCE_OWNED
	return STANCE_UNKNOWN


static func wave_outline_period(tone: Color) -> float:
	if stance(tone) == STANCE_HOSTILE:
		return HOSTILE_WAVE_DASH
	if stance(tone) == STANCE_OWNED:
		return OWN_DASH
	return DASH


static func valid(type: int) -> bool:
	return type >= 0 and type < KINDS.size()


static func kind(type: int) -> String:
	return KINDS[type] if valid(type) else ""


static func row(type: int) -> Dictionary:
	return EventKinds.THREAT_ROWS.get(kind(type), {})


static func bright(tone: Color) -> Color:
	return tone.lightened(0.35)


static func trace_tone(tone: Color) -> Color:
	return Color(tone if stance(tone) == "hostile" else bright(tone), TRACE_ALPHA)


static func flight_point(launch: Vector3, landing: Vector3, bump: float, s: float) -> Vector3:
	return launch.lerp(landing, s) + Vector3.UP * bump * s * (1.0 - s)


static func lob_bump(gravity: float, seconds: float) -> float:
	return 0.5 * gravity * seconds * seconds


# Whether any mark still warns. One that burns already has said its piece.
static func warning_up(tree: SceneTree) -> bool:
	return tree.get_nodes_in_group(GROUP).any(func(mark): return not mark.has_method("is_live") or not mark.is_live())


# Choose the stroke once at commitment so a moving camera cannot change a live tell.
static func close_crowd(tree: SceneTree, centre: Vector3) -> bool:
	if tree.get_node_count_in_group("enemy") <= 2 * Density.ENEMY_SCALE and tree.get_node_count_in_group(GROUP) < Density.THREAT_SCALE:
		return false
	var camera := tree.root.get_camera_3d()
	return camera == null or camera.global_position.distance_squared_to(centre) <= FINE_RANGE * FINE_RANGE


static func edge_width(d: Dictionary) -> float:
	var width := clampf(float(d.get("r_out", 0.0)) * EDGE_PER_METRE, EDGE_MIN, EDGE_MAX)
	return width * 0.5 if d.has("fine_lines") else width


static func normalized_progress(value: float) -> float:
	return TelegraphRecord.phase_progress(value, 1.0)


static func fill_share(d: Dictionary) -> float:
	return 1.0 if d.get("live", false) else normalized_progress(float(d.get("progress", 0.0)))


static func fill_room(d: Dictionary) -> Vector2:
	if d["form"] == "lane":
		return Vector2(0.0, maxf(0.0, float(d["half_width"]) - lane_rail(d)))
	var r_in: float = d["r_in"]
	var r_out: float = d["r_out"]
	var w := outline_width(d)
	var lo := r_in + w if r_in > 0.05 else 0.0
	var hi := r_out - w
	if hi < lo:
		lo = maxf(0.0, (lo + hi) * 0.5) if r_in > 0.05 else 0.0
		hi = lo
	return Vector2(lo, hi)


static func outline_width(d: Dictionary) -> float:
	match int(d["type"]):
		Type.PROJECTILE:
			return edge_width(d) * SHELL_EDGE
		Type.LANE:
			return FINE_EDGE if d.has("fine_lines") else RAIL + DASH_HALF
	return edge_width(d)


static func fill_end(d: Dictionary) -> float:
	var back := -float(d["back"])
	var end := maxf(back, float(d["length"]) - CAP)
	return lerpf(back, end, fill_share(d)) if travels(d) else end


# The bars fill the way the blow travels. A body that comes down its lane fills it lengthwise,
# with arrowheads; a jet or a beam hits its whole length at once and fills from the middle line;
# a shell fills from the rim to the point it lands on; a burst fills outward.
static func travels(d: Dictionary) -> bool:
	return lamp() and d["form"] == "lane" and (d.has("body_m") or d.has("front_m")) and stance(d["tone"]) == "hostile"


static func _closes_in(d: Dictionary) -> bool:
	return lamp() and int(d["type"]) == Type.PROJECTILE and d["form"] == "radial"


static func _live_lane(d: Dictionary) -> bool:
	return int(d["type"]) == Type.LANE and live_band(d)


static func live_band(d: Dictionary) -> bool:
	return d.get("live", false) and not d.has("front_m") and not d.has("body_m")


static func fill_span(d: Dictionary) -> Vector2:
	if _live_lane(d):
		return Vector2(0.0, float(d["half_width"]) * LIVE_LANE) if d["form"] == "lane" else Vector2(d["r_in"], d["r_out"])
	var p := fill_share(d)
	var room := fill_room(d)
	if travels(d):
		return Vector2(0.0, room.y)
	if _closes_in(d):
		return Vector2(lerpf(room.y, room.x, p), room.y)
	if d["form"] == "lane" or room.x <= 0.0:
		return Vector2(0.0, room.y * p)
	var mid := (room.x + room.y) * 0.5
	var half := (room.y - room.x) * 0.5 * p
	return Vector2(mid - half, mid + half)


static func is_full(d: Dictionary) -> bool:
	return absf(float(d["a1"]) - float(d["a0"])) >= TAU - 0.001


static func front_angle(d: Dictionary) -> float:
	var a0: float = d["a0"]
	var a1: float = d["a1"]
	var sweep := signf(a1 - a0) if a1 != a0 else 1.0
	return a0 + sweep * clampf(maxf(float(d["front"]), 0.0), 0.0, absf(a1 - a0))


static func fill_tint(d: Dictionary) -> Color:
	if int(d["type"]) != Type.INSTANT or not d.get("live", false):
		return Color(0.0, 0.0, 0.0, 0.0)
	if haze() and stance(d["tone"]) == "hostile":
		if d.get("air", false):
			return Color(d.get("live_tone", d["tone"]), AIR_LIVE_ALPHA)
		return Color(_pulsed(Palette.HAZARD.lerp(Palette.CHARCOAL, LIVE_SCORCH), Palette.CHARCOAL, d), LIVE_SCORCH_ALPHA)
	var live_tone: Color = d.get("live_tone", d["tone"])
	return Color(_pulsed(live_tone, Palette.CHARCOAL, d), LIVE_ALPHA)


static func _pulsed(core: Color, deeper: Color, d: Dictionary) -> Color:
	if not d.has("live_age"):
		return core
	var swing := 0.5 - 0.5 * cos(TAU * float(d["live_age"]) / LIVE_PULSE_SECONDS)
	return core.lerp(deeper, LIVE_PULSE_MIX * swing * swing)


static func marks(d: Dictionary, motion: bool, include_fill := true) -> Array:
	var out: Array = []
	if stance(d["tone"]) == "neutral":
		if not motion:
			_lined(d, out, "outline", false, Color(Palette.SAND, EDGE_ALPHA), func(grow: float): return _dashed_outline(d, grow), {})
		return out
	if not motion and d.has("owner"):
		_lined(d, out, "owner", false, Color(d["owner"], 1.0), func(grow: float): return _owner_ticks(d, grow), {"owner": d["owner"]})
	if not motion and int(d["type"]) != Type.WAVE and not (lamp() and stance(d["tone"]) == "hostile"):
		_fence(out, d)
	match int(d["type"]):
		Type.INSTANT:
			_instant(d, motion, out, include_fill)
		Type.WAVE:
			_wave(d, motion, out)
		Type.PROJECTILE:
			_projectile(d, motion, out)
		Type.LANE:
			_lane(d, motion, out)
	return out


static func static_marks(d: Dictionary) -> Array:
	return marks(d, false, false)


static func all_marks(d: Dictionary) -> Array:
	return marks(d, false) + marks(d, true)


# While a machine still aims, its mark is the bare edge. It moves every tick, so it is laid straight on
# the ground here and skips the fitting a resting mark gets.
static func aim_marks(d: Dictionary, ground: Callable, lift: float) -> Array:
	var alpha := hostile_edge_alpha() if stance(d["tone"]) == "hostile" else EDGE_ALPHA
	var half := (RAIL if d["form"] == "lane" else edge_width(d) * 0.5)
	var under := PackedVector3Array()
	var line := PackedVector3Array()
	for run: PackedVector3Array in _aim_runs(d):
		_ribbon(under, run, half + UNDERLAY * 0.5, ground, lift)
		_ribbon(line, run, half, ground, lift + 0.02)
	var out := [_mark("edge_under", "under", Color(Palette.CHARCOAL, UNDERLAY_ALPHA), under), _mark("edge", "base", Color(d["tone"], alpha), line)]
	for m in out:
		m["abs"] = true
	return out


# The outline as lines with a point every AIM_STEP metres.
static func _aim_runs(d: Dictionary) -> Array:
	var c: Vector3 = d["centre"]
	var runs := []
	if d["form"] == "lane":
		var half: float = d["half_width"]
		var back := -float(d["back"])
		var length: float = d["length"]
		for ends in [[back, -half, length, -half], [back, half, length, half], [length, -half, length, half]]:
			runs.append(_aim_run(_lane_at(d, ends[0], ends[1]), _lane_at(d, ends[2], ends[3])))
		return runs
	var a0: float = d["a0"]
	var a1: float = d["a1"]
	for r: float in [d["r_in"], d["r_out"]]:
		if r <= 0.05:
			continue
		var n := maxi(12, ceili(absf(a1 - a0) * r / AIM_STEP))
		var run := PackedVector3Array()
		for i in n + 1:
			run.append(_at(c, lerpf(a0, a1, float(i) / n), r))
		runs.append(run)
	if not is_full(d):
		for a: float in [a0, a1]:
			runs.append(_aim_run(_at(c, a, d["r_in"]), _at(c, a, d["r_out"])))
	return runs


static func _aim_run(from: Vector3, to: Vector3) -> PackedVector3Array:
	var n := maxi(1, ceili(from.distance_to(to) / AIM_STEP))
	var run := PackedVector3Array()
	for i in n + 1:
		run.append(from.lerp(to, float(i) / n))
	return run


static func _ribbon(tris: PackedVector3Array, run: PackedVector3Array, half: float, ground: Callable, lift: float) -> void:
	var last := run.size() - 1
	var left := Vector3.ZERO
	var right := Vector3.ZERO
	for i in last + 1:
		var way := (run[mini(i + 1, last)] - run[maxi(i - 1, 0)]).slide(Vector3.UP).normalized()
		var side := way.cross(Vector3.UP) * half
		var y: float = ground.call(run[i]) + lift
		var l := Vector3(run[i].x - side.x, y, run[i].z - side.z)
		var r := Vector3(run[i].x + side.x, y, run[i].z + side.z)
		if i > 0:
			for p: Vector3 in [left, l, r, left, r, right]:
				tris.append(p)
		left = l
		right = r


static func roles(d: Dictionary) -> Array:
	var out: Array = []
	for m in all_marks(d):
		if not m["layer"].ends_with("under") and not m.get("ornament", false) and not m["role"] in out:
			out.append(m["role"])
	out.sort()
	return out


static func can_drive(d: Dictionary) -> bool:
	if int(d["type"]) != Type.WAVE:
		return true
	return is_full(d) and _area_layer(d, true) != "motion"


static func driven_marks(d: Dictionary) -> Array:
	var out: Array = []
	if stance(d["tone"]) == "neutral":
		return out
	var lane: bool = d["form"] == "lane"
	match int(d["type"]):
		Type.INSTANT:
			var fill_tris := _lane_strip(d, -float(d["back"]), fill_end(d), -float(d["half_width"]), float(d["half_width"])) if lane else _footprint(d)
			out.append(_driven(_mark("fill", _area_layer(d, true), _area_tone(d, FILL_ALPHA), fill_tris),
				Drive.LANE if lane else Drive.RADIAL))
		Type.LANE:
			var tris: PackedVector3Array
			if lane:
				var half: float = d["half_width"]
				tris = _lane_strip(d, -float(d["back"]), float(d["length"]), -half, half)
			else:
				tris = _arc(d, d["r_in"], d["r_out"], d["a0"], d["a1"])
			out.append(_driven(_mark("run", _area_layer(d, true), _area_tone(d, RUN_ALPHA), tris),
				Drive.LANE if lane else Drive.RADIAL, 1.0))
		Type.WAVE:
			_driven_wave(d, out)
		Type.PROJECTILE:
			_driven_projectile(d, out)
	return out


static func drive(d: Dictionary) -> Dictionary:
	var out := {}
	var live: bool = d.get("live", false)
	match int(d["type"]):
		Type.INSTANT:
			out[_area_layer(d, true)] = _span_clip(d, 1.0)
		Type.LANE:
			var band := live_band(d)
			var entry := _span_clip(d, live_alpha() / RUN_ALPHA if band else 1.0)
			entry["live"] = band
			out[_area_layer(d, true)] = entry
		Type.WAVE:
			var r_in: float = d["r_in"]
			var r_out: float = d["r_out"]
			var arming := float(d["front"]) < 0.0
			var f := maxf(float(d["front"]), 0.0)
			var inner := maxf(r_in, f - WAVE_EDGE)
			var outer := minf(r_out, f + WAVE_EDGE)
			var lines := {"clip": Vector4(inner, outer, f + WAVE_EDGE + 0.3 + CHEVRON_DEPTH, clampf(f, r_in, r_out)),
				"alpha": lerpf(0.35, 0.8, float(d["progress"])) if arming else 1.0, "radius": f, "inner": inner, "outer": outer}
			out["motion"] = lines
			out["motion_under"] = lines
			out[_area_layer(d, true)] = {"clip": Vector4(-FAR, -1.0 if arming else maxf(r_in, f - WAVE_EDGE), 0.0, 0.0), "alpha": 1.0}
		Type.PROJECTILE:
			if stance(d["tone"]) == "hostile":
				out[_area_layer(d, true)] = _span_clip(d, 1.0)
			var arc := {"clip": Vector4(0.0, 0.0, float(d["progress"]), 0.0), "alpha": 1.0}
			out["motion"] = arc
			out["motion_under"] = arc
	return out


static func _span_clip(d: Dictionary, alpha: float) -> Dictionary:
	var span := fill_span(d)
	var clip := Vector4(span.x, span.y, 0.0, 0.0)
	if d["form"] == "lane":
		clip = Vector4(-FAR, float(d["length"]) if _live_lane(d) else fill_end(d), ARROW_BARS if travels(d) else -1.0, span.y)
	return {"clip": clip, "alpha": alpha, "span": span, "share": fill_share(d)}


static func _driven(m: Dictionary, drive_mode: int, scaled := 0.0, grow := 0.0) -> Dictionary:
	m["c1"] = Vector4(drive_mode, scaled, grow, 0.0)
	return m


static func _driven_lined(d: Dictionary, out: Array, role: String, hot: Color, build: Callable) -> void:
	var under: Dictionary = build.call(FINE_UNDERLAY if d.has("fine_lines") else UNDERLAY)
	under.merge({"role": role + "_under", "layer": "motion_under", "tone": Color(Palette.CHARCOAL, UNDERLAY_ALPHA)}, true)
	out.append(under)
	var line: Dictionary = build.call(0.0)
	line.merge({"role": role, "layer": "motion", "tone": hot}, true)
	out.append(line)


static func _driven_wave(d: Dictionary, out: Array) -> void:
	var c: Vector3 = d["centre"]
	var r_in: float = d["r_in"]
	var r_out: float = d["r_out"]
	var reach: float = d["reach"]
	out.append(_driven(_mark("swept", _area_layer(d, true), _area_tone(d, SWEPT_ALPHA), _arc(d, r_in, r_out, 0.0, TAU)), Drive.RADIAL))
	var hot := Color(bright(d["tone"]), 1.0)
	_driven_lined(d, out, "front", hot, func(grow: float):
		var m := _mark("front", "", hot, _arc(d, r_in - grow, r_out + grow, 0.0, TAU))
		_driven(m, Drive.RADIAL, 0.0 if grow > 0.0 else 1.0, grow)
		if d.has("fine_lines"):
			m["c1"].w = FINE_EDGE
		return m)
	_driven_lined(d, out, "chevrons", hot, func(grow: float):
		var tris := PackedVector3Array()
		var c0 := PackedFloat32Array()
		for i in RADIAL_CHEVRONS:
			var a := TAU * (i + 0.5) / RADIAL_CHEVRONS
			var ray := Vector3(cos(a), 0.0, sin(a))
			var side := Vector3.UP.cross(ray)
			var tip := _at(c, a, r_out)
			var start := tris.size()
			_chevron(tris, tip, ray, (FINE_EDGE * 0.5 if d.has("fine_lines") else CHEVRON_LINE) + grow)
			for k in range(start, tris.size()):
				var off: Vector3 = tris[k] - tip
				c0.append_array([ray.x, ray.z, off.dot(ray), off.dot(side)])
		var m := _mark("chevrons", "", hot, tris, {"outward": true})
		m["c0"] = c0
		m["c1"] = Vector4(Drive.CHEVRON, 0.0 if grow > 0.0 else 1.0, r_out, 0.0)
		return m)
	# The shipped look stands nothing up from the floor.
	if Painter.lamp_on():
		return
	var wall := PackedVector3Array()
	var top := PackedVector3Array()
	var fine := d.has("fine_lines")
	var half := FINE_RAIL_HALF if fine else rail_half()
	var posts := PackedFloat32Array()
	var rays := PackedFloat32Array()
	for i in CURTAIN_STEPS:
		var a0 := TAU * i / CURTAIN_STEPS
		var a1 := TAU * (i + 1) / CURTAIN_STEPS
		var post_end := lerpf(a0, a1, 0.1) if fine else a1
		_wall(wall, _at(c, a0, r_out), _at(c, post_end, r_out), 0.0, reach)
		if fine:
			for a in [a0, a0, post_end, a0, post_end, post_end]:
				posts.append_array([cos(a), sin(a), 0.0, 0.0])
		_wall(top, _at(c, a0, r_out), _at(c, a1, r_out), reach - half, reach + half)
		for a in [a0, a0, a1, a0, a1, a1]:
			rays.append_array([cos(a), sin(a), 0.0, 0.0])
	var band := _driven(_mark("band", "motion", Color(hot, BAND_ALPHA), wall, {"height": reach}), Drive.CURTAIN)
	band["c0"] = posts if fine else rays
	out.append(band)
	var band_top := _driven(_mark("band_top", "motion", Color(hot, top_alpha()), top, {"height": reach}), Drive.CURTAIN, 1.0)
	band_top["c0"] = rays
	out.append(band_top)


static func _driven_projectile(d: Dictionary, out: Array) -> void:
	if stance(d["tone"]) == "hostile":
		out.append(_driven(_mark("fill", _area_layer(d, true), _area_tone(d, FILL_ALPHA), _footprint(d)), Drive.RADIAL))
	if not d.has("launch"):
		return
	var arc := _flight_arc(d, 0.0)
	var under := _driven(_mark("trace_under", "motion_under", Color(Palette.CHARCOAL, UNDERLAY_ALPHA), _flight_arc(d, UNDERLAY * 0.25)["tris"]), Drive.DOTS)
	under["abs"] = true
	under["c0"] = arc["shares"]
	out.append(under)
	var trace := _driven(_mark("trace", "motion", trace_tone(d["tone"]), arc["tris"], {"points": arc["points"]}), Drive.DOTS)
	trace["abs"] = true
	trace["c0"] = arc["shares"]
	out.append(trace)


static func _flight_arc(d: Dictionary, grow: float, from := 0.0) -> Dictionary:
	var c: Vector3 = d["centre"]
	var launch: Vector3 = d["launch"]
	var bump: float = d["bump"]
	var steps := clampi(int((launch.distance_to(c) + bump * 0.5) / DOT_SPACING), 6, 48)
	var tris := PackedVector3Array()
	var points := PackedVector3Array()
	var shares := PackedFloat32Array()
	for i in steps:
		var s1 := float(i + 1) / steps
		if s1 < from:
			continue
		var a := flight_point(launch, c, bump, (i + 1.0 - TRACE_DASH) / steps)
		var b := flight_point(launch, c, bump, s1)
		points.append(b)
		var along := (b - a).normalized()
		var flat := along.cross(Vector3.UP)
		flat = flat.normalized() if flat.length() > 0.001 else Vector3.RIGHT
		var tall := along.cross(flat).normalized()
		var start := tris.size()
		for side in [flat, tall]:
			var w: Vector3 = side * (TRACE_HALF + grow)
			_quad(tris, a - w, a + w, b + w, b - w)
		for k in tris.size() - start:
			shares.append_array([s1, 0.0, 0.0, 0.0])
	return {"tris": tris, "points": points, "shares": shares}


static func _instant(d: Dictionary, motion: bool, out: Array, include_fill := true) -> void:
	var tone: Color = d["tone"]
	if motion:
		out.append(_grown_fill(d, "fill", _area_tone(d, FILL_ALPHA)))
		return
	var area_a := hostile_area_alpha() if stance(tone) == "hostile" else AREA_ALPHA
	var edge_a := hostile_edge_alpha() if stance(tone) == "hostile" else EDGE_ALPHA
	var fp := _footprint(d)
	out.append(_with_footprint_batch(_mark("area", _area_layer(d, false), _area_tone(d, area_a), fp), d))
	_lined(d, out, "edge", false, Color(tone, edge_a), func(grow: float): return _edge_tris(d, grow),
		{"r_in": d.get("r_in", 0.0), "r_out": d.get("r_out", 0.0)})
	if stance(tone) == "hostile":
		_emit_hostile_ornament(out, d, Color(tone, edge_a))
	if include_fill:
		out.append(_with_footprint_batch(_mark("solid", "fill", Color.WHITE, fp), d))


static func _wave(d: Dictionary, motion: bool, out: Array) -> void:
	var tone: Color = d["tone"]
	if d["form"] != "radial":
		push_error("threat_grammar: a WAVE needs a radial form")
		return
	var fine := d.has("fine_lines") and not is_full(d)
	if not motion:
		if fine:
			return
		var period := wave_outline_period(tone)
		_lined(d, out, "outline", false, Color(tone, OUTLINE_ALPHA), func(grow: float): return _dashed_outline(d, grow, period), {"period": period})
		return
	var arming := float(d["front"]) < 0.0
	if not arming and not fine:
		var swept: PackedVector3Array
		if is_full(d):
			swept = _arc(d, d["r_in"], maxf(float(d["r_in"]), float(d["front"]) - WAVE_EDGE), 0.0, TAU)
		else:
			swept = _arc(d, d["r_in"], d["r_out"], d["a0"], front_angle(d))
		out.append(_mark("swept", _area_layer(d, true), _area_tone(d, SWEPT_ALPHA), swept))
	var hot := Color(bright(tone), lerpf(0.35, 0.8, float(d["progress"])) if arming else 1.0)
	var reach: float = d["reach"]
	var c: Vector3 = d["centre"]
	var r_in: float = d["r_in"]
	var r_out: float = d["r_out"]
	if is_full(d):
		var f := maxf(float(d["front"]), 0.0)
		var inner := maxf(r_in, f - WAVE_EDGE)
		var outer := minf(r_out, f + WAVE_EDGE)
		_lined(d, out, "front", true, hot, func(grow: float): return _arc(d, inner - grow, outer + grow, 0.0, TAU),
			{"radius": f, "inner": inner, "outer": outer})
		var ahead := f + WAVE_EDGE + 0.3 + CHEVRON_DEPTH
		if ahead <= r_out:
			_lined(d, out, "chevrons", true, hot, func(grow: float): return _radial_chevrons(c, ahead, grow), {"outward": true})
		var ring: Array = []
		for i in 49:
			ring.append(_at(c, TAU * i / 48.0, clampf(f, r_in, r_out)))
		_band(out, ring, reach, hot)
		return
	var angle := front_angle(d)
	var a0: float = d["a0"]
	var a1: float = d["a1"]
	var sweep := signf(a1 - a0) if a1 != a0 else 1.0
	var front := {"angle": angle, "offset": maxf(float(d["front"]), 0.0)}
	if fine:
		_fine_sweep(d, out, front, sweep, hot.a)
		if d.get("outline_only", false):
			return
	else:
		_lined(d, out, "front", true, hot, func(grow: float): return _spoke(c, angle, r_in, r_out, WAVE_EDGE + grow), front)
		var tangent := Vector3(-sin(angle), 0.0, cos(angle)) * sweep
		_lined(d, out, "chevrons", true, hot, func(grow: float): return _sweep_chevrons(c, angle, r_in, r_out, tangent, CHEVRON_LINE + grow), {"along": sweep})
	var line: Array = []
	for i in 9:
		line.append(_at(c, angle, lerpf(r_in, r_out, i / 8.0)))
	_band(out, line, reach, hot, fine)


static func _fine_sweep(d: Dictionary, out: Array, front: Dictionary, sweep: float, alpha: float) -> void:
	var c: Vector3 = d["centre"]
	var tone: Color = d["tone"]
	var r_in: float = d["r_in"]
	var r_out: float = d["r_out"]
	var angle: float = front["angle"]
	var end: float = d["a1"]
	var charging := float(d["front"]) < 0.0
	var rim := _arc(d, r_out - FINE_EDGE, r_out, angle, end)
	rim.append_array(_arc(d, r_in, r_in + FINE_EDGE, angle, end))
	rim.append_array(_spoke(c, end, r_in, r_out, FINE_EDGE * 0.5))
	if d.get("outline_only", false):
		# The next cut is committed, but the floor still belongs to the moving edge.
		rim.append_array(_spoke(c, angle, r_in, r_out, FINE_EDGE * 0.5))
		out.append(_mark("outline", "motion", Color(tone, 0.48), rim))
		return
	# Roll the warning back with the live edge, leaving clear ground behind it.
	var veil := _arc(d, r_in, r_out, angle, end)
	out.append(_mark("ahead", "motion", Color(tone, 0.145 if charging else 0.064), veil, {"ornament": true}))
	out.append(_mark("outline", "motion", Color(tone, 0.44 if charging else 0.22), rim))
	out.append(_mark("margin", "motion", Color(tone, 0.16 * alpha), _spoke(c, angle, r_in, r_out, WAVE_EDGE), {"ornament": true}))
	out.append(_mark("front", "motion", Color(tone, alpha), _spoke(c, angle, r_in, r_out, FINE_EDGE * 0.5), front))
	if not charging:
		return
	var fins := PackedVector3Array()
	var along := Vector3(cos(angle), 0.0, sin(angle))
	var tangent := Vector3(-along.z, 0.0, along.x) * sweep
	for share in SWEEP_CHEVRONS:
		var foot := _at(c, angle, lerpf(r_in, r_out, share))
		fins.append(foot - along * 0.52)
		fins.append(foot + along * 0.52)
		fins.append(foot + tangent * 0.65)
	# Teeth grow in from the charging rim and vanish on release, leaving the live edge alone.
	var depth := minf(r_out - r_in, lerpf(0.52, 1.18, float(d["progress"])))
	for i in 5:
		var tooth := (i + 0.5) / 5.0
		fins.append(_at(c, lerpf(angle, end, tooth - 0.035), r_out))
		fins.append(_at(c, lerpf(angle, end, tooth + 0.035), r_out))
		fins.append(_at(c, lerpf(angle, end, tooth + 0.026), r_out - depth))
	out.append(_mark("chevrons", "motion", Color(tone, alpha), fins, {"along": sweep}))


static func _projectile(d: Dictionary, motion: bool, out: Array) -> void:
	var tone: Color = d["tone"]
	var c: Vector3 = d["centre"]
	var r: float = d["r_out"]
	if not motion:
		out.append(_with_footprint_batch(_mark("area", _area_layer(d, false), _area_tone(d, SHELL_AREA_ALPHA), _footprint(d)), d))
		var w := outline_width(d)
		_lined(d, out, "edge", false, Color(tone, EDGE_ALPHA * 0.8), func(grow: float): return _own_edge_tris(d, grow) if stance(tone) == "owned" else _arc(d, r - w - grow, r + grow, 0.0, TAU),
			{"r_out": r, "centre": c})
		return
	if stance(tone) == "hostile":
		out.append(_grown_fill(d, "fill", _area_tone(d, FILL_ALPHA)))
	if d.has("launch"):
		var arc := _flight_arc(d, 0.0, float(d["progress"]))
		var under := _mark("trace_under", "motion_under", Color(Palette.CHARCOAL, UNDERLAY_ALPHA),
			_flight_arc(d, UNDERLAY * 0.25, float(d["progress"]))["tris"])
		under["abs"] = true
		out.append(under)
		var trace := _mark("trace", "motion", trace_tone(tone), arc["tris"], {"points": arc["points"]})
		trace["abs"] = true
		out.append(trace)


static func crowd_marks(d: Dictionary) -> Array:
	var tone := Color(d["tone"], EDGES_FILL if look() == "edges" else 1.0)
	var out := [_mark("area", "stripe", tone, _footprint(d))]
	var h: float = d["reach"]
	if h <= 0.05 or d["form"] != "lane" or Painter.lamp_on():
		return out
	# Keep the jump height at the attacking end, clear of the rolling ball.
	var posts := PackedVector3Array()
	for side: float in [-1.0, 1.0]:
		var rim: float = side * d["half_width"]
		var at := _lane_at(d, 0.0, rim)
		_wall(posts, at, _lane_at(d, 0.0, rim - side * 0.065), maxf(0.0, h - 0.38), h)
		_wall(posts, at, _lane_at(d, 0.0, rim - side * 0.32), h - 0.09, h)
		_wall(posts, at, _lane_at(d, 0.32, rim), h - 0.09, h)
	out.append(_mark("band", "fence", Color(d["tone"], CLEAR_RAIL_ALPHA), posts, {"height": h}))
	return out


static func _lane(d: Dictionary, motion: bool, out: Array) -> void:
	var tone: Color = d["tone"]
	var run_tone := _area_tone(d, live_alpha() if live_band(d) else RUN_ALPHA)
	var run_layer := _area_layer(d, true)
	var area_a := hostile_area_alpha() if stance(tone) == "hostile" else AREA_ALPHA
	var edge_a := hostile_edge_alpha() if stance(tone) == "hostile" else EDGE_ALPHA
	if d["form"] == "lane":
		var length: float = d["length"]
		var half: float = d["half_width"]
		if motion:
			out.append(_grown_fill(d, "run", run_tone, run_layer))
			return
		out.append(_with_footprint_batch(_mark("area", _area_layer(d, false), _area_tone(d, area_a), _footprint(d)), d))
		_lined(d, out, "edge", false, Color(tone, edge_a), func(grow: float): return _edge_tris(d, grow),
			{"half_width": half, "length": length})
		if stance(tone) == "hostile":
			_emit_hostile_ornament(out, d, Color(tone, edge_a))
		return
	var r_in: float = d["r_in"]
	var r_out: float = d["r_out"]
	var a0: float = d["a0"]
	var a1: float = d["a1"]
	if motion:
		out.append(_grown_fill(d, "run", run_tone, run_layer))
		return
	out.append(_with_footprint_batch(_mark("area", _area_layer(d, false), _area_tone(d, area_a), _footprint(d)), d))
	var c: Vector3 = d["centre"]
	_lined(d, out, "edge", false, Color(tone, edge_a), func(grow: float): return _spoke(c, a0, r_in, r_out, RAIL + grow) + _spoke(c, a1, r_in, r_out, RAIL + grow),
		{"r_out": r_out})
	_lined(d, out, "outline", false, Color(tone, edge_a), func(grow: float): return _dashes(d, r_out - RAIL, DASH_HALF + grow, a0, a1), {})
	var mid := (a0 + a1) * 0.5
	var pull: bool = d.get("pull", false)
	var toward := Vector3(cos(mid), 0.0, sin(mid)) * (-1.0 if pull else 1.0)
	_lined(d, out, "chevrons", false, Color(tone, edge_a), func(grow: float): return _line_chevrons(c, mid, r_in, r_out, toward, grow),
		{"pull": pull})


static func _area_layer(d: Dictionary, motion: bool) -> String:
	if stance(d["tone"]) == "hostile":
		return "stripe_motion" if motion else "stripe"
	return "motion" if motion else "base"


static func live_alpha() -> float:
	return CLEAR_LIVE_ALPHA if soft() else LIVE_ALPHA


static func _area_tone(d: Dictionary, alpha: float) -> Color:
	if look() == "edges":
		alpha *= EDGES_FILL
	if stance(d["tone"]) != "hostile":
		return Color(d["tone"], alpha)
	var base_col := Palette.HAZARD.darkened(0.22) if visual_proto == "B" else Palette.HAZARD
	return Color(base_col, alpha * HAZE_FILL) if haze() else Color(1.0, 1.0, 1.0, alpha)


static func _with_footprint_batch(m: Dictionary, d: Dictionary) -> Dictionary:
	if d["form"] == "lane":
		var from_m := -float(d["back"])
		var to_m := float(d["length"])
		var half := float(d["half_width"])
		if to_m > from_m and half > 0.0:
			m["batch_quad"] = [d["centre"], d["dir"], from_m, to_m, -half, half]
	else:
		var open: Array = d.get("open", [])
		var r0 := maxf(0.0, float(d["r_in"]))
		var r1 := float(d["r_out"])
		if r1 > r0 and not open.has(true):
			m["batch_rad"] = [d["centre"], r0, r1, float(d["a0"]), float(d["a1"])]
	return m


static func _grown_fill(d: Dictionary, role: String, tone: Color, layer := "") -> Dictionary:
	var span := fill_span(d)
	var tris: PackedVector3Array
	var extra := {"span": span, "share": fill_share(d)}
	if d["form"] == "lane":
		var from_m := -float(d["back"])
		var to_m := float(d["length"]) if _live_lane(d) else fill_end(d)
		tris = _lane_strip(d, from_m, to_m, -span.y, span.y)
		if to_m > from_m and span.y > 0.0:
			extra["batch_quad"] = [d["centre"], d["dir"], from_m, to_m, -span.y, span.y]
	else:
		tris = _arc(d, span.x, span.y, d["a0"], d["a1"])
		var open: Array = d.get("open", [])
		var r0 := maxf(0.0, span.x)
		if span.y > r0 and not open.has(true):
			extra["batch_rad"] = [d["centre"], r0, span.y, float(d["a0"]), float(d["a1"])]
	return _mark(role, layer if layer != "" else _area_layer(d, true), tone, tris, extra)


static func _fence(out: Array, d: Dictionary) -> void:
	var reach: float = d["reach"]
	if reach <= 0.05:
		return
	var tone: Color = d["tone"]
	var lines := _boundary(d)
	var soft_fence := soft()
	var fine := d.has("fine_lines")
	var post := POST_HALF * 0.5 if fine else POST_HALF
	var layer := "fence" if soft_fence else "base"
	if int(d["type"]) == Type.PROJECTILE:
		out.append(_mark("band", layer, Color(tone, CLEAR_SPIKE_ALPHA if soft_fence else SPIKE_ALPHA), _spikes(lines, reach), {"height": reach}))
		return
	var posts := PackedVector3Array()
	for line in lines:
		var run := 0.0
		for i in line.size():
			if i > 0:
				run += (line[i] as Vector3).distance_to(line[i - 1])
			if i == 0 or run >= POST_SPACING:
				run = 0.0
				var at: Vector3 = line[i]
				_wall(posts, at + Vector3(-post, 0.0, 0.0), at + Vector3(post, 0.0, 0.0), 0.0, reach)
				_wall(posts, at + Vector3(0.0, 0.0, -post), at + Vector3(0.0, 0.0, post), 0.0, reach)
	if soft_fence:
		var ink := 0.16 if d.has("ground_strike") else 1.0
		out.append(_mark("band", layer, Color(tone, CLEAR_POST_ALPHA * ink), posts, {"height": reach}))
		out.append(_mark("band_top", layer, Color(tone, CLEAR_RAIL_ALPHA * ink), _rail(lines, reach, FINE_RAIL_HALF if fine else CLEAR_RAIL_HALF), {"height": reach}))
		return
	out.append(_mark("band", "base", Color(tone, POST_ALPHA), posts, {"height": reach}))
	_lined(d, out, "band_top", false, Color(tone, RAIL_ALPHA), func(grow: float): return _rail(lines, reach, (FINE_RAIL_HALF if fine else BAND_TOP) + grow), {"height": reach})


static func _spikes(lines: Array, reach: float) -> PackedVector3Array:
	var tris := PackedVector3Array()
	for line in lines:
		var run := 0.0
		var closed: bool = line.size() > 2 and (line[0] as Vector3).is_equal_approx(line[-1])
		for i in line.size():
			if i > 0:
				run += (line[i] as Vector3).distance_to(line[i - 1])
			if (i > 0 and run < POST_SPACING) or (closed and i == line.size() - 1):
				continue
			run = 0.0
			var at := Vector3((line[i] as Vector3).x, 0.0, (line[i] as Vector3).z)
			for side in [Vector3(SPIKE_HALF, 0.0, 0.0), Vector3(0.0, 0.0, SPIKE_HALF)]:
				tris.append_array(PackedVector3Array([at - side, Vector3(at.x, reach, at.z), at + side]))
	return tris


static func _rail(lines: Array, h: float, half: float) -> PackedVector3Array:
	var tris := PackedVector3Array()
	for line in lines:
		for i in line.size() - 1:
			_wall(tris, line[i], line[i + 1], h - half, h + half)
	return tris


static func _boundary(d: Dictionary) -> Array:
	var lines: Array = []
	if d["form"] == "lane":
		var half: float = d["half_width"]
		for side in [-1.0, 1.0]:
			lines.append([_lane_at(d, -float(d["back"]), side * half), _lane_at(d, float(d["length"]), side * half)])
		return lines
	var c: Vector3 = d["centre"]
	var r: float = d["r_out"]
	var a0: float = d["a0"]
	var a1: float = d["a1"]
	var open: Array = d.get("open", [])
	var steps := maxi(4, int(ceil(absf(a1 - a0) * r / LANE_STEP)))
	var line: Array = []
	if not is_full(d):
		line.append(_at(c, a0, float(d["r_in"])))
	for i in steps + 1:
		var a := lerpf(a0, a1, float(i) / steps)
		if _is_open(open, a):
			if line.size() > 1:
				lines.append(line)
			line = []
			continue
		line.append(_at(c, a, r))
	if not is_full(d):
		line.append(_at(c, a1, float(d["r_in"])))
	if line.size() > 1:
		lines.append(line)
	return lines


static func _owner_ticks(d: Dictionary, grow: float) -> PackedVector3Array:
	var tris := PackedVector3Array()
	if d["form"] == "lane":
		var half: float = d["half_width"]
		var along := -float(d["back"])
		while along <= float(d["length"]):
			for side in [-1.0, 1.0]:
				_seg(tris, _lane_at(d, along, side * (half - 0.8)), _lane_at(d, along, side * (half + 0.4)), 0.2 + grow)
			along += OWNER_SPACING
		return tris
	var c: Vector3 = d["centre"]
	var r: float = d["r_out"]
	var a0: float = d["a0"]
	var a1: float = d["a1"]
	if d.has("fine_lines") and int(d["type"]) == Type.WAVE and not is_full(d):
		# Only the stop stays on the rim for the entire sweep.
		return _spoke(c, a1, r - 1.2, r + 0.4, 0.2 + grow)
	var count := int(floor(absf(a1 - a0) / OWNER_STEP + 0.001))
	var sweep := signf(a1 - a0) if a1 != a0 else 1.0
	for i in count + (0 if is_full(d) else 1):
		var a := a0 + sweep * OWNER_STEP * i
		if _is_open(d.get("open", []), a):
			continue
		_seg(tris, _at(c, a, r - 1.2), _at(c, a, r + 0.4), 0.2 + grow)
	return tris


static func _radial_chevrons(c: Vector3, r: float, grow: float) -> PackedVector3Array:
	var tris := PackedVector3Array()
	for i in RADIAL_CHEVRONS:
		var a := TAU * (i + 0.5) / RADIAL_CHEVRONS
		_chevron(tris, _at(c, a, r), Vector3(cos(a), 0.0, sin(a)), CHEVRON_LINE + grow)
	return tris


static func _sweep_chevrons(c: Vector3, angle: float, r_in: float, r_out: float, tangent: Vector3, stroke: float) -> PackedVector3Array:
	var tris := PackedVector3Array()
	for share in SWEEP_CHEVRONS:
		var at := _at(c, angle, lerpf(r_in, r_out, share)) + tangent * (WAVE_EDGE + 0.3 + CHEVRON_DEPTH)
		_chevron(tris, at, tangent, stroke)
	return tris


static func _line_chevrons(c: Vector3, angle: float, r_in: float, r_out: float, toward: Vector3, grow: float) -> PackedVector3Array:
	var tris := PackedVector3Array()
	for share in PULL_CHEVRONS:
		_chevron(tris, _at(c, angle, lerpf(r_in, r_out, share)), toward, CHEVRON_LINE + 0.05 + grow)
	return tris


static func _spoke(c: Vector3, angle: float, r0: float, r1: float, half: float) -> PackedVector3Array:
	var tris := PackedVector3Array()
	_seg(tris, _at(c, angle, r0), _at(c, angle, r1), half)
	return tris


static func _mark(role: String, layer: String, tone: Color, tris: PackedVector3Array, extra := {}) -> Dictionary:
	var m := {"role": role, "layer": layer, "tone": tone, "tris": tris, "abs": false}
	m.merge(extra, true)
	return m


static func _lined(d: Dictionary, out: Array, role: String, motion: bool, tone: Color, draw: Callable, extra: Dictionary) -> void:
	var u := underlay_width() if role == "edge" and stance(tone) == "hostile" else UNDERLAY
	if d.has("fine_lines"):
		u = minf(u, FINE_UNDERLAY)
	if u > 0.001:
		out.append(_mark(role + "_under", "motion_under" if motion else "under", Color(Palette.CHARCOAL, UNDERLAY_ALPHA), draw.call(u), extra))
	out.append(_mark(role, "motion" if motion else "base", tone, draw.call(0.0), extra))


static func _band(out: Array, line: Array, reach: float, hot: Color, fine := false) -> void:
	if Painter.lamp_on():
		return
	var wall := PackedVector3Array()
	var top := PackedVector3Array()
	var half := FINE_RAIL_HALF if fine else rail_half()
	for i in line.size() - 1:
		_wall(wall, line[i], line[i + 1], 0.0, reach)
		_wall(top, line[i], line[i + 1], reach - half, reach + half)
	out.append(_mark("band", "motion", Color(hot, 0.035 if fine else BAND_ALPHA), wall, {"height": reach}))
	out.append(_mark("band_top", "motion", Color(hot, (0.16 if fine else top_alpha()) * hot.a), top, {"height": reach}))


static func rail_half() -> float:
	return CLEAR_RAIL_HALF if soft() else BAND_TOP


static func top_alpha() -> float:
	return CLEAR_BAND_TOP_ALPHA if soft() else 0.8


static func _footprint(d: Dictionary) -> PackedVector3Array:
	if d["form"] == "lane":
		return _lane_strip(d, -float(d["back"]), float(d["length"]), -float(d["half_width"]), float(d["half_width"]))
	return _arc(d, d["r_in"], d["r_out"], d["a0"], d["a1"])


static func _edge_tris(d: Dictionary, grow: float) -> PackedVector3Array:
	if stance(d["tone"]) == "owned":
		return _own_edge_tris(d, grow)
	var tris := PackedVector3Array()
	if d["form"] == "lane":
		var back: float = d["back"]
		var length: float = d["length"]
		var half: float = d["half_width"]
		var end_grow := minf(grow, UNDERLAY)
		var rail := lane_rail(d)
		for side in [-1.0, 1.0]:
			tris.append_array(_lane_strip(d, -back - end_grow, length + end_grow, side * half - rail - grow, side * half + rail + grow))
		tris.append_array(_lane_strip(d, length - 2.0 * rail - end_grow, length + end_grow, -half, half))
		return tris
	var w := edge_width(d)
	var r_in: float = d["r_in"]
	var r_out: float = d["r_out"]
	var a0: float = d["a0"]
	var a1: float = d["a1"]
	tris.append_array(_arc(d, r_out - w - grow, r_out + grow, a0, a1))
	if r_in > 0.05:
		tris.append_array(_arc(d, r_in - grow, r_in + w + grow, a0, a1))
	if not is_full(d):
		var c: Vector3 = d["centre"]
		for a in [a0, a1]:
			_seg(tris, _at(c, a, r_in), _at(c, a, r_out), w * 0.5 + grow)
	return tris


static func _emit_hostile_ornament(out: Array, d: Dictionary, tone: Color) -> void:
	if lamp() or visual_proto == "before" or visual_proto == "washed_control":
		return
	var base_tris := _hostile_ornament_tris(d, 0.0)
	if base_tris.is_empty():
		return
	var u := minf(underlay_width(), FINE_UNDERLAY) if d.has("fine_lines") else underlay_width()
	if u > 0.001:
		out.append(_mark("teeth_under", "under", Color(Palette.CHARCOAL, UNDERLAY_ALPHA), _hostile_ornament_tris(d, u), {"ornament": true}))
	out.append(_mark("teeth", "base", tone, base_tris, {"ornament": true}))


static func _hostile_ornament_tris(d: Dictionary, grow: float) -> PackedVector3Array:
	var tris := PackedVector3Array()
	if d["form"] == "lane":
		_append_hostile_lane_ornament(tris, d, grow)
	else:
		_append_hostile_ring_ornament(tris, d, edge_width(d), grow)
	return tris


static func _append_hostile_ring_ornament(tris: PackedVector3Array, d: Dictionary, w: float, grow: float) -> void:
	if visual_proto == "before" or visual_proto == "washed_control":
		return
	var c: Vector3 = d["centre"]
	var r_in: float = d["r_in"]
	var r_out: float = d["r_out"]
	var a0: float = d["a0"]
	var a1: float = d["a1"]
	var span := r_out - r_in
	if span < 1.2:
		return
	var open: Array = d.get("open", [])
	if visual_proto == "A":
		var depth := FINE_TOOTH if d.has("fine_lines") else clampf(span * 0.14, TOOTH_DEPTH_MIN, TOOTH_DEPTH_MAX)
		var half_w := depth * TOOTH_HALF_RATIO
		var out_count := clampi(int(round(absf(a1 - a0) * r_out / TOOTH_STEP)), TOOTH_MIN, TOOTH_MAX)
		for i in out_count:
			var a := lerpf(a0, a1, (i + 0.5) / out_count)
			if _is_open(open, a):
				continue
			var inward := Vector3(-cos(a), 0.0, -sin(a))
			_tooth(tris, _at(c, a, r_out - w * 0.85), inward, depth, half_w, grow)
		if r_in > 0.05:
			var in_count := clampi(int(round(absf(a1 - a0) * r_in / TOOTH_STEP)), TOOTH_MIN, TOOTH_MAX)
			for i in in_count:
				var a := lerpf(a0, a1, (i + 0.5) / in_count)
				if _is_open(open, a):
					continue
				var outward := Vector3(cos(a), 0.0, sin(a))
				_tooth(tris, _at(c, a, r_in + w * 0.85), outward, depth, half_w, grow)
	elif visual_proto == "B":
		var inset := minf(0.65, span * 0.16)
		var inner_w := w * 0.55
		tris.append_array(_arc(d, r_out - w - inset - inner_w - grow, r_out - w - inset + grow, a0, a1))
		if r_in > 0.05:
			tris.append_array(_arc(d, r_in + w + inset - grow, r_in + w + inset + inner_w + grow, a0, a1))
	elif visual_proto == "C":
		var hatch_len := minf(0.95, span * 0.22)
		var count := clampi(int(round(absf(a1 - a0) * r_out / 1.8)), 10, 36)
		for i in count:
			var a := lerpf(a0, a1, (i + 0.5) / count)
			if _is_open(open, a):
				continue
			var p0 := _at(c, a, r_out - w * 0.5)
			var p1 := _at(c, a + 0.06, r_out - w - hatch_len)
			_seg(tris, p0, p1, 0.14 + grow * 0.7)
		if r_in > 0.05:
			var in_count := clampi(int(round(absf(a1 - a0) * r_in / 1.8)), 8, 28)
			for i in in_count:
				var a := lerpf(a0, a1, (i + 0.5) / in_count)
				if _is_open(open, a):
					continue
				var p0 := _at(c, a, r_in + w * 0.5)
				var p1 := _at(c, a + 0.06, r_in + w + hatch_len)
				_seg(tris, p0, p1, 0.14 + grow * 0.7)


static func _append_hostile_lane_ornament(tris: PackedVector3Array, d: Dictionary, grow: float) -> void:
	if visual_proto == "before" or visual_proto == "washed_control":
		return
	var back: float = d["back"]
	var length: float = d["length"]
	var half: float = d["half_width"]
	if half < 0.9:
		return
	var dir: Vector3 = Vector3(d["dir"].x, 0.0, d["dir"].z).normalized()
	var right := Vector3.UP.cross(dir).normalized()
	if visual_proto == "A":
		var depth := FINE_TOOTH if d.has("fine_lines") else clampf(half * 0.28, 0.38, 0.78)
		var rail := FINE_EDGE * 0.5 if d.has("fine_lines") else RAIL
		var half_w := depth * TOOTH_HALF_RATIO
		var count := clampi(int(round((length + back) / TOOTH_STEP)), 3, 18)
		for side: float in [-1.0, 1.0]:
			var inward: Vector3 = -right * side
			for i in count:
				var along := lerpf(-back + 0.6, length - CAP - 0.6, (i + 0.5) / count)
				_tooth(tris, _lane_at(d, along, side * (half - rail * 0.8)), inward, depth, half_w, grow)
	elif visual_proto == "B":
		var inset := minf(0.55, half * 0.28)
		var inner_rail := RAIL * 0.55
		for side: float in [-1.0, 1.0]:
			var lat: float = side * (half - RAIL - inset)
			tris.append_array(_lane_strip(d, -back - grow, length - CAP + grow, lat - inner_rail - grow, lat + inner_rail + grow))
	elif visual_proto == "C":
		var hatch_len := minf(0.85, half * 0.35)
		var count := clampi(int(round((length + back) / 1.8)), 4, 24)
		for side: float in [-1.0, 1.0]:
			for i in count:
				var along := lerpf(-back + 0.4, length - CAP - 0.4, (i + 0.5) / count)
				var p0 := _lane_at(d, along, side * (half - RAIL * 0.5))
				var p1 := _lane_at(d, along + 0.45, side * (half - RAIL - hatch_len))
				_seg(tris, p0, p1, 0.14 + grow * 0.7)


static func _tooth(tris: PackedVector3Array, base_center: Vector3, inward: Vector3, depth: float, half_w: float, grow: float) -> void:
	var side := Vector3.UP.cross(inward).normalized()
	var pad := grow * 0.65
	var b0 := base_center - side * (half_w + pad) - inward * pad * 0.4
	var b1 := base_center + side * (half_w + pad) - inward * pad * 0.4
	var tip := base_center + inward * (depth + pad * 1.15)
	tris.append_array(PackedVector3Array([b0, b1, tip]))


static func _own_edge_tris(d: Dictionary, grow: float) -> PackedVector3Array:
	var tris := PackedVector3Array()
	if d["form"] == "lane":
		var back: float = d["back"]
		var length: float = d["length"]
		var half: float = d["half_width"]
		var count := maxi(2, int(round((length + back) / OWN_DASH)))
		for side in [-1.0, 1.0]:
			for i in count:
				tris.append_array(_lane_strip(d, lerpf(-back, length, (i + 0.225) / count) - grow, lerpf(-back, length, (i + 0.775) / count) + grow,
					side * half - RAIL - grow, side * half + RAIL + grow))
		var across := maxi(1, int(round(2.0 * half / OWN_DASH)))
		for i in across:
			tris.append_array(_lane_strip(d, length - CAP - grow, length + grow, lerpf(-half, half, (i + 0.225) / across) - grow,
				lerpf(-half, half, (i + 0.775) / across) + grow))
		return tris
	var w := outline_width(d)
	var r_in: float = d["r_in"]
	var r_out: float = d["r_out"]
	var a0: float = d["a0"]
	var a1: float = d["a1"]
	tris.append_array(_dashes(d, r_out - w * 0.5, w * 0.5 + grow, a0, a1, OWN_DASH))
	if r_in > 0.05:
		tris.append_array(_dashes(d, r_in + w * 0.5, w * 0.5 + grow, a0, a1, OWN_DASH))
	if not is_full(d):
		var c: Vector3 = d["centre"]
		for a in [a0, a1]:
			var n := maxi(2, int(round((r_out - r_in) / OWN_DASH)))
			for i in n:
				_seg(tris, _at(c, a, lerpf(r_in, r_out, (i + 0.225) / n)), _at(c, a, lerpf(r_in, r_out, (i + 0.775) / n)), w * 0.5 + grow)
	return tris


static func _dashed_outline(d: Dictionary, grow: float, period := DASH) -> PackedVector3Array:
	var w := edge_width(d) * 0.5
	if d["form"] == "lane":
		return _dashed_lane(d, w + grow, period)
	var r_in: float = d["r_in"]
	var r_out: float = d["r_out"]
	var a0: float = d["a0"]
	var a1: float = d["a1"]
	var tris := _dashes(d, r_out - w, w + grow, a0, a1, period)
	if r_in > 0.05:
		tris.append_array(_dashes(d, r_in + w, w + grow, a0, a1, period))
	if not is_full(d):
		var c: Vector3 = d["centre"]
		for a in [a0, a1]:
			var count := maxi(2, int(round((r_out - r_in) / period)))
			for i in count:
				var s0 := lerpf(r_in, r_out, (i + 0.225) / count)
				var s1 := lerpf(r_in, r_out, (i + 0.775) / count)
				_seg(tris, _at(c, a, s0), _at(c, a, s1), w + grow)
	return tris


static func _dashed_lane(d: Dictionary, half: float, period := DASH) -> PackedVector3Array:
	var tris := PackedVector3Array()
	var back: float = d["back"]
	var length: float = d["length"]
	var width: float = d["half_width"]
	var count := maxi(2, int(round((length + back) / period)))
	for side in [-1.0, 1.0]:
		for i in count:
			_seg(tris, _lane_at(d, lerpf(-back, length, (i + 0.225) / count), side * width),
				_lane_at(d, lerpf(-back, length, (i + 0.775) / count), side * width), half)
	var across := maxi(1, int(round(2.0 * width / period)))
	for i in across:
		_seg(tris, _lane_at(d, length, lerpf(-width, width, (i + 0.225) / across)),
			_lane_at(d, length, lerpf(-width, width, (i + 0.775) / across)), half)
	return tris


static func _dashes(d: Dictionary, r: float, half: float, a0: float, a1: float, period := DASH) -> PackedVector3Array:
	var tris := PackedVector3Array()
	var count := maxi(3, int(round(absf(a1 - a0) * r / period)))
	for i in count:
		var b0 := lerpf(a0, a1, (i + 0.225) / count)
		var b1 := lerpf(a0, a1, (i + 0.775) / count)
		tris.append_array(_arc(d, r - half, r + half, b0, b1))
	return tris


static func _arc(d: Dictionary, r0: float, r1: float, a0: float, a1: float) -> PackedVector3Array:
	if d.has("ground_strike") and r1 - r0 > 1.0:
		var bands := PackedVector3Array()
		while r0 < r1:
			bands.append_array(_arc_strip(d, r0, minf(r0 + 1.0, r1), a0, a1))
			r0 += 1.0
		return bands
	return _arc_strip(d, r0, r1, a0, a1)


static var _unit_cos := PackedFloat32Array()
static var _unit_sin := PackedFloat32Array()


static func _ensure_unit_circle() -> void:
	if _unit_cos.size() == SEGMENTS + 1:
		return
	_unit_cos.resize(SEGMENTS + 1)
	_unit_sin.resize(SEGMENTS + 1)
	for i in SEGMENTS + 1:
		var a := TAU * float(i) / float(SEGMENTS)
		_unit_cos[i] = cos(a)
		_unit_sin[i] = sin(a)


static func _arc_strip(d: Dictionary, r0: float, r1: float, a0: float, a1: float) -> PackedVector3Array:
	var tris := PackedVector3Array()
	r0 = maxf(0.0, r0)
	if r1 <= r0:
		return tris
	var c: Vector3 = d["centre"]
	var cx := c.x
	var cz := c.z
	var open: Array = d.get("open", [])
	var has_open := open.size() == SEGMENTS
	var span := a1 - a0
	var full_lut := a0 == 0.0 and is_equal_approx(a1, TAU)
	var segs := SEGMENTS if full_lut else maxi(1, int(ceil(absf(span) / TAU * SEGMENTS - 0.001)))
	if full_lut:
		_ensure_unit_circle()
	tris.resize(segs * 6)
	var write := 0
	var b0 := a0
	var c0 := _unit_cos[0] if full_lut else cos(b0)
	var s0 := _unit_sin[0] if full_lut else sin(b0)
	for i in segs:
		var b1 := a0 + span * (i + 1) / segs
		var c1 := _unit_cos[i + 1] if full_lut else cos(b1)
		var s1 := _unit_sin[i + 1] if full_lut else sin(b1)
		if not has_open or not open[i if full_lut else int(floor(wrapf((b0 + b1) * 0.5, 0.0, TAU) / TAU * SEGMENTS)) % SEGMENTS]:
			var a := Vector3(cx + c0 * r0, 0.0, cz + s0 * r0)
			var b := Vector3(cx + c0 * r1, 0.0, cz + s0 * r1)
			var p := Vector3(cx + c1 * r1, 0.0, cz + s1 * r1)
			var q := Vector3(cx + c1 * r0, 0.0, cz + s1 * r0)
			tris[write] = a
			tris[write + 1] = b
			tris[write + 2] = p
			tris[write + 3] = a
			tris[write + 4] = p
			tris[write + 5] = q
			write += 6
		b0 = b1
		c0 = c1
		s0 = s1
	if write < tris.size():
		tris.resize(write)
	return tris


static func _is_open(open: Array, angle: float) -> bool:
	if open.size() != SEGMENTS:
		return false
	return open[int(floor(wrapf(angle, 0.0, TAU) / TAU * SEGMENTS)) % SEGMENTS]


static func _lane_strip(d: Dictionary, from: float, to: float, left: float, right: float) -> PackedVector3Array:
	var tris := PackedVector3Array()
	if to <= from:
		return tris
	var c: Vector3 = d["centre"]
	var dir: Vector3 = d["dir"]
	var side := Vector3.UP.cross(dir).normalized()
	var left_v := side * left
	var right_v := side * right
	var steps := maxi(1, int(ceil((to - from) / LANE_STEP)))
	tris.resize(steps * 6)
	var write := 0
	for i in steps:
		var t0 := lerpf(from, to, float(i) / steps)
		var t1 := lerpf(from, to, float(i + 1) / steps)
		var b0 := c + dir * t0
		var b1 := c + dir * t1
		var a := Vector3(b0.x + left_v.x, 0.0, b0.z + left_v.z)
		var b := Vector3(b0.x + right_v.x, 0.0, b0.z + right_v.z)
		var p := Vector3(b1.x + right_v.x, 0.0, b1.z + right_v.z)
		var q := Vector3(b1.x + left_v.x, 0.0, b1.z + left_v.z)
		tris[write] = a
		tris[write + 1] = b
		tris[write + 2] = p
		tris[write + 3] = a
		tris[write + 4] = p
		tris[write + 5] = q
		write += 6
	return tris


static func _lane_at(d: Dictionary, along: float, lateral: float) -> Vector3:
	var c: Vector3 = d["centre"]
	var dir: Vector3 = d["dir"]
	var p := c + dir * along + Vector3.UP.cross(dir).normalized() * lateral
	return Vector3(p.x, 0.0, p.z)


static func _chevron(tris: PackedVector3Array, tip: Vector3, forward: Vector3, half: float) -> void:
	var side := Vector3.UP.cross(forward).normalized()
	for s in [-1.0, 1.0]:
		_seg(tris, tip, tip - forward * CHEVRON_DEPTH + side * s * CHEVRON_HALF, half)


static func _at(c: Vector3, angle: float, r: float) -> Vector3:
	return Vector3(c.x + cos(angle) * r, 0.0, c.z + sin(angle) * r)


static func _seg(tris: PackedVector3Array, p: Vector3, q: Vector3, half: float) -> void:
	var along := Vector3(q.x - p.x, 0.0, q.z - p.z)
	if along.length() < 0.001:
		return
	var side := Vector3.UP.cross(along.normalized()) * half
	var a := Vector3(p.x, 0.0, p.z)
	var b := Vector3(q.x, 0.0, q.z)
	_quad(tris, a - side, a + side, b + side, b - side)


static func _wall(tris: PackedVector3Array, p: Vector3, q: Vector3, h0: float, h1: float) -> void:
	_quad(tris, Vector3(p.x, h0, p.z), Vector3(p.x, h1, p.z), Vector3(q.x, h1, q.z), Vector3(q.x, h0, q.z))


static func _quad(tris: PackedVector3Array, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	var n := tris.size()
	tris.resize(n + 6)
	tris[n] = a
	tris[n + 1] = b
	tris[n + 2] = c
	tris[n + 3] = a
	tris[n + 4] = c
	tris[n + 5] = d


class Painter:
	extends Node3D

	var ground := Callable()
	var ground_many := Callable()
	var flat_ground := false
	var floor_y := 0.0
	var lift := 0.2
	var driven := false
	var centre := Vector3.ZERO
	var heading := Vector2(0.0, -1.0)
	var motion_class := "fill"
	var area_class := "area"
	var _live := false
	var _governed := {}
	var _layers := {}
	var _driven_values := {}
	var _last_pull_cam := Vector3.INF
	var _bound_host: MeshInstance3D
	var _bound_proxy: VisibleOnScreenNotifier3D
	var _batched := {}
	var _layer_tints := {}
	var _exact_heights := {}
	var _ground_planar := false
	var _plane_fit_done := false
	var _plane_cx := 0.0
	var _plane_cz := 0.0
	var _plane_y0 := 0.0
	var _plane_sx := 0.0
	var _plane_sz := 0.0
	var _pending_motion: Array = []
	var _has_pending_motion := false
	var _batch_hidden := false

	static var batching_enabled := true
	static var _batch_pool

	static func _ensure_pool(tree: SceneTree):
		if tree == null or tree.root == null:
			return null
		if is_instance_valid(_batch_pool) and _batch_pool.is_inside_tree() and _batch_pool.get_tree() == tree:
			return _batch_pool
		if is_instance_valid(_batch_pool):
			if _batch_pool.is_inside_tree():
				_batch_pool.get_parent().remove_child(_batch_pool)
			_batch_pool.free()
		var pool := BatchPool.new()
		pool.name = "ThreatBatchPool"
		pool.process_mode = Node.PROCESS_MODE_ALWAYS
		tree.root.add_child(pool)
		_batch_pool = pool
		return pool

	static func _current_pool():
		return _batch_pool if is_instance_valid(_batch_pool) else null

	static var _stripes := {}
	# Godot frees a shader when its last material referencing it is freed (~5 ms compile hitch).
	static var _held_looks := {}
	static var _look := ""

	static func look_now() -> String:
		if _look == "":
			var flags := Tuning.new()
			flags.apply_cmdline("launch")
			_look = flags.option(Tuning.FLAGS[TELEGRAPH_FLAG][0])
		return _look

	static func haze_on() -> bool:
		return look_now() != "classic"

	static func soft_on() -> bool:
		return look_now() in ["clear", "edges", "tape", "lamp"]

	# Paint goes no further up a wall than the blow whose floor `reach` laid.
	func hold(reach, raw: Callable, many := Callable()) -> void:
		ground = func(point: Vector3) -> float: return reach.held(point, float(raw.call(point)), raw)
		if many.is_valid():
			ground_many = func(points: PackedVector2Array) -> PackedFloat64Array:
				var heights: PackedFloat64Array = many.call(points)
				for i in heights.size():
					heights[i] = reach.held(Vector3(points[i].x, 0.0, points[i].y), heights[i], raw)
				return heights

	static func lamp_on() -> bool:
		return look_now() == "lamp"

	static func striped_on() -> bool:
		return look_now() in ["classic", "tape", "lamp"]

	static var _materials := {}
	static var materials_built := 0
	static var _warmed := false

	static func mark_key(fill_class: String, stripes: bool, priority: int, governed: bool) -> String:
		# Crowd warnings share one material. The instance selects a density-scaled fill or an exempt rim.
		if fill_class == "crowd":
			governed = false
		return "%s/%s/%d/%s/%s" % [fill_class, stripes, priority, governed, look_now() if lamp_on() else str(soft_on())]

	static func mark_material(fill_class: String, stripes: bool, priority: int, governed: bool) -> ShaderMaterial:
		var depth := soft_on()
		var key := mark_key(fill_class, stripes, priority, governed)
		if _materials.has(key):
			return _materials[key]
		var code := "shader_type spatial;\n"
		if stripes:
			code += "#define STRIPES\n"
		if depth:
			code += "#define DEPTH_AWARE\n"
		if FILL_STENCIL.has(fill_class):
			code += "stencil_mode read, write, compare_not_equal, %d;\n" % FILL_STENCIL[fill_class]
		if fill_class == "crowd":
			code += "#include \"res://assets/shaders/horde_lane.gdshaderinc\"\n"
		else:
			code += "#include \"res://assets/shaders/telegraph_mark.gdshaderinc\"\n"
		var shader := Shader.new()
		shader.code = code
		var mat := ShaderMaterial.new()
		mat.shader = shader
		mat.render_priority = priority
		mat.set_shader_parameter("lens", Vector2(FENCE_CLEAR, FENCE_FULL) if fill_class == "fence" else Vector2(LENS_CLEAR, LENS_FULL))
		mat.set_shader_parameter("ink_col", Palette.CHARCOAL)
		mat.set_shader_parameter("flash_scale", FlashGuard.info(1.0))
		if depth:
			mat.set_shader_parameter("depth_pull", DEPTH_PULL)
		if fill_class == "crowd":
			mat.set_shader_parameter("hazard_col", Palette.HAZARD)
			mat.set_shader_parameter("floor_dot", Tuning.MAX_SLOPE_DOT)
			mat.set_shader_parameter("stripe_lamp", 1.0 if lamp_on() else 0.0)
		else:
			mat.set_shader_parameter("governed", 1.0 if governed else 0.0)
			mat.set_shader_parameter("is_fill", 1.0 if fill_class in ["fill", "run", "swept"] else 0.0)
			mat.set_shader_parameter("is_fence", 1.0 if fill_class == "fence" else 0.0)
		if stripes and fill_class != "crowd":
			mat.set_shader_parameter("texture_albedo", stripe_texture())
			mat.set_shader_parameter("uv1_scale", Vector3.ONE / (STRIPE_PITCH * sqrt(2.0)))
			mat.set_shader_parameter("stripe_pitch", LAMP_STRIPE_PITCH if lamp_on() else STRIPE_PITCH)
			mat.set_shader_parameter("stripe_lamp", 1.0 if lamp_on() else 0.0)
			mat.set_shader_parameter("stripe_tape", 1.0 if soft_on() else 0.0)
			mat.set_shader_parameter("tape_dark", Color(TAPE_SHADE, TAPE_SHADE, TAPE_SHADE))
			mat.set_shader_parameter("tape_share", TAPE_SHARE)
			mat.set_shader_parameter("hazard_col", Palette.HAZARD)
		_materials[key] = mat
		materials_built += 1
		return mat

	static func warm_keys() -> Array:
		var keys := []
		# Only driven stripe layers use a fill stencil. Their texture follows the active look.
		var stripes := striped_on()
		for fill_class in FILL_STENCIL:
			if fill_class == "crowd":
				if soft_on():
					keys.append([fill_class, stripes, PRIORITY, false])
				continue
			for governed in [false, true]:
				keys.append([fill_class, stripes, LIVE_PRIORITY if fill_class == "live" else PRIORITY, governed])
		keys.append(["", false, LINE_UNDER_PRIORITY, false])
		keys.append(["", false, LINE_PRIORITY, false])
		if soft_on():
			keys.append(["", false, PRIORITY, false])
			keys.append(["fence", false, LINE_PRIORITY, false])
			if striped_on():
				keys.append(["", true, PRIORITY, false])
		return keys

	static func warm_up(parent: Node) -> Node3D:
		if _warmed or parent == null:
			return null
		_warmed = true
		return warm_env(parent)

	static func warm_during_menu(parent: Node) -> void:
		if _warmed or parent == null or not parent.is_inside_tree():
			return
		_warmed = true
		var keys := warm_keys()
		for i in keys.size():
			await parent.get_tree().process_frame
			if not is_instance_valid(parent) or not parent.is_inside_tree():
				return
			var holder := mount_warm_env(parent, [keys[i]], i == keys.size() - 1)
			_free_after_frames(holder, 3)

	static func warm_env(parent: Node) -> Node3D:
		var holder := mount_warm_env(parent)
		if holder != null:
			_free_after_frames(holder, 3)
		return holder

	static func mount_warm_env(parent: Node, keys := [], with_lines := true) -> Node3D:
		if parent == null or not parent.is_inside_tree():
			return null
		var holder := Node3D.new()
		parent.add_child(holder)
		var formats := [true, false] if soft_on() else [true]
		for pair in _cross(warm_keys() if keys.is_empty() else keys, formats):
			var key: Array = pair[0]
			var custom: bool = pair[1]
			var arrays := []
			arrays.resize(Mesh.ARRAY_MAX)
			arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3.ZERO, Vector3(0.01, 0.0, 0.0), Vector3(0.0, 0.0, 0.01)])
			arrays[Mesh.ARRAY_COLOR] = PackedColorArray([Color.WHITE, Color.WHITE, Color.WHITE])
			var flags := 0
			if custom:
				arrays[Mesh.ARRAY_CUSTOM0] = PackedFloat32Array([0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0])
				arrays[Mesh.ARRAY_CUSTOM1] = PackedFloat32Array([0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0])
				flags = (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) \
					| (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT)
			var mesh := ArrayMesh.new()
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, flags)
			var instance := MeshInstance3D.new()
			instance.top_level = true
			instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			instance.extra_cull_margin = 16384.0
			instance.mesh = mesh
			instance.material_override = mark_material(key[0], key[1], key[2], key[3])
			instance.sorting_offset = FILL_SORT.get(key[0], 0.0)
			instance.set_instance_shader_parameter("centre", Vector3.ZERO)
			instance.set_instance_shader_parameter("heading", Vector2(0.0, -1.0))
			instance.set_instance_shader_parameter("clip", Vector4.ZERO)
			instance.set_instance_shader_parameter("alpha_scale", 0.0)
			holder.add_child(instance)
		if not with_lines:
			return holder
		var tri_arrays := []
		tri_arrays.resize(Mesh.ARRAY_MAX)
		tri_arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3.ZERO, Vector3(0.01, 0.0, 0.0), Vector3(0.0, 0.0, 0.01)])
		tri_arrays[Mesh.ARRAY_COLOR] = PackedColorArray([Color.WHITE, Color.WHITE, Color.WHITE])
		var tri_mesh := ArrayMesh.new()
		tri_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, tri_arrays)
		for rp in [PRIORITY, LINE_PRIORITY, LINE_UNDER_PRIORITY]:
			for nd in [true, false]:
				var smat := StandardMaterial3D.new()
				smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				smat.cull_mode = BaseMaterial3D.CULL_DISABLED
				smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				smat.no_depth_test = nd
				smat.vertex_color_use_as_albedo = true
				smat.vertex_color_is_srgb = true
				smat.render_priority = rp
				smat.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
				smat.distance_fade_min_distance = LENS_CLEAR
				smat.distance_fade_max_distance = LENS_FULL
				_held_looks["warm_%d_%s" % [rp, str(nd)]] = smat
				var si := MeshInstance3D.new()
				si.top_level = true
				si.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				si.extra_cull_margin = 16384.0
				si.mesh = tri_mesh
				si.material_override = smat
				holder.add_child(si)
		return holder

	static func _cross(keys: Array, formats: Array) -> Array:
		var out := []
		for key in keys:
			for custom in formats:
				if not custom and FILL_STENCIL.has(key[0]):
					continue
				out.append([key, custom])
		return out

	static func _free_after_frames(node: Node, frames: int) -> void:
		var tree := node.get_tree()
		if tree == null:
			return
		var drawn := 0
		for _i in 8:
			await tree.process_frame
			if Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME) > 0:
				drawn += 1
				if drawn >= frames:
					break
		if is_instance_valid(node):
			node.queue_free()

	static func stripe_texture() -> ImageTexture:
		var tape := soft_on()
		if not _stripes.has(tape):
			var size := 128
			var image := Image.create_empty(size, size, false, Image.FORMAT_RGBA8)
			var light := Color.WHITE if tape else Palette.HAZARD
			var dark := Color(TAPE_SHADE, TAPE_SHADE, TAPE_SHADE) if tape else Palette.CHARCOAL
			var band := int(round(size * (1.0 - TAPE_SHARE))) if tape else size / 2
			for y in size:
				for x in size:
					image.set_pixel(x, y, light if (x + y) % size < band else dark)
			image.generate_mipmaps()
			_stripes[tape] = ImageTexture.create_from_image(image)
		return _stripes[tape]

	func _notification(what: int) -> void:
		if what == NOTIFICATION_EXIT_TREE:
			_release_all_batched()
		elif what == NOTIFICATION_VISIBILITY_CHANGED:
			if not is_inside_tree():
				return
			var shown := visible and is_visible_in_tree()
			if not shown and not _batch_hidden:
				_hide_all_batched()
			elif shown and _batch_hidden:
				_restore_all_batched()

	static func prepare_lane(host: Node) -> void:
		if not batching_enabled or not host.is_inside_tree():
			return
		var pool = _ensure_pool(host.get_tree())
		for priority in [LINE_UNDER_PRIORITY, LINE_PRIORITY]:
			pool.warm_lane(host, "", priority, soft_on(), _batch_cfg(""))
		pool.warm_lane(host, "fence", LINE_PRIORITY, soft_on(), _batch_cfg("fence"))

	static func _batch_cfg(layer: String) -> Dictionary:
		return {
			"lens": Vector2(FENCE_CLEAR, FENCE_FULL) if layer == "fence" else Vector2(LENS_CLEAR, LENS_FULL),
			"ink_col": Palette.CHARCOAL,
			"depth_pull": DEPTH_PULL,
			"stripe_pitch": LAMP_STRIPE_PITCH if lamp_on() else STRIPE_PITCH,
			"stripe_lamp": 1.0 if lamp_on() else 0.0,
			"tape_dark": Color(TAPE_SHADE, TAPE_SHADE, TAPE_SHADE),
			"tape_share": TAPE_SHARE,
			"hazard_col": Palette.HAZARD,
		}

	static func _mul_color(a: Color, b: Color) -> Color:
		return Color(a.r * b.r, a.g * b.g, a.b * b.b, a.a * b.a)

	func _release_all_batched() -> void:
		var pool = _current_pool()
		if pool != null:
			pool.unmark_dirty(self)
			for info in _batched.values():
				if info["submitted"]:
					pool.remove(info["key"], info["id"])
		_batched.clear()
		_has_pending_motion = false
		_pending_motion.clear()
		_batch_hidden = false

	func _hide_all_batched() -> void:
		_batch_hidden = true
		var pool = _current_pool()
		if pool != null:
			pool.unmark_dirty(self)
			for info in _batched.values():
				if info["submitted"]:
					pool.remove(info["key"], info["id"])
					info["submitted"] = false

	func _restore_all_batched() -> void:
		_batch_hidden = false
		var pool = _ensure_pool(get_tree())
		if pool == null:
			return
		for layer in _batched:
			_push_batched_entry(pool, layer, _batched[layer])
		if _has_pending_motion:
			pool.mark_dirty(self)

	func _remove_batched_layer(layer: String) -> void:
		if not _batched.has(layer):
			return
		var info: Dictionary = _batched[layer]
		var pool = _current_pool()
		if pool != null and info["submitted"]:
			pool.remove(info["key"], info["id"])
		_batched.erase(layer)

	func _sync_bound_proxy() -> void:
		var merged := AABB()
		var has_any := false
		for info in _batched.values():
			var box: AABB = info["aabb"]
			if box.size != Vector3.ZERO:
				merged = merged.merge(box) if has_any else box
				has_any = true
		if not has_any:
			if _bound_proxy != null:
				_bound_proxy.visible = false
				_bound_proxy.aabb = AABB()
			return
		if _bound_proxy == null:
			_bound_host = MeshInstance3D.new()
			_bound_host.top_level = true
			_bound_host.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(_bound_host)
			_bound_proxy = VisibleOnScreenNotifier3D.new()
			_bound_proxy.top_level = true
			_bound_host.add_child(_bound_proxy)
		_bound_proxy.aabb = merged
		_bound_proxy.visible = true

	func invalidate_ground() -> void:
		_exact_heights.clear()
		_ground_planar = false
		_plane_fit_done = false

	func _fit_ground_plane() -> void:
		if _plane_fit_done:
			return
		_plane_fit_done = true
		if flat_ground:
			_ground_planar = true
			_plane_cx = centre.x
			_plane_cz = centre.z
			_plane_y0 = floor_y
			_plane_sx = 0.0
			_plane_sz = 0.0
			return
		var n := _exact_heights.size()
		if n < 3:
			_ground_planar = false
			return
		var mx := 0.0
		var mz := 0.0
		var my := 0.0
		for k: Vector2 in _exact_heights:
			mx += k.x
			mz += k.y
			my += float(_exact_heights[k])
		var inv_n := 1.0 / float(n)
		mx *= inv_n
		mz *= inv_n
		my *= inv_n
		var sxx := 0.0
		var sxz := 0.0
		var szz := 0.0
		var sxy := 0.0
		var szy := 0.0
		for k: Vector2 in _exact_heights:
			var dx := k.x - mx
			var dz := k.y - mz
			var dy := float(_exact_heights[k]) - my
			sxx += dx * dx
			sxz += dx * dz
			szz += dz * dz
			sxy += dx * dy
			szy += dz * dy
		var det := sxx * szz - sxz * sxz
		var sx := 0.0
		var sz := 0.0
		if absf(det) >= 1.0e-4:
			sx = (szz * sxy - sxz * szy) / det
			sz = (sxx * szy - sxz * sxy) / det
		var max_err := 0.0
		for k: Vector2 in _exact_heights:
			var pred := my + sx * (k.x - mx) + sz * (k.y - mz)
			max_err = maxf(max_err, absf(float(_exact_heights[k]) - pred))
		if max_err <= 0.22:
			_ground_planar = true
			_plane_cx = mx
			_plane_cz = mz
			_plane_y0 = my
			_plane_sx = sx
			_plane_sz = sz
		else:
			_ground_planar = false

	func flush_deferred() -> void:
		if not _has_pending_motion:
			return
		_has_pending_motion = false
		var pending := _pending_motion
		_pending_motion = []
		if not is_inside_tree() or not visible or not is_visible_in_tree():
			return
		_paint_batched(pending, MOTION_LAYERS, true)

	func _push_batched_entry(pool, layer: String, info: Dictionary) -> void:
		var tinted: bool = info["tinted"]
		var tint_col: Color = _layer_tints.get(layer, Color(0.0, 0.0, 0.0, 0.0) if layer == "fill" else Color.WHITE) if tinted else Color.WHITE
		if tint_col.a <= 0.001:
			if info["submitted"]:
				pool.remove(info["key"], info["id"])
				info["submitted"] = false
			return
		var cfg := _batch_cfg(layer)
		var shape: String = info["shape"]
		var kind: String = info["kind"]
		var stripes: bool = info["stripes"]
		var priority: int = info["priority"]
		var soft: bool = info["soft"]
		var sort_off: float = info["sort"]
		if shape == "rad":
			var col := _mul_color(info["tone"], tint_col)
			pool.submit_radial(info["key"], info["id"], info["xf"], col, info["custom"], kind, stripes, priority, soft, sort_off, cfg)
			info["submitted"] = true
		elif shape == "quad":
			var col := _mul_color(info["tone"], tint_col)
			pool.submit_quad(info["key"], info["id"], info["xf"], col, kind, stripes, priority, soft, sort_off, cfg)
			info["submitted"] = true
		else:
			var packed: PackedFloat32Array = info["packed"] if not tinted else BatchPool.pack_tris(info["raw_verts"], info["raw_colors"], tint_col, layer == "fence", info["raw_rel_y"])
			pool.submit_tris(info["key"], info["id"], packed, int(info["verts"]) / 3, kind, stripes, priority, soft, sort_off, cfg)
			info["submitted"] = true

	# Adjacent triangles and stacked warning layers share floor samples. Keep vertex order.
	func _sample_heights(all: Array, layers: Array, cache: bool) -> PackedFloat64Array:
		var indices := {}
		var keys := PackedVector2Array()
		var order := PackedInt32Array()
		for layer in layers:
			for mark in all:
				if mark["layer"] != layer or mark["abs"]:
					continue
				var tris: PackedVector3Array = mark["tris"]
				for v in tris:
					var pt := Vector2(v.x, v.z)
					if not indices.has(pt):
						indices[pt] = keys.size()
						keys.append(pt)
					order.append(indices[pt])
		var result := PackedFloat64Array()
		if keys.is_empty():
			return result
		var heights: PackedFloat64Array = ground_many.call(keys)
		if heights.size() != keys.size():
			return result
		result.resize(order.size())
		for k in order.size():
			var idx := order[k]
			result[k] = heights[idx]
			if cache:
				var pt := keys[idx]
				_exact_heights[pt] = heights[idx]
		return result

	func _paint_batched(all: Array, layers: Array, is_motion: bool) -> void:
		var pool = _ensure_pool(get_tree())
		if pool == null:
			return
		var shown := visible and is_visible_in_tree()
		if is_motion and not _ground_planar:
			_exact_heights.clear()
		var batch_ys := PackedFloat64Array()
		if not flat_ground and not _ground_planar and ground_many.is_valid():
			batch_ys = _sample_heights(all, layers, true)
		var use_batch := not batch_ys.is_empty()
		var ground_checked := false
		var has_ground := false
		var y_read := 0
		var flat_y := floor_y + lift
		var soft := soft_on()
		var striped := striped_on()
		var bounds_dirty := false
		for layer in layers:
			var layer_marks: Array = []
			var total := 0
			for m in all:
				if m["layer"] == layer:
					var sz := (m["tris"] as PackedVector3Array).size()
					if sz > 0:
						layer_marks.append(m)
						total += sz
			if total == 0:
				if _batched.has(layer):
					_remove_batched_layer(layer)
					bounds_dirty = true
				continue
			var stripes: bool = layer.begins_with("stripe") and striped
			var kind := "fence" if layer == "fence" else ("fill" if layer == "stripe_motion" else "")
			var priority := _priority(layer)
			var sort_off := CRACK_SORT if layer == "crack" else 0.0
			var tinted: bool = layer in TINTED_LAYERS
			var single: Dictionary = layer_marks[0] if layer_marks.size() == 1 else {}
			var can_planar := _ground_planar and layer_marks.size() == 1 and not bool(single["abs"])
			if can_planar and single.has("batch_rad"):
				var rad: Array = single["batch_rad"]
				var c: Vector3 = rad[0]
				var r0: float = rad[1]
				var r1: float = rad[2]
				var a0: float = rad[3]
				var a1: float = rad[4]
				if r1 <= r0:
					if _batched.has(layer):
						_remove_batched_layer(layer)
						bounds_dirty = true
					continue
				var cy := _plane_y0 + _plane_sx * (c.x - _plane_cx) + _plane_sz * (c.z - _plane_cz) + lift
				var xf := BatchPool.radial_transform(c.x, cy, c.z, _plane_sx, _plane_sz, r1)
				var custom := Color(r0 / r1, a0, a1 - a0, 0.0)
				var dy_span := r1 * (absf(_plane_sx) + absf(_plane_sz)) + 0.1
				var box := AABB(Vector3(c.x - r1, cy - dy_span, c.z - r1), Vector3(r1 * 2.0, dy_span * 2.0, r1 * 2.0))
				var bkey := "rad|%s|%s|%d|%s|%.0f" % [kind, str(stripes), priority, str(soft), sort_off]
				var entry_id := _reuse_or_alloc_entry(pool, layer, bkey)
				var info := {"key": bkey, "id": entry_id, "verts": total, "aabb": box, "shape": "rad",
					"tinted": tinted, "xf": xf, "custom": custom, "tone": single["tone"],
					"kind": kind, "stripes": stripes, "priority": priority, "soft": soft, "sort": sort_off,
					"submitted": _batched.has(layer) and bool(_batched[layer]["submitted"]) and _batched[layer]["key"] == bkey}
				_batched[layer] = info
				if shown:
					_push_batched_entry(pool, layer, info)
				bounds_dirty = true
				continue
			if can_planar and single.has("batch_quad"):
				var qd: Array = single["batch_quad"]
				var c: Vector3 = qd[0]
				var dir: Vector3 = qd[1]
				var from_m: float = qd[2]
				var to_m: float = qd[3]
				var left_m: float = qd[4]
				var right_m: float = qd[5]
				var xf := BatchPool.quad_transform(c, dir, from_m, to_m, left_m, right_m, _plane_y0 + lift, _plane_cx, _plane_cz, _plane_sx, _plane_sz)
				var p00 := xf * Vector3(0.0, 0.0, -1.0)
				var p01 := xf * Vector3(0.0, 0.0, 1.0)
				var p10 := xf * Vector3(1.0, 0.0, -1.0)
				var p11 := xf * Vector3(1.0, 0.0, 1.0)
				var box := AABB(p00, Vector3.ZERO).expand(p01).expand(p10).expand(p11)
				if box.size.y < 0.05:
					box.size.y = 0.05
				var bkey := "quad|%s|%s|%d|%s|%.0f" % [kind, str(stripes), priority, str(soft), sort_off]
				var entry_id := _reuse_or_alloc_entry(pool, layer, bkey)
				var info := {"key": bkey, "id": entry_id, "verts": total, "aabb": box, "shape": "quad",
					"tinted": tinted, "xf": xf, "tone": single["tone"],
					"kind": kind, "stripes": stripes, "priority": priority, "soft": soft, "sort": sort_off,
					"submitted": _batched.has(layer) and bool(_batched[layer]["submitted"]) and _batched[layer]["key"] == bkey}
				_batched[layer] = info
				if shown:
					_push_batched_entry(pool, layer, info)
				bounds_dirty = true
				continue
			var verts := PackedVector3Array()
			verts.resize(total)
			var colors := PackedColorArray()
			colors.resize(total)
			var is_fence: bool = layer == "fence"
			var rel_y := PackedFloat32Array()
			if is_fence:
				rel_y.resize(total)
			var fill_single := layer_marks.size() == 1
			if fill_single:
				colors.fill(layer_marks[0]["tone"])
			var write := 0
			for m in layer_marks:
				var tone: Color = m["tone"]
				var absolute: bool = m["abs"]
				var mtris: PackedVector3Array = m["tris"]
				var mlen := mtris.size()
				if is_fence:
					for k in mlen:
						rel_y[write + k] = mtris[k].y
				if absolute:
					for k in mlen:
						verts[write + k] = mtris[k]
				elif flat_ground:
					for k in mlen:
						var v := mtris[k]
						verts[write + k] = Vector3(v.x, flat_y + v.y, v.z)
				elif _ground_planar:
					for k in mlen:
						var v := mtris[k]
						var hy := _plane_y0 + _plane_sx * (v.x - _plane_cx) + _plane_sz * (v.z - _plane_cz)
						verts[write + k] = Vector3(v.x, hy + lift + v.y, v.z)
				elif use_batch:
					for k in mlen:
						var v := mtris[k]
						verts[write + k] = Vector3(v.x, batch_ys[y_read + k] + lift + v.y, v.z)
					y_read += mlen
				else:
					if not ground_checked:
						ground_checked = true
						has_ground = ground.is_valid()
					for k in mlen:
						var v := mtris[k]
						var key := Vector2(v.x, v.z)
						var h: float
						if _exact_heights.has(key):
							h = float(_exact_heights[key])
						else:
							h = float(ground.call(Vector3(v.x, floor_y, v.z))) if has_ground else floor_y
							_exact_heights[key] = h
						verts[write + k] = Vector3(v.x, h + lift + v.y, v.z)
				if not fill_single:
					for k in mlen:
						colors[write + k] = tone
				write += mlen
			var vmin := verts[0]
			var vmax := verts[0]
			for k in range(1, total):
				var p := verts[k]
				vmin = vmin.min(p)
				vmax = vmax.max(p)
			var box := AABB(vmin, (vmax - vmin).max(Vector3(0.01, 0.01, 0.01)))
			var bkey := "tri|%s|%s|%d|%s|%.0f" % [kind, str(stripes), priority, str(soft), sort_off]
			var entry_id := _reuse_or_alloc_entry(pool, layer, bkey)
			var info := {"key": bkey, "id": entry_id, "verts": total, "aabb": box, "shape": "tri",
				"tinted": tinted, "kind": kind, "stripes": stripes, "priority": priority, "soft": soft, "sort": sort_off,
				"submitted": _batched.has(layer) and bool(_batched[layer]["submitted"]) and _batched[layer]["key"] == bkey}
			if tinted:
				info["raw_verts"] = verts
				info["raw_colors"] = colors
				info["raw_rel_y"] = rel_y
			else:
				info["packed"] = BatchPool.pack_tris(verts, colors, Color.WHITE, is_fence, rel_y)
			_batched[layer] = info
			if shown:
				_push_batched_entry(pool, layer, info)
			bounds_dirty = true
		if not is_motion and not _plane_fit_done and ("under" in layers or "base" in layers or "stripe" in layers):
			_fit_ground_plane()
		if bounds_dirty:
			_sync_bound_proxy()

	func _reuse_or_alloc_entry(pool, layer: String, bkey: String) -> int:
		if _batched.has(layer):
			var prev: Dictionary = _batched[layer]
			if prev["key"] == bkey:
				return int(prev["id"])
			if pool != null and prev["submitted"]:
				pool.remove(prev["key"], prev["id"])
		return pool.alloc_entry_id()

	func paint(all: Array, layers: Array) -> void:
		if not flat_ground and not _ground_planar and ground.is_valid():
			all = GroundMark.new().fit(all, ground, ground_many, lift)
		if batching_enabled and is_inside_tree():
			var driven_list: Array = []
			var batch_list: Array = []
			for layer in layers:
				if _is_driven(layer):
					driven_list.append(layer)
				else:
					batch_list.append(layer)
			if driven_list.is_empty() and batch_list == MOTION_LAYERS:
				_pending_motion = all
				_has_pending_motion = true
				var pool = _ensure_pool(get_tree())
				if pool != null and visible and is_visible_in_tree():
					pool.mark_dirty(self)
				return
			if not batch_list.is_empty():
				_paint_batched(all, batch_list, false)
			if driven_list.is_empty():
				return
			layers = driven_list
		var batch_ys := PackedFloat64Array()
		if not flat_ground and ground_many.is_valid():
			batch_ys = _sample_heights(all, layers, false)
		var use_batch := not batch_ys.is_empty()
		var heights := {}
		var ground_checked := false
		var has_ground := false
		var y_read := 0
		var flat_y := floor_y + lift
		for layer in layers:
			var custom := _is_driven(layer)
			var total := 0
			var mark_count := 0
			var single_tone := Color.WHITE
			for m in all:
				if m["layer"] == layer:
					total += (m["tris"] as PackedVector3Array).size()
					mark_count += 1
					single_tone = m["tone"]
			if total == 0:
				if layer == "fence" and not _layers.has(layer):
					continue
				_set_layer(layer, PackedVector3Array(), PackedColorArray(), PackedFloat32Array(), PackedFloat32Array(), false)
				continue
			var verts := PackedVector3Array()
			verts.resize(total)
			var colors := PackedColorArray()
			colors.resize(total)
			var fill_single := mark_count == 1
			if fill_single:
				colors.fill(single_tone)
			var c0 := PackedFloat32Array()
			var c1 := PackedFloat32Array()
			var write := 0
			for m in all:
				if m["layer"] != layer:
					continue
				var tone: Color = m["tone"]
				var absolute: bool = m["abs"]
				var mtris: PackedVector3Array = m["tris"]
				var mlen := mtris.size()
				if absolute:
					if fill_single and write == 0:
						verts = mtris.duplicate()
					else:
						for k in mlen:
							verts[write + k] = mtris[k]
					if not fill_single:
						for k in mlen:
							colors[write + k] = tone
				elif flat_ground:
					for k in mlen:
						var v := mtris[k]
						verts[write + k] = Vector3(v.x, flat_y + v.y, v.z)
					if not fill_single:
						for k in mlen:
							colors[write + k] = tone
				elif use_batch:
					for k in mlen:
						var v := mtris[k]
						verts[write + k] = Vector3(v.x, batch_ys[y_read + k] + lift + v.y, v.z)
					y_read += mlen
					if not fill_single:
						for k in mlen:
							colors[write + k] = tone
				else:
					if not ground_checked:
						ground_checked = true
						has_ground = ground.is_valid()
					for k in mlen:
						var v := mtris[k]
						var key := Vector2(v.x, v.z)
						var h: float
						if heights.has(key):
							h = heights[key]
						else:
							h = ground.call(Vector3(v.x, floor_y, v.z)) if has_ground else floor_y
							heights[key] = h
						verts[write + k] = Vector3(v.x, h + lift + v.y, v.z)
					if not fill_single:
						for k in mlen:
							colors[write + k] = tone
				write += mlen
				if custom:
					_append_custom(c0, m.get("c0"), mlen)
					_append_custom(c1, m.get("c1"), mlen)
			_set_layer(layer, verts, colors, c0, c1, custom and layer_governed(all, layer))

	var _layer_middles := {}

	static func layer_governed(all: Array, layer: String) -> bool:
		var governed := 0
		var exempt := 0
		for m in all:
			if m["layer"] != layer:
				continue
			if Density.is_shed_exempt(Density.class_of_role(m["role"])):
				exempt += 1
			else:
				governed += 1
		if governed > 0 and exempt > 0:
			push_error("Painter: layer %s mixes governed and exempt roles; left ungoverned" % layer)
		return governed > 0 and exempt == 0 and layer.begins_with("stripe")

	func paint_crowd(marks: Array, half_angle: float) -> void:
		area_class = "crowd"
		motion_class = "crowd"
		paint(marks, ["stripe", "fence"])
		var inside: MeshInstance3D = _layers["stripe"]
		var rim := _layer("stripe_motion")
		rim.mesh = inside.mesh
		rim.set_instance_shader_parameter("rim_only", true)
		if half_angle > 0.0:
			var fan := Vector2(sin(half_angle), cos(half_angle))
			inside.set_instance_shader_parameter("fan", fan)
			rim.set_instance_shader_parameter("fan", fan)
		# Both meshes carry world coordinates. Use their shared origin so camera motion
		# cannot overtake the time order, even at opposite ends of a long dive.
		inside.sorting_use_aabb_center = false
		rim.sorting_use_aabb_center = false

	func crowd_phase(length: float, half_width: float, progress: float, remaining: float) -> void:
		var phase := Vector4(length, half_width, progress, remaining)
		# Stencil accepts the first fragment. All interiors go before any rims, so a
		# crossing has one fill and only the union's exposed outline survives.
		for layer in ["stripe", "stripe_motion"]:
			var view: MeshInstance3D = _layers[layer]
			view.sorting_offset = (100.0 if layer == "stripe" else 200.0) + remaining
			view.set_instance_shader_parameter("phase", phase)

	func rush_body(along: float, reach: float) -> void:
		for layer in ["stripe", "stripe_motion"]:
			_layers[layer].set_instance_shader_parameter("runner", Vector2(along, reach))

	func drive(values: Dictionary) -> void:
		for layer in values:
			var instance: MeshInstance3D = _layers.get(layer)
			if instance == null:
				continue
			var now: Dictionary = values[layer]
			var last: Dictionary = _driven_values.get(layer, {})
			if layer == "stripe_motion" and bool(now.get("live", false)) != _live:
				_live = bool(now.get("live", false))
				_apply_class(layer)
			if last.get("clip") != now["clip"]:
				instance.set_instance_shader_parameter("clip", now["clip"])
			if last.get("alpha") != now["alpha"]:
				var a_val := float(now["alpha"])
				instance.set_instance_shader_parameter("alpha_scale", a_val)
				instance.visible = a_val > 0.001 and instance.mesh != null
			_driven_values[layer] = now

	func has_layer(layer: String) -> bool:
		return _layers.has(layer) or _batched.has(layer)

	func hide_layer(layer: String) -> void:
		if _batched.has(layer):
			var info: Dictionary = _batched[layer]
			var pool = _current_pool()
			if pool != null and info["submitted"]:
				pool.remove(info["key"], info["id"])
				info["submitted"] = false
			return
		if _layers.has(layer):
			_layers[layer].visible = false

	func tint(layer: String, color: Color) -> void:
		var prev = _layer_tints.get(layer)
		if prev is Color and (prev as Color) == color:
			return
		_layer_tints[layer] = color
		if _batched.has(layer):
			if visible and is_visible_in_tree():
				var pool = _ensure_pool(get_tree())
				if pool != null:
					_push_batched_entry(pool, layer, _batched[layer])
			return
		if batching_enabled and is_inside_tree() and not _is_driven(layer) and layer in TINTED_LAYERS:
			return
		var instance := _layer(layer)
		var mat := instance.material_override as StandardMaterial3D
		if mat != null and mat.albedo_color != color:
			mat.albedo_color = color
		instance.visible = color.a > 0.001 and instance.mesh != null

	func _is_driven(layer: String) -> bool:
		return driven and layer in DRIVEN_LAYERS

	static func _append_custom(into: PackedFloat32Array, value, count: int) -> void:
		if value is PackedFloat32Array:
			into.append_array(value)
			return
		var per: Vector4 = value if value is Vector4 else Vector4.ZERO
		var base := into.size()
		into.resize(base + count * 4)
		var px := per.x
		var py := per.y
		var pz := per.z
		var pw := per.w
		for i in count:
			var off := base + i * 4
			into[off] = px
			into[off + 1] = py
			into[off + 2] = pz
			into[off + 3] = pw

	func vertex_count(layer: String) -> int:
		if _has_pending_motion and layer in MOTION_LAYERS:
			flush_deferred()
		if _batched.has(layer):
			return int(_batched[layer]["verts"])
		if not _layers.has(layer) or _layers[layer].mesh == null:
			return 0
		return (_layers[layer].mesh as ArrayMesh).surface_get_array_len(0)

	# Read-only snapshot of every layer this Painter holds (both unbatched/driven _layers and
	# ThreatBatchPool entries), reporting material, priority, depth/lens config, tint/alpha, and
	# world-space triangle vertices without exposing internal storage.
	func drawn_layers() -> Dictionary:
		if _has_pending_motion:
			flush_deferred()
		var out := {}
		var pool = _current_pool()
		var tree_shown := visible and (not is_inside_tree() or is_visible_in_tree())
		for layer: String in _layers:
			var instance: MeshInstance3D = _layers[layer]
			if instance == null or instance.mesh == null:
				continue
			var mesh := instance.mesh as ArrayMesh
			var arrays := mesh.surface_get_arrays(0)
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
			var c1: PackedFloat32Array = arrays[Mesh.ARRAY_CUSTOM1] if arrays.size() > Mesh.ARRAY_CUSTOM1 and arrays[Mesh.ARRAY_CUSTOM1] != null else PackedFloat32Array()
			var mat: Material = instance.material_override
			var priority := mat.render_priority if mat != null else 0
			var depth_tested := false
			var depth_pull := 0.0
			var lens := Vector2.ZERO
			var striped := false
			var stencil := 0
			var tint_col := Color.WHITE
			var alpha_scale := 1.0
			var max_alpha := 0.0
			var rep_color := colors[0] if not colors.is_empty() else Color.WHITE
			for c in colors:
				max_alpha = maxf(max_alpha, c.a)
			var eff_alpha := max_alpha
			if mat is ShaderMaterial:
				var smat := mat as ShaderMaterial
				var code := smat.shader.code if smat.shader != null else ""
				depth_tested = code.contains("DEPTH_AWARE")
				depth_pull = float(smat.get_shader_parameter("depth_pull")) if depth_tested else 0.0
				var lval = smat.get_shader_parameter("lens")
				lens = lval if lval is Vector2 else Vector2.ZERO
				striped = "#define STRIPES" in code
				var at := code.find("compare_not_equal, ")
				stencil = int(code.substr(at + 19)) if at >= 0 else 0
				var set_scale = instance.get_instance_shader_parameter("alpha_scale")
				alpha_scale = 1.0 if set_scale == null else float(set_scale)
				var scaled := (c1[1] > 0.5) if c1.size() > 1 else false
				eff_alpha = max_alpha * (alpha_scale if scaled else 1.0)
			elif mat is StandardMaterial3D:
				var bmat := mat as StandardMaterial3D
				depth_tested = not bmat.no_depth_test
				depth_pull = instance.global_position.length() if depth_tested else 0.0
				lens = Vector2(bmat.distance_fade_min_distance, bmat.distance_fade_max_distance) \
					if bmat.distance_fade_mode == BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA else Vector2.ZERO
				striped = bmat.albedo_texture != null
				tint_col = bmat.albedo_color
				eff_alpha = max_alpha * tint_col.a
			var clip_val = instance.get_instance_shader_parameter("clip")
			var centre_val = instance.get_instance_shader_parameter("centre")
			out[layer] = {
				"batched": false,
				"visible": instance.visible and tree_shown,
				"shape": "mesh",
				"material": mat,
				"priority": priority,
				"sorting_offset": instance.sorting_offset,
				"depth_tested": depth_tested,
				"depth_pull": depth_pull,
				"lens": lens,
				"striped": striped,
				"stencil": stencil,
				"tint": tint_col,
				"alpha_scale": alpha_scale,
				"alpha": eff_alpha,
				"color": Color(rep_color.r * tint_col.r, rep_color.g * tint_col.g, rep_color.b * tint_col.b, eff_alpha),
				"vertex_count": verts.size(),
				"vertices": verts,
				"colors": colors,
				"mesh_id": mesh.get_instance_id(),
				"driven": _is_driven(layer),
				"clip": clip_val if clip_val is Vector4 else Vector4.ZERO,
				"centre": centre_val if centre_val is Vector3 else centre,
				"custom1": c1,
				"governed": bool(_governed.get(layer, false)),
				"global_position": instance.global_position,
			}
		for layer: String in _batched:
			var info: Dictionary = _batched[layer]
			var vcount := int(info["verts"])
			if vcount <= 0:
				continue
			var shape: String = info["shape"]
			var kind: String = info["kind"]
			var stripes: bool = info["stripes"]
			var priority: int = info["priority"]
			var soft: bool = info["soft"]
			var sort_off: float = info["sort"]
			var tinted: bool = info["tinted"]
			var tint_col: Color = _layer_tints.get(layer, Color(0.0, 0.0, 0.0, 0.0) if layer == "fill" else Color.WHITE) if tinted else Color.WHITE
			var cfg := _batch_cfg(layer)
			var mat: ShaderMaterial = pool.batch_material(shape, kind, stripes, priority, soft, cfg) if pool != null else null
			var code := mat.shader.code if (mat != null and mat.shader != null) else ""
			var depth_tested := code.contains("DEPTH_AWARE") if mat != null else soft
			var depth_pull := (float(mat.get_shader_parameter("depth_pull")) if mat != null else DEPTH_PULL) if depth_tested else 0.0
			var lval = mat.get_shader_parameter("lens") if mat != null else cfg["lens"]
			var lens: Vector2 = lval if lval is Vector2 else Vector2.ZERO
			var verts := PackedVector3Array()
			var colors := PackedColorArray()
			var rep_color := Color.WHITE
			var eff_alpha := 0.0
			if shape == "rad":
				var xf: Transform3D = info["xf"]
				var custom: Color = info["custom"]
				var col := _mul_color(info["tone"], tint_col)
				rep_color = col
				eff_alpha = col.a
				var segs := BatchPool.SEGMENTS
				verts.resize(segs * 6)
				var w := 0
				for i in segs:
					var ang0 := custom.g + custom.b * (float(i) / float(segs))
					var ang1 := custom.g + custom.b * (float(i + 1) / float(segs))
					var r_in := custom.r
					var a := xf * Vector3(cos(ang0) * r_in, 0.0, sin(ang0) * r_in)
					var b := xf * Vector3(cos(ang0), 0.0, sin(ang0))
					var p := xf * Vector3(cos(ang1), 0.0, sin(ang1))
					var q := xf * Vector3(cos(ang1) * r_in, 0.0, sin(ang1) * r_in)
					verts[w] = a
					verts[w + 1] = b
					verts[w + 2] = p
					verts[w + 3] = a
					verts[w + 4] = p
					verts[w + 5] = q
					w += 6
				colors.resize(verts.size())
				colors.fill(info["tone"])
			elif shape == "quad":
				var xf: Transform3D = info["xf"]
				var col := _mul_color(info["tone"], tint_col)
				rep_color = col
				eff_alpha = col.a
				var p00 := xf * Vector3(0.0, 0.0, -1.0)
				var p01 := xf * Vector3(0.0, 0.0, 1.0)
				var p11 := xf * Vector3(1.0, 0.0, 1.0)
				var p10 := xf * Vector3(1.0, 0.0, -1.0)
				verts = PackedVector3Array([p00, p01, p11, p00, p11, p10])
				colors.resize(verts.size())
				colors.fill(info["tone"])
			else:
				if tinted and info.has("raw_verts"):
					verts = info["raw_verts"]
					var rcols: PackedColorArray = info["raw_colors"]
					colors = rcols
					if not rcols.is_empty():
						rep_color = _mul_color(rcols[0], tint_col)
					for c in rcols:
						eff_alpha = maxf(eff_alpha, c.a * tint_col.a)
				else:
					var packed: PackedFloat32Array = info.get("packed", PackedFloat32Array())
					var stride := 20 if kind == "fence" else 16
					var tri_count := packed.size() / stride
					verts.resize(tri_count * 3)
					colors.resize(tri_count * 3)
					for t_idx in tri_count:
						var off := t_idx * stride
						var a := Vector3(packed[off + 3], packed[off + 7], packed[off + 11])
						var bx := Vector3(packed[off], packed[off + 4], packed[off + 8])
						var bz := Vector3(packed[off + 2], packed[off + 6], packed[off + 10])
						verts[t_idx * 3] = a
						verts[t_idx * 3 + 1] = a + bx
						verts[t_idx * 3 + 2] = a + bz
						var tc := Color(packed[off + 12], packed[off + 13], packed[off + 14], packed[off + 15])
						colors[t_idx * 3] = tc
						colors[t_idx * 3 + 1] = tc
						colors[t_idx * 3 + 2] = tc
						if t_idx == 0:
							rep_color = tc
						eff_alpha = maxf(eff_alpha, tc.a)
			out[layer] = {
				"batched": true,
				"visible": bool(info["submitted"]) and tree_shown,
				"shape": shape,
				"material": mat,
				"priority": priority,
				"sorting_offset": sort_off,
				"depth_tested": depth_tested,
				"depth_pull": depth_pull,
				"lens": lens,
				"striped": "#define STRIPES" in code if mat != null else stripes,
				"stencil": 0,
				"tint": tint_col,
				"alpha_scale": 1.0,
				"alpha": eff_alpha,
				"color": rep_color,
				"vertex_count": vcount,
				"vertices": verts,
				"colors": colors,
				"mesh_id": 0,
				"driven": false,
				"clip": Vector4.ZERO,
				"centre": centre,
				"custom1": PackedFloat32Array(),
				"governed": false,
				"global_position": Vector3.ZERO,
			}
		return out

	func _set_layer(layer: String, verts: PackedVector3Array, colors: PackedColorArray,
			c0 := PackedFloat32Array(), c1 := PackedFloat32Array(), governed := false) -> void:
		var instance := _layer(layer)
		if _is_driven(layer):
			_governed[layer] = governed
			_apply_class(layer)
		if verts.is_empty():
			instance.mesh = null
			instance.visible = false
			return
		instance.visible = true
		if layer in TINTED_LAYERS:
			_last_pull_cam = Vector3.INF
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_COLOR] = colors
		var flags := 0
		if _is_driven(layer):
			arrays[Mesh.ARRAY_CUSTOM0] = c0
			arrays[Mesh.ARRAY_CUSTOM1] = c1
			flags = (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) \
				| (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT)
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, flags)
		instance.mesh = mesh
		if layer in TINTED_LAYERS:
			_layer_middles[layer] = mesh.get_aabb().get_center()

	func _fill_class(layer: String) -> String:
		if not layer.begins_with("stripe"):
			return ""
		if layer == "stripe":
			return area_class
		return "live" if _live else motion_class

	func _apply_class(layer: String) -> void:
		var instance: MeshInstance3D = _layers[layer]
		var fill_class := _fill_class(layer)
		instance.material_override = mark_material(fill_class, layer.begins_with("stripe") and striped_on(), LIVE_PRIORITY if fill_class == "live" else _priority(layer), _governed.get(layer, false))
		instance.sorting_offset = FILL_SORT.get(fill_class, 0.0)

	static func _priority(layer: String) -> int:
		if layer == "crack" or layer == "fence":
			return LINE_PRIORITY
		if layer.ends_with("under"):
			return LINE_UNDER_PRIORITY
		if layer == "base" or layer == "motion":
			return LINE_PRIORITY
		return PRIORITY

	func pull_toward_eye() -> void:
		if not visible or not is_visible_in_tree():
			return
		var tree := get_tree()
		var horde_on := tree != null and tree.root != null and bool(tree.root.get_meta("horde_active", false))
		if horde_on and _last_pull_cam != Vector3.INF and (Engine.get_frames_drawn() + absi(roundi(centre.x + centre.z))) % 3 != 0:
			return
		var cam := get_viewport().get_camera_3d()
		if cam == null:
			return
		var cam_pos := cam.global_position
		var cam_d2 := cam_pos.distance_squared_to(centre)
		if _last_pull_cam != Vector3.INF and cam_d2 > 25.0 and ((Engine.get_process_frames() + absi(roundi(centre.x + centre.z))) & 1) != 0:
			return
		var dist_sq := cam_pos.distance_squared_to(_last_pull_cam) if _last_pull_cam != Vector3.INF else INF
		var thresh := 0.81 if cam_d2 > 36.0 else 0.04
		if dist_sq < thresh:
			return
		_last_pull_cam = cam_pos
		for layer in TINTED_LAYERS:
			if not _layers.has(layer):
				continue
			var instance: MeshInstance3D = _layers[layer]
			if not instance.visible or instance.mesh == null or (instance.material_override as StandardMaterial3D).no_depth_test:
				continue
			var middle_local: Vector3 = _layer_middles.get(layer, Vector3.ZERO)
			var middle := instance.global_basis * middle_local
			instance.global_position = (cam_pos - middle).normalized() * DEPTH_PULL

	var _pulls := false

	# Godot auto-enables _process at _ready for any script defining _process, so gate it here.
	func _ready() -> void:
		set_process(_pulls)


	func _process(_delta: float) -> void:
		pull_toward_eye()

	func _layer(layer: String) -> MeshInstance3D:
		if _layers.has(layer):
			return _layers[layer]
		var instance := MeshInstance3D.new()
		instance.top_level = true
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if _is_driven(layer):
			instance.extra_cull_margin = 4.0
			instance.set_instance_shader_parameter("centre", centre)
			instance.set_instance_shader_parameter("heading", heading)
			add_child(instance)
			_layers[layer] = instance
			_apply_class(layer)
			return instance
		if soft_on() and not layer in TINTED_LAYERS:
			instance.material_override = mark_material("fence" if layer == "fence" else "", layer.begins_with("stripe") and striped_on(), _priority(layer), false)
			add_child(instance)
			_layers[layer] = instance
			return instance
		var need_depth_pull := soft_on() and layer in TINTED_LAYERS
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.no_depth_test = not need_depth_pull
		if not mat.no_depth_test:
			_pulls = true
			set_process(true)
		mat.vertex_color_use_as_albedo = true
		mat.vertex_color_is_srgb = true
		mat.render_priority = _priority(layer)
		mat.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
		mat.distance_fade_min_distance = FENCE_CLEAR if layer == "fence" else LENS_CLEAR
		mat.distance_fade_max_distance = FENCE_FULL if layer == "fence" else LENS_FULL
		if layer.begins_with("stripe") and striped_on():
			mat.albedo_texture = stripe_texture()
			mat.uv1_triplanar = true
			mat.uv1_world_triplanar = true
			mat.uv1_scale = Vector3.ONE / (STRIPE_PITCH * sqrt(2.0))
		var look := "striped" if mat.albedo_texture != null else "plain"
		if not _held_looks.has(look):
			_held_looks[look] = mat
		instance.material_override = mat
		if layer == "crack":
			instance.sorting_offset = CRACK_SORT
		add_child(instance)
		_layers[layer] = instance
		return instance


class Flash:
	extends Painter

	var _age := 0.0
	var _tone := Color.WHITE
	var _fill := false
	var _crack := false
	var _dust := Callable()
	var _dust_accum := 0.0
	var _show_accum := 0.0
	var _life := 0.0
	var _crack_alpha := Callable()

	func start(fill: Array, tone: Color, crack: Array, crack_alpha: Callable, dust: Callable, life: float) -> void:
		_tone = tone
		_fill = not fill.is_empty()
		_crack = not crack.is_empty()
		_crack_alpha = crack_alpha
		_dust = dust
		_dust_accum = 0.0
		_show_accum = 0.0
		_life = life
		var layers: Array = []
		if _fill:
			layers.append("fill")
		if _crack:
			layers.append("crack")
		paint(fill + crack, layers)
		set_process(true)
		_show(0.0)

	func _ready() -> void:
		set_process(true)


	func _process(delta: float) -> void:
		_age += delta
		if _age >= _life:
			queue_free()
			return
		_dust_accum += delta
		var tree := get_tree()
		var horde_on := tree != null and tree.root != null and bool(tree.root.get_meta("horde_active", false))
		if horde_on:
			_show_accum += delta
			if _show_accum < 0.024:
				return
			_show_accum = 0.0
		_show(_age)

	func _show(age: float) -> void:
		_show_marks(age)
		pull_toward_eye()

	func _show_marks(age: float) -> void:
		if _fill:
			if age >= FLASH_SECONDS:
				_fill = false
				hide_layer("fill")
			else:
				tint("fill", Color(_tone, FlashGuard.info(FLASH_ALPHA) * (1.0 - age / FLASH_SECONDS)))
		if _crack:
			tint("crack", Color(1.0, 1.0, 1.0, _crack_alpha.call(age)))
		if _dust.is_valid():
			if age >= DUST_SECONDS:
				_dust = Callable()
				hide_layer("dust")
				return
			if age == 0.0 or _dust_accum >= 0.032:
				_dust_accum = 0.0
				var dust: Dictionary = _dust.call(age)
				paint([dust], ["dust"])
				tint("dust", Color(1.0, 1.0, 1.0, dust["alpha"]))


static func crack_alpha(age: float) -> float:
	if age <= CRACK_HOLD:
		return CRACK_ALPHA
	return CRACK_ALPHA * clampf(1.0 - (age - CRACK_HOLD) / (CRACK_SECONDS - CRACK_HOLD), 0.0, 1.0)


static func lands(d: Dictionary) -> bool:
	return stance(d["tone"]) == "hostile" and int(d["type"]) != Type.WAVE \
		and not d.get("air", false) and not d.get("aerial", false)


static func landing(d: Dictionary) -> Array:
	if not lands(d):
		return []
	var rng := RandomNumberGenerator.new()
	var c: Vector3 = d["centre"]
	rng.seed = hash(Vector3i((c * 10.0).round()))
	var size: float = d["r_out"] if d["form"] == "radial" else float(d["half_width"]) * 2.0
	var reach := clampf(size * CRACK_LENGTH, CRACK_SHORT, CRACK_LONG)
	var tris := PackedVector3Array()
	for line in _boundary(d):
		_jagged(tris, line, rng)
	var edge := _edge_points(d, rng)
	var from := RAIL + UNDERLAY if d["form"] == "lane" else 0.0
	var puffs: Array = []
	for e in edge:
		var out: Vector3 = e[1]
		var p: Vector3 = e[0] + out * from
		var side := Vector3.UP.cross(out)
		var long := reach * rng.randf_range(0.7, 1.15)
		var bend := side * long * CRACK_JAG * (1.0 if rng.randf() < 0.5 else -1.0)
		var mid := p + out * long * 0.5 + bend
		var tip := p + out * long + side * long * rng.randf_range(-0.15, 0.15)
		_seg(tris, p - out * CRACK_HALF * 2.0, mid, CRACK_HALF)
		_seg(tris, mid, tip, CRACK_HALF * 0.7)
		if rng.randf() < 0.5:
			_seg(tris, mid, mid + (out - bend.normalized() * 0.8).normalized() * long * 0.45, CRACK_HALF * 0.6)
		puffs.append([p, out])
	return [_mark("crack", "crack", Palette.CHARCOAL, tris, {"cracks": edge.size()}),
		_mark("dust", "dust", DUST_TONE, PackedVector3Array(), {"puffs": puffs})]


static func dust_tris(puffs: Array, throw: float, t: float) -> PackedVector3Array:
	var tris := PackedVector3Array()
	var half := DUST_SIZE * 0.5 * (1.0 + DUST_SWELL * t)
	for puff in puffs:
		var out: Vector3 = puff[1]
		var at: Vector3 = puff[0] + out * (DUST_KICK * throw + half)
		at.y = float(puff[2]) if puff.size() > 2 else 0.0
		var side := Vector3.UP.cross(out)
		_quad(tris, at - out * half, at + side * half, at + out * half, at - side * half)
	return tris


static func _jagged(tris: PackedVector3Array, line: Array, rng: RandomNumberGenerator) -> void:
	for i in line.size() - 1:
		var p: Vector3 = line[i]
		var q: Vector3 = line[i + 1]
		var side := Vector3.UP.cross(q - p).normalized()
		var mid := (p + q) * 0.5 + side * rng.randf_range(-CRACK_RING_JAG, CRACK_RING_JAG)
		_seg(tris, p, mid, CRACK_RING_HALF)
		_seg(tris, mid, q, CRACK_RING_HALF)


static func _edge_points(d: Dictionary, rng: RandomNumberGenerator) -> Array:
	var out: Array = []
	if d["form"] == "lane":
		var back: float = d["back"]
		var length: float = d["length"]
		var half: float = d["half_width"]
		var dir: Vector3 = Vector3(d["dir"].x, 0.0, d["dir"].z).normalized()
		var right := Vector3.UP.cross(dir).normalized()
		var per_side := clampi(int(round((length + back) / CRACK_STEP)), CRACK_MIN / 2, CRACK_MAX / 2)
		for s in [-1.0, 1.0]:
			for i in per_side:
				var along := lerpf(-back, length, (i + rng.randf_range(0.3, 0.7)) / per_side)
				out.append([_lane_at(d, along, s * half), right * s])
		var cap := maxi(1, int(round(half * 2.0 / CRACK_STEP)))
		for i in cap:
			out.append([_lane_at(d, length, lerpf(-half, half, (i + 0.5) / cap)), dir])
		return out
	var c: Vector3 = d["centre"]
	var r: float = d["r_out"]
	var a0: float = d["a0"]
	var a1: float = d["a1"]
	var open: Array = d.get("open", [])
	var count := clampi(int(round(absf(a1 - a0) * r / CRACK_STEP)), CRACK_MIN, CRACK_MAX)
	for i in count:
		var a := lerpf(a0, a1, (i + rng.randf_range(0.3, 0.7)) / count)
		if _is_open(open, a):
			continue
		out.append([_at(c, a, r), Vector3(cos(a), 0.0, sin(a))])
	return out


static func flash(parent: Node, d: Dictionary, floor_y: float, lift: float, ground := Callable(), ground_many := Callable()) -> Node3D:
	var instant := int(d["type"]) == Type.INSTANT
	var landed := landing(d)
	if not instant and landed.is_empty():
		return null
	var node := Flash.new()
	node.floor_y = floor_y
	node.lift = lift
	node.ground = ground
	node.ground_many = ground_many
	parent.add_child(node)
	var fill: Array = []
	if instant:
		var fill_tris: PackedVector3Array
		if d.has("ground_strike"):
			fill_tris = _arc(d, d["r_out"] - 0.85, d["r_out"], d["a0"], d["a1"])
		else:
			fill_tris = _lane_strip(d, -float(d["back"]), fill_end(d), -float(d["half_width"]), float(d["half_width"])) if d["form"] == "lane" else _footprint(d)
		fill = [_mark("solid", "fill", Color.WHITE, fill_tris)]
	var crack := landed.filter(func(m): return m["layer"] == "crack")
	var puffs: Array = landed[1]["puffs"] if landed.size() > 1 else []
	if not puffs.is_empty():
		var puff_ys := PackedFloat64Array()
		if ground_many.is_valid():
			var pkeys := PackedVector2Array()
			pkeys.resize(puffs.size())
			for pi in puffs.size():
				var pat: Vector3 = puffs[pi][0]
				pkeys[pi] = Vector2(pat.x, pat.z)
			puff_ys = ground_many.call(pkeys)
		var use_puff_batch := puff_ys.size() == puffs.size()
		var has_g := ground.is_valid()
		for pi in puffs.size():
			var puff: Array = puffs[pi]
			var at: Vector3 = puff[0]
			var gy: float = puff_ys[pi] if use_puff_batch else (float(ground.call(Vector3(at.x, floor_y, at.z))) if has_g else floor_y)
			puff.append(gy + lift)
	var dust := Callable()
	if not puffs.is_empty():
		dust = func(age: float) -> Dictionary: return dust_at(puffs, age)
	node.start(fill, d["tone"], crack, crack_alpha, dust, flash_life(not fill.is_empty(), not crack.is_empty(), not puffs.is_empty()))
	return node


# A crack that a blow of the player's opens along a line: crooked and dark, with splinters out to `width`, so what it
# struck can be read. A thin edge of `tone` stands beside it for CRACK_SECONDS. It lies in the floor and covers nothing.
static func split(parent: Node, from: Vector3, to: Vector3, width: float, tone: Color, stay: float, lift: float, ground: Callable) -> Array[Node3D]:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i((from * 10.0).round()))
	var dir := Vector3(to.x - from.x, 0.0, to.z - from.z)
	var length := dir.length()
	dir = dir.normalized()
	var side := Vector3.UP.cross(dir)
	var steps := maxi(2, roundi(length / SPLIT_STEP))
	var lines := []
	var last := from
	for i in range(1, steps + 1):
		var t := float(i) / steps
		var next := to
		if i < steps:
			next = from + dir * (length * t + rng.randf_range(-0.3, 0.3)) + side * rng.randf_range(-SPLIT_JAG, SPLIT_JAG)
		lines.append([last, next, lerpf(SPLIT_HALF, 0.0, t - 1.0 / steps) if i > 1 else CRACK_HALF, lerpf(SPLIT_HALF, 0.0, t)])
		if i < steps:
			# One splinter to each side in turn, bent on the way and thin at its tip. The first two and every third after
			# them end on the edge of what the crack strikes, the others are short.
			var out := side * (1.0 if posmod(i, 2) == 0 else -1.0)
			var reach := 1.0 if i <= 2 or posmod(i, 3) == 0 else rng.randf_range(0.35, 0.65)
			var tip := next + dir * rng.randf_range(0.1, 0.9) * reach
			tip += side * (out.dot(side) * width * 0.5 * reach - (tip - from).dot(side))
			var mid := next.lerp(tip, rng.randf_range(0.35, 0.6)) + dir * rng.randf_range(-0.25, 0.25)
			lines.append([next, mid, CRACK_HALF, CRACK_HALF * 0.7])
			lines.append([mid, tip, CRACK_HALF * 0.7, 0.0])
		last = next
	var dark := PackedVector3Array()
	var edge := PackedVector3Array()
	for line in lines:
		var a := Vector3(line[0].x, 0.0, line[0].z)
		var b := Vector3(line[1].x, 0.0, line[1].z)
		var across := Vector3.UP.cross((b - a).normalized())
		var near: Vector3 = across * line[2]
		var far: Vector3 = across * line[3]
		_quad(dark, a - near, a + near, b + far, b - far)
		for way in [1.0, -1.0]:
			_seg(edge, a + (near + across * SPLIT_EDGE) * way, b + (far + across * SPLIT_EDGE) * way, SPLIT_EDGE)
	var nodes: Array[Node3D] = []
	for part in [[dark, Palette.CHARCOAL, stay], [edge, tone, CRACK_SECONDS]]:
		var life: float = part[2]
		var node := Flash.new()
		node.centre = from.lerp(to, 0.5)
		node.floor_y = from.y
		node.lift = lift
		node.ground = ground
		parent.add_child(node)
		node.start([], tone, [_mark("crack", "crack", part[1], part[0])],
			func(age: float) -> float: return CRACK_ALPHA * clampf((life - age) / (life * 0.4), 0.0, 1.0), Callable(), life)
		nodes.append(node)
	return nodes


static func flash_life(fill: bool, crack: bool, dust: bool) -> float:
	var out := FLASH_SECONDS if fill else 0.0
	if crack:
		out = maxf(out, CRACK_SECONDS)
	if dust:
		out = maxf(out, DUST_SECONDS)
	return out


static func dust_at(puffs: Array, age: float) -> Dictionary:
	var t := clampf(age / DUST_SECONDS, 0.0, 1.0)
	var throw := (1.0 - (1.0 - t) * (1.0 - t)) * EnemyMotion.motion_scale
	var grounded: bool = not puffs.is_empty() and (puffs[0] as Array).size() > 2
	return _mark("dust", "dust", DUST_TONE, dust_tris(puffs, throw, t), {"alpha": DUST_ALPHA * (1.0 - t), "abs": grounded})
