extends Node3D

# The three workers and their pipe, drawn: what they do is in pipe_crew.gd. The plates are far bigger than anybody would
# make them, so that a ball at full speed can read them, and each carries its number a second time in dots.

const AmbientKinds := preload("res://src/core/ambient_kinds.gd")
const PaintedNumber := preload("res://src/presentation/painted_number.gd")
const PipeCrew := preload("res://src/presentation/pipe_crew.gd")
const PipeWedges := preload("res://src/presentation/pipe_wedges.gd")
const PlainShapes := preload("res://src/presentation/plain_shapes.gd")

const PLATE := Vector2(2.1, 2.7)
# How the three plates stand round the opening, from its middle.
const FAN := [Vector3(2.25, 1.55, -0.5), Vector3(0.0, 2.75, -0.45), Vector3(-2.25, 1.55, -0.5)]
const NUMBER_SIZE := 0.86
const NUMBER_UP_M := 0.32
const SIZE := 1.45
const SEAT_APART_M := 1.75
# How much of them is below the top of the pipe when they sit astride it.
const ASTRIDE := 0.34
const STRICT := 2
const PEOPLE := 3
# The plates turn after the ball, but only so far that the pipe does not get in front of them.
const TURN := 0.8
const TURN_DIZZY := 1.3
const TURN_RATE := 8.0
const BEHIND := 2.4
# For somebody who creeps up they do not get off the pipe, and hold small plates over their heads.
const IDLE_SIZE := 0.75
const IDLE_APART_M := 1.6
const BORED := 0
# After a hit they need a moment to see that they hold their plates upside down, one after the other.
const TURNS_UP := Vector2(0.9, 1.25)
const TURNS_UP_APART_S := 0.2

const STEEL := Color(0.4, 0.45, 0.47)
const STEEL_IN := Color(0.07, 0.08, 0.09)
const RIM := Color(0.62, 0.56, 0.42)
const IRON := Color(0.13, 0.15, 0.17)
const CREAM := Color(0.97, 0.92, 0.76)
const DUST := Color(0.5, 0.46, 0.39)
const SLEEVE := Color(0.62, 0.5, 0.33)
const ARM_M := 0.09


class Hand:
	extends RefCounted
	var body: Node3D
	var animator: AnimationPlayer
	var feet := 0.0
	var tall := 1.0
	var plate: Node3D
	var paint: MeshInstance3D
	# The same on the other face: whoever has hit them may stop on either side.
	var back: MeshInstance3D
	var mark := 0
	var arms: Array[MeshInstance3D] = []


var crew := PipeCrew.new()
# What happened since the last read: [what, where].
var happened: Array = []

var _pipe := Node3D.new()
var _drum := Node3D.new()
var _wedges := PipeWedges.new()
var _hands: Array[Hand] = []
var _numbers: Array[ArrayMesh] = []
var _clock := 0.0
var _facing := 0.0


