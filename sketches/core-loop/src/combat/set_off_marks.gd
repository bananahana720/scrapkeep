extends Node3D

# Draws what set_off.gd plans. Teal is the player's: a large diamond over everybody who goes off or will, a small one over
# who is only hit, a thin broken line in the air from each to whom it will meet, and a circle where a shell or a blast
# reaches. Cream says whom to hit: four corners that close in on a
# machine that winds up, and are shut and teal while a hit is worth the most.

const EnemyBase := preload("res://src/combat/enemy.gd")
const Rows := preload("res://src/combat/set_off_rows.gd")
const Blow := preload("res://src/combat/set_off_blow.gd")
const Palette := preload("res://src/core/palette.gd")

const TEAL := Palette.ARC
const CREAM := Palette.LEDGER_CREAM
const LIFT := 0.22
const DASH_EVERY := 1.1
const MOST := {"head": 48, "dash": 240, "dot": 320, "gem": 64, "corner": 64, "shut": 64, "shell": 8, "trail": 32}
# Nothing is drawn further from the ball than this.
const REACH := 90.0
const RING_DOTS := 20

var _sets := {}
var _counts := {}


func _ready() -> void:
	top_level = true
	_add("head", _arrow(), TEAL, 0.85)
	_add("dash", _box(Vector3(0.1, 0.1, 0.55)), TEAL, 0.9)
	_add("dot", _box(Vector3(0.7, 0.06, 0.2)), TEAL, 0.85)
	_add("gem", _gem(0.42), TEAL, 1.0)
	_add("corner", _corner(), CREAM, 0.95)
	_add("shut", _corner(), TEAL, 1.0)
	_add("trail", _box(Vector3(0.28, 0.28, 1.0)), TEAL, 0.55)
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
func show_all(blows: Array, shown: Array, loaded: Dictionary, pool: Array, terrain: RefCounted, middle: Vector3) -> void:
	var around := AABB(middle - Vector3.ONE * REACH, Vector3.ONE * REACH * 2.0)
	for id: String in _counts:
		_counts[id] = 0
	for one: Blow in blows:
		_draw_blow(one, terrain)
	for one: Blow in shown:
		_draw_blow(one, terrain)
	for other: Variant in pool:
		var enemy: EnemyBase = other if is_instance_valid(other) else null
		if enemy != null and loaded.has(enemy.get_instance_id()):
			_draw_loaded(enemy, float(loaded[enemy.get_instance_id()]))
	for id: String in _sets:
		_sets[id].visible_instance_count = _counts[id]
		_sets[id].custom_aabb = around


func clear() -> void:
	for id: String in _sets:
		_sets[id].visible_instance_count = 0


func _draw_blow(one: Blow, terrain: RefCounted) -> void:
	var done := maxf(0.0, one.clock) * float(one.row.speed)
	var end := one.end_point()
	if one.alive():
		_over(one.enemy)
		if one.clock >= 0.0 and one.form in ["dash", "charge"]:
			_trail(one, minf(done, one.length))
	if one.blasts and one.clock < 0.0:
		var stood := one.from
		@warning_ignore("unsafe_method_access")
		stood.y = terrain.ground_below(stood) + LIFT
		_ring(stood, Rows.BLAST_M)
	if one.row.has("radius"):
		var middle := end if one.form == "lob" else one.from
		@warning_ignore("unsafe_method_access")
		middle.y = terrain.ground_below(middle) + LIFT
		_ring(middle, float(one.row.radius))
	if one.clock >= 0.0 and one.length > 0.0 and one.form in ["shot", "lob"]:
		var share := clampf(one.clock / one.ends, 0.0, 1.0)
		var bow := sin(share * PI) * 4.0 if one.form == "lob" else 0.0
		_put("shell", Transform3D(Basis.IDENTITY, one.from.lerp(end, share) + Vector3.UP * bow))
	for i in range(one.met, one.hits.size()):
		var enemy: EnemyBase = one.hits[i].enemy if is_instance_valid(one.hits[i].enemy) else null
		if enemy == null or enemy.is_dead():
			continue
		var start := one.enemy.global_position if one.alive() and one.clock >= 0.0 else one.from
		_thread(start, enemy)
		if one.hits[i].next == null:
			_put("gem", Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 0.5), enemy.global_position + Vector3.UP * (enemy.half_height + 0.9)))


