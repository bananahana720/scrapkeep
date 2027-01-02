extends Node3D

const Tuning := preload("res://src/movement/tuning.gd")
const Palette := preload("res://src/core/palette.gd")
const Threat := preload("res://src/combat/threat_grammar.gd")
const WarningBound := preload("res://src/combat/warning_bound.gd")
const BigBlow := preload("res://src/boss/big_blow.gd")
const GroundLight := preload("res://src/combat/ground_light.gd")
const Reach := preload("res://src/combat/reach.gd")
const Roster := preload("res://src/combat/roster.gd")

enum Shape { SECTOR, ANNULUS, LANE }
enum { WARN, LIVE, DONE }

signal went_live

const MIN_WARN := 1.0
const AIM_MAX := 0.6
const DRAW_LIFT := 0.08
# The middle of a ball that lies on the ground is no higher than this.
const LIES_M := Tuning.RADIUS + 0.5
const MOLTEN := Color("ff7a2e")
const RING_SEGMENTS := Threat.SEGMENTS

var attack_id := ""
var type := Threat.UNSET
var shape := Shape.ANNULUS
var state := WARN
var age := 0.0
var warn_seconds := MIN_WARN
var warn_floor := MIN_WARN
var cued := false
var live_seconds := 1.0
# He aims first: for this long, at the head of the warning, the empty edge slides after the ball.
# Then it stops dead and the rest of the warning fills it. `aim_with` moves the shape each step.
var aim_seconds := 0.0
var aim_with := Callable()
var centre := Vector3.ZERO
var r_in := 0.0
var r_out := 0.0
var a_from := 0.0
var a_to := 0.0
var heading := Vector3.FORWARD
var back := 0.0
var length := 0.0
var half_width := 0.0
var reach := 3.0
# The blow really goes up, so it is not cut off on walls (reach.gd). Set after a commit.
var tall := false
var _reach := Reach.new()
var ground := Callable()
var ground_many := Callable()
var excluded := Callable()
var color := Palette.HAZARD
var fine_lines := false
# A sweep that must read by shape alone: broad dark and lit bars over the ground it has yet to cross.
var hatched := false
# Where its warning sounds from. Not given, that is its centre.
var heard_at := Vector3.INF
# What the mark is painted on where that is not the ground it is measured from, such as raised bars.
var drawn_on := Callable()
# Its light fills from the outer edge inwards and grows brighter until it strikes (ground_light.gd).
var gathers := false
# A boss's big blow (big_blow.gd): a second rim inside the first.
var big := false
var warning_only := false
var owner_voice := ""
var mechanic_tag := ""
# The kind of the machine whose blow this marks (Roster), empty for one of the world.
var struck_by := "":
	set(kind):
		struck_by = kind
		_of_boss = Roster.is_boss(kind)
# A boss strikes here, not a machine: dark teeth stand across its rim. A shape, so it reads without colour too.
var _of_boss := false
var prev_fraction := 0.0

var _painter
# The mark on the floor; the painter keeps only what stands up from it.
var _light
var _preceding_sweep
var _driven := false
var _built := false
var _outline_drawn := false
var _open: Array[bool] = []
var _bound := AABB()
var _bound_stale := false
var bound_merges := 0
var _last_paint_state := -1
var _last_paint_progress := -1.0
var _last_paint_front := -2.0
var _last_paint_lane_front := -2.0
var _ground_cache: Dictionary = {}


func commit_sector(id: String, threat_type: int, at: Vector3, band: Vector2, from_angle: float, to_angle: float, height: float,
		warn: float, live: float) -> void:
	shape = Shape.SECTOR
	attack_id = id
	centre = at
	r_in = band.x
	r_out = band.y
	a_from = from_angle
	a_to = to_angle
	reach = height
	_times(threat_type, warn, live)


func hold_fill_until_clear(previous) -> void:
	# Follow the actual cut, including an early finish, without moving either attack's clock.
	_preceding_sweep = previous


func commit_annulus(id: String, threat_type: int, at: Vector3, band: Vector2, height: float, warn: float, live: float) -> void:
	shape = Shape.ANNULUS
	attack_id = id
	centre = at
	r_in = band.x
	r_out = band.y
	reach = height
	_times(threat_type, warn, live)


func commit_lane(id: String, threat_type: int, from: Vector3, dir: Vector3, behind: float, ahead: float, half: float,
		height: float, warn: float, live: float) -> void:
	shape = Shape.LANE
	attack_id = id
	centre = from
	heading = Vector3(dir.x, 0.0, dir.z).normalized()
	back = behind
	length = ahead
	half_width = half
	reach = height
	_times(threat_type, warn, live)