# bodies: three people with their clips, [Node3D, AnimationPlayer or null].
func setup(bodies: Array, row: Dictionary, seed_number: int, floor_at: Callable) -> void:
	crew.setup(row, seed_number, floor_at)
	for number in range(1, PipeCrew.TOP + 1):
		_numbers.append(PaintedNumber.mesh(str(number), number))
	add_child(_pipe)
	_pipe.add_child(_drum)
	_make_pipe()
	add_child(_wedges)
	_wedges.setup(crew.pos, crew.along(), PipeCrew.RADIUS_M, floor_at)
	for i in bodies.size():
		var hand := Hand.new()
		hand.body = bodies[i][0]
		hand.animator = bodies[i][1]
		hand.body.scale = Vector3.ONE * SIZE
		var span := PlainShapes.span(hand.body)
		hand.feet = -span.x * SIZE
		hand.tall = (span.y - span.x) * SIZE
		_pipe.add_child(hand.body)
		if hand.animator != null and hand.animator.has_animation(AmbientKinds.LOOPS.idle):
			hand.animator.play(AmbientKinds.LOOPS.idle)
			hand.animator.seek(i * 0.7)
		hand.plate = _plate(IRON, RIM)
		hand.paint = PaintedNumber.view("1", CREAM)
		hand.paint.scale = Vector3.ONE * NUMBER_SIZE
		hand.paint.position.y = NUMBER_UP_M
		hand.paint.name = "Front"
		hand.plate.add_child(hand.paint)
		hand.back = hand.paint.duplicate()
		hand.back.name = "Back"
		hand.back.transform = Transform3D(Basis(Vector3.UP, PI)) * hand.paint.transform
		hand.plate.add_child(hand.back)
		_pipe.add_child(hand.plate)
		for side in 2:
			var arm := PlainShapes.piece(PlainShapes.rod(ARM_M, 1.0), SLEEVE, Vector3.ZERO)
			_pipe.add_child(arm)
			hand.arms.append(arm)
		_hands.append(hand)
	# The top one lies where nobody has picked it up for years.
	var top := _plate(DUST.darkened(0.35), DUST.darkened(0.2))
	var number := PaintedNumber.view(str(PipeCrew.TOP), DUST)
	number.mesh = _numbers[PipeCrew.TOP - 1]
	number.scale = Vector3.ONE * NUMBER_SIZE
	number.position.y = NUMBER_UP_M
	top.add_child(number)
	add_child(top)
	var beside := crew.pos + crew.road() * (PipeCrew.RADIUS_M + 1.7) - crew.along() * 0.6
	top.position = Vector3(beside.x, float(floor_at.call(beside.x, beside.z)) + 0.2, beside.z)
	top.basis = Basis(Quaternion(Vector3.UP, PlainShapes.normal(floor_at, beside))) * Basis(Vector3.UP, crew.yaw + 0.3) * Basis(Vector3.RIGHT, PI * 0.5 - 0.1)
	_draw(Vector3.ZERO)


func step(dt: float, ball: Vector3, velocity: Vector3, calm := true, other := Vector3.INF) -> void:
	_clock += dt
	crew.step(dt, ball, velocity, calm, other)
	happened.append_array(crew.happened)
	crew.happened.clear()
	_wedges.step(dt, crew.state in [PipeCrew.ROLL, PipeCrew.DIZZY, PipeCrew.HOME])
	_turn_plates(dt, ball)
	_draw(ball)


# Where the plates are and which way they face, for whoever wants to know whether they can be read.
func plates() -> Array:
	return _hands.map(func(hand: Hand) -> Node3D: return hand.plate)


func people() -> Array:
	return _hands.map(func(hand: Hand) -> Node3D: return hand.body)


func wedges() -> Array:
	return _wedges.views()


func _turn_plates(dt: float, ball: Vector3) -> void:
	var to_ball := Basis(Vector3.UP, crew.yaw).inverse() * (ball - crew.pos) - Vector3(0.0, 0.0, crew.end * PipeCrew.HALF_M)
	var straight := 0.0 if crew.end < 0.0 else PI
	var off := angle_difference(straight, atan2(to_ball.x, to_ball.z) + PI)
	var most := TURN_DIZZY if crew.trick == "ram" else PI if crew.trick == "slow" else TURN
	if crew.trick == "ram" and absf(off) > PI * 0.5:
		off = angle_difference(PI, off)
	if absf(off) > BEHIND and crew.trick != "slow":
		off = 0.0
	var to := straight + clampf(off, -most, most)
	_facing = to if crew.out <= 0.0 else lerp_angle(_facing, to, 1.0 - exp(-TURN_RATE * dt))


func _draw(ball: Vector3) -> void:
	_pipe.position = crew.pos + Vector3.UP * PipeCrew.RADIUS_M
	_pipe.basis = Basis(Vector3.UP, crew.yaw)
	_drum.rotation.z = -crew.rolled
	var to_ball := _pipe.basis.inverse() * (ball - _pipe.position)
	var to_guest := _pipe.basis.inverse() * (crew.guest - _pipe.position) if crew.guest.is_finite() else to_ball
	for i in _hands.size():
		_pose(_hands[i], i, to_ball, to_guest)
		_hold(_hands[i], i)


