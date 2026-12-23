extends Node3D

# Three dam hands on their break. While the ball is carried up to them they crank old valve covers upright, each with a
# number painted on it. They never agree, and the third is always too strict. The covers are 3 m across so the numbers
# read from 45 m away. Local -Z is where the ball comes from.

const PlainShapes := preload("res://src/presentation/plain_shapes.gd")

const COVER_M := 1.5
const APART_M := 5.0
const LIES := 1.45
const HEAVES := 5
const TURNS_PER_HEAVE := 0.75
const CRANK_AT := Vector3(1.95, 0.85, -0.1)
# By how much of the way each of them starts and has it upright. The strict one takes the longest to decide.
const SPANS := [Vector2(0.0, 0.82), Vector2(0.06, 0.9), Vector2(0.12, 1.0)]
const STRICT := 2
const TOP := 10
const RATTLE_S := 0.7
const JOY_S := 0.62
const JOY_M := 0.5

const IRON := Color(0.13, 0.15, 0.17)
const RIM := Color(0.3, 0.27, 0.22)
const WOOD := Color(0.42, 0.31, 0.2)
const CREAM := Color(0.97, 0.92, 0.76)
const DUST := Color(0.5, 0.46, 0.39)
const PAINT_M := 0.34
# Brush strokes, each a line of points in a field 1 wide and 1.7 high around the middle.
const STROKES := {
	"0": [[[0.0, 0.85], [-0.42, 0.6], [-0.5, 0.0], [-0.42, -0.6], [0.0, -0.85], [0.42, -0.6], [0.5, 0.0], [0.42, 0.6], [0.0, 0.85]]],
	"1": [[[-0.3, 0.5], [0.08, 0.85], [0.05, -0.85]]],
	"2": [[[-0.46, 0.5], [-0.2, 0.83], [0.25, 0.8], [0.46, 0.45], [0.3, 0.05], [-0.5, -0.8]], [[-0.5, -0.8], [0.52, -0.78]]],
	"3": [[[-0.44, 0.65], [0.0, 0.86], [0.42, 0.6], [0.32, 0.2], [-0.08, 0.05], [0.38, -0.12], [0.47, -0.5], [0.05, -0.86], [-0.48, -0.65]]],
	"4": [[[0.12, 0.86], [-0.52, -0.22], [0.56, -0.2]], [[0.24, 0.3], [0.22, -0.86]]],
	"5": [[[0.46, 0.8], [-0.36, 0.82], [-0.42, 0.12], [0.1, 0.2], [0.47, -0.14], [0.42, -0.6], [0.0, -0.86], [-0.48, -0.66]]],
	"6": [[[0.36, 0.8], [-0.2, 0.5], [-0.48, -0.15], [-0.36, -0.7], [0.05, -0.86], [0.45, -0.55], [0.38, -0.08], [-0.02, 0.06], [-0.44, -0.22]]],
	"7": [[[-0.48, 0.8], [0.5, 0.8], [-0.1, -0.86]]],
	"8": [[[0.02, 0.05], [-0.38, 0.38], [-0.24, 0.8], [0.22, 0.82], [0.38, 0.42], [0.02, 0.05], [-0.46, -0.36], [-0.28, -0.82], [0.26, -0.84], [0.47, -0.38], [0.02, 0.05]]],
	"9": [[[0.42, 0.3], [0.05, -0.06], [-0.4, 0.14], [-0.42, 0.6], [-0.05, 0.86], [0.36, 0.68], [0.44, 0.2], [0.22, -0.86]]],
}


class Hand:
	extends RefCounted
	var body: Node3D
	var animator: AnimationPlayer
	var feet := 0.0
	var tall := 1.0
	var frame: Node3D
	var cover: Node3D
	var wheel: Node3D
	var up := 0.0
	var stood := -1.0
	var clip := ""


var marks: Array[int] = []
# What happened since the last read: [what, where]. "heave" for each pull, "up" when a number stands.
var happened: Array = []

var _hands: Array[Hand] = []
var _t := 0.0


# How they saw it: well from 0 to 1. Two are kind and still one apart, the strict one finds fault with everything.
static func verdict(well: float, seed_number: int) -> Array[int]:
	var kind := 7 + roundi(clampf(well, 0.0, 1.0) * 2.0)
	var other := kind - 1 if posmod(seed_number, 2) == 0 or kind == TOP - 1 else kind + 1
	var strict := 2 + roundi(clampf(well, 0.0, 1.0) * 3.0) + posmod(seed_number, 2)
	return [kind, other, strict]


