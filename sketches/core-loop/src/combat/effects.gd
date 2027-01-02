extends Node3D

const BlastWeight := preload("res://src/combat/blast_weight.gd")
const Bolts := preload("res://src/combat/bolts.gd")
const Strokes := preload("res://src/combat/effect_strokes.gd")
const Density := preload("res://src/presentation/density.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const Palette := preload("res://src/core/palette.gd")
const ShotBits := preload("res://src/build/shot_bits.gd")
const ShotChips := preload("res://src/combat/shot_chips.gd")

const CORE_SHARE := 0.35
const CORE_HEAT := 0.7
const PRIORITY := 1
const ARC_LIFE := 0.16
const RING_LIFE := 0.24
const SPARK_LIFE := 0.12
# Widths in metres of the stroke with its glow; the hot core is a third of it.
const ARC_WIDTH := 0.44
# A short arc, such as one step of a rocket's trail, is no wider than this share of its length.
const ARC_SLIM := 0.2
const HULL_ARC_WIDTH := 0.18
const RING_WIDTH := 0.42
const SPARK_WIDTH := 0.15
const SPARK_REACH := 0.95
const BEAM_WIDTH := 0.30
const FLAIR_WIDTH := 0.20
# A bolt's light reaches past its core.
const BOLT_SHEATH := 2.4
const HOOP_SEGMENTS := 28
const BIT_LIFE := 0.16
const PAYOFF_LIFE := 0.3
const BIT_CAP := 12
const PAYOFF_CAP := 8
const FLAIR_CLASS := "P5"
const BIT_ALPHA := 1.0
const PAYOFF_ALPHA := 0.7
const BIT_REACH := 1.4
const FROST_POINTS := 6
const FROST_REACH := 0.8
const QUAKE_SEGMENTS := 32
const PRESS_POP := 0.4
const STATUS_ARC_CAP := 18
const STATUS_ARC_LIFE := 0.14
const PLATE_M := 2.5
const PLATE_BANDS := [-0.8, 0.0, 0.8]
const PLATE_HALF_RAD := 0.75
const PLATE_POINTS := 11
const PLATE_WIDTH := 0.7
const BOLT_LIFE := 0.4
const BALL_RING_POINTS := 25
const BALL_RING_WIDTH := 0.3
const BOLT_CAP := 16
const BOLT_ALPHA := 0.9
# The thick lines are the ball's own. None is drawn as a surface close to the lens, or wider than this share of the
# picture, so one that passes the camera cannot cover what is ahead.
const LENS_GONE_M := 3.0
const LENS_WHOLE_M := 5.0
const LENS_CUT_M := 1.5
const LENS_SHARE := 1.0 / 30.0

var _arcs: Array = []
var _rings: Array = []
var _sparks: Array = []
var _beams: Array = []
var _bolts: Array = []
var _flair: Array = []
var _mesh: ImmediateMesh
# The thick lines' surface is opened by the first piece drawn: one with no point in it cannot be closed.
var _thick_open := false
var _strokes: Strokes
var _thick: StandardMaterial3D
var _weight: BlastWeight
var _chips: ShotChips
var _arc_rng := RandomNumberGenerator.new()
var _mesh_accum := 0.0
var _ball_at := Callable()


func _init() -> void:
	_arc_rng.seed = 0xA7C


func setup() -> void:
	name = "CombatEffects"
	_mesh = ImmediateMesh.new()
	var view := MeshInstance3D.new()
	view.mesh = _mesh
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_thick = _material()
	view.top_level = true
	add_child(view)
	_strokes = Strokes.new()
	_strokes.name = "Strokes"
	add_child(_strokes)
	_strokes.build()
	_weight = BlastWeight.new()
	_weight.name = "BlastWeight"
	add_child(_weight)
	_weight.build()
	_chips = ShotChips.new()
	_chips.name = "ShotChips"
	add_child(_chips)
	_chips.build()
	set_process(false)


static func _material() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.render_priority = PRIORITY
	mat.albedo_texture = _soft_sides()
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	mat.distance_fade_min_distance = LENS_GONE_M
	mat.distance_fade_max_distance = LENS_WHOLE_M
	return mat


# Across a thick line: solid in the middle, gone at both sides, so it has no cut edge.
static func _soft_sides() -> GradientTexture1D:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.42, 0.58, 1.0])
	gradient.colors = PackedColorArray([Color(1.0, 1.0, 1.0, 0.0), Color.WHITE, Color.WHITE, Color(1.0, 1.0, 1.0, 0.0)])
	var texture := GradientTexture1D.new()
	texture.gradient = gradient
	texture.width = 64
	return texture


