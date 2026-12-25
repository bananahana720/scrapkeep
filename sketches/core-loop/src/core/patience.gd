extends RefCounted

# How long a wait may go on in which nothing gets ready. Told frame by frame whether the graphics driver is busy.
# It is asked at the end of a frame, so a frame counts only when the driver was free at the end of the one before too.

# Nothing can get ready in a frame that stands still, so a long one counts as a short one.
const LONGEST_FRAME_S := 0.1
const FRAMES_MAX_S := 120.0
# With a few frames a second every frame is longer than that, so real time ends the wait too.
const REAL_MAX_S := 180.0
# A driver that began and finished inside one standing frame was free at both ends of it.
const REAL_FRAME_S := 10.0

var _frames_s := 0.0
var _real_s := 0.0
var _was_busy := true


func start() -> void:
	_frames_s = 0.0
	_real_s = 0.0
	_was_busy = true


func pass_time(seconds: float, busy: bool) -> void:
	if not busy and not _was_busy:
		_frames_s += minf(seconds, LONGEST_FRAME_S)
		_real_s += minf(seconds, REAL_FRAME_S)
	_was_busy = busy


func is_over() -> bool:
	return _frames_s >= FRAMES_MAX_S or _real_s >= REAL_MAX_S


func _to_string() -> String:
	return "%.1f of %d s in short frames, %.1f of %d s in real time" % [_frames_s, FRAMES_MAX_S, _real_s, REAL_MAX_S]
