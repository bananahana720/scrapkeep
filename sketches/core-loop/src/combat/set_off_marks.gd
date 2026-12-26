extends Node3D

# Draws what set_off.gd plans. Teal is the player's: arrow heads along each lane, a circle where a shell or a blast
# reaches, a large diamond over everybody who will go off and a small one over who is only hit. Cream says where to hit:
# four corners round a machine that winds up, and over the one the ball will hit an upright bar for each that will go off.

const Palette := preload("res://src/core/palette.gd")

const TEAL := Palette.ARC
const CREAM := Palette.LEDGER_CREAM
const LIFT := 0.22
const HEAD_EVERY := 1.7
const MOST := {"head": 160, "dot": 240, "gem": 64, "corner": 64, "pip": 96, "shell": 8, "trail": 32}
# Nothing is drawn further from the ball than this.
const REACH := 90.0
const RING_DOTS := 20

var _sets := {}
var _counts := {}


func _ready() -> void:
	top_level = true
	_add("head", _arrow(), TEAL, 0.85)
	_add("dot", _box(Vector3(0.7, 0.06, 0.2)), TEAL, 0.85)
	_add("gem", _gem(0.42), TEAL, 1.0)
	_add("corner", _corner(), CREAM, 0.95)
	_add("pip", _box(Vector3(0.13, 0.55, 0.13)), CREAM, 1.0)
	_add("trail", _box(Vector3(0.16, 0.16, 1.0)), TEAL, 0.7)
	var ball := SphereMesh.new()
	ball.radius = 0.55
	ball.height = 1.1
	_add("shell", ball, TEAL, 1.0)


func _add(id: String, mesh: Mesh, color: Color, alpha: float) -> void:
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = mesh
	many.instance_count = MOST[id]
	many.visible_instance_count = 0
	var node := MultiMeshInstance3D.new()
	node.multimesh = many
	var mat := Palette.unshaded(Color(color, alpha))
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	_sets[id] = many
	_counts[id] = 0


# `blows` are what goes off now, `shown` what would if the ball rolls on. `loaded` is who winds up, by id, with how far it is.
func show_all(blows: Array, shown: Array, loaded: Dictionary, pool: Array, terrain, middle: Vector3) -> void:
	var around := AABB(middle - Vector3.ONE * REACH, Vector3.ONE * REACH * 2.0)
	for id in _counts:
		_counts[id] = 0
	for one in blows:
		_draw_blow(one, terrain)
	for one in shown:
		_draw_blow(one, terrain)
	for enemy in pool:
		if is_instance_valid(enemy) and loaded.has(enemy.get_instance_id()):
			_draw_loaded(enemy, float(loaded[enemy.get_instance_id()]))
	if not shown.is_empty() and is_instance_valid(shown[0].enemy):
		_draw_bars(shown[0].enemy, shown.size())
	for id in _sets:
		_sets[id].visible_instance_count = _counts[id]
		_sets[id].custom_aabb = around


func clear() -> void:
	for id in _sets:
		_sets[id].visible_instance_count = 0


func _draw_blow(one, terrain) -> void:
	var speed := float(one.row.speed)
	var done := maxf(0.0, one.clock) * speed
	var low: float = terrain.ground_below(one.from) + LIFT
	if one.length > 0.0:
		var end: Vector3 = one.end_point()
		var end_low: float = terrain.ground_below(end) + LIFT
		var turn := Basis.looking_at(one.dir)
		var size := 1.0 if one.link == 0 else 0.72
		var count := int(one.length / HEAD_EVERY)
		for i in range(1, count + 1):
			var far := i * HEAD_EVERY
			if far > done:
				var at: Vector3 = one.from + one.dir * far
				at.y = lerpf(low, end_low, far / one.length)
				_put("head", Transform3D(turn.scaled(Vector3.ONE * size), at))
		if one.clock >= 0.0 and one.form in ["dash", "charge"] and one.alive():
			_trail(one, turn, minf(done, one.length))
		if one.form == "shot" and one.clock >= 0.0:
			_put("shell", Transform3D(Basis.IDENTITY, (one.from as Vector3).lerp(Vector3(end.x, end_low + 1.0, end.z), clampf(done / one.length, 0.0, 1.0))))
		if one.form == "lob":
			_ring(Vector3(end.x, end_low, end.z), float(one.row.radius))
			if one.clock >= 0.0:
				var share := clampf(one.clock / one.ends, 0.0, 1.0)
				_put("shell", Transform3D(Basis.IDENTITY, (one.from as Vector3).lerp(Vector3(end.x, end_low, end.z), share) + Vector3.UP * sin(share * PI) * 4.0))
	else:
		_ring(Vector3(one.from.x, low, one.from.z), float(one.row.radius))
	for i in range(one.met, one.hits.size()):
		var enemy = one.hits[i].enemy
		if is_instance_valid(enemy) and not enemy.is_dead():
			var big := 1.0 if one.hits[i].next != null else 0.5
			_put("gem", Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * big), enemy.global_position + Vector3.UP * (enemy.half_height + 1.1)))


