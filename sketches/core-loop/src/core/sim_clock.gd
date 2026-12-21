extends RefCounted


static var ticks := false
static var movie_input := false


static func reset_for_tests() -> void:
	ticks = false
	movie_input = false


static func msec() -> int:
	if ticks or movie_input:
		return int(Engine.get_physics_frames() * 1000 / Engine.physics_ticks_per_second)
	return Time.get_ticks_msec()


# Keep normal device-backed audio and threaded loading in interactive movies.
# The mixer consumes one frame of samples per draw, even after a long wait.
static func device_usec() -> int:
	if movie_input:
		return int(Engine.get_physics_frames() * 1000000 / Engine.physics_ticks_per_second)
	return Time.get_ticks_usec()


static func display_msec() -> int:
	return msec() if movie_input else Time.get_ticks_msec()
