extends "res://src/combat/threat_zone.gd"

const TelegraphRecord := preload("res://src/combat/telegraph_record.gd")
const LandingFit := preload("res://src/combat/landing_fit.gd")

const PRIORITY := Threat.PRIORITY
const LIFT := 0.2
const SECONDARY_TELL_FLOOR := 0.60

enum Shape { RING, LANE, WEDGE }

const UNTIMED_WARN_S := 1.0

var shape := Shape.RING
var center := Vector3.ZERO
var radius := 0.0
var dir := Vector3.FORWARD
var half_angle := 0.0
var width := 0.0
var reach_up := 3.5
var aerial := false
# The floor under the mark as it is. The painter's own is held at the walls, the light's is not.
var _ground := Callable()
var _ground_many := Callable()
var terrain
var progress := 0.0
var volley_flight := 0.0
var speed := 0.0
var launch := Vector3.ZERO
var bump := 0.0
var has_flight := false
var air_only := false

var _flashed := false
var lands_on_live := true
# What lands here hurts nobody by landing: it cracks the ground and throws dust, without the red flash of a blow.
var lands_dry := false
var _body_m := 0.0
var _body_reach := -1.0
var _lamplit := false
var _dark := false
var _from_m := 0.0
var _fine_lines := false
var _ground_strike := false
var _crowd_warning := false
# The ball's own strike: a thin ring on the ground, never a filled or standing mark.
var _own := false
var _fill_tint := Color(-1.0, -1.0, -1.0, -1.0)
var _bound_centre := Vector3.ZERO
var _last_painted_progress := -1.0
var _last_painted_age := -1.0
# The landing of this blow as far as it is ready (landing_fit.gd). A mark that moves has none.
var _landing: LandingFit
var _landing_moves := false


static func _make(terrain_ref: Variant, threat_type: int, zone_shape: Shape, at: Vector3, reach: float,
		is_aerial: bool = false) -> Node3D:
	var node: Node3D = new()
	node.type = threat_type
	node.shape = zone_shape
	node.terrain = terrain_ref
	node.reach_up = reach
	node.aerial = is_aerial
	node.center = at if is_aerial else Vector3(at.x, ground_under(terrain_ref, at), at.z)
	return node


static func _attach(parent: Node, node: Node3D) -> Node3D:
	parent.add_child(node)
	node._build()
	return node


static func ring(parent: Node, terrain_ref, threat_type: int, at: Vector3, ring_radius: float, reach := 3.5,
		tint := Palette.HAZARD, ground_strike := false) -> Node3D:
	var node := _make(terrain_ref, threat_type, Shape.RING, at, reach)
	node._ground_strike = ground_strike
	node.color = tint
	node.radius = ring_radius
	return _attach(parent, node)


static func own_ring(parent: Node, terrain_ref, at: Vector3, ring_radius: float, reach: float, tint: Color,
		threat_type := Threat.Type.INSTANT) -> Node3D:
	var node := _make(terrain_ref, threat_type, Shape.RING, at, reach)
	node._own = true
	node.color = tint
	node.radius = ring_radius
	return _attach(parent, node)


static func aerial_ring(parent: Node, terrain_ref, threat_type: int, band_bottom: Vector3, ring_radius: float,
		band_height: float, tint := Palette.HAZARD) -> Node3D:
	var node := _make(terrain_ref, threat_type, Shape.RING, band_bottom, band_height, true)
	node.color = tint
	node.radius = ring_radius
	return _attach(parent, node)


static func wave(parent: Node, terrain_ref, at: Vector3, wave_radius: float, wave_speed: float, warn: float,
		reach := 3.5) -> Node3D:
	var node := _make(terrain_ref, Threat.Type.WAVE, Shape.RING, at, reach)
	node.radius = wave_radius
	node.speed = wave_speed
	node.warn_seconds = warn
	return _attach(parent, node)


