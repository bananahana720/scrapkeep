extends RefCounted
# Tells a machine's body which pose to show, by name, once for each change. The body
# owns how it looks. A pose it does not have is taken back, so it never stands in
# the last one.

var _told := ""
var _left := false


# pose "" lets go. left is the machine's own left.
func tell(body: Node3D, pose: String, left := false) -> void:
	if body == null or (pose == _told and left == _left):
		return
	_told = pose
	_left = left
	if not body.answer(pose, left):
		body.answer("")
