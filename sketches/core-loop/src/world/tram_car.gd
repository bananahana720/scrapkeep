extends Node3D

# A tram car that stands wedged on a cable. The first blow of the double beat shakes its wedge half out, the
# second one frees it: the car shoots up the cable, and a ball that rides behind it is pulled along faster. A ball that
# comes to the cable first knocks the wedge out itself and loses no speed by it. The car never stands in anybody's way.
const ClearViewProps := preload("res://src/world/clear_view_props.gd")

const MODEL := "res://assets/models/highdraft/w3_ore_bucket.glb"
const TIMBER := "res://assets/textures/pbr/w3_ash_beam_%s.png"
const IRON := "res://assets/textures/pbr/w3_cast_bronze_%s.png"
# Over the model's own colours this turns its red box into tarred timber and its hanger, rims and wheels into iron,
# dark like the masts, so the car stands out before pale granite.
const TAR := Color(0.51, 0.85, 1.2)
# Pale weathered ash tint for the wooden brake chock so it reads against dark tarred timber without glowing orange.
const WEDGE_WOOD := Color(1.06, 0.96, 0.78)
const WEDGE_IRON := Color(0.26, 0.27, 0.29)
const GRAIN_PER_M := 0.4
const SPEED := 46.0
# As much faster than the ball that knocks it loose.
const AHEAD_OF_BALL := 1.3
const START_S := 0.15
const TOUCH_M := 5.0
# So long the cable pulls after the beat freed the car.
const PULL_S := 3.0
# Out of the player's sight it stands in its place again.
const BACK_M := 150.0
const GONE_S := 3.5
const FALL := 26.0
const FALLS_ASIDE := 7.0
const WEDGE_SIZE := Vector3(1.1, 1.7, 2.8)
const WEDGE_AHEAD_M := 2.0
# Shares of the car's speed: aside, up and ahead. The strain of the cable throws it, off the line and away from
# the rider, and a faster ball finds it as far out of its way as a slow one.
const WEDGE_THROW := Vector3(0.45, 0.1, 0.3)
const WEDGE_SPIN := Vector3(9.0, 4.0, 6.0)
const SHAKE_S := 0.5
const SHAKE_RAD := 0.22
const SLIPS_M := 0.7

var wedge_throw := WEDGE_THROW

var _from := Vector3.ZERO
var _way := Vector3.ZERO
var _length := 0.0
var _at_m := 0.0
var _size := 1.0
var _place := ""
var _pulls := 0.0
var _beat
var _car: Node3D
var _wedge: Node3D
var _shaken := false
var _loose := false
var _by_beat := false
var _speed := SPEED
# Seconds since the last blow or since it came loose.
var _since := 0.0


func setup(from: Vector3, to: Vector3, car_row: Dictionary) -> void:
	_from = from
	_way = (to - from).normalized()
	_length = from.distance_to(to)
	_at_m = float(car_row["at_m"])
	_size = float(car_row["size"])
	_place = String(car_row["beat"])
	_pulls = float(car_row["pulls"])
	_car = Node3D.new()
	if ResourceLoader.exists(MODEL):
		var model := (load(MODEL) as PackedScene).instantiate() as Node3D
		for view: GeometryInstance3D in model.find_children("*", "GeometryInstance3D", true, false):
			view.material_override = _timber(TAR)
		ClearViewProps.mark(model)
		_car.add_child(model)
	add_child(_car)
	_wedge = _make_wedge()
	add_child(_wedge)
	reset()


func listen(beat) -> void:
	if _beat == beat or beat == null:
		return
	_beat = beat
	beat.struck.connect(_on_struck)
	beat.dropped.connect(_on_dropped)


func reset() -> void:
	_shaken = false
	_loose = false
	_by_beat = false
	_since = 0.0
	_show(0.0)


func step(delta: float, ball: Vector3, velocity: Vector3, taken: bool) -> void:
	_since += delta
	if _loose:
		if ball.distance_to(_from) > BACK_M:
			reset()
	elif taken or ball.distance_to(_rest()) < TOUCH_M * _size:
		_let_loose(maxf(SPEED, velocity.length() * AHEAD_OF_BALL))