static func lane(parent: Node, terrain_ref, threat_type: int, from: Vector3, heading: Vector3, lane_length: float,
		lane_width: float, reach := 3.5, rush_warn := 0.0, from_above := false) -> Node3D:
	var node := _make(terrain_ref, threat_type, Shape.LANE, from, reach)
	node.tall = from_above
	var flat := Vector3(heading.x, 0.0, heading.z)
	node.dir = flat.normalized() if flat.length() > 0.01 else Vector3.FORWARD
	node.length = lane_length
	node.width = lane_width
	node.warn_seconds = rush_warn
	return _attach(parent, node)


static func wedge(parent: Node, terrain_ref, threat_type: int, apex: Vector3, heading: Vector3, wedge_radius: float,
		half_angle_deg: float, reach := 3.5, warn := 0.0, flight := 0.0) -> Node3D:
	var node := _make(terrain_ref, threat_type, Shape.WEDGE, apex, reach)
	var flat := Vector3(heading.x, 0.0, heading.z)
	node.dir = flat.normalized() if flat.length() > 0.01 else Vector3.FORWARD
	node.radius = wedge_radius
	node.half_angle = deg_to_rad(half_angle_deg)
	node.warn_seconds = warn
	node.volley_flight = flight
	return _attach(parent, node)


static func secondary_ring(parent: Node, terrain_ref, threat_type: int, at: Vector3, ring_radius: float,
		warn: float, reach := 3.5) -> Node3D:
	var node := ring(parent, terrain_ref, threat_type, at, ring_radius, reach, Palette.HAZARD)
	node.warn_seconds = maxf(warn, SECONDARY_TELL_FLOOR)
	return node


static func secondary_lane(parent: Node, terrain_ref, threat_type: int, from: Vector3, heading: Vector3,
		lane_length: float, lane_width: float, warn: float, reach := 3.5) -> Node3D:
	var node := lane(parent, terrain_ref, threat_type, from, heading, lane_length, lane_width, reach)
	node.warn_seconds = maxf(warn, SECONDARY_TELL_FLOOR)
	return node


static func secondary_wedge(parent: Node, terrain_ref, threat_type: int, apex: Vector3, heading: Vector3,
		wedge_radius: float, half_angle_deg: float, warn: float, reach := 3.5, flight := 0.0) -> Node3D:
	return wedge(parent, terrain_ref, threat_type, apex, heading, wedge_radius, half_angle_deg,
		reach, maxf(warn, SECONDARY_TELL_FLOOR), flight)


static func ground_under(terrain_ref, point: Vector3) -> float:
	if terrain_ref.has_method("height_at"):
		return terrain_ref.height_at(point)
	return terrain_ref.height(point.x, point.z)


func contains(point: Vector3) -> bool:
	if not _covers(point):
		return false
	if not aerial and not tall and terrain != null:
		_reach.lay_for([center, dir, radius, length, width, half_angle], descriptor, _ground, _ground_many)
		if not _reach.reaches(point, _ground):
			return false
	var ground: float = center.y if aerial else (ground_under(terrain, point) if terrain != null else center.y)
	var above := point.y - ground
	return above <= reach_up and above >= (0.0 if aerial else -2.0)


func _covers(point: Vector3) -> bool:
	var flat := Vector3(point.x - center.x, 0.0, point.z - center.z)
	if shape == Shape.RING:
		if type == Threat.Type.WAVE:
			var front := front_radius()
			return front >= 0.0 and flat.length() <= radius and absf(flat.length() - front) <= Threat.WAVE_EDGE
		return flat.length() <= radius
	if shape == Shape.WEDGE:
		var out := flat.length()
		return out <= radius and (out < 0.01 or flat.dot(dir) >= out * cos(half_angle))
	var along := flat.dot(dir)
	if along < _from_m or along > length:
		return false
	return (flat - dir * along).length() <= width * 0.5


# Metres over the ground from `point` to the nearest edge of what this mark covers, 0 inside it. A wedge counts as its
# whole circle, so the answer can be short for one and never long.
func gap_to(point: Vector3) -> float:
	var flat := Vector3(point.x - center.x, 0.0, point.z - center.z)
	if shape == Shape.LANE:
		flat -= dir * clampf(flat.dot(dir), minf(_from_m, length), length)
		return maxf(0.0, flat.length() - width * 0.5)
	return maxf(0.0, flat.length() - radius)


