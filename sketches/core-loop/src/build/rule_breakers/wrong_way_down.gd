extends "res://src/build/rule_breakers/effect.gd"

# Hit a wall hard and the spot you hit is the floor: light machines in front of that wall fall onto it. Hit another
# wall while they still fall and they swing across to that one, faster and harder, up to three walls. Then it rests.
# The ball keeps its own gravity. A falling machine passes through the ball and cannot strike.

const SIDEWAYS := 0.4
const SAME_WALL := 0.7
const OFF_FLOOR := 0.12
const RINGS := 3
const ARROWS := 8
# Nearer to the spot than this a machine falls straight at the wall, so it does not swing round the spot.
const STRAIGHT_M := 2.5
const BOB_AT := Vector3(-1.3, 0.95, 0.15)
# A bob on a hand's breadth of string swings there and back in this time. A jerk of the ball leaves it behind.
const BOB_SWING_S := 0.85
const BOB_LOSS := 0.16
const BOB_LAG := 0.03
const BOB_MOST := 1.1

var _wall := Vector3.ZERO
var _at := Vector3.ZERO
var _left := 0.0
var _rest := 0.0
var _pull := 0.0
var _swings := 0
var _falling: Array[Node3D] = []
var _hit := {}
var _mark: Node3D
var _mat: StandardMaterial3D
var _bob: Node3D
var _bob_way := Vector3.DOWN
var _bob_speed := Vector3.ZERO
var _ball_was := Vector3.ZERO
var _bob_ring: MeshInstance3D
var _bob_mat: StandardMaterial3D


func _ready() -> void:
	hear(ctx.events.bumped, _on_bumped)
	hear(ctx.events.enemy_walled, _on_walled)
	_mat = glow(Palette.ARC)
	_mark = Node3D.new()
	_mark.top_level = true
	_mark.visible = false
	add_child(_mark)
	for i in RINGS:
		var outer := 1.6 + 1.7 * i
		fix(_mark, hoop(outer, outer - 0.22), _mat)
	# Flat arrow heads round the blow that point at it: that way is down.
	for i in ARROWS:
		var head := PrismMesh.new()
		head.size = Vector3(1.3, 1.1, 0.06)
		var turn := TAU * float(i) / ARROWS
		var out := Vector3(cos(turn), 0.0, sin(turn))
		piece(_mark, head, _mat, out * 4.2 + Vector3.UP * 0.05).basis = Basis(Vector3.UP.cross(out), -out, Vector3.UP)
	_hang_bob()


# A plumb line on the ball: it points at what is down now. Its ring is whole when the next wall counts.
func _hang_bob() -> void:
	_bob = Node3D.new()
	_bob.name = "PlumbLine"
	ctx.player.pod_mount().add_child(_bob)
	var line := CylinderMesh.new()
	line.top_radius = 0.02
	line.bottom_radius = 0.02
	line.height = 0.3
	fix(_bob, line, Palette.solid(Palette.LEDGER_CREAM), Vector3.DOWN * 0.15)
	var lead := CylinderMesh.new()
	lead.top_radius = 0.11
	lead.bottom_radius = 0.0
	lead.height = 0.3
	fix(_bob, lead, Palette.solid(Palette.BRASS), Vector3.DOWN * 0.42)
	_bob_mat = glow(Palette.ARC, 1.0)
	_bob_ring = piece(_bob, hoop(0.17, 0.13), _bob_mat)


func _exit_tree() -> void:
	super()
	if is_instance_valid(_bob):
		_bob.queue_free()


func forget() -> void:
	_let_go()
	_rest = 0.0


func _on_bumped(at: Vector3, normal: Vector3, speed: float) -> void:
	if live() and absf(normal.y) <= SIDEWAYS and speed >= p("min_speed"):
		turn_down(at, flat(normal).normalized())


# The wall at `at`, whose face looks along `normal`, is down from now on.
func turn_down(at: Vector3, normal: Vector3) -> void:
	var swing := _left > 0.0
	if _rest > 0.0 or swing and (normal.dot(_wall) > SAME_WALL or _swings >= int(p("walls"))):
		return
	_swings = _swings + 1 if swing else 1
	_wall = normal
	_at = at
	_left = p("seconds")
	_pull = 0.0
	_hit.clear()
	var reach := p("radius")
	for enemy: Node3D in near(at + normal * reach * 0.5, reach, 99):
		if _falling.size() >= int(p("most")):
			break
		if not enemy in _falling and throwable(enemy, p("most_weight")) and (enemy.global_position - at).dot(normal) > 0.0:
			_falling.append(enemy)
			ctx.player.hold_ahead(enemy)
			enemy.call("break_attack")
	_mark.global_transform = Transform3D(Basis(Quaternion(Vector3.UP, normal)), at + normal * 0.15)
	_mark.visible = true
	sound("core_slam", 0.0, 0.6 + 0.12 * _swings)


