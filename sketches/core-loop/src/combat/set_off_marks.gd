extends Node3D

# Draws what set_off.gd plans. Teal is the player's: a large diamond over everybody who goes off or will, a small one over
# who is only hit. Only for the machine the ball would hit next is its own blow drawn too: a thin broken line in the air to
# each it meets, and a circle where a shell or a blast reaches. Once it runs, a star bursts on each machine that is struck.
# Cream says whom to hit: a frame that closes in on a machine that winds up, and is shut and teal while a hit is worth the
# most.

const EnemyBase := preload("res://src/combat/enemy.gd")
const Rows := preload("res://src/combat/set_off_rows.gd")
const Blow := preload("res://src/combat/set_off_blow.gd")
const Palette := preload("res://src/core/palette.gd")

const TEAL := Palette.ARC
const CREAM := Palette.LEDGER_CREAM
const LIFT := 0.22
const DASH_EVERY := 1.1
const MOST := {"head": 48, "dash": 240, "dot": 160, "gem": 64, "corner": 64, "shut": 64, "shell": 8, "flash": 32, "star": 256}
# Nothing is drawn further from the ball than this.
const REACH := 90.0
const RING_DOTS := 20
# A diamond is this big as seen from so far off. Nearer it shrinks, and right at the lens there is none.
const GEM_FULL_M := 16.0
const GEM_NEAREST_M := 5.0

const FLASH_S := 0.35
const STAR_RAYS := 8
# In front of the machine, or its own body would hide it.
const STAR_OFF_M := 1.6
const COMET_M := 3.5
# It follows whoever it hit so far, and no farther: the machine flies off, the flash stays where it struck.
const FLASH_FOLLOWS_M := 2.0

var _flashes: Array[Dictionary] = []
var _sets := {}
var _counts := {}


func _ready() -> void:
	top_level = true
	_add("head", _arrow(), TEAL, 0.85)
	_add("dash", _box(Vector3(0.1, 0.1, 0.55)), TEAL, 0.9)
	_add("dot", _box(Vector3(0.7, 0.06, 0.2)), TEAL, 0.85)
	_add("gem", _gem(0.42), TEAL, 1.0)
	_add("corner", _corner(), CREAM, 0.95)
	_add("shut", _corner(0.42), TEAL, 1.0)
	_add("flash", _wedge(), TEAL, 0.9)
	_add("star", _ray(), TEAL, 1.0)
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
func show_all(blows: Array, shown: Array, loaded: Dictionary, pool: Array, terrain: RefCounted, middle: Vector3, delta: float) -> void:
	var around := AABB(middle - Vector3.ONE * REACH, Vector3.ONE * REACH * 2.0)
	for id: String in _counts:
		_counts[id] = 0
	for one: Blow in blows:
		_name(one)
		_draw_flight(one, terrain)
	for one: Blow in shown:
		_name(one)
	if not shown.is_empty():
		_draw_reach(shown[0], terrain)
	_draw_flashes(delta)
	for other: Variant in pool:
		var enemy: EnemyBase = other if is_instance_valid(other) else null
		if enemy != null and loaded.has(enemy.get_instance_id()):
			_draw_loaded(enemy, float(loaded[enemy.get_instance_id()]))
	for id: String in _sets:
		_sets[id].visible_instance_count = _counts[id]
		_sets[id].custom_aabb = around


func clear() -> void:
	_flashes.clear()
	for id: String in _sets:
		_sets[id].visible_instance_count = 0


# Who goes off, and who is only hit.
func _name(one: Blow) -> void:
	if one.alive():
		_gem_over(one.enemy, 1.0)
	for i in range(one.met, one.hits.size()):
		var enemy := _hit(one, i)
		if enemy != null and one.hits[i].next == null:
			_gem_over(enemy, 0.5)


# The first blow of a chain that has not begun.
func _draw_reach(one: Blow, terrain: RefCounted) -> void:
	if one.row.has("radius"):
		_ring(_on_ground(one.end_point() if one.form == "lob" else one.from, terrain), float(one.row.radius))
	for i in one.hits.size():
		var enemy := _hit(one, i)
		if enemy != null:
			_thread(one.from, enemy)


func _draw_flight(one: Blow, terrain: RefCounted) -> void:
	if one.clock < 0.0:
		return
	if one.alive() and one.form in ["dash", "charge"]:
		_comet(one.enemy.global_position, one.dir, minf(one.clock * float(one.row.speed), one.length))
	if one.length > 0.0 and one.form in ["shot", "lob"]:
		var share := clampf(one.clock / one.ends, 0.0, 1.0)
		var bow := sin(share * PI) * 4.0 if one.form == "lob" else 0.0
		var at := one.from.lerp(one.end_point(), share) + Vector3.UP * bow
		_comet(at, one.dir, share * one.length)
		_put("shell", Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * _near_lens(at)), at))
	if one.form == "lob" and one.clock < one.ends:
		_ring(_on_ground(one.end_point(), terrain), float(one.row.radius))