static func warm_views() -> Array[Node3D]:
	var view := MeshInstance3D.new()
	var im := ImmediateMesh.new()
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _material())
	for corner in [Vector3.ZERO, Vector3.UP * 0.5, Vector3.RIGHT * 0.5]:
		im.surface_set_color(Color.WHITE)
		im.surface_set_uv(Vector2.ZERO)
		im.surface_add_vertex(corner)
	im.surface_end()
	view.mesh = im
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var out: Array[Node3D] = [view, _warm_strokes()]
	var weight := BlastWeight.new()
	out.append_array(weight.warm_views())
	weight.free()
	var chips := ShotChips.new()
	out.append_array(chips.warm_views())
	chips.free()
	return out


static func _warm_strokes() -> Node3D:
	var strokes := Strokes.new()
	strokes.build()
	strokes.begin()
	for kind: Strokes.Kind in Strokes.Kind.values():
		strokes.add(kind, Vector3.ZERO, Vector3.UP * 0.5, 0.1, Color.WHITE, 1.0, 0.5)
	strokes.end()
	return strokes


# One place in the shader's table of chance, so every stroke has a shape of its own and keeps it.
func _seed() -> float:
	return floorf(_arc_rng.randf_range(0.0, 512.0))


static func arc_width(from: Vector3, to: Vector3) -> float:
	return minf(ARC_WIDTH, from.distance_to(to) * ARC_SLIM)


func arc(from: Vector3, to: Vector3, color: Color) -> void:
	_arcs.append({"from": from, "to": to, "color": color, "life": ARC_LIFE,
		"width": arc_width(from, to), "seed": _seed()})
	set_process(true)


func hull_filaments(center: Vector3, hull_radius: float, hull_half_height: float, primary := Palette.COBALT, accent := Palette.ANCIENT) -> void:
	var governed: Vector3 = Density.live().apply(FLAIR_CLASS, 1.0, 1.0, STATUS_ARC_LIFE)
	var strands := 1 if Density.live().value >= 0.7 else 2
	var r := maxf(hull_radius, 0.7) * 1.15
	var h := maxf(hull_half_height, 0.9) * 0.75
	for i in strands:
		if _arcs.size() >= STATUS_ARC_CAP:
			_drop_oldest_arc()
		var a0 := _arc_rng.randf_range(0.0, TAU)
		var a1 := a0 + _arc_rng.randf_range(PI * 0.45, PI * 0.95)
		var from := center + Vector3(cos(a0) * r, _arc_rng.randf_range(-h * 0.4, h * 0.5), sin(a0) * r)
		var to := center + Vector3(cos(a1) * r, _arc_rng.randf_range(-h * 0.4, h * 0.5), sin(a1) * r)
		var base := primary if i % 2 == 0 else accent
		var tint := Color(base.r, base.g, base.b, FlashGuard.info(governed.x))
		_arcs.append({"from": from, "to": to, "color": tint, "life": governed.z, "width": HULL_ARC_WIDTH, "seed": _seed()})
	set_process(true)


