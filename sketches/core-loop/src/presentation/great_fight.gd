extends Node3D
# The arena of the great ball: its ground, fires and pools, the three parts of the fight (great_bout.gd, great_climb.gd,
# great_rest.gd) and their view and sound. It applies every throw to the player's ball. It knows no health and no run:
# whoever owns it sets `bout.lands`, and hears `began` for the place to start again from.

const PlayerBall := preload("res://src/movement/player_ball.gd")
const GreatBall := preload("res://src/world/great_ball.gd")
const GreatBout := preload("res://src/world/great_bout.gd")
const GreatClimb := preload("res://src/world/great_climb.gd")
const GreatGround := preload("res://src/world/great_ground.gd")
const GreatRest := preload("res://src/world/great_rest.gd")
const GreatStone := preload("res://src/presentation/great_stone.gd")
const GreatPlace := preload("res://src/presentation/great_place.gd")
const GreatShow := preload("res://src/presentation/great_show.gd")
const HeatView := preload("res://src/presentation/heat_view.gd")
const HeatWorks := preload("res://src/world/heat_works.gd")
const ClimbLamps := preload("res://src/presentation/climb_lamps.gd")
const Tuning := preload("res://src/movement/tuning.gd")

# A phase begins, GreatBout.GROOVE to GreatBout.THROWN, by itself or by `begin`. THROWN is the climb.
signal began(phase: int)
# The climb is in its last part.
signal slowed
# The climb is done. Nothing hurts from here on.
signal home
# The updraft has begun its count.
signal daylight
# The updraft has taken the ball through the opening.
signal gone_up

# Half the way between two posts, from middle to middle.
const GATE_HALF := 9.5
const POST_UP := 24.0
const UNDER_M := 3.0
const MATE_LATE_S := 0.15
const MATE_BESIDE_M := 3.0

var phase := GreatBout.GROOVE
var works := HeatWorks.new()
var bout := GreatBout.new()
var climb := GreatClimb.new()
var rest := GreatRest.new()
var place := GreatPlace.new()
var show := GreatShow.new()
var lamps := ClimbLamps.new()
var player
var _ground: GreatGround
var _plan := {}
var _skin: Node3D
var _climb_skin: Node3D
var _posts: Array[StaticBody3D] = []
# Seconds since the updraft threw the second small ball, or below 0.
var _mate_up := -1.0
var _mate_v := Vector3.ZERO


# `ground` is a child of this or stands where this stands. `plan` is what lies beside its heights.
func setup(player_ref, camera, audio, ground: GreatGround, plan: Dictionary) -> void:
	player = player_ref
	_ground = ground
	_plan = plan
	add_child(works)
	var at := global_position
	var land := func(x: float, z: float) -> float: return at.y + _ground.height(x - at.x, z - at.z)
	works.land = land
	works.setup(player, HeatWorks.laid(HeatWorks.rows_of(plan, at), land))
	works.thrown.connect(func(_at: Vector3, _heat: float, v: Vector3) -> void: _throw(v))
	var tuning: Object = player.tuning
	rest.gravity = tuning.call("f", "gravity")
	bout.gravity = rest.gravity
	add_child(show)
	show.setup(player, camera, audio)
	add_child(place)
	place.setup(ground, plan)
	_set_bowl(plan.bout)
	_set_climb(plan.climb, int(plan.climb_turns))
	begin(GreatBout.GROOVE)


# `open` says for each siding of the round below whether the great ball broke its arch open.
func light_climb(open: Array[bool]) -> void:
	lamps.stand(_ground.height, open)
	add_child(lamps)