static func _hit(one: Blow, i: int) -> EnemyBase:
	var enemy: EnemyBase = one.hits[i].enemy if is_instance_valid(one.hits[i].enemy) else null
	return enemy if enemy != null and not enemy.is_dead() else null


static func _on_ground(at: Vector3, terrain: RefCounted) -> Vector3:
	@warning_ignore("unsafe_method_access")
	return Vector3(at.x, float(terrain.ground_below(at)) + LIFT, at.z)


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


func _near_lens(at: Vector3) -> float:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return 1.0
	var far := camera.global_position.distance_to(at)
	return minf(1.0, far / GEM_FULL_M) if far >= GEM_NEAREST_M else 0.0


func _gem_over(enemy: EnemyBase, size: float) -> void:
	var at := enemy.global_position + Vector3.UP * (enemy.half_height + 0.9)
	size *= _near_lens(at)
	_put("gem", Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * size), at))


# The tail of whatever flies: a machine, a hook, a shell. It is what strikes the next one.
func _comet(at: Vector3, dir: Vector3, flown: float) -> void:
	var long := minf(flown, COMET_M)
	var start := at - dir * long
	var thick := 0.7 * minf(_near_lens(start), _near_lens(at))
	if long > 0.5 and thick > 0.0:
		_put("flash", Transform3D(Basis.looking_at(dir).scaled_local(Vector3(thick, thick, long)), start))


# Whoever is struck: a star that stands on it, faces the player, grows and thins out.
func struck(enemy: EnemyBase) -> void:
	if _flashes.size() * STAR_RAYS < MOST.star:
		_flashes.append({"at": enemy.global_position, "on": weakref(enemy), "left": FLASH_S})


func _draw_flashes(delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	for flash: Dictionary in _flashes.duplicate():
		flash.left -= delta
		if flash.left <= 0.0 or camera == null:
			_flashes.erase(flash)
			continue
		var enemy: EnemyBase = flash.on.get_ref()
		if enemy != null and enemy.global_position.distance_to(flash.at) < FLASH_FOLLOWS_M:
			flash.at = enemy.global_position
		var age: float = 1.0 - flash.left / FLASH_S
		var size := lerpf(0.7, 1.5, sqrt(age)) * _near_lens(flash.at)
		var thin := 1.0 - age * age
		var face := camera.global_basis.orthonormalized()
		var at: Vector3 = flash.at + face.z * STAR_OFF_M
		if size > 0.0:
			for i in STAR_RAYS:
				var turn := face * Basis(Vector3.BACK, TAU * (i + 0.5) / STAR_RAYS)
				_put("star", Transform3D(turn.scaled_local(Vector3(thin * size, size, 1.0)), at + turn.y * size * age))


# A frame of four corners stands round a machine, facing the player, and closes in as its wind-up runs out. Shut, broad and
# teal it says: hit it now.
func _draw_loaded(enemy: EnemyBase, progress: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var shut := progress >= Rows.LATE
	var out: float = maxf(enemy.radius, enemy.half_height) + (0.45 if shut else lerpf(2.4, 0.8, progress / Rows.LATE))
	var face := camera.global_basis.orthonormalized()
	for i in 4:
		var turn := face * Basis(Vector3.BACK, PI * 0.5 * i)
		_put("shut" if shut else "corner", Transform3D(turn, enemy.global_position + turn * Vector3(out, out, 0.0)))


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


# An L whose corner points out to +X +Y, `wide` across.
static func _corner(wide := 0.24) -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var points := [Vector2(0, 0), Vector2(-1.1, 0), Vector2(-1.1, -wide), Vector2(-wide, -wide), Vector2(-wide, -1.1), Vector2(0, -1.1)]
	for i: int in [0, 1, 2, 0, 2, 3, 0, 3, 4, 0, 4, 5]:
		st.set_normal(Vector3.BACK)
		st.add_vertex(Vector3(points[i].x, points[i].y, 0.0))
	return st.commit()


# One metre long along -Z, a point at its start and broad at its end.
static func _wedge() -> Mesh:
	var cone := CylinderMesh.new()
	cone.top_radius = 0.75
	cone.bottom_radius = 0.06
	cone.height = 1.0
	cone.radial_segments = 6
	cone.rings = 1
	var st := SurfaceTool.new()
	st.append_from(cone, 0, Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(0.0, 0.0, -0.5)))
	return st.commit()


# A ray of the star, along +Y from a little off its middle.
static func _ray() -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for at: Vector2 in [Vector2(-0.22, 0.7), Vector2(0.0, 2.0), Vector2(0.22, 0.7), Vector2(-0.22, 0.7), Vector2(0.22, 0.7), Vector2(0.0, 0.35)]:
		st.set_normal(Vector3.BACK)
		st.add_vertex(Vector3(at.x, at.y, 0.0))
	return st.commit()


static func _flat(points: Array, order: Array) -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i: int in order:
		st.set_normal(Vector3.UP)
		st.add_vertex(Vector3(points[i].x, 0.0, points[i].y))
	return st.commit()