# A bolt is an attack and stays; the oldest thin arc makes room.
func _drop_oldest_arc() -> void:
	for i in _arcs.size():
		var entry: Dictionary = _arcs[i]
		if not entry.has("span"):
			_arcs.remove_at(i)
			return


func ring(at: Vector3, radius: float, color: Color) -> void:
	_rings.append({"at": at, "radius": radius, "color": color, "life": RING_LIFE, "seed": _seed()})
	set_process(true)


func spark(at: Vector3, color: Color) -> void:
	_sparks.append({"at": at, "color": color, "life": SPARK_LIFE, "seed": _seed()})
	set_process(true)


func beam(from: Vector3, to: Vector3, color: Color, life: float) -> void:
	_beams.append({"from": from, "to": to, "color": color, "life": life, "span": life})
	set_process(true)


# A thick bolt of lightning. Its channel stands and fades, so it is seen at speed; only its small kinks shift.
func bolt(from: Vector3, to: Vector3, color: Color, width: float) -> void:
	_arcs.append({"from": from, "to": to, "color": color, "life": BOLT_LIFE, "span": BOLT_LIFE, "width": width * BOLT_SHEATH, "seed": _seed()})
	set_process(true)


# A thick line through these points, seen from every side, that fades.
func ribbon(points: PackedVector3Array, color: Color, width: float) -> void:
	_add_ribbon({"points": points, "color": color, "width": width, "life": BOLT_LIFE})


# A line whose points are told from the ball's middle. It goes along: left where it began, a sign on a fast ball is
# out of the picture before anybody has seen it.
func ball_ribbon(points: PackedVector3Array, color: Color, width: float) -> void:
	_add_ribbon({"points": points, "color": color, "width": width, "life": BOLT_LIFE, "on_ball": true})


# A ring that closes round the ball: something is loaded and waits for the next blow.
func ball_ring(radius: float, color: Color) -> void:
	var points := PackedVector3Array()
	var _sized := points.resize(BALL_RING_POINTS)
	for i in BALL_RING_POINTS:
		var angle := TAU * i / (BALL_RING_POINTS - 1)
		points[i] = Vector3(cos(angle) * radius, 0.0, sin(angle) * radius)
	ball_ribbon(points, color, BALL_RING_WIDTH)


func _add_ribbon(entry: Dictionary) -> void:
	if _bolts.size() >= BOLT_CAP:
		_bolts.pop_front()
	_bolts.append(entry)
	set_process(true)


# A thick ring lying flat round a machine, which shows something growing: the next one takes its place, and between the
# two it goes wherever its machine goes.
func hoop(on: Node3D, up: float, radius: float, width: float, color: Color) -> void:
	for old: Dictionary in hoops_of(on):
		_bolts.erase(old)
	var middle := _drawn_at(on)
	var points := PackedVector3Array()
	for i in HOOP_SEGMENTS + 1:
		var _full := points.append(middle + Vector3.UP * up + Vector3.RIGHT.rotated(Vector3.UP, TAU * i / HOOP_SEGMENTS) * radius)
	ribbon(points, color, width)
	var latest: Dictionary = _bolts.back()
	latest["on"] = weakref(on)
	latest["middle"] = middle


func hoops_of(on: Node3D) -> Array:
	return _bolts.filter(func(entry: Dictionary) -> bool: return _carried_by(entry) == on)


static func _carried_by(entry: Dictionary) -> Node3D:
	var whose: WeakRef = entry.get("on")
	return whose.get_ref() if whose != null else null


static func _drawn_at(on: Node3D) -> Vector3:
	return on.get_global_transform_interpolated().origin


func _carry_hoops() -> void:
	for entry: Dictionary in _bolts:
		var on := _carried_by(entry)
		if on == null or not on.is_inside_tree():
			continue
		var middle := _drawn_at(on)
		var was: Vector3 = entry["middle"]
		var points: PackedVector3Array = entry["points"]
		entry["points"] = Transform3D(Basis.IDENTITY, middle - was) * points
		entry["middle"] = middle


