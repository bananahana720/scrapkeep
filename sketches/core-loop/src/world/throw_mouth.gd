extends Node3D

# What makes the first machine of a line ask to be hit: a jaw and two wings that open toward the player, slowly, and
# snap shut, over and over, a round ringed plate where the ball should hit, and one amber lamp on a mast.
# Seen, never felt: nothing here is solid, and all of it hangs over the ball's head or lies in the machine's own face.

const Palette := preload("res://src/core/palette.gd")

const BEAT_S := 2.4
const OPEN_S := 1.5
const SNAP_AT := 1.9
const SNAP_S := 0.2
# From above the bench edge a shut jaw is seen edge on and an open one flat.
const JAW_SHUT := deg_to_rad(18.0)
const JAW_OPEN := deg_to_rad(66.0)
const WING_SHUT := deg_to_rad(20.0)
const WING_OPEN := deg_to_rad(55.0)
const JAW_M := 5.5
const JAW_Y := 7.4
const WING := Vector3(0.4, 4.2, 7.0)
const HEAD_ROOM := 3.2
const LAMP_Y := 15.0
const LAMP_R := 1.3
const LAMP_GLOW := 0.7
# The only round thing on the floor. Radius of each ring, light and dark in turn.
const PLATE_Y := 3.5
const PLATE := [3.2, 2.5, 1.6, 0.8]
const LIGHT := Color(0.88, 0.88, 0.86)
const DARK := Color(0.12, 0.12, 0.13)
# The light parts hang in their own shadow; this much light of their own keeps them light.
const LIGHT_GLOW := 0.22

# How far open, 0 to 1, and how often it has snapped shut.
var open := 0.0
var snaps := 0

var _at_s := 0.0
var _from := 1.0
var _jaw: Node3D
var _wings: Array[Node3D] = []


# `part` is what the machine kicks forward on a hit; the plate rides on it.
func setup(size: Vector3, part: Node3D) -> void:
	name = "Mouth"
	_jaw = _hinge(Vector3(0.0, JAW_Y, 0.0))
	var wide := size.x - 4.0
	_box(_jaw, Vector3(wide, 0.35, JAW_M), Vector3(0.0, 0.0, JAW_M * 0.5), DARK)
	# Light bars on the inside, slanting from both sides down to the plate.
	for k in 3:
		for side in [-1.0, 1.0]:
			var bar := _box(_jaw, Vector3(1.1, 0.12, JAW_M * 1.05), Vector3(side * (2.0 + k * 3.6), -0.24, JAW_M * 0.5), LIGHT)
			bar.rotation.y = side * deg_to_rad(34.0)
	_box(_jaw, Vector3(wide, 0.5, 0.5), Vector3(0.0, -0.05, JAW_M), LIGHT)
	for k in PLATE.size():
		var ring := _drum(part, PLATE[k], 0.1, Vector3(0.0, PLATE_Y, size.z * 0.5 - 0.29 + k * 0.06), LIGHT if k % 2 == 0 else DARK)
		ring.rotation.x = PI * 0.5
	for side in [-1.0, 1.0]:
		var end: float = side * (size.x * 0.5 - 0.4)
		_drum(self, 0.45, HEAD_ROOM + WING.y + 0.4, Vector3(end, (HEAD_ROOM + WING.y + 0.4) * 0.5, 0.0), DARK)
		var wing := _hinge(Vector3(end, HEAD_ROOM + WING.y * 0.5, 0.0))
		wing.set_meta("side", side)
		_box(wing, WING, Vector3(0.0, 0.0, WING.z * 0.5), DARK)
		for edge in [-1.0, 1.0]:
			_box(wing, Vector3(0.6, 0.5, WING.z), Vector3(0.0, edge * (WING.y * 0.5 - 0.25), WING.z * 0.5), LIGHT)
		_wings.append(wing)
	var back := -size.z * 0.5 - 0.9
	_box(self, Vector3(0.8, LAMP_Y, 0.8), Vector3(0.0, LAMP_Y * 0.5, back), DARK)
	var hood := _drum(self, LAMP_R * 1.6, 0.5, Vector3(0.0, LAMP_Y, back + 0.6), DARK)
	hood.rotation.x = PI * 0.5
	var lamp := _drum(self, LAMP_R, 0.4, Vector3(0.0, LAMP_Y, back + 1.0), DARK)
	lamp.name = "Lamp"
	lamp.rotation.x = PI * 0.5
	lamp.material_override = Palette.solid(Palette.AMBER, LAMP_GLOW, false)
	_pose()


func step(delta: float) -> void:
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
	_jaw.rotation.x = -lerpf(JAW_SHUT, JAW_OPEN, open)
	for wing in _wings:
		wing.rotation.y = float(wing.get_meta("side")) * lerpf(WING_SHUT, WING_OPEN, open)


func _hinge(at: Vector3) -> Node3D:
	var node := Node3D.new()
	node.position = at
	add_child(node)
	return node


func _box(parent: Node3D, size: Vector3, at: Vector3, color: Color) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	return _show(parent, mesh, at, color)


func _drum(parent: Node3D, radius: float, length: float, at: Vector3, color: Color) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = length
	return _show(parent, mesh, at, color)


func _show(parent: Node3D, mesh: Mesh, at: Vector3, color: Color) -> MeshInstance3D:
	var view := MeshInstance3D.new()
	view.mesh = mesh
	view.material_override = Palette.solid(color, LIGHT_GLOW if color == LIGHT else 0.0)
	view.position = at
	parent.add_child(view)
	return view
