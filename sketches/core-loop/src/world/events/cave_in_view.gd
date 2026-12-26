extends Node3D
## What a cave-in looks like. It has no say in the hit: rubble_fall.gd owns the ring, the clock and the ball.
## Under rock the stones drop from above with a trail of grit. Under open sky the ground gives way from below:
## the floor trembles, dust seeps out of the crack, and the same stones are thrown up and fall back.
## Every pose follows from the age alone, so it is the same at any tick rate.

const LoosePaint := preload("res://src/core/loose_paint.gd")
const Palette := preload("res://src/core/palette.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const CraftPropMeshes := preload("res://src/core/craft_prop_meshes.gd")
const SOFT_DUST := preload("res://assets/shaders/break_dust.gdshader")

const DROP_M := 9.0
# The drop keeps this far under the rock: the pile's own half height and the evened-out roof above it.
const UNDER_ROCK_M := 2.5
const LAND_LIFT_M := 0.3
# As high as the ball: nothing thrown out of an open floor rises over it.
const THROW_TOP_M := 2.0
const THROW_SCALE := 0.55
const FALL_MPS2 := 20.0
const AFTER_S := 1.5
const DUST_TOP_M := 1.4
const SINK_FROM_S := 0.1
const SINK_S := 0.5

const STONES := [
	{"pos": Vector3(0.0, 0.15, 0.0), "rad": Vector3(1.65, 0.95, 1.45), "rot": Vector3(0.2, 0.7, -0.15), "seed": 13, "rock": "dark"},
	{"pos": Vector3(-1.45, -0.1, 0.85), "rad": Vector3(1.15, 0.78, 1.05), "rot": Vector3(-0.35, 1.4, 0.25), "seed": 29, "rock": "mid"},
	{"pos": Vector3(1.5, 0.05, -0.65), "rad": Vector3(1.25, 0.82, 0.95), "rot": Vector3(0.45, -0.8, 0.3), "seed": 47, "rock": "dark"},
	{"pos": Vector3(0.65, -0.18, 1.45), "rad": Vector3(0.95, 0.65, 1.1), "rot": Vector3(0.15, 2.2, -0.4), "seed": 61, "rock": "mid"},
	{"pos": Vector3(-0.95, 0.22, -1.35), "rad": Vector3(1.05, 0.7, 0.9), "rot": Vector3(-0.5, 0.3, 0.6), "seed": 79, "rock": "slag"},
	{"pos": Vector3(2.05, -0.25, 0.75), "rad": Vector3(0.75, 0.52, 0.72), "rot": Vector3(0.7, 1.1, -0.2), "seed": 97, "rock": "dark"},
	{"pos": Vector3(-2.0, -0.22, -0.45), "rad": Vector3(0.78, 0.55, 0.68), "rot": Vector3(-0.2, 2.7, 0.5), "seed": 113, "rock": "mid"},
	{"pos": Vector3(0.1, 0.55, -0.25), "rad": Vector3(0.88, 0.58, 0.82), "rot": Vector3(0.35, -1.6, 0.1), "seed": 131, "rock": "slag"},
]
# Thrown out of an open floor the stones are pieces of that floor: its colour, this much darker inside.
const FRESH_BREAK := {"mid": 0.28, "dark": 0.42, "slag": 0.56}
# Dust keeps the hue of its floor. In the sun it is as bright as it gets, or nobody sees it over that same floor.
# Under rock there is no sun: this many times the floor's own brightness, more looks like cotton wool in the dark.
const DUST_UNDER_ROCK := 1.15
# How far a corner of a stone may stand out over its radius, see _stone_mesh.
const STONE_REACH := 1.18
const GRIT := 24
const PLATES := 16
const SEEPS := 8
const CLOUDS := 8

var _age := 0.0
var _warn_s := 1.2
var _under_rock := false
var _from_y := 0.0
var _at := Vector3.ZERO
var _radius := 4.5
var _ground := Callable()
var _busy := false
var _started := false
var _starts := Callable()
var _stones: Array[MeshInstance3D] = []
var _rebar: MeshInstance3D
var _grit: MultiMeshInstance3D
var _plates: MultiMeshInstance3D
var _bits_at: Array[Transform3D] = []
var _dust: Array[MeshInstance3D] = []


static func warm_materials() -> Array[Material]:
	return [_dust_material(), _soil_material(Palette.SANDSTONE), LoosePaint.of(_soil_material(Palette.SANDSTONE))]


func _init() -> void:
	name = "CaveInView"
	for i in STONES.size():
		_stones.append(_part("CaveInStone_%d" % i, CraftPropMeshes.cached_mesh("cavein_stone_%d" % i, _stone_mesh.bind(STONES[i].rad, STONES[i].seed)),
				_rock_material(STONES[i].rock)))
	_rebar = _part("CaveInRebar", CraftPropMeshes.cached_mesh("cavein_rebar", _rebar_mesh),
			CraftPropMeshes.weathered_material(Palette.RUST.darkened(0.25), 0.72, 0.48, 0.0, "cavein_rebar"))
	LoosePaint.wear(_rebar)
	_grit = _many("CaveInGrit", CraftPropMeshes.cached_mesh("cavein_grit", _stone_mesh.bind(Vector3.ONE, 29)), GRIT)
	_plates = _many("CaveInPlates", CraftPropMeshes.cached_mesh("cavein_plate", _plate_mesh), PLATES)
	_bits_at.resize(GRIT + PLATES)
	for i in SEEPS + CLOUDS:
		var cloud := _part("CaveInDust_%d" % i, CraftPropMeshes.cached_mesh("cavein_dust", _quad), _dust_material())
		cloud.set_instance_shader_parameter("seed", float(i) * 0.173)
		_dust.append(cloud)
	visible = false


## `roof_y`: the lowest rock over the place, INF under open sky. `ground`: height of the floor at x and z.
## `starts`: true once the warning runs, nothing shows before. Without it the warning runs at once.
func begin(at: Vector3, radius: float, warn_s: float, roof_y: float, ground: Callable, dust: Color, starts := Callable()) -> void:
	_at = at
	_radius = radius
	_warn_s = warn_s
	_ground = ground
	_under_rock = is_finite(roof_y)
	_from_y = at.y + DROP_M if not _under_rock else maxf(at.y + LAND_LIFT_M, minf(at.y + DROP_M, roof_y - UNDER_ROCK_M))
	_plates.visible = not _under_rock
	for many: MultiMeshInstance3D in [_grit, _plates]:
		many.material_override = LoosePaint.of(_soil_material(dust.darkened(0.12)))
		many.custom_aabb = AABB(at + Vector3(-radius, -3.0, -radius), Vector3(radius * 2.0, _from_y - at.y + 5.0, radius * 2.0))
	for i in _stones.size():
		_stones[i].material_override = _rock_material(STONES[i].rock) if _under_rock else _soil_material(dust.darkened(FRESH_BREAK[STONES[i].rock]))
		LoosePaint.wear(_stones[i])
	var haze := Color.from_hsv(dust.h, dust.s, minf(dust.v * DUST_UNDER_ROCK, 1.0) if _under_rock else 1.0)
	for cloud in _dust:
		cloud.set_instance_shader_parameter("cloud_tint", haze)
	_starts = starts
	_age = 0.0
	_busy = true
	_started = false


func advance(delta: float) -> void:
	if not _busy:
		return
	if not _started:
		if not _starts.is_null():
			if not _starts.is_valid():
				stop()
				return
			if not _starts.call():
				return
		_started = true
		visible = true
	_age += delta
	if _age >= _warn_s + AFTER_S:
		stop()
		return
	_pose()


func stop() -> void:
	_busy = false
	visible = false


func busy() -> bool:
	return _busy


func under_rock() -> bool:
	return _under_rock


## The space every drawn piece takes up right now, in the world. Empty while nothing shows.
func extent() -> AABB:
	var out := AABB()
	if not visible:
		return out
	var boxes: Array[AABB] = []
	for part: MeshInstance3D in _stones + [_rebar] + _dust:
		if part.visible:
			boxes.append(part.transform * part.mesh.get_aabb())
	for i in _bits_at.size():
		if _bits_at[i].basis.x != Vector3.ZERO:
			boxes.append(_bits_at[i] * (_grit if i < GRIT else _plates).multimesh.mesh.get_aabb())
	for i in boxes.size():
		out = boxes[i] if i == 0 else out.merge(boxes[i])
	return out


func _pose() -> void:
	var after := _age - _warn_s
	if _under_rock:
		_drop(after)
	else:
		_throw(after)
	_pose_bits(after)
	_pose_dust(after)


# --- under rock: down from above, apart on the floor, and into it ---

func _drop(after: float) -> void:
	var t := clampf(_age / _warn_s, 0.0, 1.0)
	var pile := Vector3(_at.x, lerpf(_from_y, _at.y + LAND_LIFT_M, t * t), _at.z)
	var apart := 1.0 + 0.45 * (1.0 - exp(-7.0 * maxf(after, 0.0)))
	var sink := 2.4 * smoothstep(SINK_FROM_S, SINK_FROM_S + SINK_S, after)
	var gone := after >= SINK_FROM_S + SINK_S
	for i in _stones.size():
		var row: Dictionary = STONES[i]
		_stones[i].visible = not gone
		_stones[i].transform = Transform3D(Basis.from_euler(row.rot),
				pile + Vector3(row.pos.x * apart, row.pos.y - sink, row.pos.z * apart))
	_rebar.visible = not gone
	_rebar.transform = Transform3D(Basis.IDENTITY, pile + Vector3.DOWN * sink)


# --- open sky: up out of the floor, no higher than the ball, and back ---

func _throw(after: float) -> void:
	_rebar.visible = false
	for i in _stones.size():
		var row: Dictionary = STONES[i]
		var reach: float = maxf(row.rad.x, maxf(row.rad.y, row.rad.z)) * STONE_REACH * THROW_SCALE
		var s := after - 0.018 * float(i)
		# Every stone starts and ends just under the floor and turns back when its top is level with the ball's.
		var up := sqrt(2.0 * FALL_MPS2 * THROW_TOP_M)
		var flight := 2.0 * up / FALL_MPS2
		_stones[i].visible = s > 0.0 and s < flight
		if not _stones[i].visible:
			continue
		var turn := TAU * (float(i) + 0.35 * sin(float(row.seed))) / float(_stones.size())
		var out := lerpf(_radius * 0.5, _radius - reach, s / flight)
		var at := _on_floor(turn, out) + Vector3.UP * (up * s - 0.5 * FALL_MPS2 * s * s - reach)
		var spin := s * (3.0 + float(i % 3)) * (0.0 if MotionPrefs.reduced_motion else 1.0)
		_stones[i].transform = Transform3D((Basis(Vector3(-sin(turn), 0.0, cos(turn)), spin) * Basis.from_euler(row.rot)).scaled(Vector3.ONE * THROW_SCALE), at)


func _on_floor(turn: float, out: float) -> Vector3:
	var x := _at.x + cos(turn) * out
	var z := _at.z + sin(turn) * out
	return Vector3(x, float(_ground.call(x, z)), z)


# --- grit and loose plates of the floor, one draw each ---

func _pose_bits(after: float) -> void:
	for i in _bits_at.size():
		var bit := Transform3D(Basis.from_scale(Vector3.ZERO), _at)
		if _under_rock:
			if i < GRIT:
				bit = _trail(i)
		elif i < GRIT:
			bit = _hop(i, after)
		else:
			bit = _plate(i - GRIT, after)
		_bits_at[i] = bit
		if i < GRIT:
			_grit.multimesh.set_instance_transform(i, bit)
		else:
			_plates.multimesh.set_instance_transform(i - GRIT, bit)


# A thin trail behind the stones: the same drop, a little later.
func _trail(i: int) -> Transform3D:
	var dice := _dice(i)
	var t := (_age - 0.05 - 0.22 * dice.x) / _warn_s
	if t <= 0.0 or t >= 1.0:
		return Transform3D(Basis.from_scale(Vector3.ZERO), _at)
	var out := 1.5 * sqrt(dice.y)
	var spot := Vector3(_at.x + cos(TAU * dice.z) * out, lerpf(_from_y, _at.y, t * t), _at.z + sin(TAU * dice.z) * out)
	return Transform3D(Basis.from_euler(dice * TAU).scaled(Vector3.ONE * lerpf(0.05, 0.13, dice.x)), spot)


func _hop(i: int, after: float) -> Transform3D:
	var dice := _dice(i)
	var size := lerpf(0.07, 0.17, dice.x)
	var out := _radius * lerpf(0.3, 0.82, dice.y)
	var lift := 0.0
	if after > 0.0:
		var up := lerpf(3.5, 7.0, dice.x)
		lift = up * after - 0.5 * FALL_MPS2 * after * after
		if lift < -size:
			return Transform3D(Basis.from_scale(Vector3.ZERO), _at)
		out += after * lerpf(0.4, 1.6, dice.y)
	elif not MotionPrefs.reduced_motion:
		var grown := clampf(_age / _warn_s, 0.0, 1.0)
		lift = absf(sin(_age * lerpf(13.0, 21.0, dice.z) + dice.x * TAU)) * lerpf(0.03, 0.28, grown * grown)
	var shown := smoothstep(0.0, 0.2, _age)
	return Transform3D(Basis.from_euler(dice * TAU).scaled(Vector3.ONE * maxf(size * shown, 0.001)), _on_floor(TAU * dice.z, out) + Vector3.UP * (lift + size * 0.5))


func _plate(i: int, after: float) -> Transform3D:
	var dice := _dice(i + GRIT)
	var turn := TAU * (float(i) + 0.4 * dice.x) / float(PLATES)
	var up := 0.05 * smoothstep(0.0, 0.35, _age) - 0.09
	var tilt := Vector3.ZERO
	if after > 0.0:
		up -= after * 1.6
		if up < -0.4:
			return Transform3D(Basis.from_scale(Vector3.ZERO), _at)
	elif not MotionPrefs.reduced_motion:
		var grown := clampf(_age / _warn_s, 0.0, 1.0)
		up += grown * 0.05 * (0.5 + 0.5 * sin(_age * 47.0 + dice.y * TAU))
		tilt = Vector3(sin(_age * 41.0 + dice.x * TAU), 0.0, sin(_age * 53.0 + dice.z * TAU)) * 0.05 * grown
	var wide := Vector3(lerpf(0.28, 0.55, dice.x), 0.08, lerpf(0.24, 0.46, dice.y))
	# Broken loose, no piece lies level any more.
	tilt += Vector3(dice.y - 0.5, 0.0, dice.z - 0.5) * 0.5 * smoothstep(0.0, 0.35, _age)
	return Transform3D(Basis.from_euler(tilt) * Basis(Vector3.UP, dice.z * TAU) * Basis.from_scale(wide),
			_on_floor(turn, _radius * lerpf(0.3, 0.8, dice.y)) + Vector3.UP * up)


# Numbers from 0 to 1 that belong to one piece and never change.
static func _dice(i: int) -> Vector3:
	return Vector3(fposmod(float(i) * 0.8191725 + 0.31, 1.0), fposmod(float(i) * 0.6710436 + 0.17, 1.0), fposmod(float(i) * 0.5497005 + 0.53, 1.0))


# --- soft dust, low enough to see the ball and the goal over it ---

func _pose_dust(after: float) -> void:
	for i in SEEPS:
		_cloud(_dust[i], (_age - 0.15 - 0.09 * float(i)) / 0.75 if not _under_rock else -1.0,
				TAU * (float(i * 3 % SEEPS) + 0.2) / float(SEEPS), _radius * lerpf(0.4, 0.8, _dice(i).z), 0.25, Vector2(0.9, 0.5), 0.9)
	for i in CLOUDS:
		var dice := _dice(i)
		_cloud(_dust[SEEPS + i], after / lerpf(1.1, AFTER_S - 0.05, dice.x),
				TAU * (float(i) + 0.5 * dice.y) / float(CLOUDS), _radius * 0.36, _radius * 0.4, Vector2(lerpf(1.8, 2.5, dice.y), DUST_TOP_M * lerpf(0.4, 0.5, dice.z)), 1.2)


# `share` of its life, from 0 to 1. Still dust keeps its place, its size and its swirl, and only fades.
func _cloud(cloud: MeshInstance3D, share: float, turn: float, from: float, roll: float, half: Vector2, thick: float) -> void:
	cloud.visible = share > 0.0 and share < 1.0
	if not cloud.visible:
		return
	var calm := MotionPrefs.reduced_motion
	var spread := 0.6 if calm else 1.0 - pow(1.0 - share, 2.5)
	half *= lerpf(0.6, 1.0, spread)
	cloud.transform = Transform3D(Basis.from_scale(Vector3(half.x, half.y, half.x)), _on_floor(turn, from + roll * spread) + Vector3.UP * half.y)
	# The shader thins a cloud from its first moment on. This one stays whole for half its life and then goes.
	cloud.set_instance_shader_parameter("progress", 0.2 if calm else lerpf(0.09, 0.4, share))
	cloud.set_instance_shader_parameter("alpha_scale", thick * smoothstep(0.0, 0.12, share) * (1.0 - smoothstep(0.5, 1.0, share)))


# --- meshes and materials ---

func _part(part_name: String, mesh: Mesh, mat: Material) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.name = part_name
	part.mesh = mesh
	part.material_override = mat
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	part.visible = false
	add_child(part)
	return part


func _many(many_name: String, mesh: Mesh, count: int) -> MultiMeshInstance3D:
	var many := MultiMeshInstance3D.new()
	many.name = many_name
	many.multimesh = MultiMesh.new()
	many.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	many.multimesh.mesh = mesh
	many.multimesh.instance_count = count
	many.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(many)
	return many


static func _dust_material() -> ShaderMaterial:
	return CraftPropMeshes.cached_material("cavein_dust", func() -> Material:
		var mat := ShaderMaterial.new()
		mat.shader = SOFT_DUST
		mat.set_shader_parameter("clear_ball", true)
		return mat) as ShaderMaterial


static func _soil_material(color: Color) -> StandardMaterial3D:
	return CraftPropMeshes.weathered_material(color, 0.95, 0.0, 0.0, "cavein_soil", false)


static func _rock_material(rock: String) -> StandardMaterial3D:
	match rock:
		"dark":
			return CraftPropMeshes.weathered_material(Palette.SANDSTONE.darkened(0.45), 0.9, 0.06, 0.0, "cavein_rock_dark")
		"mid":
			return CraftPropMeshes.weathered_material(Palette.SANDSTONE.darkened(0.32), 0.88, 0.05, 0.0, "cavein_rock_mid")
	return CraftPropMeshes.weathered_material(Palette.CHARCOAL.lightened(0.14), 0.78, 0.32, 0.0, "cavein_slag")


# So much more of the same dust, for whoever throws some up: one draw. Each cloud brings its progress, seed and strength as
# its own data, and its tint as its colour.
static func dust_clouds(count: int) -> MultiMeshInstance3D:
	var look := ShaderMaterial.new()
	look.shader = _dust_material().shader
	look.set_shader_parameter("many", true)
	look.set_shader_parameter("clear_ball", true)
	var clouds := MultiMeshInstance3D.new()
	clouds.multimesh = MultiMesh.new()
	clouds.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	clouds.multimesh.use_colors = true
	clouds.multimesh.use_custom_data = true
	clouds.multimesh.mesh = CraftPropMeshes.cached_mesh("cavein_dust", _quad)
	clouds.multimesh.instance_count = count
	clouds.material_override = look
	clouds.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return clouds


static func _quad() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.BACK)
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		st.set_uv(Vector2(corner.x, -corner.y) * 0.5 + Vector2(0.5, 0.5))
		st.add_vertex(Vector3(corner.x, corner.y, 0.0))
	return st.commit()