func _set_bowl(plan: Dictionary) -> void:
	add_child(bout)
	bout.setup(player, plan, _ground.height)
	bout.glow = works.glow
	bout.knocked.connect(func(kind: String, at: Vector3) -> void: show.knock(kind, to_global(at)))
	bout.struck.connect(_throw)
	bout.pushed.connect(func(strength: float, on_beat: bool, steamed: bool, v: Vector3) -> void:
		_throw(v)
		var hit: Vector3 = player.shown_position()
		show.pushed_off(strength, on_beat, steamed, hit.direction_to(to_global(bout.centre())))
		show.tear_band(_skin, _next_band(phase + 1), hit, bout.speed, strength, steamed))
	bout.opened.connect(_open_mouth)
	bout.kindled.connect(func(at: Vector3) -> void: show.burst(to_global(at), HeatView.FIRE))
	bout.thrown.connect(func(at: Vector3) -> void: show.throw_up(to_global(at), bout.body()))
	bout.barred.connect(func(at: Vector3) -> void: show.burst(to_global(at), HeatView.CLAY))
	bout.landed.connect(func(_at: Vector3) -> void:
		show.camera.shake(0.8, 0.8)
		begin(GreatBout.THROWN))
	bout.band_burst.connect(_lose_band)
	bout.body().let_go.connect(_throw)
	_skin = show.dress(bout.body())
	for gate: Array in plan.gates:
		var side := Vector3(gate[1], 0, -gate[0]).normalized() * GATE_HALF
		for s: float in [-1.0, 1.0]:
			_posts.append(_post(Vector3(gate[0], 0, gate[1]) + side * s))


func _set_climb(rows: Array, turns: int) -> void:
	add_child(climb)
	climb.setup(player, rows, turns, _ground.height)
	climb.glow = works.glow
	climb.pushed.connect(_push_up)
	climb.shoved.connect(func(strength: float) -> void: show.ground_on(to_global(climb.centre()), climb.way(), strength))
	climb.knocked.connect(func(kind: String, at: Vector3) -> void: show.knock(kind, to_global(at)))
	climb.slowed.connect(slowed.emit)
	climb.arrived.connect(home.emit)
	climb.rested.connect(func() -> void: rest.begin(climb.centre() + Vector3.DOWN * (GreatBall.RADIUS - GreatBall.FLAT_M)))
	climb.body().let_go.connect(_throw)
	_climb_skin = show.dress(climb.body())
	rest.daylight.connect(func() -> void:
		show.let_day_in(to_global(climb.centre()))
		place.let_day_in()
		daylight.emit())
	rest.drew_breath.connect(func() -> void: show.hear(to_global(climb.centre()), 3.0, 0.5, "steam_whistle_percussion_drop"))
	rest.thrown.connect(func(v: Vector3) -> void:
		_mate_up = 0.0
		_mate_v = Vector3.UP * GreatRest.UP
		_throw(v))
	rest.gone_up.connect(gone_up.emit)


# The start of a phase, for a fight that begins and for one that is tried again. With `turns` 0 the climb is already done.
func begin(which: int, turns := int(_plan.climb_turns)) -> void:
	var fights := which < GreatBout.THROWN
	phase = which
	if fights:
		GreatShow.mend(_skin)
		bout.begin(which)
	_wake(bout, fights)
	_wake(climb, not fights)
	rest.reset()
	_mate_up = -1.0
	show.shut_day_out()
	show.mate.visible = not fights
	climb.reset(turns)
	place.begin(which, bout.shut, 1.0 - float(turns) / int(_plan.climb_turns))
	_bar_way_out(fights)
	began.emit(which)


# Its landing breaks the posts of the way out, the last two.
func _bar_way_out(barred: bool) -> void:
	for post in _posts.slice(-2):
		if not barred and post.visible:
			show.break_up(GreatPlace.POST, "Lump", post.global_transform, post.global_position + Vector3.FORWARD * 2.0, Vector3.BACK)
		post.visible = barred
		post.process_mode = Node.PROCESS_MODE_INHERIT if barred else Node.PROCESS_MODE_DISABLED


# Where the ball starts a phase, and which way it goes: the first time down the whole way in, later from its last stretch.
func start(which: int, again := false) -> Array:
	var line: Array = _plan.lines.climb.pts if which == GreatBout.THROWN else _plan.lines.again.pts if again else _plan.lines.bowl.pts
	var way := Vector3(line[1][0] - line[0][0], 0, line[1][1] - line[0][1]).normalized()
	return [_on_ground(line[0][0], line[0][1]), way]


# Behind the stone where it lies at the end of the climb.
func start_behind(far: float) -> Array:
	var at := climb.centre() - climb.way() * far
	return [_on_ground(at.x, at.z), climb.way()]


func stone_at() -> Vector3:
	return to_global(climb.centre() if phase == GreatBout.THROWN else bout.centre())


