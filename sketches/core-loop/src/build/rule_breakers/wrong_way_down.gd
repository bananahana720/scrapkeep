extends "res://src/build/rule_breakers/effect.gd"

# Hit a wall hard and the wall is the floor for a moment: the machines in front of it fall sideways onto it.
# The ball keeps its own gravity. A falling machine passes through the ball and cannot strike.
# Capped: one wall at a time, one blow for each machine on each wall, and the same wall again only after a rest.

const SIDEWAYS := 0.4
const SAME_WALL := 0.7
const OFF_FLOOR := 0.12
const RINGS := 3
const ARROWS := 8

var _wall := Vector3.ZERO
var _at := Vector3.ZERO
var _left := 0.0
var _rest := 0.0
var _pull := 0.0
var _falling: Array[Node3D] = []
var _hit := {}
var _mark: Node3D
var _mat: StandardMaterial3D


func _ready() -> void:
	ctx.events.bumped.connect(_on_bumped)
	ctx.events.enemy_walled.connect(_on_walled)
	_mat = glow(Palette.ARC)
	_mark = Node3D.new()
	_mark.top_level = true
	_mark.visible = false
	add_child(_mark)
	for i in RINGS:
		var ring := TorusMesh.new()
		ring.outer_radius = 1.6 + 1.7 * i
		ring.inner_radius = ring.outer_radius - 0.22
		piece(_mark, ring, _mat)
	# Flat arrow heads round the blow that point at it: that way is down.
	for i in ARROWS:
		var head := PrismMesh.new()
		head.size = Vector3(1.3, 1.1, 0.06)
		var turn := TAU * float(i) / ARROWS
		var out := Vector3(cos(turn), 0.0, sin(turn))
		var arrow := piece(_mark, head, _mat, out * 4.2 + Vector3.UP * 0.05)
		arrow.basis = Basis(Vector3.UP.cross(out), -out, Vector3.UP)


func forget() -> void:
	_let_go()
	_rest = 0.0


func _on_bumped(at: Vector3, normal: Vector3, speed: float) -> void:
	if not live() or absf(normal.y) > SIDEWAYS or speed < p("min_speed"):
		return
	turn_down(at, Vector3(normal.x, 0.0, normal.z).normalized())


# The wall at `at`, whose face looks along `normal`, is down from now on.
func turn_down(at: Vector3, normal: Vector3) -> void:
	if (_left > 0.0 or _rest > 0.0) and normal.dot(_wall) > SAME_WALL:
		return
	_let_go()
	_wall = normal
	_at = at
	_left = p("seconds")
	_rest = _left + p("rest")
	_pull = 0.0
	_hit.clear()
	var off := maxf(p("radius"), 1.0)
	for enemy in ctx.build.enemies_near(at + normal * off * 0.5, off, 99):
		if _falling.size() >= int(p("most")):
			break
		if throwable(enemy, p("most_weight")) and (enemy.global_position - at).dot(normal) > 0.0:
			_falling.append(enemy)
			ctx.player.hold_ahead(enemy)
			enemy.break_attack()
	_mark.global_transform = Transform3D(Basis(Quaternion(Vector3.UP, normal)), at + normal * 0.15)
	_mark.visible = true
	sound("core_slam", 0.0, 0.7)


func falling() -> Array[Node3D]:
	return _falling


func _physics_process(delta: float) -> void:
	_rest = maxf(0.0, _rest - delta)
	if _left <= 0.0:
		return
	_left -= delta
	_pull -= delta
	var share := clampf(_left / p("seconds"), 0.0, 1.0)
	_mat.albedo_color.a = 0.25 + 0.6 * share
	for i in RINGS:
		# The rings run together into the point of the blow, as things do that fall.
		var ring := _mark.get_child(i) as Node3D
		ring.scale = Vector3.ONE * (0.35 + 0.65 * fposmod(share * 3.0 + float(i) / RINGS, 1.0))
	if _pull <= 0.0:
		_pull = p("pull_every")
		var speed := p("fall_speed") * (1.0 + (1.0 - share) * p("speed_up"))
		for enemy in _falling:
			if throwable(enemy, p("most_weight")) and not _hit.has(enemy.get_instance_id()):
				enemy.knock(-_wall + Vector3.UP * OFF_FLOOR, speed * float(enemy.weight))
				enemy.knockdown(p("pull_every") * 2.0, -_wall, 0.1)
	if _left <= 0.0:
		_let_go()


func _on_walled(enemy: Node3D, at: Vector3, normal: Vector3, speed: float) -> void:
	if _left <= 0.0 or not enemy in _falling or normal.dot(_wall) < SAME_WALL or _hit.has(enemy.get_instance_id()):
		return
	_hit[enemy.get_instance_id()] = true
	sound("chain_crash", -4.0, 0.9 + 0.06 * _hit.size())
	ctx.spawner.effects.spark(at, Palette.ARC)
	ctx.build.item_hit(enemy, p("blow") + p("blow_per_speed") * speed, "", item.id)


func _let_go() -> void:
	_left = 0.0
	for enemy in _falling:
		if is_instance_valid(enemy):
			ctx.player.put_down(enemy)
	_falling.clear()
	if _mark != null:
		_mark.visible = false
