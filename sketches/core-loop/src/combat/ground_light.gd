extends MeshInstance3D
# A mark on the ground as light: a zone described the way threat_grammar.gd describes one, lit on
# whatever solid surface lies under it. One box per mark, nothing sampled per vertex.
# Where it lies: assets/shaders/ground_light.gdshader. What is painted in it:
# assets/shaders/ground_paint.gdshaderinc.

const Threat := preload("res://src/combat/threat_grammar.gd")
const Palette := preload("res://src/core/palette.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const Reach := preload("res://src/combat/reach.gd")
const SHADER_PATH := "res://assets/shaders/ground_light.gdshader"

const AREA := 1
const SHOT := 2
const LANE := 3
const SHOVE := 4
# A live strip that a lamp burns: warm flickering pools of light (the lamp swarm's beam).
const LAMPLIT := 10
const RING_FRONT := 5
const SWEEP := 6
const DASHED := 7
# An area that fills from its outer edge inwards and grows brighter until it strikes.
const GATHER := 8
# A sweep on ground of the danger's own brightness: broad bars with dark ones between them.
const HATCH := 9

const EDGE_M := 0.2
# Flicker of a lamplit strip, beats a second.
const LAMP_HZ := 2.4
# How far under and over the sampled ground a surface still takes the light.
const BELOW_M := 0.8
const ABOVE_M := 1.2
const DISC_SIDES := 12
# Seconds the light takes to go out once the blow has landed. Out means safe.
const OUT_S := 0.15
# The mesh painter's marks that stay painted: those that stand up in the air, and a boss's brass
# rim ticks, which say whose blow it is. Everything else it drew on the floor is the light's.
const STANDING_ROLES := ["trace", "trace_under", "band", "band_top", "owner"]

# Off, a floor mark is left to the mesh painter, as one in the air is: the painter's own tests
# draw that way.
static var floor_light := true
static var _box: BoxMesh
static var _drum: CylinderMesh
static var _material: ShaderMaterial

# What `_shape` works out, for a second light on the same zone to take over.
const SHAPE_PARAMETERS := [&"middle", &"floor_near", &"floor_far", &"origin", &"extent", &"slope", &"ceiling"]

var _key := []
var _fill := Vector4.ZERO
# False for a mark that never fills.
var _fills := true
var _reach := Reach.new()
# Lowest and highest metres from the tilted ground plane that take the light.
var _span := Vector2.ZERO
# Below 1 for a lesser blow.
var strength := 1.0
# The edge alone, for a floor that shows its own heat.
var hollow := false
# Metres over the ground plane that take the light, for a mark at the foot of a wall that is about to fall
# through it. Below 0 the light goes as high as the blow reaches.
var low_m := -1.0
# A street is dark this many metres from where it starts.
var from_m := 0.0
var _out := -1.0
var _lit := AABB()


static func reset_for_tests() -> void:
	floor_light = true
	_box = null
	_drum = null
	_material = null


static func shared_material() -> ShaderMaterial:
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = load(SHADER_PATH)
		_material.render_priority = Threat.PRIORITY
		_material.set_shader_parameter("climb", Vector3(Reach.CLIMB_M, Reach.WALL_Y, Reach.FILL_M))
	return _material


# Both windows for the warm-up, without a zone, so they light nothing.
static func warm_views() -> Array[Node3D]:
	_make_windows()
	var out: Array[Node3D] = []
	for window: Mesh in [_box, _drum]:
		var view := MeshInstance3D.new()
		view.mesh = window
		view.material_override = shared_material()
		view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		out.append(view)
	return out


static func _make_windows() -> void:
	if _box == null:
		_box = BoxMesh.new()
		_box.size = Vector3.ONE
		_drum = CylinderMesh.new()
		_drum.radial_segments = DISC_SIDES
		_drum.rings = 0
		# Its flat sides stand one radius from the middle, so the disc fits inside.
		_drum.top_radius = 1.0 / cos(PI / DISC_SIDES)
		_drum.bottom_radius = _drum.top_radius
		_drum.height = 1.0


func _init() -> void:
	_make_windows()
	material_override = shared_material()
	top_level = true
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	set_instance_shader_parameter("open_bits", Vector2i.ZERO)


static func standing(marks: Array) -> Array:
	return marks.filter(func(m: Dictionary) -> bool: return m["role"] in STANDING_ROLES)


# The floor is walked once for a mark: its owner, which asks whom the blow hits, hands its own here.
func share_floor(reach: Reach) -> void:
	_reach = reach


# The blow has landed: the whole zone is lit for the frame it hits and is gone OUT_S later. Of a blow into the ground
# only the rim is lit, so that what struck stays clear.
# `warned` is the light that warned of it, already fitted to the ground.
static func strike(parent: Node, d: Dictionary, ground := Callable(), warned: MeshInstance3D = null) -> Node3D:
	var light: MeshInstance3D = load("res://src/combat/ground_light.gd").new()
	light._out = 0.0
	light.strength = FlashGuard.info(1.0)
	parent.add_child(light)
	if warned != null:
		light._take_shape(warned)
	var full := d.duplicate()
	full["live"] = true
	light.show_zone(full, ground)
	if d.has("ground_strike"):
		var ends: Vector4 = light.get_instance_shader_parameter("extent")
		ends.x = maxf(ends.x, ends.y - Threat.GROUND_STRIKE_RIM)
		light.set_instance_shader_parameter("extent", ends)
	return light


func _ready() -> void:
	set_process(_out >= 0.0)


func _process(delta: float) -> void:
	_out += delta
	if _out >= OUT_S:
		queue_free()
		return
	var share: Vector4 = get_instance_shader_parameter("fill")
	share.w = strength * (1.0 - _out / OUT_S)
	set_instance_shader_parameter("fill", share)


# The ground changed under the mark.
func forget() -> void:
	_key = []
	_reach.forget()


# The world box of what takes the light. The mesh is only a window onto it, and larger.
func lit_box() -> AABB:
	return _lit


# The zone shown last, with more of its warning run. Nothing else in it may have changed.
func fill_to(progress: float) -> void:
	if _fills and _fill.x != progress:
		_fill.x = progress
		set_instance_shader_parameter("fill", _fill)


# Which way a zone fills: toward where the blow goes.
static func kind_of(d: Dictionary) -> int:
	var type := int(d["type"])
	var stance := Threat.stance(d["tone"])
	# Harmless ground and the player's own shot: a dashed edge and no bars, so that shape tells
	# them from danger where colour cannot. The player's own wave keeps its moving front.
	if stance == Threat.STANCE_NEUTRAL or (stance == Threat.STANCE_OWNED and type != Threat.Type.WAVE):
		return DASHED
	if type == Threat.Type.WAVE:
		if Threat.is_full(d):
			return RING_FRONT
		return HATCH if d.has("hatched") else SWEEP
	if type == Threat.Type.PROJECTILE:
		return SHOT
	if d["form"] == "lane":
		if d.has("lamplit") and d.get("live", false):
			return LAMPLIT
		# A body comes down the street, or everything in it is hit at once.
		return SHOVE if Threat.travels(d) else LANE
	return GATHER if d.has("gathers") else AREA


# Draw the zone `d`. `ground` answers the height under a point; without it the zone is taken as
# level at its centre.
func show_zone(d: Dictionary, ground := Callable()) -> void:
	var c: Vector3 = d["centre"]
	var kind := kind_of(d)
	var lane: bool = d["form"] == "lane"
	var key: Array = [c, lane, d.get("tall", false)]
	if lane:
		key.append_array([d["dir"], d["back"], d["length"], d["half_width"]])
	else:
		key.append_array([d["r_in"], d["r_out"], d["a0"], d["a1"]])
	if key != _key:
		_key = key
		_shape(d, ground)
	if from_m > 0.0 and lane:
		var ends: Vector4 = get_instance_shader_parameter("extent")
		ends.x = -from_m
		set_instance_shader_parameter("extent", ends)

	var live: bool = d.get("live", false)
	var share := 1.0 if live else clampf(float(d.get("progress", 0.0)), 0.0, 1.0)
	var front_half := 0.0
	var front := -1.0
	if kind == RING_FRONT:
		front = float(d["front"])
		front_half = Threat.WAVE_EDGE
	elif kind in [SWEEP, HATCH]:
		front = float(d["front"])
		front_half = 0.35
	elif kind == LAMPLIT:
		# The flicker's speed, and how deep it goes.
		front = FlashGuard.rate(LAMP_HZ)
		front_half = 0.0 if MotionPrefs.reduced_motion else 1.0
	set_instance_shader_parameter("own_ground", d.has("own"))
	set_instance_shader_parameter("danger", Threat.stance(d["tone"]) == Threat.STANCE_HOSTILE)
	set_instance_shader_parameter("big", d.has("big"))
	_fills = not (d.has("outline_only") or hollow)
	if not _fills:
		share = 0.0
	# A zone that stays dangerous stays full and its bars creep.
	if live and float(d.get("live_age", 0.0)) > 0.15:
		share = 2.0
	var tone: Color = d["tone"]
	if Threat.stance(tone) == Threat.STANCE_HOSTILE:
		tone = Palette.HAZARD
	elif Threat.stance(tone) == Threat.STANCE_NEUTRAL:
		tone = Palette.SAND
	# One family for all the ball's own strikes, never near the red and orange of danger.
	if d.has("own"):
		tone = Palette.LEDGER_CREAM
	set_instance_shader_parameter("band", Vector4(_span.x, _span.y if low_m < 0.0 else minf(_span.y, low_m), front, EDGE_M))
	set_instance_shader_parameter("tone", tone)
	_fill = Vector4(share, kind, front_half, strength)
	set_instance_shader_parameter("fill", _fill)
	var bits := Vector2i.ZERO
	var open: Array = d.get("open", [])
	for i in open.size():
		if open[i]:
			if i < 24:
				bits.x |= 1 << i
			else:
				bits.y |= 1 << (i - 24)
	set_instance_shader_parameter("open_bits", bits)


func _take_shape(other: MeshInstance3D) -> void:
	_key = other._key
	_reach = other._reach
	_span = other._span
	_lit = other._lit
	mesh = other.mesh
	transform = other.transform
	for parameter: StringName in SHAPE_PARAMETERS:
		set_instance_shader_parameter(parameter, other.get_instance_shader_parameter(parameter))


# The volume the shader runs in: hugging the zone's outline, tilted with the ground under it.
func _shape(d: Dictionary, ground: Callable) -> void:
	var c: Vector3 = d["centre"]
	var origin := Vector4(c.x, c.y, c.z, 0.0)
	var extent: Vector4
	var samples: Array[Vector3] = [c]
	var along := Vector3.RIGHT
	var middle := c
	var half := Vector2.ZERO
	if d["form"] == "lane":
		along = d["dir"]
		var side := Vector3(-along.z, 0.0, along.x)
		var back: float = d["back"]
		var length: float = d["length"]
		var width: float = d["half_width"]
		origin.w = 1.0
		extent = Vector4(back, length, width, atan2(along.z, along.x))
		middle = c + along * (length - back) * 0.5
		half = Vector2((length + back) * 0.5, width)
		for i in 7:
			var at := c + along * lerpf(-back, length, i / 6.0)
			for across: float in [-width, -width * 0.5, 0.0, width * 0.5, width]:
				samples.append(at + side * across)
		mesh = _box
	else:
		var r_out: float = d["r_out"]
		var a0: float = d["a0"]
		var a1: float = d["a1"]
		if int(d["type"]) == Threat.Type.WAVE and not Threat.is_full(d):
			extent = Vector4(d["r_in"], r_out, a0, a1 - a0)
		else:
			extent = Vector4(d["r_in"], r_out, (a0 + a1) * 0.5, minf(absf(a1 - a0) * 0.5, PI))
		half = Vector2(r_out, r_out)
		for i in DISC_SIDES:
			var out := Vector3(cos(TAU * i / DISC_SIDES), 0.0, sin(TAU * i / DISC_SIDES))
			samples.append(c + out * r_out)
			samples.append(c + out * r_out * 0.5)
		mesh = _drum

	# Least-squares slope of the ground, so a mark on a bank is a thin tilted slab. Ground the blow
	# does not reach neither tilts the slab nor opens it upward: a rock ledge up a cliff stays dark.
	_reach.lay(d, ground)
	var heights := PackedFloat64Array()
	for at in samples:
		var height := float(ground.call(at)) if ground.is_valid() else c.y
		heights.append(height if _reach.reaches(at, ground) else _reach.floor_at(at))
	var sxx := 0.0
	var sxz := 0.0
	var szz := 0.0
	var sxy := 0.0
	var szy := 0.0
	for i in samples.size():
		var dx := samples[i].x - middle.x
		var dz := samples[i].z - middle.z
		sxx += dx * dx
		sxz += dx * dz
		szz += dz * dz
		sxy += dx * (heights[i] - c.y)
		szy += dz * (heights[i] - c.y)
	var det := sxx * szz - sxz * sxz
	var slope := Vector2.ZERO
	if absf(det) > 0.001:
		slope = Vector2(szz * sxy - sxz * szy, sxx * szy - sxz * sxy) / det
	_lit = _zone_box(d, c, heights)
	var low := INF
	var high := -INF
	for i in samples.size():
		var off := heights[i] - (c.y + slope.x * (samples[i].x - c.x) + slope.y * (samples[i].z - c.z))
		low = minf(low, off)
		high = maxf(high, off)
	_span = Vector2(low - BELOW_M, high + ABOVE_M)
	# The plane can stand well off the floor between samples, at the foot of a wall or in a pipe:
	# take the light from the floor itself up to where the blow stops.
	for at in samples:
		var plane := c.y + slope.x * (at.x - c.x) + slope.y * (at.z - c.z)
		var under := _reach.floor_at(at) if not d.get("tall", false) else c.y
		_span.x = minf(_span.x, under - plane - BELOW_M)
		if not d.get("tall", false):
			_span.y = maxf(_span.y, under + Reach.CLIMB_M + 0.2 - plane)
	var floor_posts := _reach.posts
	set_instance_shader_parameter("middle", Vector4(_reach.from.x - c.x, _reach.from.z - c.z, _reach.to.x - c.x, _reach.to.z - c.z))
	set_instance_shader_parameter("floor_near", Vector4(floor_posts[0], floor_posts[1], floor_posts[2], floor_posts[3]))
	set_instance_shader_parameter("floor_far", Vector4(floor_posts[4], floor_posts[5], floor_posts[6], floor_posts[7]))
	set_instance_shader_parameter("origin", origin)
	set_instance_shader_parameter("extent", extent)
	set_instance_shader_parameter("slope", slope)
	set_instance_shader_parameter("ceiling", _reach.ceiling)

	# The rim's dark line lies just outside the zone.
	half += Vector2(0.3, 0.3)
	var across_axis := Vector3(-along.z, 0.0, along.x)
	var x_axis := along * half.x * (2.0 if mesh == _box else 1.0)
	var z_axis := across_axis * half.y * (2.0 if mesh == _box else 1.0)
	x_axis.y = slope.x * x_axis.x + slope.y * x_axis.z
	z_axis.y = slope.x * z_axis.x + slope.y * z_axis.z
	middle.y = c.y + slope.x * (middle.x - c.x) + slope.y * (middle.z - c.z) + (_span.x + _span.y) * 0.5
	transform = Transform3D(Basis(x_axis, Vector3.UP * (_span.y - _span.x), z_axis), middle)


func _zone_box(d: Dictionary, c: Vector3, heights: PackedFloat64Array) -> AABB:
	var points: Array[Vector3] = []
	if d["form"] == "lane":
		var along: Vector3 = d["dir"]
		var side := Vector3(-along.z, 0.0, along.x) * float(d["half_width"])
		for at in [c - along * float(d["back"]), c + along * float(d["length"])]:
			points.append(at + side)
			points.append(at - side)
	else:
		var a0: float = d["a0"]
		var a1: float = d["a1"]
		var full := Threat.is_full(d)
		for i in 25:
			var a := lerpf(a0, a1, i / 24.0)
			var ray := Vector3(cos(a), 0.0, sin(a))
			points.append(c + ray * float(d["r_out"]))
			if not full:
				points.append(c + ray * float(d["r_in"]))
	var box := AABB(Vector3(points[0].x, c.y, points[0].z), Vector3.ZERO)
	for at in points:
		box = box.expand(Vector3(at.x, c.y, at.z))
	for y in heights:
		box = box.expand(Vector3(box.position.x, y, box.position.z))
	box.size.y += EDGE_M
	return box