func _times(threat_type: int, warn: float, live: float) -> void:
	type = threat_type
	warn_seconds = maxf(warn_floor, warn)
	live_seconds = live
	tall = false
	if not aiming():
		name = "Hazard_%s" % attack_id


func take_aim(seconds: float, slide: Callable) -> void:
	aim_seconds = clampf(seconds, 0.0, AIM_MAX + BigBlow.longer(big))
	aim_with = slide


func aiming() -> bool:
	return state == WARN and age < aim_seconds


# How far the bars have come. Empty while he aims, full in the step the blow lands.
func fill_fraction() -> float:
	return warn_fraction() if aim_seconds <= 0.0 else clampf((age - aim_seconds) / maxf(warn_seconds - aim_seconds, 0.001), 0.0, 1.0)


func _ready() -> void:
	if is_hostile():
		add_to_group(Threat.GROUP)
	if not Threat.valid(type):
		push_error("hazard %s committed without an attack type" % attack_id)
		return
	if type == Threat.Type.WAVE and shape != Shape.SECTOR:
		push_error("hazard %s: a WAVE hazard is a sector sweep" % attack_id)
		return
	_painter = Threat.Painter.new()
	_painter.floor_y = centre.y
	_painter.lift = DRAW_LIFT
	if shape == Shape.ANNULUS and excluded.is_valid():
		_open = _open_segments()
	var d0 := descriptor()
	_reach.lay(d0, ground_at)
	_painter.hold(_reach, shown_at(), _ground_many_cached if ground_many.is_valid() and not drawn_on.is_valid() else Callable())
	_driven = Threat.can_drive(d0)
	_painter.driven = _driven
	_painter.centre = centre
	_painter.heading = Vector2(heading.x, heading.z)
	_painter.motion_class = {Threat.Type.WAVE: "swept", Threat.Type.LANE: "run"}.get(type, "fill")
	_painter.area_class = "reach" if type == Threat.Type.PROJECTILE else "area"
	add_child(_painter)
	_light = GroundLight.new()
	_light.share_floor(_reach)
	add_child(_light)
	_paint(true)
	_cut_bound()


func step(delta: float) -> void:
	prev_fraction = live_fraction()
	var sliding := aiming() and aim_with.is_valid()
	if sliding:
		aim_with.call(self)
		_follow_shape()
	age += delta
	if state == WARN and age >= warn_seconds:
		state = LIVE
		went_live.emit()
		land()
	if state == LIVE and age >= warn_seconds + live_seconds:
		state = DONE
	var reshaped := false
	if shape == Shape.ANNULUS and excluded.is_valid() and is_inside_tree():
		var open := _open_segments()
		if open != _open:
			_open = open
			reshaped = true
	_paint(reshaped or sliding)
	if reshaped or (sliding and not aiming()):
		_cut_bound()
	_grow_bound()


func _follow_shape() -> void:
	if _painter == null:
		return
	_painter.centre = centre
	_painter.heading = Vector2(heading.x, heading.z)
	_painter.floor_y = centre.y
	_reach.lay(descriptor(), ground_at)
	_painter.invalidate_ground()


func draws(point: Vector3) -> bool:
	var r := _flat(point - centre).length()
	if shape != Shape.ANNULUS or r < r_in or r > r_out:
		return contains(point)
	var d := _flat(point - centre)
	var i := int(floor(wrapf(atan2(d.z, d.x), 0.0, TAU) / TAU * RING_SEGMENTS)) % RING_SEGMENTS
	return _open.size() != RING_SEGMENTS or not _open[i]


func _open_segments() -> Array[bool]:
	var open: Array[bool] = []
	var mid := (r_in + r_out) * 0.5
	for i in RING_SEGMENTS:
		var a := TAU * (i + 0.5) / RING_SEGMENTS
		open.append(excluded.is_valid() and excluded.call(centre + Vector3(cos(a), 0.0, sin(a)) * mid))
	return open


var lane_front := -1.0


func is_live() -> bool:
	return state == LIVE


func is_done() -> bool:
	return state == DONE


func seconds_until_live() -> float:
	return maxf(0.0, warn_seconds - age)


func warn_fraction() -> float:
	return clampf(age / warn_seconds, 0.0, 1.0)


func live_fraction() -> float:
	return clampf((age - warn_seconds) / maxf(0.001, live_seconds), 0.0, 1.0)


func sweep_angle() -> float:
	return lerpf(a_from, a_to, live_fraction())


func front() -> float:
	if state == WARN:
		return -1.0
	return absf(a_to - a_from) * live_fraction()