# A curved plate that shuts beside the ball on the side `toward` points to: three bands, one above the other.
func shut_plate(toward: Vector3, color: Color) -> void:
	var way := Vector3(toward.x, 0.0, toward.z).normalized()
	if way == Vector3.ZERO:
		return
	for band: float in PLATE_BANDS:
		var points := PackedVector3Array()
		var _sized := points.resize(PLATE_POINTS)
		for i in PLATE_POINTS:
			var turn := lerpf(-PLATE_HALF_RAD, PLATE_HALF_RAD, float(i) / (PLATE_POINTS - 1))
			points[i] = way.rotated(Vector3.UP, turn) * PLATE_M + Vector3.UP * band
		_add_ribbon({"points": points, "color": color, "width": PLATE_WIDTH, "life": BOLT_LIFE, "on_ball": true, "upright": true})


# A ram through a machine: a bow wave thrown to both sides and a crest over it.
func bow_wave(at: Vector3, way: Vector3, reach: float, color: Color, crest: Color) -> void:
	var side := Vector3(-way.z, 0.0, way.x)
	for row in [[side, 0.12, color, 0.55], [-side, 0.12, color, 0.55], [side * 0.55, 0.85, crest, 0.32], [-side * 0.55, 0.85, crest, 0.32]]:
		var points := PackedVector3Array()
		for i in 6:
			var t := float(i) / 5.0
			points.append(at + way * (1.4 - 2.2 * t * t) + (row[0] as Vector3) * reach * t + Vector3.UP * (reach * float(row[1]) * sin(t * PI * 0.6) + 0.2))
		_add_ribbon({"points": points, "color": row[2], "width": row[3], "life": BOLT_LIFE, "thins": true})


func bit_hit(bit_name: String, point: Vector3, dir: Vector3, aim := Vector3.ZERO, fork_deg := Bolts.SPLIT_ANGLE_DEG) -> void:
	if not ShotBits.TABLE.has(bit_name) or (bit_name == "pull" and _flat(aim).length_squared() < 0.0001):
		return
	_add_flair({"kind": bit_name, "at": point, "dir": dir, "aim": aim, "fork_deg": fork_deg,
		"color": ShotBits.TABLE[bit_name]["color"]}, BIT_ALPHA, BIT_LIFE, BIT_CAP)


func frost_flash(at: Vector3) -> void:
	_add_flair({"kind": "frost", "at": at, "color": Palette.ICE}, PAYOFF_ALPHA, PAYOFF_LIFE, PAYOFF_CAP)


# The smoke and dust of a demolition charge, and what it throws up. It opens around the ball, wherever `ball_at` says it is.
# `stuff` is what it went off on, and flies with it.
func blast(at: Vector3, radius: float, stuff := "") -> void:
	if _weight != null:
		_weight.blast(at, radius)
	if _chips != null and stuff != "":
		var sight: Vector3 = at - _weight.ball_at.call() if _weight != null and _weight.ball_at.is_valid() else Vector3.FORWARD
		_chips.blast(stuff, at, radius, sight)


# What a shot flying along `flight` knocks off the thing it met. `normal` is a wall's face; a machine has none.
func strike(stuff: String, at: Vector3, flight: Vector3, normal := Vector3.ZERO, share := 1.0, sparks := 1.0,
		tone := Color.TRANSPARENT) -> void:
	if _chips != null and stuff != "" and share > 0.0:
		_chips.strike(stuff, at, flight, normal, share, sparks, tone)


func watch_ball(ball_at: Callable) -> void:
	_ball_at = ball_at
	if _weight != null:
		_weight.ball_at = ball_at


func watch_ground(ground_at: Callable) -> void:
	if _chips != null:
		_chips.ground_at = ground_at


func shockwave(at: Vector3, radius: float, color: Color) -> void:
	_add_flair({"kind": "quake", "at": at, "radius": radius, "color": color}, PAYOFF_ALPHA, PAYOFF_LIFE, PAYOFF_CAP)


