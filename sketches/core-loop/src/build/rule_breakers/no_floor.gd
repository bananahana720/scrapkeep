extends "res://src/build/rule_breakers/effect.gd"

# A slam no longer ends on the ground. Jump as the ring closes after a slam and the ball goes up again, the light
# machines around it with it. Slam again and those above the ring on the ground come down where the ball comes down.
# While a wall is down for Wrong Way Down the pack goes up from that wall and comes down on it.
# Only a catch earns the next throw, three in a row at most. Without the jump a slam is the slam it always was.

# How fast a thrown machine comes down again, in m/s each second: more than the ball does.
const MACHINE_FALL := 26.0
const STANDS := 0.6
# A slam falls about this fast, so this long after it begins the ball is down.
const SLAM_SPEED := 38.0
# Below this drop there is no ground to come back to.
const ABYSS_M := 25.0
const OVER_S := 1.0
# A caught machine that is not down by then is let go: it may hang on something, or be too far off to be told it stands.
const DIVE_MORE_S := 0.5
const SPRINGS := 3
const SPRING_AT := Vector3(0.0, -0.25, 0.0)
const SPRING_OUT := 1.12

var throws := 0
var caught := 0
var _window := 0.0
var _eaten := Vector3.ZERO
var _jumping := false
var _rolling := 0.0
var _slam_was := false
var _up: Array[Node3D] = []
var _spiked: Array[Node3D] = []
var _air := 0.0
var _dive := 0.0
var _link := 1.0
var _sprung := 9.0
var _hoop: MeshInstance3D
var _hoop_mat: StandardMaterial3D
var _spot: MeshInstance3D
var _collar: Node3D
var _spring_mats: Array[StandardMaterial3D] = []


func _ready() -> void:
	hear(ctx.events.slammed, _on_slammed)
	hear(ctx.events.jumped, _on_jumped)
	_hoop_mat = glow(Palette.ARC, 0.0)
	_hoop = piece(self, hoop(1.0, 0.93), _hoop_mat)
	_hoop.top_level = true
	_spot = piece(self, hoop(1.0, 0.94), glow(Palette.ARC, 0.8))
	_spot.top_level = true
	_spot.visible = false
	_collar = Node3D.new()
	_collar.name = "SpringCollar"
	ctx.player.pod_mount().add_child(_collar)
	# One spring at the back for each throw that is left.
	for i in SPRINGS:
		var mat := Palette.solid(Palette.STEEL, 0.0, false)
		_spring_mats.append(mat)
		var turn := deg_to_rad(-38.0 + 38.0 * i)
		var foot := Vector3(sin(turn), 0.0, cos(turn)) * SPRING_OUT
		for k in 4:
			fix(_collar, hoop(0.13, 0.08), mat, foot + Vector3.UP * 0.09 * k)


func _exit_tree() -> void:
	super()
	if is_instance_valid(_collar):
		_collar.queue_free()


func forget() -> void:
	_drop_all()
	throws = 0
	caught = 0
	_window = 0.0
	_jumping = false
	_eaten = Vector3.ZERO


# How long a jump still counts after a slam.
func window_left() -> float:
	return _window


func in_air() -> Array[Node3D]:
	return _up


# Whether this slam may be jumped: the first always, a later one only if the last throw caught something.
func may_throw() -> bool:
	return throws == 0 or throws < int(p("most_throws")) and caught > 0


func _on_slammed(at: Vector3, strength: float, _flatness: float) -> void:
	if not live() or strength < p("least_strength"):
		return
	_land_spikes()
	if not may_throw():
		if throws > 0:
			sound("scrap_tick", 0.0, 0.5)
		return
	_window = p("window")
	_eaten = flat(ctx.player.kit.slam_velocity)
	_hoop.global_position = at + Vector3.UP * 0.1


func _on_jumped(air: bool) -> void:
	if air or _window <= 0.0 or not live():
		return
	_window = 0.0
	# The slam key may still be down: without this it would slam the throw at once. It slams again after a fresh press.
	ctx.player.kit.brake_from_ground = true
	# The jump itself only shows in the ball's speed from the next step on.
	_jumping = true


func throw_up() -> void:
	var ball: Vector3 = ctx.player.ball_position()
	var up := p("throw_speed") + p("throw_more") * throws
	_link = 1.0 + p("link_blow") * throws
	throws += 1
	_sprung = 0.0
	caught = 0
	_rolling = 0.0
	# Over the ground it gets back the speed the slam had eaten: the way it rolls now, or the old way if the slam has
	# stopped it. Never less than it has, never another way, and never out over an open edge.
	var now: Vector3 = ctx.player.state.velocity
	var rolling := flat(now)
	var way := rolling if rolling.length() > STANDS else _eaten
	var back := way.normalized() * maxf(0.0, _eaten.length() - rolling.length())
	if ground_below(ball + _eaten * OVER_S) < ball.y - ABYSS_M:
		back = Vector3.ZERO
	_eaten = Vector3.ZERO
	ctx.player.add_velocity(back + Vector3.UP * maxf(0.0, up - now.y))
	ctx.player.refresh_air()
	_drop_all()
	var lift := up * p("pack_share")
	# While a wall is down the pack goes up from there.
	var wall := rules.item("wrong_way_down")
	if wall != null and bool(wall.call("lift", lift)):
		flash(ball, p("radius"))
		sound("shell_spring", 2.0, 0.8 + 0.18 * throws)
		return
	_air = 2.0 * lift / MACHINE_FALL
	for enemy: Node3D in near(ball, p("radius"), 40):
		if _up.size() >= int(p("most")):
			break
		if not throwable(enemy, p("most_weight")) or keeps_height(enemy):
			continue
		_up.append(enemy)
		rules.hold(enemy, part_id)
		enemy.call("break_attack")
		enemy.call("knockdown", _air + 0.3, Vector3.UP, lift * weight(enemy))
	var boulder := rules.boulder()
	if boulder != null and boulder.global_position.distance_to(ball) < p("radius"):
		boulder.call("fling", Vector3.UP * lift)
	flash(ball, p("radius"))
	sound("shell_spring", 2.0, 0.8 + 0.18 * throws)