func end_point() -> Vector3:
	return center + dir * length


func front_radius() -> float:
	if type != Threat.Type.WAVE or age < warn_seconds:
		return -1.0
	return speed * (age - warn_seconds)


func is_spent() -> bool:
	return type == Threat.Type.WAVE and front_radius() - Threat.WAVE_EDGE > radius


func step(delta: float) -> void:
	age += delta
	set_progress(TelegraphRecord.phase_progress(age, warn_seconds))


# How much of the warning has run, 1 at the hit. A Hazard answers the same question.
func warn_fraction() -> float:
	return progress


func timing_progress() -> float:
	return clampf(progress, 0.0, 1.0)


func remaining_warn() -> float:
	return TelegraphRecord.remaining_seconds(warn_seconds, progress)


func set_flight(from: Vector3, arc_bump: float) -> void:
	launch = from
	bump = arc_bump
	has_flight = true
	_shine()
	_paint_motion()
	_repaint()
	_cut_bound()


func _horde_active() -> bool:
	if not is_inside_tree():
		return false
	var tree := get_tree()
	return tree != null and tree.root != null and bool(tree.root.get_meta("horde_active", false))


# How long what was lobbed at this mark is in the air, 0 without a throw (Threat.lob_bump turned round).
func flight_seconds(gravity: float) -> float:
	return sqrt(2.0 * bump / gravity) if has_flight else 0.0


func set_progress(value: float) -> void:
	var armed := progress < 1.0
	progress = clampf(value, 0.0, 1.0)
	if progress < 1.0:
		_prepare_landing()
	_shine()
	# Crossing warnings must agree on which attack hits first on this tick.
	var skip_repaint := not _crowd_warning and _painter != null and _last_painted_progress >= 0.0 \
		and not (armed and progress >= 1.0) and progress > 0.0 and progress < 1.0
	if skip_repaint:
		if type == Threat.Type.WAVE:
			if _last_painted_age >= 0.0 and age >= _last_painted_age:
				var age_diff := age - _last_painted_age
				if age_diff < 0.045 or (age_diff < 0.095 and _horde_active()):
					return
		else:
			var prog_diff := absf(progress - _last_painted_progress)
			if prog_diff < 0.032 or (prog_diff < (0.050 if _driven else 0.085) and _horde_active()):
				return
	_repaint()
	if armed and progress >= 1.0:
		_emit_went_live()
	if progress >= 1.0 and not _flashed:
		_flashed = true
		if lands_on_live:
			land()


func land() -> void:
	if not is_inside_tree() or not is_hostile():
		return
	var zone := descriptor()
	var lit := _light != null and Threat.lands(zone)
	var d := _landing_zone(zone, lit)
	var prepared: Array = _landing.take(d) if _landing != null else []
	_landing = null
	var flash := _flash_landing(d, center.y, LIFT, _painter != null and _painter.same_ground, prepared)
	if lit and flash != null and not lands_dry:
		GroundLight.strike(flash, zone, _ground, _light)


# The zone as its landing is drawn.
func _landing_zone(zone: Dictionary, lit: bool) -> Dictionary:
	var d := zone.duplicate()
	if _crowd_warning and shape == Shape.LANE:
		# A dash kicks up dirt at takeoff. A full lane of cracks would keep marking spent ground.
		d["length"] = minf(length, 1.0)
	if lit:
		# The grammar still cracks the ground and throws dust; the light is its flash, and an
		# instant is the only type it would fill as well.
		d["type"] = Threat.Type.PROJECTILE
	return d


# While it warns, a mark that stays where it is gets its landing ready bit by bit.
func _prepare_landing() -> void:
	if _landing_moves or _painter == null or not _painter.same_ground or not lands_on_live or not is_hostile():
		return
	var zone := descriptor()
	if not Threat.lands(zone):
		return
	var d := _landing_zone(zone, _light != null)
	if _landing == null:
		_landing = LandingFit.new(d, _painter.ground, _painter.ground_many, _painter.lift)
	elif not _landing.fits(d):
		_landing = null
		_landing_moves = true
	else:
		_landing.step()