# Four bars behind the machine that flies, from its corners back.
func _trail(one, turn: Basis, done: float) -> void:
	var enemy: Node3D = one.enemy
	# Never back to where it was hit: the ball is there, and bars would lie across it.
	var long := minf((done - enemy.radius) * 0.6, 5.0)
	if long < 0.5:
		return
	for i in 4:
		var out := Vector3((-0.7 if i % 2 else 0.7) * enemy.radius, (0.6 if i < 2 else -0.3) * enemy.half_height, long * 0.5 + enemy.radius)
		_put("trail", Transform3D(turn.scaled_local(Vector3(1.0, 1.0, long)), enemy.global_position + turn * out))


func _draw_loaded(enemy: Node3D, progress: float) -> void:
	var foot: Vector3 = enemy.global_position - Vector3.UP * (enemy.half_height - LIFT)
	# The corners close in on it as its wind-up runs out.
	var out: float = enemy.radius + lerpf(1.7, 0.7, progress)
	for i in 4:
		var turn := Basis(Vector3.UP, PI * 0.5 * i)
		_put("corner", Transform3D(turn, foot + turn * Vector3(out, 0.0, out)))


func _draw_bars(enemy: Node3D, pips: int) -> void:
	var side := get_viewport().get_camera_3d().global_basis.x if get_viewport().get_camera_3d() != null else Vector3.RIGHT
	for i in pips:
		_put("pip", Transform3D(Basis.IDENTITY, enemy.global_position + Vector3.UP * (enemy.half_height + 0.9) + side * (i - (pips - 1) * 0.5) * 0.3))


func _ring(at: Vector3, reach: float) -> void:
	for i in RING_DOTS:
		var turn := Basis(Vector3.UP, TAU * i / RING_DOTS)
		_put("dot", Transform3D(turn, at + turn * Vector3(0.0, 0.0, reach)))


func _put(id: String, at: Transform3D) -> void:
	var n: int = _counts[id]
	if n >= MOST[id]:
		return
	_sets[id].set_instance_transform(n, at)
	_counts[id] = n + 1


static func _box(size: Vector3) -> Mesh:
	var box := BoxMesh.new()
	box.size = size
	return box


static func _gem(size: float) -> Mesh:
	var gem := SphereMesh.new()
	gem.radius = size
	gem.height = size * 2.6
	gem.radial_segments = 4
	gem.rings = 1
	return gem


# An open arrow head, flat, that points along -Z.
static func _arrow() -> Mesh:
	return _flat([Vector2(0, -0.7), Vector2(1.1, 0.3), Vector2(1.1, 0.95), Vector2(0, 0.0), Vector2(-1.1, 0.95), Vector2(-1.1, 0.3)],
		[0, 1, 2, 0, 2, 3, 0, 3, 4, 0, 4, 5])


# An L whose corner points out to +X +Z.
static func _corner() -> Mesh:
	return _flat([Vector2(0, 0), Vector2(-0.9, 0), Vector2(-0.9, -0.24), Vector2(-0.24, -0.24), Vector2(-0.24, -0.9), Vector2(0, -0.9)],
		[0, 1, 2, 0, 2, 3, 0, 3, 4, 0, 4, 5])


static func _flat(points: Array, order: Array) -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in order:
		st.set_normal(Vector3.UP)
		st.add_vertex(Vector3(points[i].x, 0.0, points[i].y))
	return st.commit()
