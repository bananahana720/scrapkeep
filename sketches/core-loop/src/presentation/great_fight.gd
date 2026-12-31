extends Node3D
# The arena of the great ball: its ground, fires and pools, the three parts of the fight (great_bout.gd, great_climb.gd,
# great_rest.gd) and their view and sound. It applies every throw to the player's ball. It knows no health and no run:
# whoever owns it sets `bout.lands`, and hears `began` for the place to start again from.

const GreatBall := preload("res://src/world/great_ball.gd")
const GreatBout := preload("res://src/world/great_bout.gd")
const GreatClimb := preload("res://src/world/great_climb.gd")
const GreatGround := preload("res://src/world/great_ground.gd")
const GreatRest := preload("res://src/world/great_rest.gd")
const GreatStone := preload("res://src/presentation/great_stone.gd")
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

const POST := Color(0.62, 0.58, 0.52)
const RING := Color(0.95, 0.66, 0.28)
# Half the way between two posts, from middle to middle.
const GATE_HALF := 9.5
# The walled ways are shut with the same brick as those of the park.
const MOUTH: PackedScene = preload("res://assets/models/world_four/track_brick.glb")
const SILL_M := -1.0
const POST_UP := 24.0
const RING_WIDE := 2.6
const UNDER_M := 3.0
const MATE_LATE_S := 0.15
const MATE_BESIDE_M := 3.0

var phase := GreatBout.GROOVE
var works := HeatWorks.new()
var bout := GreatBout.new()
var climb := GreatClimb.new()
var rest := GreatRest.new()
var show := GreatShow.new()
var lamps := ClimbLamps.new()
var player
var _ground: GreatGround
var _plan := {}
var _skin: Node3D
var _climb_skin: Node3D
var _ring: MeshInstance3D
var _mouths: Array[MeshInstance3D] = []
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
	works.setup(player, HeatWorks.laid(HeatWorks.rows_of(plan, at), land))
	works.thrown.connect(func(_at: Vector3, _heat: float, v: Vector3) -> void: _throw(v))
	var tuning: Object = player.tuning
	rest.gravity = tuning.call("f", "gravity")
	bout.gravity = rest.gravity
	add_child(show)
	show.setup(player, camera, audio)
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
		show.pushed_off(strength, on_beat, steamed, player.shown_position().direction_to(to_global(bout.centre()))))
	bout.opened.connect(_open_mouth)
	bout.kindled.connect(func(at: Vector3) -> void: show.burst(to_global(at), HeatView.FIRE))
	bout.thrown.connect(func(at: Vector3) -> void: show.burst(to_global(at), GreatShow.STEAM))
	bout.barred.connect(func(at: Vector3) -> void: show.burst(to_global(at), HeatView.CLAY))
	bout.landed.connect(func(_at: Vector3) -> void:
		show.camera.shake(0.8, 0.8)
		begin(GreatBout.THROWN))
	bout.band_burst.connect(_lose_band)
	bout.body().let_go.connect(_throw)
	_skin = show.dress(bout.body())
	_ring = MeshInstance3D.new()
	_ring.mesh = _ring_mesh(float(plan.ring))
	_ring.material_override = HeatView.paint(RING, 1.1)
	add_child(_ring)
	for mouth: Array in plan.mouths:
		_mouths.append(_mouth_view(mouth))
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
		bout.begin(which)
	_wake(bout, fights)
	_wake(climb, not fights)
	rest.reset()
	_mate_up = -1.0
	show.shut_day_out()
	show.mate.visible = not fights
	climb.reset(turns)
	_ring.visible = which == GreatBout.GROOVE
	for i in _mouths.size():
		_mouths[i].visible = fights and bout.shut[i]
	_bar_way_out(fights)
	began.emit(which)


# Its landing breaks the posts of the way out, the last two.
func _bar_way_out(barred: bool) -> void:
	for post in _posts.slice(-2):
		if not barred and post.visible:
			show.shards(post.global_position, 8, POST, Vector3(3.0, 2.2, 2.4))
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
	player.reset_to(_on_ground(here.x, here.z), Vector3(v.x, 0.0, v.z))


func _process(_delta: float) -> void:
	GreatShow.look(_skin, 4 - phase, bout.hot, false)
	GreatShow.look(_climb_skin, 1, false, climb.loose())
	if _mate_up < 0.0:
		show.mate.global_position = to_global(climb.mate)


# The one place the stone, the steam and the updraft throw the ball.
func _throw(v: Vector3) -> void:
	player.end_smash()
	player.set_velocity_now(v, "steam")


# It goes: the ball is taken along at its speed.
func _push_up(_left: int, _strength: float, steamed: bool, carry: float) -> void:
	var way := climb.way()
	var speed: Vector3 = player.state.velocity
	_throw(speed + way * maxf(0.0, carry - speed.dot(way)))
	show.pushed_up(way, steamed)


func _open_mouth(mouth: int, at: Vector3) -> void:
	_mouths[mouth].visible = false
	show.burst(to_global(at), HeatView.CLAY)
	show.shards(to_global(at) + Vector3.UP * 8.0, 14, HeatView.CLAY, Vector3(2.4, 1.6, 1.2))


func _lose_band(lost: int, at: Vector3) -> void:
	show.shards(to_global(at) + Vector3.UP * 12.0, 10, GreatShow.BRONZE, Vector3(3.4, 0.4, 1.4))
	show.burst(to_global(at), RING)
	if lost < GreatBout.THROWN:
		phase = lost
		_ring.visible = false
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
	var mesh := CylinderMesh.new()
	mesh.top_radius = 1.8
	mesh.bottom_radius = 2.2
	mesh.height = POST_UP
	view.mesh = mesh
	view.material_override = HeatView.paint(POST, 0.12)
	body.add_child(view)
	add_child(body)
	body.position = Vector3(at.x, _ground.height(at.x, at.z) + POST_UP / 3.0, at.z)
	return body


# Glazed brick, laid flush in its arch and looking at the middle of the bowl.
func _mouth_view(mouth: Array) -> MeshInstance3D:
	var gate: Node = MOUTH.instantiate()
	var door: MeshInstance3D = gate.get_node("Brick")
	door.owner = null
	gate.remove_child(door)
	gate.free()
	door.material_override = GreatStone.FINISH
	add_child(door)
	var at := Vector3(mouth[0], _ground.height(mouth[0], mouth[1]) + SILL_M, mouth[1]) * Vector3(1.05, 1.0, 1.05)
	door.look_at_from_position(to_global(at), to_global(Vector3(0, at.y, 0)), Vector3.UP, true)
	return door


# The worn ring on the floor, so the stone beside it says how far it is off.
func _ring_mesh(ring: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in 181:
		var out := Vector3(sin(TAU * i / 180.0), 0.0, cos(TAU * i / 180.0))
		for r: float in [ring - RING_WIDE, ring + RING_WIDE]:
			var at := out * r
			st.set_normal(Vector3.UP)
			st.add_vertex(at + Vector3.UP * (_ground.height(at.x, at.z) + 0.25))
	return st.commit()