# Whether all of the landing is worked out already.
func landing_ready() -> bool:
	return _landing != null and _landing.ready()


func run_body(along: float, reach: float) -> void:
	_body_m = along
	_body_reach = reach
	_shine()
	if _crowd_warning:
		_painter.rush_body(along, reach)


func descriptor() -> Dictionary:
	var d := {"type": type, "tone": color, "centre": center, "reach": reach_up, "progress": progress, "live": progress >= 1.0}
	if _ground_strike:
		d["ground_strike"] = true
	if _fine_lines:
		d["fine_lines"] = true
	if tall:
		d["tall"] = true
	if _lamplit:
		d["lamplit"] = true
	if _own:
		d["outline_only"] = true
		d["own"] = true
	match shape:
		Shape.RING:
			d["form"] = "radial"
			d["r_in"] = 0.0
			d["r_out"] = radius
			d["a0"] = 0.0
			d["a1"] = TAU
		Shape.WEDGE:
			var mid := atan2(dir.z, dir.x)
			d["form"] = "radial"
			d["r_in"] = 0.0
			d["r_out"] = radius
			d["a0"] = mid - half_angle
			d["a1"] = mid + half_angle
			d["pull"] = true
		Shape.LANE:
			d["form"] = "lane"
			d["dir"] = dir
			d["back"] = 0.0
			d["length"] = length
			d["half_width"] = width * 0.5
			if _body_reach >= 0.0:
				d["body_m"] = _body_m
				d["body_reach"] = _body_reach
	if aerial:
		d["aerial"] = true
	if type == Threat.Type.WAVE:
		d["front"] = front_radius()
	if has_flight:
		d["launch"] = launch
		d["bump"] = bump
	if air_only:
		d["air"] = true
	return d


func threat_at() -> Vector3:
	return center


# How far from threat_at() it still hits.
func threat_reach() -> float:
	return length if shape == Shape.LANE else radius


# `heard_s` is how long ago its warning sounded.
func seconds_until_hit(heard_s: float) -> float:
	# A mark that is only driven by its progress does not say how long it runs: its pace so far does.
	if warn_seconds > 0.0:
		return remaining_warn() + volley_flight
	return heard_s * (1.0 - progress) / progress if progress > 0.1 else UNTIMED_WARN_S


# While live, this strip is lit as lamp light on the ground.
func set_lamplit() -> void:
	_lamplit = true
	_shine()


# The strip has no harm left in it: its light goes out. contains() still answers.
func put_out() -> void:
	_dark = true
	_shine()


# A lesser blow shows a lesser light.
func soften(strength: float) -> void:
	if _light != null:
		_light.strength = strength
		_shine()


# Laid ahead of time: nobody sees it and it warns of nothing until appear(). Again after appear() it
# starts over.
func stand_by() -> void:
	visible = false
	remove_from_group("telegraph")
	if is_in_group(Threat.GROUP):
		remove_from_group(Threat.GROUP)
	age = 0.0
	set_progress(0.0)


func appear() -> void:
	visible = true
	add_to_group("telegraph")
	if is_hostile():
		add_to_group(Threat.GROUP)


# The blow has passed the first `metres` of a street: they are dark and no danger any more.
func begin_at(metres: float) -> void:
	_from_m = metres
	if _light != null:
		_light.from_m = metres
		_shine()


# Only the floor shows the mark, up to `metres` over it: no wall and nothing that falls through it.
func keep_low(metres: float) -> void:
	if _light != null:
		_light.low_m = metres
		_shine()


func _can_read_bound() -> bool:
	return center == _bound_centre


func _cut_bound() -> void:
	if _painter == null or not is_hostile():
		return
	_bound_centre = center
	super()