# bodies: three people with their clips, [Node3D, AnimationPlayer or null].
func setup(bodies: Array, numbers: Array[int]) -> void:
	marks = numbers
	for i in bodies.size():
		var hand := Hand.new()
		hand.body = bodies[i][0]
		hand.animator = bodies[i][1]
		var span := PlainShapes.span(hand.body)
		hand.feet = -span.x * hand.body.scale.y
		hand.tall = (span.y - span.x) * hand.body.scale.y
		hand.frame = _frame()
		hand.frame.position.x = (i - 1) * -APART_M
		add_child(hand.frame)
		hand.cover = hand.frame.get_node("Cover")
		hand.cover.get_child(0).add_child(_painted(str(numbers[i]), CREAM))
		hand.wheel = hand.frame.get_node("Wheel")
		hand.frame.add_child(hand.body)
		_hands.append(hand)
	# The top one lies beside the strict one, face up under its dust. It has been used once.
	var top := _cover(DUST.darkened(0.35), DUST.darkened(0.2))
	top.add_child(_painted(str(TOP), DUST))
	top.scale = Vector3.ONE * 0.55
	top.rotation = Vector3(PI * 0.5 - 0.12, 0.35, 0.0)
	top.position = Vector3(-APART_M - 3.4, 0.16, 0.5)
	add_child(top)
	step(0.0, 0.0)


# way: how much of its way up to them the ball has behind it, 0 to 1. Nothing here runs on its own clock until a number
# stands, so the ball always finds them at the same point of their work.
func step(dt: float, way: float) -> void:
	_t += dt
	for i in _hands.size():
		_step_hand(_hands[i], i, dt, way)


# Whether every number can be read.
func all_up() -> bool:
	return _hands.all(func(hand: Hand) -> bool: return hand.stood >= 0.0)


func _step_hand(hand: Hand, i: int, dt: float, way: float) -> void:
	var span: Vector2 = SPANS[i]
	var work := maxf(hand.up, clampf((way - span.x) / (span.y - span.x), 0.0, 1.0))
	var before := floori(hand.up * HEAVES)
	hand.up = work
	if floori(work * HEAVES) > before:
		happened.append(["up" if work >= 1.0 else "heave", hand.frame.to_global(Vector3.UP)])
	if work >= 1.0:
		hand.stood = maxf(hand.stood, 0.0) + dt
	# In heaves: a strong pull, then the pawl holds while they get their breath.
	var pull := fmod(work * HEAVES, 1.0) if work < 1.0 else 1.0
	var raised := (floorf(minf(work * HEAVES, HEAVES - 0.001)) + smoothstep(0.0, 0.55, pull)) / HEAVES
	var rattle := 0.0
	if hand.stood >= 0.0:
		rattle = -absf(sin(hand.stood * 16.0)) * 0.16 * maxf(0.0, 1.0 - hand.stood / RATTLE_S)
	hand.cover.rotation.x = LIES * (1.0 - raised) - rattle
	var turn := raised * HEAVES * TURNS_PER_HEAVE * TAU
	hand.wheel.rotation.x = turn
	_pose(hand, i, turn)


func _pose(hand: Hand, i: int, turn: float) -> void:
	var at := Vector3(CRANK_AT.x + 0.5, 0.0, CRANK_AT.z)
	var lean := 0.0
	var yaw := PI * 0.5
	var bob := 0.0
	var clip := "idle_loop"
	if hand.stood < 0.0:
		# The whole body goes with the handle.
		lean = sin(turn) * 0.32
		bob = maxf(0.0, cos(turn)) * 0.16 if hand.up > 0.0 else 0.0
	elif i == STRICT:
		# Arms down, looks at the ball, shakes the head: that was nothing special.
		yaw = sin(hand.stood * 9.0) * 0.4 * clampf(2.2 - hand.stood, 0.0, 1.0)
		lean = 0.12
	else:
		yaw = sin(hand.stood * 5.0 + i) * 0.2
		bob = absf(sin(PI * hand.stood / JOY_S + i)) * JOY_M
		clip = "move"
	var turned := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, lean)
	hand.body.transform = Transform3D(turned.scaled_local(hand.body.scale), at + Vector3.UP * (hand.feet + bob))
	if hand.animator != null and clip != hand.clip and hand.animator.has_animation(clip):
		hand.clip = clip
		hand.animator.play(clip, 0.15)


