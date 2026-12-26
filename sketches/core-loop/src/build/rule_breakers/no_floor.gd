extends "res://src/build/rule_breakers/effect.gd"

# A slam no longer ends on the ground. Jump in the moment of the slam throws the ball back up, and the light machines
# around it with it. Slam again while they hang there and they are driven into the ground, each into those beside it.
# Without the jump a slam is the slam it always was. Capped: three throws in a row, so many machines, one spike each.

# How fast a thrown machine comes down again, in m/s each second: more than the ball does.
const MACHINE_FALL := 26.0

var throws := 0
var _window := 0.0
var _flat := Vector3.ZERO
var _rolling := 0.0
var _slam_was := false
var _up: Array[Node3D] = []
var _spiked: Array[Node3D] = []
var _air := 0.0
var _hoop: MeshInstance3D
var _hoop_mat: StandardMaterial3D


func _ready() -> void:
	ctx.events.slammed.connect(_on_slammed)
	ctx.events.jumped.connect(_on_jumped)
	_hoop_mat = glow(Palette.ARC, 0.0)
	var ring := TorusMesh.new()
	ring.outer_radius = 1.0
	ring.inner_radius = 0.93
	_hoop = piece(self, ring, _hoop_mat)
	_hoop.top_level = true


func _exit_tree() -> void:
	_drop_all()


func in_air() -> Array[Node3D]:
	return _up


func _on_slammed(at: Vector3, strength: float, _flatness: float) -> void:
	if not live() or strength < p("least_strength"):
		return
	_land_spikes()
	if throws >= int(p("most_throws")):
		return
	_window = p("window")
	_flat = Vector3(ctx.player.kit.slam_velocity.x, 0.0, ctx.player.kit.slam_velocity.z)
	_hoop.global_position = at + Vector3.UP * 0.1


func _on_jumped(air: bool) -> void:
	if air or _window <= 0.0 or not live():
		return
	_window = 0.0
	throw_up()


func throw_up() -> void:
	var ball: Vector3 = ctx.player.ball_position()
	var up := p("throw_speed") + p("throw_more") * throws
	throws += 1
	_rolling = 0.0
	# The jump has begun already: add what is missing, and give back the speed over the ground the slam had eaten.
	var now: Vector3 = ctx.player.state.velocity
	var lost := _flat - Vector3(now.x, 0.0, now.z)
	var back := lost if lost.dot(_flat) > 0.0 else Vector3.ZERO
	ctx.player.add_velocity(back + Vector3.UP * maxf(0.0, up - now.y))
	ctx.player.refresh_air()
	_drop_all()
	var lift := up * p("pack_share")
	_air = 2.0 * lift / MACHINE_FALL
	for enemy in ctx.build.enemies_near(ball, p("radius"), 40):
		if _up.size() >= int(p("most")):
			break
		if not throwable(enemy, p("most_weight")):
			continue
		var out: Vector3 = enemy.global_position - ball
		out.y = 0.0
		_up.append(enemy)
		ctx.player.hold_ahead(enemy)
		enemy.break_attack()
		enemy.knockdown(_air + 0.3, out.normalized() * 0.12 + Vector3.UP, lift * float(enemy.weight))
	ctx.build.field.flash_ring(ball, p("radius"), Palette.ARC)
	sound("shell_spring", 2.0, 0.8 + 0.18 * throws)


func _physics_process(delta: float) -> void:
	_window = maxf(0.0, _window - delta)
	_show_window()
	if not live():
		return
	var slamming: bool = ctx.player.kit.slamming
	if slamming and not _slam_was and not _up.is_empty():
		_spike()
	_slam_was = slamming
	_air -= delta
	if _air <= 0.0 and not _up.is_empty():
		_drop_all()
	for enemy in _spiked.duplicate():
		if not is_instance_valid(enemy) or enemy.is_dead():
			_spiked.erase(enemy)
		elif enemy.is_on_floor():
			_spiked.erase(enemy)
			_crash(enemy)
	if ctx.player.state.grounded and not slamming and _window <= 0.0:
		_rolling += delta
		if _rolling >= p("rest"):
			throws = 0


# Those that hang in the air go down with the ball.
func _spike() -> void:
	for enemy in _up:
		if throwable(enemy, p("most_weight")) and not enemy.is_on_floor():
			enemy.velocity.y = -p("spike_speed")
			_spiked.append(enemy)
		elif is_instance_valid(enemy):
			ctx.player.put_down(enemy)
	_up.clear()
	sound("dash_whoosh", 0.0, 0.7)


func _land_spikes() -> void:
	for enemy in _spiked.duplicate():
		if is_instance_valid(enemy) and not enemy.is_dead() and enemy.is_on_floor():
			_spiked.erase(enemy)
			_crash(enemy)


func _crash(enemy: Node3D) -> void:
	var at := enemy.global_position
	ctx.player.put_down(enemy)
	ctx.build.field.flash_ring(at, p("crash_radius"), Palette.ARC)
	sound("drop_thud", 0.0, 1.0)
	for other in ctx.build.enemies_near(at, p("crash_radius"), int(p("crash_most"))):
		if other == enemy or not throwable(other, 99.0):
			continue
		var away: Vector3 = other.global_position - at
		away.y = 0.0
		other.knock(away.normalized() + Vector3.UP * 0.3, p("crash_push") * float(other.weight))
		ctx.build.item_hit(other, p("crash_blow"), "", item.id)
	ctx.build.item_hit(enemy, p("spike_blow"), "", item.id)


func _drop_all() -> void:
	for enemy in _up + _spiked:
		if is_instance_valid(enemy):
			ctx.player.put_down(enemy)
	_up.clear()
	_spiked.clear()


# A ring that closes on the ball for as long as the jump counts.
func _show_window() -> void:
	var share := _window / p("window")
	_hoop.visible = _window > 0.0
	_hoop.scale = Vector3.ONE * (1.2 + 3.0 * share)
	_hoop_mat.albedo_color.a = 0.9