func _physics_process(delta: float) -> void:
	_window = maxf(0.0, _window - delta)
	if _window <= 0.0 and not _jumping:
		_eaten = Vector3.ZERO
	drop_beaten(_up)
	drop_beaten(_spiked)
	rules.keep_hold(_up)
	rules.keep_hold(_spiked)
	_show(delta)
	if not live():
		return
	if _jumping:
		_jumping = false
		throw_up()
	var slamming: bool = ctx.player.kit.slamming
	var wall := rules.item("wrong_way_down")
	if slamming and not _slam_was and wall != null and bool(wall.call("lifted")):
		caught += int(wall.call("drive"))
		sound("dash_whoosh", 0.0, 0.7)
	elif slamming and not _slam_was and not _up.is_empty():
		_spike()
	_slam_was = slamming
	_air -= delta
	_dive -= delta
	if _air <= 0.0 and not _up.is_empty():
		_drop_all()
	_land_spikes()
	if ctx.player.state.grounded and not slamming and _window <= 0.0:
		_rolling += delta
		if _rolling >= p("rest"):
			throws = 0


# What hovers or lives in the ground sets its own height in every step: it goes up with nobody and comes down for nobody.
static func keeps_height(enemy: Node3D) -> bool:
	return enemy.has_method("keeps_height") and bool(enemy.call("keeps_height"))


# Where the ball would come down if it slammed now.
func landing() -> Vector3:
	var ball: Vector3 = ctx.player.ball_position()
	var down := maxf(0.0, ball.y - ground_below(ball)) / SLAM_SPEED
	var at := ball + flat(ctx.player.state.velocity) * down
	at.y = ground_below(Vector3(at.x, ball.y, at.z))
	return at


# Those over the ring come down with the ball, onto the spot where it lands. The others just fall.
func _spike() -> void:
	var spot := landing()
	for enemy: CharacterBody3D in _up:
		if throwable(enemy, p("most_weight")) and not enemy.is_on_floor() and flat(enemy.global_position - spot).length() <= p("catch_radius"):
			var fall := maxf(0.1, (enemy.global_position.y - spot.y) / p("spike_speed"))
			var in_way := flat(spot - enemy.global_position)
			if in_way.length() > STANDS:
				enemy.call("knock", in_way.normalized(), in_way.length() / fall * 0.7 * weight(enemy))
			_spiked.append(enemy)
			_dive = maxf(_dive, fall + DIVE_MORE_S)
			caught += 1
		else:
			rules.let_go(enemy, part_id)
	_up.clear()
	var boulder := rules.boulder()
	if boulder != null and flat(boulder.global_position - spot).length() <= p("catch_radius") and boulder.global_position.y > spot.y + 4.0:
		boulder.call("smash", flat(spot - boulder.global_position) + Vector3.DOWN * p("spike_speed"))
	sound("dash_whoosh", 0.0, 0.7)


func _land_spikes() -> void:
	var landed: Array[Node3D] = []
	var still: Array[Node3D] = []
	drop_beaten(_spiked)
	for enemy: CharacterBody3D in _spiked:
		if enemy.is_on_floor() or _dive <= 0.0:
			landed.append(enemy)
		else:
			# A push always lifts a machine a little, so its fall is told again until it is down.
			enemy.velocity.y = minf(enemy.velocity.y, -p("spike_speed"))
			still.append(enemy)
	_spiked = still
	for enemy in landed:
		_crash(enemy)


func _crash(enemy: Node3D) -> void:
	var at := enemy.global_position
	rules.let_go(enemy, part_id)
	flash(at, p("crash_radius"))
	sound("drop_thud", 0.0, 1.0)
	for other: Node3D in near(at, p("crash_radius"), int(p("crash_most"))):
		if other == enemy or not throwable(other, 99.0):
			continue
		shove(other, flat(other.global_position - at).normalized() + Vector3.UP * 0.3, p("crash_push"))
		hit(other, p("crash_blow") * _link)
	hit(enemy, p("spike_blow") * _link)


func _drop_all() -> void:
	drop_all(_up)
	drop_all(_spiked)


# A ring that closes on the ball for as long as the jump counts, and up there the ring a slam would catch.
func _show(delta: float) -> void:
	_hoop.visible = window_left() > 0.0
	_hoop.scale = Vector3.ONE * (1.2 + 3.0 * _window / p("window"))
	_hoop_mat.albedo_color.a = 0.9
	_spot.visible = not in_air().is_empty()
	if _spot.visible:
		_spot.global_position = landing() + Vector3.UP * 0.15
		_spot.scale = Vector3(p("catch_radius"), 1.0, p("catch_radius"))
	var left := int(p("most_throws")) - throws
	for i in _spring_mats.size():
		_spring_mats[i].albedo_color = Palette.ARC if i < left else Palette.STEEL
	# Pressed flat by the slam, free in less than a tenth of a second, then it shivers out.
	_sprung += delta
	seat(_collar, SPRING_AT)
	_collar.scale.y = 0.4 if window_left() > 0.0 else 1.0 + 0.75 * exp(-_sprung * 7.0) * cos(_sprung * 30.0)
