extends Node3D

# A signal arm behind the end of the first machine. It hangs behind it while that machine is the one to hit, and
# swings up to point at the next one as soon as the ball is away. Only seen: nothing here is solid.

const ThrowLook := preload("res://src/world/throw_look.gd")

const PIVOT_Y := 9.4
const LONG := 10.5
const CASE_M := 2.3
const DARK := Color(0.4, 0.4, 0.42)
const HANGS := deg_to_rad(-88.0)
const POINTS := deg_to_rad(4.0)
const SWING_S := 0.22
const BACK_S := 0.9

var points := false

var _share := 0.0
var _arm: Node3D


# `at` is the foot of the post, `toward` the way to the next machine, both in the machine's own space.
func setup(at: Vector3, toward: Vector3, look: ThrowLook) -> void:
	name = "Pointer"
	position = at
	rotation.y = atan2(-toward.z, toward.x)
	var still := ThrowLook.Weld.new()
	still.box(look.post(), Vector3(0.62, PIVOT_Y + 1.0, 0.62), Vector3(0.0, (PIVOT_Y + 1.0) * 0.5, 0.0), Basis.IDENTITY, Color(0.8, 0.8, 0.8))
	# The boarded case it hangs in, open to the back.
	for k in 6:
		still.box(look.beam(), Vector3(CASE_M, 0.96, 0.2), Vector3(0.0, 4.4 + k, 0.25), Basis.IDENTITY, Color(0.8, 0.8, 0.8) * (0.86 + 0.07 * (k % 3)))
	for side: float in [-1.0, 1.0]:
		still.box(look.iron(), Vector3(0.2, 6.0, 0.3), Vector3(side * CASE_M * 0.42, 6.9, 0.27))
	for y: float in [1.0, 3.2, PIVOT_Y + 0.85]:
		still.box(look.iron(), Vector3(0.74, 0.2, 0.74), Vector3(0.0, y, 0.0))
	still.rod(look.iron(), Vector3(0.0, PIVOT_Y, -1.0), Vector3(0.0, PIVOT_Y, 0.5), 0.3, 12)
	still.mount(self, "Post")
	_arm = Node3D.new()
	_arm.name = "Arm"
	_arm.position = Vector3(0.0, PIVOT_Y, -0.6)
	add_child(_arm)
	var weld := ThrowLook.Weld.new()
	# Cream on a dark board, so it stands out from sky and pale rock alike. Its back stays dark: seen from there it hangs.
	# The board has a hand's depth, so from the side it is a thing and not a sheet.
	for layer: Array in [[look.iron(), 0.62, -0.13, DARK, 0.4], [look.cream(), 0.0, 0.1, Color.WHITE, 0.14]]:
		var rim: float = layer[1]
		weld.box(layer[0], Vector3(LONG, 1.2 + rim, layer[4]), Vector3(LONG * 0.5 - 0.9, 0.0, layer[2]), Basis.IDENTITY, layer[3])
		for side: float in [-1.0, 1.0]:
			var slant := Basis(Vector3.BACK, side * PI * 0.25)
			weld.box(layer[0], Vector3(4.0 + rim, 1.2 + rim, layer[4] + 0.02), Vector3(LONG - 1.9, side * -1.05, layer[2]), slant, layer[3])
	weld.box(look.iron(), Vector3(0.9, 1.5, 0.5), Vector3(-1.4, 0.0, 0.0))
	weld.mount(_arm, "Board")
	_pose()


func step(delta: float) -> void:
	var goal := 1.0 if points else 0.0
	if _share == goal:
		return
	_share = move_toward(_share, goal, delta / (SWING_S if points else BACK_S))
	_pose()


# 0 while it hangs, 1 when it points.
func pointing() -> float:
	return _share


func _pose() -> void:
	_arm.rotation.z = lerpf(HANGS, POINTS, sin(_share * PI * 0.5))