func falling() -> Array[Node3D]:
	return _falling


func swings() -> int:
	return _swings if _left > 0.0 else 0


func resting() -> bool:
	return _rest > 0.0


func _physics_process(delta: float) -> void:
	_show_bob(delta)
	if _rest > 0.0:
		_rest = maxf(0.0, _rest - delta)
		if _rest == 0.0 and live():
			sound("scrap_tick", 0.0, 1.5)
	if _left <= 0.0:
		return
	_left -= delta
	_pull -= delta
	var share := clampf(_left / p("seconds"), 0.0, 1.0)
	_mat.albedo_color.a = 0.25 + 0.6 * share
	for i in RINGS:
		# The rings run together into the point of the blow, as things do that fall.
		(_mark.get_child(i) as Node3D).scale = Vector3.ONE * (0.35 + 0.65 * fposmod(share * 3.0 + float(i) / RINGS, 1.0))
	if _pull <= 0.0:
		_pull = p("pull_every")
		_fall(p("fall_speed") * (1.0 + (1.0 - share) * p("speed_up")) * (1.0 + p("swing_speed") * (_swings - 1)))
	if _left <= 0.0:
		_let_go()


func _fall(speed: float) -> void:
	for enemy in _falling:
		if throwable(enemy, p("most_weight")) and not _hit.has(enemy.get_instance_id()):
			var way := _down_from(enemy.global_position)
			enemy.call("knock", way + Vector3.UP * OFF_FLOOR, speed * weight(enemy))
			enemy.call("knockdown", p("pull_every") * 2.0, way, 0.1)
	var boulder := rules.boulder()
	if boulder != null and (boulder.global_position - _at).dot(_wall) > 0.0 and boulder.global_position.distance_to(_at) < p("radius") * 1.5:
		boulder.call("fling", _down_from(boulder.global_position) * speed)


func _down_from(here: Vector3) -> Vector3:
	var to := flat(_at - here)
	return to.normalized() if -to.dot(_wall) > STRAIGHT_M else -_wall


func _on_walled(enemy: Node3D, at: Vector3, normal: Vector3, speed: float) -> void:
	if _left <= 0.0 or not enemy in _falling or normal.dot(_wall) < SAME_WALL or _hit.has(enemy.get_instance_id()):
		return
	_hit[enemy.get_instance_id()] = true
	sound("chain_crash", -4.0, 0.9 + 0.06 * _hit.size())
	effects().call("spark", at, Palette.ARC)
	hit(enemy, (p("blow") + p("blow_per_speed") * speed) * (1.0 + p("swing_blow") * (_swings - 1)))


func _let_go() -> void:
	if _left > 0.0 or not _falling.is_empty() or _swings > 0:
		_rest = p("rest")
	_left = 0.0
	_swings = 0
	for enemy in _falling:
		if is_instance_valid(enemy):
			ctx.player.put_down(enemy)
	_falling.clear()
	if _mark != null:
		_mark.visible = false


func _show_bob(delta: float) -> void:
	var down := -_wall if _left > 0.0 else Vector3.DOWN
	seat(_bob, BOB_AT)
	var ball: Vector3 = ctx.player.state.velocity
	var pulled := (down - ((ball - _ball_was) / delta * BOB_LAG).limit_length(BOB_MOST)).normalized()
	_ball_was = ball
	var swing := TAU / BOB_SWING_S
	_bob_speed += ((pulled - _bob_way) * swing * swing - _bob_speed * 2.0 * BOB_LOSS * swing) * delta
	_bob_way = (_bob_way + _bob_speed * delta).normalized()
	if _bob_way.y < 0.999:
		_bob.global_basis = Basis(Quaternion(Vector3.DOWN, _bob_way))
	var whole := 1.0 - _rest / p("rest")
	_bob_ring.scale = Vector3.ONE * (0.35 + 0.65 * whole)
	_bob_mat.albedo_color = Palette.ARC if whole >= 1.0 else Palette.STEEL