# Two posts with the cover hinged between their feet, and the wheel that winds it up.
static func _frame() -> Node3D:
	var root := Node3D.new()
	for side: float in [-1.0, 1.0]:
		root.add_child(PlainShapes.piece(PlainShapes.box(0.16, 1.1, 0.2), WOOD, Vector3(side * (COVER_M + 0.14), 0.55, 0.0)))
	root.add_child(PlainShapes.piece(PlainShapes.box(COVER_M * 2.0 + 0.5, 0.14, 0.34), WOOD, Vector3(0.0, 0.07, 0.0)))
	var hinge := Node3D.new()
	hinge.name = "Cover"
	hinge.position.y = 0.2
	root.add_child(hinge)
	var cover := _cover(IRON, RIM)
	cover.position.y = COVER_M
	hinge.add_child(cover)
	var wheel := Node3D.new()
	wheel.name = "Wheel"
	wheel.position = CRANK_AT
	root.add_child(wheel)
	wheel.add_child(PlainShapes.piece(PlainShapes.ring(0.27, 0.35), RIM, Vector3.ZERO, Vector3(0.0, 0.0, PI * 0.5)))
	wheel.add_child(PlainShapes.piece(PlainShapes.box(0.05, 0.62, 0.07), RIM, Vector3.ZERO))
	wheel.add_child(PlainShapes.piece(PlainShapes.rod(0.045, 0.34), WOOD, Vector3(0.2, 0.3, 0.0), Vector3(0.0, 0.0, PI * 0.5)))
	return root


static func _cover(face: Color, rim: Color) -> Node3D:
	var root := Node3D.new()
	var flat := Vector3(PI * 0.5, 0.0, 0.0)
	root.add_child(PlainShapes.piece(PlainShapes.rod(COVER_M, 0.12), rim, Vector3.ZERO, flat))
	root.add_child(PlainShapes.piece(PlainShapes.rod(COVER_M - 0.13, 0.17), face, Vector3.ZERO, flat))
	for bolt in 10:
		var out := Vector2.from_angle(TAU * bolt / 10.0) * (COVER_M - 0.065)
		root.add_child(PlainShapes.piece(PlainShapes.rod(0.045, 0.2), rim.lightened(0.15), Vector3(out.x, out.y, 0.0), flat))
	return root


# The number as somebody paints it with a broad brush, on the side the ball comes from.
static func _painted(number: String, colour: Color) -> MeshInstance3D:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_normal(Vector3.FORWARD)
	var size := 1.25 if number.length() == 1 else 0.95
	for place in number.length():
		var middle := (place - (number.length() - 1) * 0.5) * 1.15
		for stroke: Array in STROKES[number[place]]:
			for i in range(1, stroke.size()):
				_dab(tool, _at(stroke[i - 1], middle, size), _at(stroke[i], middle, size), PAINT_M * (0.5 + 0.06 * sin(i * 2.7 + place)))
	var view := PlainShapes.piece(tool.commit(), colour, Vector3(0.0, 0.0, -0.095))
	# A copy: pieces of one colour share their surface.
	var paint := view.material_override.duplicate() as StandardMaterial3D
	paint.metallic = 0.0
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	view.material_override = paint
	return view


# Mirrored, because it is read from the -Z side.
static func _at(point: Array, middle: float, size: float) -> Vector2:
	return Vector2(-(float(point[0]) + middle), float(point[1])) * size


static func _dab(tool: SurfaceTool, from: Vector2, to: Vector2, half: float) -> void:
	var across := (to - from).normalized().orthogonal() * half
	for corner: Vector2 in [from + across, to + across, to - across, from + across, to - across, from - across]:
		tool.add_vertex(Vector3(corner.x, corner.y, 0.0))
	for end: Vector2 in [from, to]:
		for k in 10:
			for corner: Vector2 in [end, end + Vector2.from_angle(TAU * k / 10.0) * half, end + Vector2.from_angle(TAU * (k + 1) / 10.0) * half]:
				tool.add_vertex(Vector3(corner.x, corner.y, 0.0))