# All in the pipe's own frame: +Z along it, its middle in the middle.
func _pose(hand: Hand, i: int, to_ball: Vector3, to_guest: Vector3) -> void:
	var seat := Vector3(0.0, PipeCrew.RADIUS_M - hand.tall * ASTRIDE, (i - 1) * SEAT_APART_M)
	# Whoever sits nearest to the opening goes first.
	var turn := float(i if crew.end < 0.0 else 2 - i)
	var way := clampf(crew.inside * 1.5 - turn * 0.25, 0.0, 1.0)
	hand.body.visible = way < 1.0 or crew.peek > 0.0
	if not hand.body.visible:
		return
	var at := seat
	var turned := Basis.IDENTITY
	if crew.peek > 0.0:
		at = Vector3((i - 1) * 0.62, -PipeCrew.RADIUS_M * 0.75 + (0.45 if i == 1 else 0.0), crew.end * (PipeCrew.HALF_M - 0.9 + crew.peek * 0.95))
		turned = Basis(Vector3.UP, atan2(to_guest.x - at.x, to_guest.z - at.z))
	elif way > 0.0:
		var lip := Vector3(0.0, PipeCrew.RADIUS_M + 0.9, crew.end * (PipeCrew.HALF_M + 0.5))
		var home := Vector3(0.0, -0.3, crew.end * (PipeCrew.HALF_M - 1.7))
		at = seat.lerp(lip, way / 0.55) if way < 0.55 else lip.lerp(home, (way - 0.55) / 0.45)
		at.y += sin(minf(way / 0.55, 1.0) * PI) * 0.7
		# Head over heels at the end.
		turned = Basis(Vector3.UP, 0.0 if crew.end > 0.0 else PI) * Basis(Vector3.RIGHT, smoothstep(0.3, 1.0, way) * PI * 1.4)
	else:
		var look := to_ball - at
		var level := Vector2(look.x, look.z).length()
		var yaw := atan2(look.x, look.z)
		var up := 0.0
		if crew.trick == "jump" and crew.state == PipeCrew.TELL:
			# After it with their eyes, and flat on their backs as it goes over their heads.
			var low := smoothstep(6.5, 3.5, level)
			up = lerpf(clampf(atan2(look.y, level), 0.0, 1.1), PI * 0.5, low)
			at.y += hand.tall * ASTRIDE * low
		elif crew.state == PipeCrew.TELL and i != BORED:
			yaw += 2.2
		else:
			yaw += sin(_clock * 1.3 + i * 2.0) * 0.15
		turned = Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, -up)
	# Their faces look down their own -Z.
	hand.body.transform = Transform3D((turned * Basis(Vector3.UP, PI)).scaled_local(Vector3.ONE * SIZE), at + turned * Vector3.UP * hand.feet)


# The plate, and the arms that hold it or do something else.
func _hold(hand: Hand, i: int) -> void:
	var outside := crew.inside < 0.5
	var mouth := Vector3(0.0, 0.0, crew.end * PipeCrew.HALF_M)
	var frame := Basis(Vector3.UP, _facing)
	var shown := smoothstep(0.0, 1.0, clampf(crew.out * 1.4 - (0.4 if i == STRICT else i * 0.2), 0.0, 1.0))
	hand.plate.visible = shown > 0.0
	var from := mouth + frame * Vector3((1 - i) * 0.55, -0.2, 0.7)
	var shoulder := hand.body.position + Vector3.UP * hand.tall * 0.35
	if outside:
		from = shoulder
	var side_way := hand.body.basis.x.normalized()
	if hand.plate.visible:
		if hand.mark != crew.marks[i]:
			hand.mark = crew.marks[i]
			hand.paint.mesh = _numbers[hand.mark - 1]
			hand.back.mesh = hand.paint.mesh
		if crew.trick == "slow":
			# Seen along the pipe they would hide each other.
			var over := Vector3.UP * (hand.tall * 1.05 + PLATE.y * IDLE_SIZE * 0.5) + frame.x * (1 - i) * IDLE_APART_M * absf(frame.z.z)
			hand.plate.transform = Transform3D((frame * Basis(Vector3.BACK, (i - 1) * 0.1)).scaled_local(Vector3.ONE * IDLE_SIZE * shown), hand.body.position + over)
			var grip := hand.plate.position - Vector3.UP * PLATE.y * IDLE_SIZE * 0.45
			_reach(hand.arms[0], shoulder, grip)
			if i == BORED:
				grip = shoulder + side_way * (0.75 + sin(_clock * 3.0) * 0.2) + Vector3.UP * 0.45
			_reach(hand.arms[1], shoulder, grip)
			return
		var spot: Vector3 = FAN[i]
		var tilt := sin(_clock * 6.0 + i * 1.9) * 0.05 * (0.0 if i == STRICT else 1.0) + (i - 1) * 0.12
		var sway := Vector3.ZERO
		var upright := 1.0
		if crew.trick == "ram":
			# Too dizzy to know which way is up.
			upright = smoothstep(TURNS_UP.x, TURNS_UP.y, crew.t - i * TURNS_UP_APART_S) if crew.state == PipeCrew.DIZZY else 0.0
			tilt = PI * (1.0 - upright) + sin(_clock * 4.0 + i) * lerpf(0.35, 0.08, upright)
			sway = (1.0 - upright) * Vector3(cos(_clock * 5.0 + i * 2.1), sin(_clock * 5.0 + i * 2.1), 0.0) * 0.4
		var hidden := Vector3(spot.x * 0.15, 0.0, 1.6)
		var at := hidden.lerp(Vector3(spot.x * 0.15, 0.0, -0.6), minf(shown * 2.0, 1.0)).lerp(spot + sway, clampf(shown * 2.0 - 1.0, 0.0, 1.0))
		hand.plate.transform = Transform3D((frame * Basis(Vector3.BACK, tilt)).scaled_local(Vector3.ONE * lerpf(0.4, 1.0, shown)), mouth + frame * at)
		for side in 2:
			_reach(hand.arms[side], from, hand.plate.position + hand.plate.basis * Vector3((side - 0.5) * 1.3, -PLATE.y * 0.42 * (upright * 2.0 - 1.0), 0.12))
		return
	var free := outside and hand.body.visible and crew.inside <= 0.0
	for side in 2:
		var arm := hand.arms[side]
		arm.visible = free and crew.state == PipeCrew.TELL
		if arm.visible:
			_reach(arm, shoulder + side_way * (side - 0.5) * 0.5, shoulder + side_way * (side - 0.5) * 0.7 + Vector3.UP * hand.tall * 0.3)