func land() -> void:
	if not is_inside_tree() or not is_hostile():
		return
	var floor: bool = _painter != null
	var d := descriptor()
	if Threat.lands(d):
		# The grammar still cracks the ground and throws dust; the light is already full, and an
		# instant is the only type it would fill as well.
		d["type"] = Threat.Type.PROJECTILE
	Threat.flash(get_parent(), d, centre.y, DRAW_LIFT, _painter.ground if floor else Callable(),
		_painter.ground_many if floor else Callable())


func finish() -> void:
	state = DONE


func invalidate_ground() -> void:
	_ground_cache.clear()
	_reach.forget()
	if _light != null:
		_light.forget()
	_reach.lay(descriptor(), ground_at)
	if _painter != null:
		_painter.invalidate_ground()
	_built = false
	_outline_drawn = false
	_last_paint_state = -1
	_last_paint_progress = -1.0
	_last_paint_front = -2.0
	_last_paint_lane_front = -2.0


# The height its picture lies on. Who is hit is always measured from the ground itself.
func shown_at() -> Callable:
	return drawn_on if drawn_on.is_valid() else ground_at


func ground_at(point: Vector3) -> float:
	if not ground.is_valid():
		return centre.y
	# A shaft lip can be a full storey below a point in the same 2 cm cell.
	var key := Vector2(point.x, point.z)
	var cached = _ground_cache.get(key)
	if cached != null:
		return float(cached)
	var h := float(ground.call(point))
	if _ground_cache.size() < 2048:
		_ground_cache[key] = h
	return h


func _ground_many_cached(points: PackedVector2Array) -> PackedFloat64Array:
	var n := points.size()
	var out := PackedFloat64Array()
	out.resize(n)
	if n == 0:
		return out
	var miss_idx := PackedInt32Array()
	var miss_pts := PackedVector2Array()
	for i in n:
		var p := points[i]
		var key := p
		var cached = _ground_cache.get(key)
		if cached != null:
			out[i] = float(cached)
		else:
			miss_idx.append(i)
			miss_pts.append(p)
	if not miss_pts.is_empty():
		var ys: PackedFloat64Array = ground_many.call(miss_pts)
		if ys.size() == miss_pts.size():
			for k in miss_pts.size():
				var h := float(ys[k])
				out[miss_idx[k]] = h
				if _ground_cache.size() < 2048:
					var p := miss_pts[k]
					_ground_cache[p] = h
		else:
			for k in miss_pts.size():
				var p := miss_pts[k]
				out[miss_idx[k]] = ground_at(Vector3(p.x, centre.y, p.y))
	return out


func contains(point: Vector3) -> bool:
	var in_shape := false
	match shape:
		Shape.SECTOR:
			var dx := point.x - centre.x
			var dz := point.z - centre.z
			var r2 := dx * dx + dz * dz
			if r2 >= r_in * r_in and r2 <= r_out * r_out:
				var u := sweep_offset(point)
				# The ball's centre, as for rings and lanes: unpainted ground does not hurt.
				in_shape = u >= 0.0 and u <= absf(a_to - a_from)
		Shape.ANNULUS:
			var dx := point.x - centre.x
			var dz := point.z - centre.z
			var r2 := dx * dx + dz * dz
			if r2 >= r_in * r_in and r2 <= r_out * r_out:
				in_shape = not (excluded.is_valid() and excluded.call(point))
		Shape.LANE:
			var local := _flat(point - centre)
			var along := local.dot(heading)
			in_shape = along >= -back and along <= length and absf(local.dot(side())) <= half_width
	if not in_shape:
		return false
	if not tall and ground.is_valid():
		_reach.lay_for([shape, centre, heading, r_out, a_from, a_to, back, length, half_width], descriptor, ground_at)
		if not _reach.reaches(point, ground_at):
			return false
	var above := point.y - ground_at(point)
	return above <= reach and above >= -2.0


# Whether a ball that lies here burns now or will before the mark is done. A flat mark has no height to measure, and the
# ball's middle is above it all the same.
func will_burn(point: Vector3) -> bool:
	if contains(point):
		return true
	var ground_y := ground_at(point)
	return point.y > ground_y and point.y <= ground_y + LIES_M and contains(Vector3(point.x, ground_y, point.z))


func sweep_offset(point: Vector3) -> float:
	var d := _flat(point - centre)
	var angle := atan2(d.z, d.x)
	var dir := signf(a_to - a_from) if a_to != a_from else 1.0
	return wrapf((angle - a_from) * dir, -PI, PI)


func side() -> Vector3:
	return Vector3.UP.cross(heading).normalized()


func lane_along(point: Vector3) -> float:
	return _flat(point - centre).dot(heading)


func lane_lateral(point: Vector3) -> float:
	return _flat(point - centre).dot(side())


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)