func loose() -> bool:
	return _loose


# Where the car hangs on the cable, or falls after it.
func where() -> Vector3:
	return _car.position


# Where the wedge sits or flies: its length along z, WEDGE_SIZE times the car's size.
func wedge() -> Transform3D:
	return _wedge.transform


# The least speed of a ride on this cable, or 0 while nothing pulls.
func pull() -> float:
	return _pulls if _loose and _by_beat and _since <= PULL_S else 0.0


func _on_struck(blow: int, beat: Dictionary) -> void:
	if _loose or beat["place"] != _place:
		return
	if blow == 1:
		_shaken = true
		_since = 0.0
	else:
		_by_beat = true
		_let_loose(SPEED)
		_beat.let_go(_place, _rest())


func _on_dropped(_beat_row: Dictionary) -> void:
	if not _loose:
		_shaken = false


func _let_loose(speed: float) -> void:
	_loose = true
	_speed = speed
	_since = 0.0


func _rest() -> Vector3:
	return _from + _way * _at_m


func _process(_delta: float) -> void:
	_show(_since + Engine.get_physics_interpolation_fraction() / Engine.physics_ticks_per_second)


func _show(since: float) -> void:
	var facing := Basis(Vector3.UP, atan2(_way.x, _way.z))
	var along := _at_m
	var swing := 0.0
	var slip := 0.0
	if _loose:
		# It reaches its speed gently enough to be seen leaving.
		along += _speed * (since - START_S * (1.0 - exp(-since / START_S)))
		swing = -0.5 * exp(-since * 1.5) * minf(since * 8.0, 1.0)
	elif _shaken:
		swing = SHAKE_RAD * sin(since * 26.0) * exp(-since / SHAKE_S)
		slip = SLIPS_M * _size * minf(since * 12.0, 1.0)
	var at := _from + _way * minf(along, _length)
	if along > _length:
		var over := (along - _length) / _speed
		at += (_way * _speed + facing.x * FALLS_ASIDE) * over + Vector3.DOWN * FALL * 0.5 * over * over
		swing -= over * 2.0
	_car.visible = not _loose or since < GONE_S
	_car.transform = Transform3D((facing * Basis(Vector3.RIGHT, swing)).scaled(Vector3.ONE * _size), at)
	var chock := _rest() + _way * WEDGE_AHEAD_M * _size + Vector3.UP * slip
	var turn := Basis.looking_at(-_way, Vector3.UP) * Basis(Vector3.RIGHT, slip * 0.5 / _size)
	if _loose:
		chock += facing * wedge_throw * _speed * since + Vector3.DOWN * FALL * 0.5 * since * since
		turn = turn * Basis.from_euler(WEDGE_SPIN * since)
	_wedge.visible = _car.visible
	_wedge.transform = Transform3D(turn.scaled(Vector3.ONE * _size), chock)


static func _timber(tint: Color) -> StandardMaterial3D:
	var paint := StandardMaterial3D.new()
	paint.vertex_color_use_as_albedo = true
	paint.albedo_color = tint
	paint.albedo_texture = load(TIMBER % "albedo")
	paint.normal_enabled = true
	paint.normal_texture = load(TIMBER % "normal")
	paint.roughness_texture = load(TIMBER % "roughness")
	paint.uv1_triplanar = true
	paint.uv1_scale = Vector3.ONE * GRAIN_PER_M
	return paint