static func is_bit_mark(entry: Dictionary) -> bool:
	return String(entry["kind"]) in ShotBits.NAMES


static func cap_group(entry: Dictionary) -> String:
	return "bit" if is_bit_mark(entry) else String(entry["kind"])


func _add_flair(entry: Dictionary, alpha: float, life: float, cap: int) -> void:
	var governed: Vector3 = Density.live().apply(FLAIR_CLASS, alpha, 1.0, life)
	entry["shade"] = governed.x
	entry["size"] = governed.y
	entry["life"] = governed.z
	entry["span"] = governed.z
	var group := cap_group(entry)
	var same: Array = _flair.filter(func(e): return cap_group(e) == group)
	for i in maxi(0, same.size() - cap + 1):
		_flair.erase(same[i])
	_flair.append(entry)
	set_process(true)


func clear() -> void:
	if _weight != null:
		_weight.clear()
	if _chips != null:
		_chips.clear()
	_beams.clear()
	_bolts.clear()
	_flair.clear()
	_arcs.clear()
	_rings.clear()
	_sparks.clear()
	_mesh.clear_surfaces()
	_strokes.clear()
	set_process(false)


func live_mark_count() -> int:
	return _arcs.size() + _rings.size() + _sparks.size() + _beams.size() + _bolts.size() + _flair.size()


func _process(delta: float) -> void:
	if not _arcs.is_empty():
		_arcs = _age(_arcs, delta)
	if not _rings.is_empty():
		_rings = _age(_rings, delta)
	if not _sparks.is_empty():
		_sparks = _age(_sparks, delta)
	if not _beams.is_empty():
		_beams = _age(_beams, delta)
	if not _bolts.is_empty():
		_bolts = _age(_bolts, delta)
		_carry_hoops()
	if not _flair.is_empty():
		_flair = _age(_flair, delta)
	_draw_strokes()
	if live_mark_count() == 0:
		_mesh.clear_surfaces()
		_mesh_accum = 0.0
		set_process(false)
		return
	_mesh_accum += delta
	if _mesh_accum < 0.022 and _mesh.get_surface_count() > 0:
		return
	_mesh_accum = 0.0
	_mesh.clear_surfaces()
	for entry in _bolts:
		_draw_bolt(entry)
	if _thick_open:
		_mesh.surface_end()
		_thick_open = false


func _draw_strokes() -> void:
	_strokes.begin()
	for entry: Dictionary in _arcs:
		var from: Vector3 = entry["from"]
		_strokes.add(Strokes.Kind.ARC, from, entry["to"] - from, entry["width"], Color(entry["color"], arc_alpha(entry)), entry["seed"], _spent(entry, _arc_span(entry)))
	for entry: Dictionary in _rings:
		_strokes.add(Strokes.Kind.RING, entry["at"] + Vector3.UP * 0.4, Vector3.RIGHT * float(entry["radius"]), RING_WIDTH,
			Color(entry["color"], ring_alpha(entry)), entry["seed"], _spent(entry, RING_LIFE))
	for entry: Dictionary in _sparks:
		_strokes.add(Strokes.Kind.SPARK, entry["at"], Vector3.RIGHT * SPARK_REACH, SPARK_WIDTH,
			Color(entry["color"], spark_alpha(entry)), entry["seed"], _spent(entry, SPARK_LIFE))
	for entry: Dictionary in _beams:
		var from: Vector3 = entry["from"]
		_strokes.add(Strokes.Kind.LINE, from, entry["to"] - from, BEAM_WIDTH, Color(entry["color"], beam_alpha(entry)), 0.0, 0.0)
	for entry: Dictionary in _flair:
		var alpha := flair_alpha(entry)
		for seg: Array in flair_lines(entry):
			var from: Vector3 = seg[0]
			_strokes.add(Strokes.Kind.LINE, from, seg[1] - from, FLAIR_WIDTH, Color(seg[2], alpha), 0.0, 0.0)
	_strokes.end()