# A flat piece of crust, one unit to each side: seven uneven corners, a level top and a rim that slopes under it.
static func _plate_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var top: Array[Vector3] = []
	var foot: Array[Vector3] = []
	for i in 7:
		var turn := TAU * (float(i) + 0.45 * sin(float(i) * 2.7)) / 7.0
		var way := Vector3(cos(turn), 0.0, sin(turn)) * (0.84 + 0.16 * sin(float(i) * 4.1))
		top.append(way * 0.92 + Vector3.UP)
		foot.append(way + Vector3.DOWN)
	for i in 7:
		var k := (i + 1) % 7
		_add_faceted_tri(st, Vector3.UP, top[i], top[k])
		_add_faceted_tri(st, top[i], foot[i], foot[k])
		_add_faceted_tri(st, top[i], foot[k], top[k])
	st.generate_tangents()
	return st.commit()


static func _stone_mesh(radii: Vector3, seed_val: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var phi := (1.0 + sqrt(5.0)) * 0.5
	var base_verts: Array[Vector3] = [
		Vector3(-1, phi, 0), Vector3(1, phi, 0), Vector3(-1, -phi, 0), Vector3(1, -phi, 0),
		Vector3(0, -1, phi), Vector3(0, 1, phi), Vector3(0, -1, -phi), Vector3(0, 1, -phi),
		Vector3(phi, 0, -1), Vector3(phi, 0, 1), Vector3(-phi, 0, -1), Vector3(-phi, 0, 1),
	]
	var verts: Array[Vector3] = []
	for i in base_verts.size():
		var dir := base_verts[i].normalized()
		var jitter := 0.72 + 0.46 * (0.5 + 0.5 * sin(float(i * 19 + seed_val) * 2.13))
		verts.append(Vector3(dir.x * radii.x * jitter, dir.y * radii.y * jitter, dir.z * radii.z * jitter))
	var faces := [
		[0, 11, 5], [0, 5, 1], [0, 1, 7], [0, 7, 10], [0, 10, 11],
		[1, 5, 9], [5, 11, 4], [11, 10, 2], [10, 7, 6], [7, 1, 8],
		[3, 9, 4], [3, 4, 2], [3, 2, 6], [3, 6, 8], [3, 8, 9],
		[4, 9, 5], [2, 4, 11], [6, 2, 10], [8, 6, 7], [9, 8, 1],
	]
	for f in faces:
		_add_faceted_tri(st, verts[f[0]], verts[f[1]], verts[f[2]])
	st.generate_tangents()
	return st.commit()


static func _rebar_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var xf_a := Transform3D(Basis(Vector3(0.4, 0.6, 0.7).normalized(), 0.75), Vector3(0.75, 0.25, 0.35))
	CraftPropMeshes.bevel_cyl(st, Vector3.ZERO, 0.08, 0.08, 2.9, 6, 0.01, 0.5, xf_a)
	var xf_b := Transform3D(Basis(Vector3(-0.6, 0.3, 0.5).normalized(), 0.9), Vector3(-0.85, 0.15, -0.45))
	CraftPropMeshes.bevel_cyl(st, Vector3.ZERO, 0.07, 0.07, 2.5, 6, 0.01, 0.5, xf_b)
	st.generate_tangents()
	return st.commit()


static func _add_faceted_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	var n := (c - a).cross(b - a).normalized()
	if n.length_squared() < 0.0001:
		return
	if n.dot(a + b + c) < 0.0:
		n = -n
	var p1 := b
	var p2 := c
	if (p1 - a).cross(p2 - a).dot(n) > 0.0:
		var tmp := p1
		p1 = p2
		p2 = tmp
	for v in [a, p1, p2]:
		st.set_normal(n)
		st.set_uv(Vector2(v.x + v.z, v.y) * 0.35)
		st.add_vertex(v)
