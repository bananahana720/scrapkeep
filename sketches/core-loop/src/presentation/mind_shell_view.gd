extends Node
# The wall of the Mind's room is drawn from the inside only, so a lens behind it looks through. The shell round it is
# drawn from the outside only, and would shut that view again. It is gone while it stands between the lens and the ball.

# How far the lens must be past the wall, and how high over its top the line to the ball must pass to be clear of it.
# The first figure lets the shell go, the second brings it back.
const PAST_M := Vector2(-0.4, -0.9)
const OVER_M := Vector2(1.6, 2.2)

var _shell: Array[MeshInstance3D] = []
var _rim := Vector2.ZERO
var _camera
var _player


# rim: the wall's radius and its height over the floor. The shell's parts are children of the room's middle.
func bind(shell: Array[MeshInstance3D], rim: Vector2, camera, player) -> void:
	# The lens is placed first.
	process_priority = 110
	_shell = shell
	_rim = rim
	_camera = camera
	_player = player


func _process(_delta: float) -> void:
	if _camera == null or _shell.is_empty():
		return
	var middle: Vector3 = _shell[0].global_position
	var gone := stands_between(_camera.cam.global_position - middle, _player.shown_position() - middle, _rim, not _shell[0].visible)
	for part in _shell:
		part.visible = not gone


# Whether the wall's round stands between the lens and a ball inside it. Both are measured from the room's middle.
static func stands_between(eye: Vector3, ball: Vector3, rim: Vector2, was: bool) -> bool:
	var from := Vector2(ball.x, ball.z)
	var way := Vector2(eye.x, eye.z) - from
	var past: float = PAST_M.y if was else PAST_M.x
	if from.length() >= rim.x or Vector2(eye.x, eye.z).length() < rim.x + past:
		return false
	# Where the line from the ball to the lens goes through the wall.
	var a := maxf(way.length_squared(), 0.0001)
	var b := from.dot(way)
	var share := (-b + sqrt(maxf(b * b - a * (from.length_squared() - rim.x * rim.x), 0.0))) / a
	return lerpf(ball.y, eye.y, clampf(share, 0.0, 1.0)) < rim.y + (OVER_M.y if was else OVER_M.x)