static func _spent(entry: Dictionary, life: float) -> float:
	return 1.0 - clampf(entry["life"] / life, 0.0, 1.0)


# With flashes reduced no stroke shines above the share for signs. Many callers have already dimmed theirs, so this is a
# ceiling and not a second share.
static func _mild(alpha: float) -> float:
	return minf(alpha, FlashGuard.info(1.0))


static func _arc_span(entry: Dictionary) -> float:
	return entry.get("span", ARC_LIFE)


static func arc_alpha(entry: Dictionary) -> float:
	# A bolt stays longer than an arc, so with flashes reduced it is a sign: dimmed all the way, not only at its top.
	if entry.has("span"):
		return FlashGuard.info(entry["color"].a * BOLT_ALPHA * _left(entry))
	return _mild(entry["color"].a * _left(entry))


static func _left(entry: Dictionary) -> float:
	return clampf(entry["life"] / _arc_span(entry), 0.0, 1.0)


static func ring_alpha(entry: Dictionary) -> float:
	return _mild(entry["color"].a * 0.7 * clampf(entry["life"] / RING_LIFE, 0.0, 1.0))


static func spark_alpha(entry: Dictionary) -> float:
	return _mild(entry["color"].a * 0.9)


static func beam_alpha(entry: Dictionary) -> float:
	return _mild(entry["color"].a * clampf(entry["life"] / entry["span"], 0.0, 1.0))


static func bolt_alpha(entry: Dictionary) -> float:
	return FlashGuard.info(entry["color"].a * BOLT_ALPHA * clampf(entry["life"] / BOLT_LIFE, 0.0, 1.0))


static func flair_alpha(entry: Dictionary) -> float:
	return FlashGuard.info(entry["color"].a * float(entry["shade"]) * clampf(entry["life"] / entry["span"], 0.0, 1.0))


func brightest() -> float:
	var best := 0.0
	for entry in _arcs:
		best = maxf(best, arc_alpha(entry))
	for entry in _rings:
		best = maxf(best, ring_alpha(entry))
	for entry in _sparks:
		best = maxf(best, spark_alpha(entry))
	for entry in _beams:
		best = maxf(best, beam_alpha(entry))
	for entry in _bolts:
		best = maxf(best, bolt_alpha(entry))
	for entry in _flair:
		best = maxf(best, flair_alpha(entry))
	return best


static func _age(list: Array, delta: float) -> Array:
	var kept: Array = []
	for entry in list:
		entry["life"] -= delta
		if entry["life"] > 0.0:
			kept.append(entry)
	return kept