# The shadow that runs ahead of the stone, as it is drawn.
func shadow() -> Array[Dictionary]:
	return bout.soon(GreatBall.SHADOW_S, GreatBall.SHADOW_PATCHES)


# From `home` until `gone_up`.
func over() -> bool:
	return climb.state == GreatClimb.HOME and phase == GreatBout.THROWN


func _physics_process(delta: float) -> void:
	var here := to_local(player.ball_position())
	_raise_mate(delta)
	var air := rest.step(delta, here, player.state.velocity)
	if air != Vector3.ZERO:
		player.add_external_accel(air)
	_keep_up(here)


# Whoever is pressed through the ground comes up again on the spot, as fast as they were.
func _keep_up(here: Vector3) -> void:
	if here.y >= _ground.height(here.x, here.z) - UNDER_M:
		return
	var v: Vector3 = player.state.velocity
	var ball: PlayerBall = player
	ball.bring_back(_on_ground(here.x, here.z), Vector3(v.x, 0.0, v.z))


func _process(_delta: float) -> void:
	GreatShow.look(_skin, 4 - phase, bout.hot, false)
	show.shade(shadow())
	GreatShow.look(_climb_skin, 1, false, climb.loose())
	if _mate_up < 0.0:
		show.mate.global_position = to_global(climb.mate)


# The one place the stone, the steam and the updraft throw the ball.
func _throw(v: Vector3) -> void:
	player.end_smash()
	player.set_velocity_now(v, "steam")


# It goes: the ball is taken along at its speed.
func _push_up(left: int, _strength: float, steamed: bool, carry: float) -> void:
	var way := climb.way()
	var speed: Vector3 = player.state.velocity
	_throw(speed + way * maxf(0.0, carry - speed.dot(way)))
	show.pushed_up(way, steamed)
	place.climb(1.0 - float(left) / int(_plan.climb_turns))


func _open_mouth(mouth: int, at: Vector3) -> void:
	var door := place.doors[mouth].global_transform
	place.open(mouth)
	var hit := door * Vector3(0.0, 7.0, 0.0)
	show.break_wall(place.lumps, door, Vector3(hit.x, maxf(hit.y, to_global(at).y), hit.z), -door.basis.z)


# The band that goes at the end of this phase, 1 to 3.
func _next_band(ends: int) -> String:
	return GreatStone.BANDS[GreatStone.BANDS.size() - ends]


func _lose_band(lost: int, _at: Vector3) -> void:
	show.burst_band(_skin, _next_band(lost), bout.speed)
	if lost < GreatBout.THROWN:
		phase = lost
		place.begin(lost, bout.shut, 0.0)
		began.emit(lost)


# The second small ball flies beside the first, a moment later, and is hidden when it is through.
func _raise_mate(delta: float) -> void:
	if _mate_up < 0.0 or not show.mate.visible:
		return
	_mate_up += delta
	if _mate_up < MATE_LATE_S:
		return
	var at := to_local(show.mate.global_position)
	var beside := (climb.mate - climb.centre()).normalized() * MATE_BESIDE_M
	_mate_v += (rest.rise(at - beside, _mate_v) + Vector3.DOWN * rest.gravity) * delta
	show.mate.global_position += _mate_v * delta
	show.mate.visible = not rest.through(at)


func _on_ground(x: float, z: float) -> Vector3:
	return to_global(Vector3(x, _ground.height(x, z) + Tuning.RADIUS + 0.3, z))


static func _wake(which: Node3D, awake: bool) -> void:
	which.visible = awake
	which.process_mode = Node.PROCESS_MODE_INHERIT if awake else Node.PROCESS_MODE_DISABLED


# One of the two posts of a way: a ball goes through between them, the stone does not.
func _post(at: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	var holder := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = 2.2
	shape.height = POST_UP
	holder.shape = shape
	body.add_child(holder)
	var view := MeshInstance3D.new()
	view.mesh = GreatPlace.mesh_of(GreatPlace.POST, "Post")
	view.material_override = GreatStone.FINISH
	body.add_child(view)
	add_child(body)
	body.position = Vector3(at.x, _ground.height(at.x, at.z) + POST_UP / 3.0, at.z)
	return body