func descriptor() -> Dictionary:
	var d := {"type": type, "tone": color, "centre": centre, "reach": reach, "progress": fill_fraction(),
		"live": state == LIVE}
	if tall:
		d["tall"] = true
	if aiming():
		d["aiming"] = true
	if gathers:
		d["gathers"] = true
	if big:
		d["big"] = true
	if fine_lines:
		d["fine_lines"] = true
		if hatched:
			d["hatched"] = true
		if state == WARN and is_instance_valid(_preceding_sweep) and not _preceding_sweep.is_done():
			d["outline_only"] = true
	if state == LIVE:
		d["live_age"] = maxf(age - warn_seconds, 0.0)
	match shape:
		Shape.SECTOR:
			d.merge({"form": "radial", "r_in": r_in, "r_out": r_out, "a0": a_from, "a1": a_to})
		Shape.ANNULUS:
			d.merge({"form": "radial", "r_in": r_in, "r_out": r_out, "a0": 0.0, "a1": TAU, "open": _open,
				"live_tone": color.lerp(MOLTEN, 0.5)})
		Shape.LANE:
			d.merge({"form": "lane", "dir": heading, "back": back, "length": length, "half_width": half_width})
			if lane_front >= 0.0:
				d["front_m"] = lane_front
	if _of_boss:
		d["owner"] = Palette.CHARCOAL
	if type == Threat.Type.WAVE:
		d["front"] = front()
	return d


func threat_kind() -> String:
	return Threat.kind(type)


func is_hostile() -> bool:
	return Threat.stance(color) == "hostile"


func threat_at() -> Vector3:
	return heard_at if heard_at.is_finite() else centre


# How far from threat_at() it still hits.
func threat_reach() -> float:
	return length if shape == Shape.LANE else r_out


# `heard_s` is how long ago its warning sounded.
func seconds_until_hit(_heard_s: float) -> float:
	return seconds_until_live()


func painter() -> Threat.Painter:
	return _painter


func light() -> GroundLight:
	return _light


func screen_bound_box() -> AABB:
	if _painter == null or state == DONE:
		return AABB()
	if _bound_stale and not WarningBound.test_skip_hazard_merge:
		_bound_stale = false
		bound_merges += 1
		_bound = _bound.merge(WarningBound.mesh_box(self))
	return _bound


func _grow_bound() -> void:
	if _bound.size != Vector3.ZERO:
		_bound_stale = true


func _cut_bound() -> void:
	if _bound.size != Vector3.ZERO or _painter == null or not is_hostile() or _open.has(true):
		return
	_bound = WarningBound.box(descriptor(), WarningBound.mesh_box(self))


func _paint(reshaped: bool) -> void:
	if _painter == null:
		return
	_painter.visible = state == WARN or (state == LIVE and not warning_only)
	_light.visible = _painter.visible
	if not _painter.visible:
		return
	var d := descriptor()
	_light.show_zone(d, shown_at())
	# While it aims the light shows the empty edge, and the painter has nothing standing to add.
	if d.has("aiming"):
		_built = false
		return
	var outline_only := d.has("outline_only")
	# A committed rim is stationary. Upload it once and repaint on the first clear tick.
	if _outline_drawn and outline_only and not reshaped:
		return
	var outline_flipped := _outline_drawn != outline_only
	_outline_drawn = outline_only
	if _driven:
		if reshaped or not _built or outline_flipped:
			_built = true
			var base_marks := Threat.marks(d, false) if type == Threat.Type.INSTANT else Threat.static_marks(d)
			if not outline_only:
				base_marks += Threat.driven_marks(d)
			_painter.paint(GroundLight.standing(base_marks), Threat.ALL_BUILD_LAYERS)
		if not outline_only:
			_painter.drive(Threat.drive(d))
		return
	if reshaped or not _built:
		_built = true
		_painter.paint(GroundLight.standing(Threat.marks(d, false)), Threat.STATIC_LAYERS)
	var prog := float(d["progress"])
	var fr := float(d.get("front", -1.0))
	var need_motion := reshaped or outline_flipped or state != _last_paint_state \
		or absf(prog - _last_paint_progress) >= 0.015 \
		or (prog >= 1.0 and _last_paint_progress < 1.0) \
		or absf(fr - _last_paint_front) >= 0.025 \
		or absf(lane_front - _last_paint_lane_front) >= 0.05
	if need_motion:
		_last_paint_state = state
		_last_paint_progress = prog
		_last_paint_front = fr
		_last_paint_lane_front = lane_front
		_painter.paint(GroundLight.standing(Threat.marks(d, true)), Threat.MOTION_LAYERS)