# A flat strip that turns its width to the eye, with a hotter core.
func _draw_bolt(entry: Dictionary) -> void:
	var points: PackedVector3Array = entry["points"]
	var color := Color(entry["color"], bolt_alpha(entry))
	var hot := color.lightened(FlashGuard.whiten(CORE_HEAT))
	var half := float(entry["width"]) * 0.5
	var lens := get_viewport().get_camera_3d()
	var eye := Vector3.ZERO
	var way := Vector3.ZERO
	# Half of the widest a line may be, for each metre it is in front of the lens.
	var per_metre := 0.0
	if lens != null:
		eye = lens.global_position
		way = -lens.global_basis.z
		var frame := lens.get_viewport().get_visible_rect().size
		var wide := frame.x / frame.y if lens.keep_aspect == Camera3D.KEEP_HEIGHT else 1.0
		per_metre = tan(deg_to_rad(lens.fov) * 0.5) * wide * LENS_SHARE
	var base := Vector3.ZERO
	if entry.has("on_ball") and _ball_at.is_valid():
		base = _ball_at.call()
	for i in points.size() - 1:
		var a := base + points[i]
		var b := base + points[i + 1]
		if a.is_equal_approx(b):
			continue
		var way_a := _across(points, i, base, eye, lens != null, entry.has("upright"))
		var way_b := _across(points, i + 1, base, eye, lens != null, entry.has("upright"))
		var half_a := half * _thinned(entry, float(i) / (points.size() - 1))
		var half_b := half * _thinned(entry, float(i + 1) / (points.size() - 1))
		if lens != null:
			var deep_a := (a - eye).dot(way)
			var deep_b := (b - eye).dot(way)
			if maxf(deep_a, deep_b) <= LENS_CUT_M:
				continue
			# Cut where it comes up to the lens, so the widths between the two ends stay under the limit too.
			if deep_a < LENS_CUT_M:
				a = a.lerp(b, (LENS_CUT_M - deep_a) / (deep_b - deep_a))
			elif deep_b < LENS_CUT_M:
				b = b.lerp(a, (LENS_CUT_M - deep_b) / (deep_a - deep_b))
			half_a = minf(half_a, maxf(deep_a, LENS_CUT_M) * per_metre)
			half_b = minf(half_b, maxf(deep_b, LENS_CUT_M) * per_metre)
		if not _thick_open:
			_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _thick)
			_thick_open = true
		_strip(a, b, way_a * half_a, way_b * half_b, color)
		# Its core is hotter than its sheath. With flashes reduced it would only add light.
		if not FlashGuard.on:
			_strip(a, b, way_a * half_a * CORE_SHARE, way_b * half_b * CORE_SHARE, hot)


# Which way a thick line is wide at one of its points: across the look of the eye, or upright for a plate. The two
# pieces that meet there share it, so a corner has no gap.
static func _across(points: PackedVector3Array, i: int, base: Vector3, eye: Vector3, seen: bool, upright: bool) -> Vector3:
	var last := points.size() - 1
	var before := points[maxi(i - 1, 0)]
	var after := points[mini(i + 1, last)]
	if last > 2 and points[0].is_equal_approx(points[last]) and (i == 0 or i == last):
		before = points[last - 1]
		after = points[1]
	var along := (after - before).normalized()
	if upright or not seen:
		var flat := along.cross(Vector3.RIGHT if absf(along.y) > 0.9 else Vector3.UP).normalized()
		return along.cross(flat) if upright else flat
	var out := along.cross(base + points[i] - eye).normalized()
	return out if out != Vector3.ZERO else Vector3.UP


# A wave thrown off a blow comes up out of nothing, is thickest early and runs out to a point.
static func _thinned(entry: Dictionary, part: float) -> float:
	return minf(1.0, part * 4.0 + 0.3) * (1.0 - part * part) if entry.has("thins") else 1.0


func _strip(a: Vector3, b: Vector3, from: Vector3, to: Vector3, color: Color) -> void:
	for corner: Array in [[a - from, 0.0], [a + from, 1.0], [b + to, 1.0], [a - from, 0.0], [b + to, 1.0], [b - to, 0.0]]:
		var across: float = corner[1]
		var at: Vector3 = corner[0]
		_mesh.surface_set_color(color)
		_mesh.surface_set_uv(Vector2(across, 0.5))
		_mesh.surface_add_vertex(at)


