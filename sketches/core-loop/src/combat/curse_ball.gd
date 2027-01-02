extends Node3D

# What a curse costs, and how it is lifted. A dark ball rolls exactly where the player rolled, LAG_S later,
# and waits while the player stands. It hurts only who rolls into its front; it never catches anybody up from behind.
# Who lets the front pass and hits its back at speed breaks it, and one curse with it. What it looks and sounds like is
# in curse_ball_look.gd; here are only its marks.

const DamageDoor := preload("res://src/combat/damage_door.gd")
const Palette := preload("res://src/core/palette.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const RunState := preload("res://src/core/run_state.gd")
const SiltBoil := preload("res://src/combat/silt_boil.gd")
const Tuning := preload("res://src/movement/tuning.gd")

signal bit(at: Vector3)
signal broke(at: Vector3)

const SOURCE := "curse_ball"
const LAG_S := 4.0
# Its way is marked on the ground so long before the two would meet, and it does nothing before the player could see that
# for so long. Who rolls at it eats up the marks as well, so they then reach further: so many times as far at most, as
# its line is no longer. Who comes at it faster than 1.7 times its own speed has less time, and has chosen that.
const WARN_S := 1.4
const FURTHER := 2.7
# The marks grow to another length so many seconds in a second.
const STRETCH := 5.0
const MARKS := 18
const STEP_S := 1.0 / 30.0
# After a bite, or once it broke, it is gone for so long.
const REST_S := 8.0
const DAMAGE := 12.0
# Its teeth reach so far, and its back is caught from further off: two balls that cross at 15 m/s leave a
# quarter of a second between its teeth and its being gone. At 25 m/s it is 0.16 s.
const REACH := Tuning.RADIUS * 2.0 + 0.3
const CATCH := Tuning.RADIUS * 2.0 + 1.6
# Nearer than this, middle to middle, the two stand in each other, as in a loop that takes LAG_S: neither of them can
# hurt the other, so it goes, within GONE_S. Once it is further off than CATCH it grows again, with all of its warning.
const INSIDE := Tuning.RADIUS * 2.0
const GONE_S := 0.12
# It moves while the player moves. Who rolls slower than this slows it down as much, and who stands stops it, so that it
# does not roll up to a ball that waits.
const STILL := 1.5
# A ball that lost its wall or its floor for less than this still counts as on it.
const LIFTS_S := 0.3
# So much of its line behind it is kept as well: there it finds a place to wait.
const KEPT_S := 4.0
# Slower than this it sleeps, and so does the ball: nobody who stands is hurt, and nobody breaks it from a stand.
const ROLLS := 6.0
# Who meets it this far round from straight ahead of it meets its front, as a cosine.
const FRONT := 0.5
# Nobody is bitten who does not roll at it so fast.
const MEETS_AT := 3.0
# How fast the two have to close for its back to break.
const BREAKS_AT := 9.0
const BURST_M := 9.0
const BURST_DAMAGE := 40.0
const BURST_TOSS := 12.0

var deal: Callable
var burst: Callable
var _ctx: Object
var _way := PackedVector3Array()
# What was up at each of these places: away from the floor, the wall or the tube it was rolled on.
var _ups := PackedVector3Array()
# 1 where it was rolled on ground that carries a ball: not in flight, and not on a wall.
var _firm := PackedByteArray()
var _before := Vector3.INF
var _pace := 1.0
var _away := Vector3.UP
var _off_s := 0.0
var _into := 0.0
var _age := 0.0
var _rest := 0.0
var _shown := false
var _inside := false
var _reach_s := WARN_S
var _turned := Basis.IDENTITY
var _marks := MultiMeshInstance3D.new()


func setup(ctx: Object) -> void:
	_ctx = ctx
	name = "CurseBall"
	top_level = true
	_build()
	_show(false)
	var player: PlayerBall = _ctx.get("player")
	var _wired := player.body().teleporting.connect(reset)


# A new park, or the ball was set down elsewhere: its line begins there.
func reset() -> void:
	_way.clear()
	_ups.clear()
	_firm.clear()
	_before = Vector3.INF
	_pace = 1.0
	_away = Vector3.UP
	_off_s = 0.0
	_into = 0.0
	_age = 0.0
	_inside = false
	_reach_s = WARN_S
	_show(false)


func new_run() -> void:
	reset()
	_rest = 0.0


func live() -> bool:
	return _shown and _age >= WARN_S


func shown() -> bool:
	return _shown and not (_inside and _age <= 0.0)


# It is after the player: not once the run is over or while something else has the screen.
func hunts() -> bool:
	var flow: Object = _ctx.get("flow")
	return _player_lives() and flow.call(&"in_play") == true


# The player stands, or nearly.
func waits() -> bool:
	return _pace <= 0.5


# Fast enough to bite.
func rolls() -> bool:
	return not waits() and not _inside and _way_at(LAG_S).length() >= ROLLS


# Where it is drawn, between two ticks as well: turned the way it rolls, its head away from what it rolls on, and as
# large as it has grown. `back` is how many seconds further back on its line.
func stands(back := 0.0) -> Transform3D:
	var ago := LAG_S + back + _pace * (1.0 - Engine.get_physics_interpolation_fraction()) / Engine.physics_ticks_per_second
	var way := _way_at(ago)
	if way.length() > 0.5:
		_turned = _along(way, up(ago))
	return Transform3D(_turned.scaled(Vector3.ONE * _grown()), where(ago))


func step(delta: float) -> void:
	var run: RunState = _ctx.get("run")
	var player: PlayerBall = _ctx.get("player")
	var ball := player.ball_position()
	if run == null or not run.cursed() or _ctx.get("calm") == true or SiltBoil.exempt(_ctx.get("flow"), ball):
		reset()
		return
	_rest = maxf(0.0, _rest - delta)
	if _rest > 0.0:
		return
	_off_s = 0.0 if player.state.grounded else _off_s + delta
	if player.state.grounded:
		_away = player.state.contact_normal
	elif _off_s >= LIFTS_S:
		_away = Vector3.UP
	_record(ball, _away, player.state.grounded and _away.y > 0.5, delta)
	if _way.size() < roundi(LAG_S / STEP_S):
		return
	_age = maxf(0.0, minf(_age, WARN_S) - WARN_S / GONE_S * delta) if _inside else _age + delta
	_show(true)
	_marks.visible = shown()
	var at := where(LAG_S)
	var way := _way_at(LAG_S)
	_reach_s = move_toward(_reach_s, warns_ahead(way, player.state.velocity), STRETCH * delta)
	_place()
	# First whether they meet: two that roll at each other come this near within one tick.
	if live() and not _inside:
		_meet(at, way, ball, player.state.velocity)
	# Once in it, it goes all the way, however fast the two are through each other.
	_inside = _shown and (at.distance_to(ball) < (CATCH if _inside else INSIDE) or (_inside and _age > 0.0))


# How many seconds further back on its line (or further on, below zero) it finds the nearest place to wait: on ground, and
# `space` metres from the ball. The ball was there itself, so there is room. Without one it takes the furthest.
func rests_back(ball: Vector3, space: float) -> float:
	var here := roundi(_way.size() - 1 - (LAG_S - _into) / STEP_S)
	var best := here
	var furthest := -1.0
	for k in _way.size():
		for i: int in [here - k, here + k]:
			if i < 0 or i >= _way.size() or _firm[i] == 0:
				continue
			var off := _way[i].distance_to(ball)
			if off >= space:
				return (here - i) * STEP_S
			if off > furthest:
				furthest = off
				best = i
	return (here - best) * STEP_S


# Where the ball was so many seconds ago.
func where(ago: float) -> Vector3:
	return _along_line(_way, ago)


func up(ago: float) -> Vector3:
	var away := _along_line(_ups, ago)
	return away.normalized() if away.length() > 0.1 else Vector3.UP


func _along_line(line: PackedVector3Array, ago: float) -> Vector3:
	var from_end := (ago - _into) / STEP_S
	var i := clampf(line.size() - 1 - from_end, 0.0, line.size() - 1)
	var low := floori(i)
	return line[low].lerp(line[mini(low + 1, line.size() - 1)], i - low)


# How many seconds of its own way are marked, so that the two meet no sooner than WARN_S after the first mark (FURTHER).
static func warns_ahead(way: Vector3, ball_way: Vector3) -> float:
	var comes := maxf(0.0, -ball_way.dot(way.normalized()))
	return WARN_S * clampf(1.0 + comes / maxf(way.length(), 0.1), 1.0, FURTHER)


# What happens as the two touch: "bite", "break" or nothing. `to_ball` points from it to the ball.
static func meeting(to_ball: Vector3, way: Vector3, ball_way: Vector3) -> String:
	if way.length() < ROLLS or ball_way.length() < ROLLS:
		return ""
	var aside := to_ball.normalized()
	var closes := -ball_way.dot(aside)
	var front := way.normalized().dot(aside)
	if to_ball.length() > (CATCH if front <= 0.0 else REACH):
		return ""
	if front > FRONT:
		return "bite" if closes >= MEETS_AT else ""
	# Whoever only grazes past its teeth, coming the other way, has not been behind it.
	if front > 0.0 and way.normalized().dot(ball_way.normalized()) < -FRONT:
		return ""
	return "break" if closes + way.dot(aside) >= BREAKS_AT else ""


func _record(ball: Vector3, away: Vector3, firm: bool, delta: float) -> void:
	_pace = clampf(ball.distance_to(_before) / (STILL * delta), 0.0, 1.0) if _before.is_finite() else 1.0
	_before = ball
	_into += delta * _pace
	while _into >= STEP_S:
		_into -= STEP_S
		var _full := _way.push_back(ball)
		_full = _ups.push_back(away)
		_full = _firm.push_back(1 if firm else 0)
	while _way.size() > ceili((LAG_S + KEPT_S) / STEP_S) + 3:
		_way.remove_at(0)
		_ups.remove_at(0)
		_firm.remove_at(0)


func _meet(at: Vector3, way: Vector3, ball: Vector3, ball_way: Vector3) -> void:
	match meeting(ball - at, way, ball_way):
		"bite":
			# It is still there as the blow lands: a last one shows who dealt it.
			deal.call(DAMAGE, at)
			bit.emit(at)
			if _player_lives():
				_go()
		"break":
			_go()
			var run: RunState = _ctx.get("run")
			if run.lift_curse():
				burst.call(at)
				broke.emit(at)


func _player_lives() -> bool:
	var run: RunState = _ctx.get("run")
	return run.alive()


func _go() -> void:
	reset()
	_rest = REST_S


func _show(on: bool) -> void:
	_shown = on
	_marks.visible = on


func _way_at(ago: float) -> Vector3:
	return (where(ago - 0.1) - where(ago)) / 0.1


func _grown() -> float:
	return clampf(_age / WARN_S, 0.05, 1.0)


func _place() -> void:
	var grown := _grown()
	for i in MARKS:
		var ago := LAG_S - _reach_s * (i + 1.0) / MARKS
		var spot := where(ago)
		var on := where(ago - 0.1) - spot
		# It rolls there so slowly that it does nothing.
		var size := 0.0 if on.length() < ROLLS * 0.1 else grown * 1.3 * (1.0 - 0.4 * i / MARKS)
		var lies := Basis.IDENTITY.scaled(Vector3.ONE * 0.001) if size == 0.0 else _along(on, up(ago)).scaled_local(Vector3.ONE * size)
		_marks.multimesh.set_instance_transform(i, Transform3D(lies, spot - up(ago) * (Tuning.RADIUS - 0.12)))


static func _along(way: Vector3, away: Vector3) -> Basis:
	return Basis.looking_at(way, away if absf(way.normalized().dot(away)) < 0.98 else way.cross(Vector3(0.3, 0.1, 0.9)))


func _build() -> void:
	# danger: the way the dark ball comes, for who rolls into its front.
	var hot := Palette.solid(Palette.HAZARD, 0.12, false)
	var marks := MultiMesh.new()
	marks.transform_format = MultiMesh.TRANSFORM_3D
	marks.mesh = _teeth(hot, Palette.solid(Palette.CHARCOAL, 0.0, false))
	marks.instance_count = MARKS
	_marks.multimesh = marks
	_marks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_marks.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_marks.custom_aabb = AABB(Vector3.ONE * -4000.0, Vector3.ONE * 8000.0)
	add_child(_marks)


# Two teeth side by side that lie on the ground and point the way it comes, as far apart as the ball is wide. No arrow:
# arrows on the ground show the way out of an attack.
static func _teeth(hot: Material, edge: Material) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	for row: Array in [[edge, 0.13, 0.0], [hot, 0.0, 0.03]]:
		var wider: float = row[1]
		var height: float = row[2]
		var stuff: Material = row[0]
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		tool.set_normal(Vector3.UP)
		for side: float in [-1.0, 1.0]:
			var tip := Vector3(side * 0.34, height, -1.15 - wider * 2.6)
			var outer := Vector3(side * (0.95 + wider), height, 0.6 + wider)
			var inner := Vector3(side * (0.5 - wider), height, 0.55 + wider)
			var bent := Vector3(side * (0.78 + wider), height, -0.25)
			var face := [tip, bent, inner, inner, bent, outer]
			if side < 0.0:
				face.reverse()
			for at: Vector3 in face:
				tool.add_vertex(at)
		mesh = tool.commit(mesh)
		mesh.surface_set_material(mesh.get_surface_count() - 1, stuff)
	return mesh