# A thin broken line at the height of their bodies, from the machine that goes off to the one it will meet, with a small
# head at its end. It hangs in the air between two machines, so that nobody takes it for a way to roll.
func _thread(from: Vector3, enemy: EnemyBase) -> void:
	var to := enemy.global_position - from
	var far := to.length() - enemy.radius
	if far < 1.0:
		return
	var way := to.normalized()
	var turn := Basis.looking_at(way, Vector3.UP if absf(way.y) < 0.95 else Vector3.RIGHT)
	for i in range(1, int(far / DASH_EVERY)):
		_put("dash", Transform3D(turn, from + way * i * DASH_EVERY))
	_put("head", Transform3D(turn, from + way * far))


# A large diamond over a machine that goes off or will: it is the one to watch.
func _over(enemy: EnemyBase) -> void:
	var at := enemy.global_position + Vector3.UP * (enemy.half_height + 0.9)
	_put("gem", Transform3D(Basis.IDENTITY, at))


# One streak behind the machine that flies. Never back to where it was hit: the ball is there.
func _trail(one: Blow, done: float) -> void:
	var enemy := one.enemy
	var long := minf((done - enemy.radius) * 0.6, 4.0)
	if long < 0.5:
		return
	var turn := Basis.looking_at(one.dir)
	_put("trail", Transform3D(turn.scaled_local(Vector3(1.0, 1.0, long)), enemy.global_position - one.dir * (long * 0.5 + enemy.radius)))


# Four corners close in on a machine as its wind-up runs out. Shut, and teal, it is the moment to hit it.
func _draw_loaded(enemy: EnemyBase, progress: float) -> void:
	var foot: Vector3 = enemy.global_position - Vector3.UP * (enemy.half_height - LIFT)
	var shut := progress >= Rows.LATE
	var out: float = enemy.radius + (0.5 if shut else lerpf(2.6, 0.9, progress / Rows.LATE))
	for i in 4:
		var turn := Basis(Vector3.UP, PI * 0.5 * i)
		_put("shut" if shut else "corner", Transform3D(turn, foot + turn * Vector3(out, 0.0, out)))


func _ring(at: Vector3, reach: float) -> void:
	for i in RING_DOTS:
		var turn := Basis(Vector3.UP, TAU * i / RING_DOTS)
		_put("dot", Transform3D(turn, at + turn * Vector3(0.0, 0.0, reach)))


func _put(id: String, at: Transform3D) -> void:
	var n: int = _counts[id]
	if n >= MOST[id]:
		return
	var many: MultiMesh = _sets[id]
	many.set_instance_transform(n, at)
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
	return _flat([Vector2(0, -0.45), Vector2(0.6, 0.35), Vector2(0.6, 0.7), Vector2(0, 0.0), Vector2(-0.6, 0.7), Vector2(-0.6, 0.35)],
		[0, 1, 2, 0, 2, 3, 0, 3, 4, 0, 4, 5])


# An L whose corner points out to +X +Z.
static func _corner() -> Mesh:
	return _flat([Vector2(0, 0), Vector2(-0.9, 0), Vector2(-0.9, -0.24), Vector2(-0.24, -0.24), Vector2(-0.24, -0.9), Vector2(0, -0.9)],
		[0, 1, 2, 0, 2, 3, 0, 3, 4, 0, 4, 5])


static func _flat(points: Array, order: Array) -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i: int in order:
		st.set_normal(Vector3.UP)
		st.add_vertex(Vector3(points[i].x, 0.0, points[i].y))
	return st.commit()