static func flair_lines(entry: Dictionary) -> Array:
	var grown := 1.0 - clampf(entry["life"] / entry["span"], 0.0, 1.0)
	var at: Vector3 = entry["at"]
	var color: Color = entry["color"]
	var reach := BIT_REACH * float(entry["size"])
	var out: Array = []
	match String(entry["kind"]):
		"pierce":
			var dir := _unit(entry["dir"], Vector3.FORWARD)
			var side := _side(dir)
			var tip := at + dir * reach * lerpf(0.7, 1.15, grown)
			out.append([at - dir * reach * 0.3, tip, color])
			out.append([tip, tip - dir * reach * 0.35 + side * reach * 0.25, color])
			out.append([tip, tip - dir * reach * 0.35 - side * reach * 0.25, color])
		"bounce":
			var leave := _unit(entry["dir"], Vector3.FORWARD)
			var came := _unit(entry["aim"], -leave.rotated(Vector3.UP, deg_to_rad(70.0)))
			out.append([at, at + came * reach * 0.8, color])
			out.append([at, at + leave * reach * lerpf(0.8, 1.1, grown), color])
			_cross(out, at, reach * 0.12, color)
		"split":
			var dir := _unit(entry["dir"], Vector3.FORWARD)
			var up := _side(dir).cross(dir).normalized()
			var fork := deg_to_rad(float(entry["fork_deg"]))
			out.append([at - dir * reach * 0.25, at, color])
			for side_sign in [-1.0, 1.0]:
				out.append([at, at + dir.rotated(up, fork * side_sign) * reach * lerpf(0.8, 1.15, grown), color])
			if float(entry["fork_deg"]) < Bolts.SPLIT_ANGLE_DEG - 0.01:
				var pop := color.lightened(FlashGuard.whiten(PRESS_POP))
				for i in 8:
					var ray := dir.rotated(up, TAU * i / 8.0)
					out.append([at + ray * reach * 0.12, at + ray * reach * lerpf(0.3, 0.45, grown), pop])
		"pull":
			var toward := _unit(_flat(entry["aim"]), Vector3.BACK)
			var side := _side(toward)
			var head := at + toward * reach * lerpf(0.8, 1.2, grown)
			out.append([at, head, color])
			out.append([head, head - toward * reach * 0.3 + side * reach * 0.22, color])
			out.append([head, head - toward * reach * 0.3 - side * reach * 0.22, color])
		"heat":
			for i in 6:
				var a := TAU * i / 6.0
				var ray := Vector3(cos(a), 1.4, sin(a)).normalized()
				out.append([at + ray * reach * 0.15, at + ray * reach * lerpf(0.45, 0.7, grown), color])
		"frost":
			var arm := FROST_REACH * lerpf(0.8, 1.0, grown)
			var centre := at
			for i in FROST_POINTS:
				var a := TAU * i / FROST_POINTS
				var out_dir := Vector3(cos(a), 0.0, sin(a))
				var tip := centre + out_dir * arm
				var knot := centre + out_dir * arm * 0.6
				out.append([centre, tip, color])
				for barb in [-1.0, 1.0]:
					out.append([knot, knot + out_dir.rotated(Vector3.UP, deg_to_rad(45.0) * barb) * arm * 0.3, color])
		"quake":
			var radius := float(entry["radius"])
			var eased := 1.0 - pow(1.0 - grown, 2.0)
			_circle(out, at, radius * lerpf(0.3, 0.92, eased), color)
			_circle(out, at, radius, color.darkened(0.25))
	return out


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)


static func _unit(v: Vector3, fallback: Vector3) -> Vector3:
	return v.normalized() if v.length_squared() > 0.0001 else fallback


static func _side(dir: Vector3) -> Vector3:
	var up_hint := Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.98 else Vector3.FORWARD
	return dir.cross(up_hint).normalized()


static func _cross(out: Array, at: Vector3, size: float, color: Color) -> void:
	for axis in [Vector3.RIGHT, Vector3.UP, Vector3.BACK]:
		out.append([at - axis * size, at + axis * size, color])


static func _circle(out: Array, at: Vector3, radius: float, color: Color) -> void:
	var centre := at + Vector3.UP * 0.4
	var previous := centre + Vector3(radius, 0.0, 0.0)
	for i in range(1, QUAKE_SEGMENTS + 1):
		var angle := TAU * i / QUAKE_SEGMENTS
		var point := centre + Vector3(cos(angle) * radius, 0.0, sin(angle) * radius)
		out.append([previous, point, color])
		previous = point