func _build() -> void:
	add_to_group("telegraph")
	if is_hostile():
		add_to_group(Threat.GROUP)
		if is_inside_tree():
			_fine_lines = Threat.close_crowd(get_tree(), center)
			var rush := type == Threat.Type.LANE and shape == Shape.LANE and warn_seconds > 0.0
			var volley := type == Threat.Type.INSTANT and shape == Shape.WEDGE and volley_flight > 0.0
			_crowd_warning = _fine_lines and (rush or volley) and _horde_active() and Threat.soft()
			if _crowd_warning and volley:
				# The shells signal their own landings after launch.
				lands_on_live = false
	global_position = center + Vector3.UP * LIFT
	if not Threat.valid(type):
		push_error("telegraph committed without an attack type")
		return
	var d := descriptor()
	_create_painter(center, dir, 0.035 if _ground_strike else LIFT, d)
	if aerial:
		var flat_y := center.y
		_painter.flat_ground = true
		_painter.ground = func(_point: Vector3) -> float: return flat_y
	elif terrain != null:
		# The strike's dust asks for the ground after this node is gone, so the lambda must not hold it.
		var land = terrain
		_painter.ground = func(point: Vector3) -> float: return ground_under(land, point)
		if terrain.has_method("heights"):
			_painter.ground_many = terrain.heights
		_ground = _painter.ground
		_ground_many = _painter.ground_many
		_reach.lay(d, _ground, _ground_many)
		_painter.hold(_reach, _painter.ground, _painter.ground_many, true)
	add_child(_painter)
	# A warning in a crowd stays painted: its passes merge crossing lanes into one fill and clear
	# the ground a runner has left, which one light to a mark cannot do.
	if not aerial and not _crowd_warning and GroundLight.floor_light:
		_mount_ground_light()
	if _crowd_warning:
		_painter.paint_crowd(Threat.crowd_marks(d), half_angle)
	elif _driven:
		var base_marks := Threat.marks(d, false) if type == Threat.Type.INSTANT else Threat.static_marks(d)
		_painter.paint(_meshed(base_marks + Threat.driven_marks(d)), Threat.ALL_BUILD_LAYERS)
	else:
		_painter.paint(_meshed(Threat.marks(d, false)), Threat.STATIC_LAYERS)
	_shine()
	_repaint()
	_cut_bound()


# What the mesh painter still draws: all of a mark in the air, only what stands up from a floor one.
func _meshed(marks: Array) -> Array:
	if _light == null:
		return marks
	if _own:
		# Nothing but the thin line a sent-back shell flies along.
		var line := marks.filter(func(m: Dictionary) -> bool: return m["role"] in ["trace", "trace_under"])
		for m: Dictionary in line:
			if m["role"] == "trace":
				m["tone"] = Color(Palette.LEDGER_CREAM, (m["tone"] as Color).a)
		return line
	return GroundLight.standing(marks)


func _shine() -> void:
	if _light == null:
		return
	_light.visible = not _dark and (not _ground_strike or progress < 1.0)
	_light.show_zone(descriptor(), _ground)


func _paint_motion() -> void:
	if _painter != null and _driven:
		_painter.paint(_meshed(Threat.driven_marks(descriptor())), Threat.MOTION_LAYERS)


func _repaint() -> void:
	if _painter == null:
		return
	if _ground_strike:
		_painter.visible = progress < 1.0
		if not _painter.visible:
			return
	_last_painted_progress = progress
	_last_painted_age = age
	if _crowd_warning:
		if shape == Shape.WEDGE:
			_painter.crowd_phase(radius, radius * sin(half_angle), progress, remaining_warn() + volley_flight)
		else:
			_painter.crowd_phase(length, width * 0.5, progress, remaining_warn())
		return
	var d := descriptor()
	if _driven:
		_painter.drive(Threat.drive(d))
	else:
		_painter.paint(_meshed(Threat.marks(d, true)), Threat.MOTION_LAYERS)
		_bound_stale = _bound_stale or _bound.size != Vector3.ZERO
	var fill := Threat.fill_tint(d) if (type == Threat.Type.INSTANT and progress >= 1.0) else Color(0.0, 0.0, 0.0, 0.0)
	if fill != _fill_tint and (_painter.has_layer("fill") or (_light == null and not _driven and type == Threat.Type.INSTANT)):
		_fill_tint = fill
		_painter.tint("fill", fill)


static func material(alpha: float, tint := Palette.HAZARD) -> StandardMaterial3D:
	var mat := Palette.unshaded(Color(tint, alpha))
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.no_depth_test = true
	mat.render_priority = PRIORITY
	return mat