# A wooden brake chock strapped in forged iron: pale weathered ash against the dark tarred car, matte and grained.
static func _make_wedge() -> Node3D:
	var view := MeshInstance3D.new()
	view.name = "WedgeWood"
	var body := PrismMesh.new()
	body.left_to_right = 0.0
	body.size = Vector3(WEDGE_SIZE.z, WEDGE_SIZE.y, WEDGE_SIZE.x)
	view.mesh = body
	view.rotation.y = PI * 0.5
	view.material_override = ClearViewProps.material(_wedge_wood())
	var iron := MeshInstance3D.new()
	iron.name = "WedgeIron"
	iron.mesh = _build_wedge_iron(body.size)
	iron.material_override = ClearViewProps.material(_wedge_iron())
	view.add_child(iron)
	var holder := Node3D.new()
	holder.add_child(view)
	return holder


static func _wedge_wood() -> StandardMaterial3D:
	var paint := StandardMaterial3D.new()
	paint.albedo_color = WEDGE_WOOD
	paint.albedo_texture = load(TIMBER % "albedo")
	paint.normal_enabled = true
	paint.normal_texture = load(TIMBER % "normal")
	paint.normal_scale = 0.85
	paint.roughness = 0.90
	paint.roughness_texture = load(TIMBER % "roughness")
	paint.metallic = 0.0
	paint.uv1_triplanar = true
	paint.uv1_scale = Vector3.ONE * 0.55
	return paint


static func _wedge_iron() -> StandardMaterial3D:
	var iron := StandardMaterial3D.new()
	iron.albedo_color = WEDGE_IRON
	iron.normal_enabled = true
	iron.normal_texture = load(IRON % "normal")
	iron.normal_scale = 0.45
	iron.roughness = 0.56
	iron.roughness_texture = load(IRON % "roughness")
	iron.metallic = 0.72
	iron.uv1_triplanar = true
	iron.uv1_scale = Vector3.ONE * 0.8
	return iron


# Two iron binding straps wrapping the chock, a rear heel strap, a nose shoe cap, and forged bolt heads.
static func _build_wedge_iron(size: Vector3) -> ArrayMesh:
	var half_l := size.x * 0.5
	var half_h := size.y * 0.5
	var half_w := size.z * 0.5
	var thick := 0.032
	var slope_len := sqrt(size.x * size.x + size.y * size.y)
	var slope_n := Vector2(size.y / slope_len, size.x / slope_len)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var top_y := func(x: float) -> float:
		return -half_h + size.y * clampf((half_l - x) / size.x, 0.0, 1.0)

	# Wrap bands along the chock (back strap pair + nose shoe cap).
	for band: Array in [[-0.95, 0.16], [0.05, 0.16], [half_l - 0.30, 0.32]]:
		var x0: float = float(band[0])
		var x1: float = minf(x0 + float(band[1]), half_l)
		var y0: float = top_y.call(x0)
		var y1: float = top_y.call(x1)
		# Bottom flat strap.
		_add_box_xf(st, Transform3D(Basis.IDENTITY, Vector3((x0 + x1) * 0.5, -half_h - thick * 0.4, 0.0)),
			Vector3(x1 - x0, thick, size.z + thick * 2.0))
		# Sloped top strap aligned with the hypotenuse.
		var mid_x := (x0 + x1) * 0.5
		var mid_y := (y0 + y1) * 0.5
		var seg_l := Vector2(x1 - x0, y1 - y0).length()
		var tang := Vector3(x1 - x0, y1 - y0, 0.0).normalized()
		var nrm := Vector3(slope_n.x, slope_n.y, 0.0)
		var slope_basis := Basis(tang, nrm, Vector3.BACK)
		_add_box_xf(st, Transform3D(slope_basis, Vector3(mid_x, mid_y, 0.0) + nrm * (thick * 0.4)),
			Vector3(seg_l + thick * 0.5, thick, size.z + thick * 2.0))
		# Side cheek plates hugging z = +-half_w (CW winding viewed from outside).
		for side: float in [-1.0, 1.0]:
			var z_c := side * (half_w + thick * 0.45)
			var quad := [
				Vector3(x0, -half_h, z_c),
				Vector3(x1, -half_h, z_c),
				Vector3(x1, y1, z_c),
				Vector3(x0, y0, z_c),
			]
			var zn := Vector3(0.0, 0.0, side)
			var order: Array[int] = [0, 2, 1, 0, 3, 2]
			if side <= 0.0:
				order = [0, 1, 2, 0, 2, 3]
			for idx in order:
				st.set_normal(zn)
				st.add_vertex(quad[idx])
			# Side thickness walls around the cheek perimeter.
			var z_in := side * (half_w - 0.002)
			for edge: Array in [[quad[0], quad[1]], [quad[1], quad[2]], [quad[2], quad[3]], [quad[3], quad[0]]]:
				var a: Vector3 = edge[0]
				var b: Vector3 = edge[1]
				var a2 := Vector3(a.x, a.y, z_in)
				var b2 := Vector3(b.x, b.y, z_in)
				var en := Vector3(b.y - a.y, -(b.x - a.x), 0.0).normalized()
				var tris: Array[Vector3] = [a, b, b2, a, b2, a2]
				if (b - a).cross(b2 - a).dot(en) > 0.0:
					tris = [a, b2, b, a, a2, b2]
				for v: Vector3 in tris:
					st.set_normal(en)
					st.add_vertex(v)
		# Forged bolt heads on the two main straps.
		if x1 < half_l - 0.05:
			for side: float in [-1.0, 1.0]:
				var bx := (x0 + x1) * 0.5
				var by_hi := lerpf(-half_h, (y0 + y1) * 0.5, 0.72)
				var by_lo := lerpf(-half_h, (y0 + y1) * 0.5, 0.24)
				for by: float in [by_lo, by_hi]:
					_add_box_xf(st, Transform3D(Basis.IDENTITY, Vector3(bx, by, side * (half_w + thick * 1.15))),
						Vector3(0.085, 0.085, 0.045))

	# Rear heel strap covering the vertical back face x = -half_l.
	_add_box_xf(st, Transform3D(Basis.IDENTITY, Vector3(-half_l - thick * 0.4, 0.0, 0.0)),
		Vector3(thick, size.y + thick * 1.2, size.z + thick * 1.6))
	return st.commit()