static func _reach(arm: MeshInstance3D, from: Vector3, to: Vector3) -> void:
	arm.visible = true
	var way := to - from
	var up := way.normalized()
	var side := up.cross(Vector3.BACK if absf(up.z) < 0.9 else Vector3.RIGHT).normalized()
	arm.transform = Transform3D(Basis(side, way, side.cross(up)), (from + to) * 0.5)


func _make_pipe() -> void:
	var along := Vector3(PI * 0.5, 0.0, 0.0)
	var outer := PlainShapes.rod(PipeCrew.RADIUS_M, PipeCrew.HALF_M * 2.0)
	outer.cap_top = false
	outer.cap_bottom = false
	outer.radial_segments = 32
	var shell := PlainShapes.piece(outer, STEEL, Vector3.ZERO, along)
	shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_drum.add_child(shell)
	var inner := PlainShapes.rod(PipeCrew.RADIUS_M - 0.12, PipeCrew.HALF_M * 2.0)
	inner.cap_top = false
	inner.cap_bottom = false
	inner.flip_faces = true
	_drum.add_child(PlainShapes.piece(inner, STEEL_IN, Vector3.ZERO, along))
	for end: float in [-1.0, 1.0]:
		var flange := PlainShapes.ring(PipeCrew.RADIUS_M - 0.13, PipeCrew.RADIUS_M + 0.16)
		flange.rings = 32
		_drum.add_child(PlainShapes.piece(flange, RIM, Vector3(0.0, 0.0, end * PipeCrew.HALF_M), along))
	var band := PlainShapes.rod(PipeCrew.RADIUS_M + 0.03, 0.35)
	band.radial_segments = 32
	band.cap_top = false
	band.cap_bottom = false
	_drum.add_child(PlainShapes.piece(band, RIM, Vector3.ZERO, along))
	# A stripe along it, so that one sees it turn.
	for side in 3:
		var out := Vector3(sin(side * TAU / 3.0 + 0.9), cos(side * TAU / 3.0 + 0.9), 0.0)
		_drum.add_child(PlainShapes.piece(PlainShapes.box(0.28, 0.05, PipeCrew.HALF_M * 1.9), CREAM, out * PipeCrew.RADIUS_M, Vector3(0.0, 0.0, -side * TAU / 3.0 - 0.9)))


static func _plate(face: Color, rim: Color) -> Node3D:
	var root := Node3D.new()
	root.add_child(PlainShapes.piece(PlainShapes.box(PLATE.x, PLATE.y, 0.1), rim, Vector3.ZERO))
	root.add_child(PlainShapes.piece(PlainShapes.box(PLATE.x - 0.22, PLATE.y - 0.22, 0.14), face, Vector3.ZERO))
	return root
