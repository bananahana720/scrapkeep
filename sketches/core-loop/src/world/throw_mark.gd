extends Node3D

# What says "hit here" on a throwing machine: a round ringed plate in its face and a lamp on a mast behind it.
# In one line only the lamp of the machine to hit now burns, and its plate swells and shrinks with it.
# Seen, never felt: nothing here is solid.

const ThrowLook := preload("res://src/world/throw_look.gd")

const BEAT_S := 0.8
const SWELL := 0.16
const LAMP_R := 1.3
const LAMP_GLOW := 0.7
const HIGH := 15.0
# The only round thing on the floor. Radius of each ring, light and dark in turn.
const PLATE_Y := 3.5
const PLATE := [3.2, 2.5, 1.6, 0.8]
const DARK := Color(0.3, 0.3, 0.32)

var lit := false

var _at_s := 0.0
var _plate: Node3D
var _lamp: MeshInstance3D
var _on: Material
var _off: Material


# `host` is what the plate rides on, `off` metres along the machine and `face_z` in front of its middle. `back_z` is
# where the mast stands.
func setup(host: Node3D, look: ThrowLook, off: float, face_z: float, back_z: float, high := HIGH) -> void:
	name = "Mark"
	_plate = Node3D.new()
	_plate.name = "Plate"
	_plate.position = Vector3(off, PLATE_Y, face_z)
	host.add_child(_plate)
	var iron := look.iron()
	var cream := look.cream()
	var target := ThrowLook.Weld.new()
	for k in PLATE.size():
		var z := k * 0.06
		target.rod(cream if k % 2 == 0 else iron, Vector3(0.0, 0.0, z - 0.05), Vector3(0.0, 0.0, z + 0.05), PLATE[k], 40, Color.WHITE if k % 2 == 0 else DARK)
	target.mount(_plate, "Target")
	var mast := ThrowLook.Weld.new()
	var foot := Vector3(off, 0.0, back_z)
	mast.box(look.post(), Vector3(0.78, high, 0.78), foot + Vector3.UP * high * 0.5, Basis.IDENTITY, Color(0.8, 0.8, 0.8))
	for y in range(3, int(high), 4):
		mast.box(iron, Vector3(0.9, 0.24, 0.9), foot + Vector3.UP * y)
	# The lamp's iron case with its hood.
	var case := foot + Vector3(0.0, high, 0.35)
	mast.rod(iron, case, case + Vector3.BACK * 0.5, LAMP_R * 1.45, 28, DARK)
	mast.hoop(iron, case + Vector3.BACK * 0.9, Vector3.BACK, Vector3.UP, LAMP_R * 1.3, LAMP_R * 1.5, 0.9, 28)
	mast.mount(self, "Mast")
	_lamp = MeshInstance3D.new()
	_lamp.name = "Lamp"
	var glass := CylinderMesh.new()
	glass.top_radius = LAMP_R
	glass.bottom_radius = LAMP_R
	glass.height = 0.4
	_lamp.mesh = glass
	_lamp.rotation.x = PI * 0.5
	_lamp.position = case + Vector3.BACK * 0.65
	add_child(_lamp)
	_on = look.lamp_lit(LAMP_GLOW)
	_off = look.lamp_dark()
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