static func _add_box_xf(st: SurfaceTool, xf: Transform3D, dim: Vector3) -> void:
	var h := dim * 0.5
	var faces := [
		[Vector3.RIGHT, Vector3(h.x, -h.y, -h.z), Vector3(h.x, h.y, -h.z), Vector3(h.x, h.y, h.z), Vector3(h.x, -h.y, h.z)],
		[Vector3.LEFT, Vector3(-h.x, -h.y, h.z), Vector3(-h.x, h.y, h.z), Vector3(-h.x, h.y, -h.z), Vector3(-h.x, -h.y, -h.z)],
		[Vector3.UP, Vector3(-h.x, h.y, -h.z), Vector3(-h.x, h.y, h.z), Vector3(h.x, h.y, h.z), Vector3(h.x, h.y, -h.z)],
		[Vector3.DOWN, Vector3(-h.x, -h.y, h.z), Vector3(-h.x, -h.y, -h.z), Vector3(h.x, -h.y, -h.z), Vector3(h.x, -h.y, h.z)],
		[Vector3.BACK, Vector3(-h.x, -h.y, h.z), Vector3(h.x, -h.y, h.z), Vector3(h.x, h.y, h.z), Vector3(-h.x, h.y, h.z)],
		[Vector3.FORWARD, Vector3(h.x, -h.y, -h.z), Vector3(-h.x, -h.y, -h.z), Vector3(-h.x, h.y, -h.z), Vector3(h.x, h.y, -h.z)],
	]
	for f: Array in faces:
		var n: Vector3 = (xf.basis * (f[0] as Vector3)).normalized()
		var p0: Vector3 = xf * (f[1] as Vector3)
		var p1: Vector3 = xf * (f[2] as Vector3)
		var p2: Vector3 = xf * (f[3] as Vector3)
		var p3: Vector3 = xf * (f[4] as Vector3)
		for v: Vector3 in [p0, p2, p1, p0, p3, p2]:
			st.set_normal(n)
			st.add_vertex(v)
