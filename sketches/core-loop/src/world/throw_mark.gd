extends Node3D

# What says "hit here" on a throwing machine: a round ringed plate in its face and a lamp on a mast behind it.
# In one line only the lamp of the machine to hit now burns, and its plate swells and shrinks with it.
# Seen, never felt: nothing here is solid.

const Palette := preload("res://src/core/palette.gd")

const BEAT_S := 0.8
const SWELL := 0.16
const LAMP_R := 1.3
const LAMP_GLOW := 0.7
const HIGH := 15.0
# The only round thing on the floor. Radius of each ring, light and dark in turn.
const PLATE_Y := 3.5
const PLATE := [3.2, 2.5, 1.6, 0.8]
const LIGHT := Color(0.88, 0.88, 0.86)
const DARK := Color(0.12, 0.12, 0.13)
# The light parts hang in their own shadow; this much light of their own keeps them light.
const LIGHT_GLOW := 0.22

var lit := false

var _at_s := 0.0
var _plate: Node3D
var _lamp: MeshInstance3D
var _on: Material
var _off: Material


# `part` is what the machine kicks forward on a hit; the plate rides on it, `off` metres along the machine and
# `face_z` in front of its middle. `back_z` is where the mast stands.
func setup(part: Node3D, off: float, face_z: float, back_z: float, high := HIGH) -> void:
	name = "Mark"
	_plate = Node3D.new()
	_plate.name = "Plate"
	_plate.position = Vector3(off, PLATE_Y, face_z)
	part.add_child(_plate)
	for k in PLATE.size():
		var ring := _disc(_plate, PLATE[k], 0.1, Vector3(0.0, 0.0, k * 0.06), LIGHT if k % 2 == 0 else DARK)
		ring.material_override = Palette.solid(LIGHT, LIGHT_GLOW) if k % 2 == 0 else Palette.solid(DARK)
	var mast := MeshInstance3D.new()
	mast.mesh = BoxMesh.new()
	mast.mesh.size = Vector3(0.8, high, 0.8)
	mast.material_override = Palette.solid(DARK)
	mast.position = Vector3(off, high * 0.5, back_z)
	add_child(mast)
	_disc(self, LAMP_R * 1.6, 0.5, Vector3(off, high, back_z + 0.6), DARK)
	_lamp = _disc(self, LAMP_R, 0.4, Vector3(off, high, back_z + 1.0), DARK)
	_lamp.name = "Lamp"
	_on = Palette.solid(Palette.AMBER, LAMP_GLOW, false)
	_off = Palette.solid(DARK.lightened(0.12))
	light(false)


func light(on: bool) -> void:
	if on and not lit:
		_at_s = 0.0
	lit = on
	_lamp.material_override = _on if on else _off


func step(delta: float) -> void:
	_at_s = fmod(_at_s + delta, BEAT_S)
	var big := 1.0 + (SWELL * (0.5 - 0.5 * cos(TAU * _at_s / BEAT_S)) if lit else 0.0)
	_plate.scale = Vector3(big, big, 1.0)


func _disc(parent: Node3D, radius: float, length: float, at: Vector3, color: Color) -> MeshInstance3D:
	var view := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = length
	view.mesh = mesh
	view.rotation.x = PI * 0.5
	view.material_override = Palette.solid(color)
	view.position = at
	parent.add_child(view)
	return view
