extends RefCounted

# A boss holds its first attack until the player has met it and can see it. Nothing here touches the
# ball or the camera: the boss waits, the player keeps rolling.

# It stops waiting this long after its own intro time, so a player who never looks is not safe.
const CAP_SECONDS := 6.0

var _open := false


func reset() -> void:
	_open = false


# False once the fight may begin; it never goes back to waiting.
func holding(ctx, body: Node3D, clock: float, intro_s: float) -> bool:
	if not _open:
		_open = clock >= intro_s + CAP_SECONDS or clock >= intro_s and _met(ctx, body)
	return not _open


func _met(ctx, body: Node3D) -> bool:
	var presentation = ctx.root.get("presentation") if ctx.root != null else null
	if presentation != null and presentation.introducing(false):
		return false
	var camera = ctx.camera.get("cam") if ctx.camera != null else null
	return camera == null or not is_instance_valid(body) or camera.is_position_in_frustum(body.global_position)
