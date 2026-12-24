extends Node3D

# What makes the first machine of a line ask to be hit: a jaw and two wings that open toward the player, slowly, and
# snap shut, over and over, around the round plate where the ball should hit (throw_mark.gd).
# Seen, never felt: nothing here is solid, and all of it hangs over the ball's head or lies in the machine's own face.

const ThrowLook := preload("res://src/world/throw_look.gd")

const BEAT_S := 2.4
const OPEN_S := 1.5
const SNAP_AT := 1.9
const SNAP_S := 0.2
# From above the bench edge a shut jaw is seen edge on and an open one flat.
const JAW_SHUT := deg_to_rad(18.0)
const JAW_OPEN := deg_to_rad(66.0)
const WING_SHUT := deg_to_rad(20.0)
const WING_OPEN := deg_to_rad(55.0)
# While another machine is to be hit, the wings lie flat along this one and the jaw stays down, out of the ball's picture.
const WING_AWAY := deg_to_rad(-88.0)
const JAW_AWAY := deg_to_rad(4.0)
const AWAY_S := 0.25
const JAW_M := 5.5
const JAW_Y := 7.4
const WING := Vector3(0.4, 4.2, 7.0)
const HEAD_ROOM := 3.2
const TONE := Color(0.7, 0.7, 0.7)

# How far open, 0 to 1, and how often it has snapped shut.
var open := 0.0
var snaps := 0
var asks := true

var _at_s := 0.0
var _from := 1.0
var _away := 0.0
var _jaw: Node3D
var _wings: Array[Node3D] = []


func setup(size: Vector3, look: ThrowLook) -> void:
	name = "Mouth"
	var beam := look.beam()
	var iron := look.iron()
	var cream := look.cream()
	_jaw = _hinge(Vector3(0.0, JAW_Y, 0.0))
	var wide := size.x - 4.0
	var flap := ThrowLook.Weld.new()
	# Boards side by side, held by iron on the back.
	for k in 6:
		flap.box(beam, Vector3(wide, 0.3, JAW_M / 6.0 - 0.05), Vector3(0.0, 0.0, JAW_M * (k + 0.5) / 6.0), Basis.IDENTITY, TONE * (0.86 + 0.09 * (k % 3)))
	for k in 5:
		flap.box(iron, Vector3(0.36, 0.16, JAW_M), Vector3((k - 2) * wide * 0.23, 0.2, JAW_M * 0.5))
	# Light bars on iron ones on the inside, slanting from both sides down to the plate.
	for k in 3:
		for side: float in [-1.0, 1.0]:
			var slant := Basis(Vector3.UP, side * deg_to_rad(34.0))
			flap.box(iron, Vector3(1.5, 0.12, JAW_M * 1.1), Vector3(side * (2.0 + k * 3.6), -0.17, JAW_M * 0.5), slant)
			flap.box(cream, Vector3(1.0, 0.12, JAW_M * 1.03), Vector3(side * (2.0 + k * 3.6), -0.22, JAW_M * 0.5), slant)
	flap.box(cream, Vector3(wide, 0.5, 0.5), Vector3(0.0, -0.05, JAW_M))
	flap.mount(_jaw, "Flap")
	var still := ThrowLook.Weld.new()
	still.rod(iron, Vector3(-size.x * 0.5, JAW_Y, 0.0), Vector3(size.x * 0.5, JAW_Y, 0.0), 0.2, 10)
	for side: float in [-1.0, 1.0]:
		var end: float = side * (size.x * 0.5 - 0.4)
		var tall := HEAD_ROOM + WING.y + 0.8
		still.box(look.post(), Vector3(0.7, tall, 0.7), Vector3(end, tall * 0.5, 0.0), Basis.IDENTITY, TONE)
		for y: float in [HEAD_ROOM + 0.5, HEAD_ROOM + WING.y - 0.5]:
			still.box(iron, Vector3(0.84, 0.3, 0.84), Vector3(end, y, 0.0))
		var wing := _hinge(Vector3(end, HEAD_ROOM + WING.y * 0.5, 0.0))
		wing.set_meta("side", side)
		var leaf := ThrowLook.Weld.new()
		for k in 5:
			leaf.box(beam, Vector3(WING.x * 0.7, WING.y / 5.0 - 0.04, WING.z), Vector3(0.0, WING.y * ((k + 0.5) / 5.0 - 0.5), WING.z * 0.5), Basis.IDENTITY, TONE * (0.86 + 0.09 * (k % 3)))
		for z: float in [0.8, WING.z * 0.55]:
			leaf.box(iron, Vector3(WING.x, WING.y - 0.6, 0.3), Vector3(0.0, 0.0, z))
		for edge: float in [-1.0, 1.0]:
			leaf.box(cream, Vector3(0.6, 0.5, WING.z), Vector3(0.0, edge * (WING.y * 0.5 - 0.25), WING.z * 0.5))
		leaf.mount(wing, "Leaf")
		_wings.append(wing)
	still.mount(self, "Posts")
	_pose()


func step(delta: float) -> void:
	_away = move_toward(_away, 0.0 if asks else 1.0, delta / AWAY_S)
	_at_s += delta
	if _at_s >= BEAT_S:
		_at_s -= BEAT_S
	if _at_s < SNAP_AT:
		open = smoothstep(0.0, OPEN_S, _at_s)
		_from = open
	else:
		var gone := clampf((_at_s - SNAP_AT) / SNAP_S, 0.0, 1.0)
		if gone >= 1.0 and open > 0.0:
			snaps += 1
		open = _from * (1.0 - gone * gone)
	_pose()


# The ball is in: shut now, from wherever the jaw stands, and begin the beat again.
func bite() -> void:
	_from = open
	_at_s = SNAP_AT


func _pose() -> void:
	_jaw.rotation.x = -lerpf(lerpf(JAW_SHUT, JAW_OPEN, open), JAW_AWAY, _away)
	for wing in _wings:
		wing.rotation.y = float(wing.get_meta("side")) * lerpf(lerpf(WING_SHUT, WING_OPEN, open), WING_AWAY, _away)


func _hinge(at: Vector3) -> Node3D:
	var node := Node3D.new()
	node.position = at
	add_child(node)
	return node
