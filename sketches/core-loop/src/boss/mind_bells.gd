extends RefCounted

# Twelve bells hang round the hall, one above every hour. The bell above the lane the hand will strike touches softly
# on each count of the mark and rings out on the blow, from where it hangs: a player who only watches the ball hears
# which way the blow falls. Once the clock has lost its time they ring cracked, at no hour and on no count.

const HOURS := 12
const OUT := 45.3
const UP := 11.0
const NODE := "Bells"
const CLIP := "strike"
const TOUCH := 0.1
const TAP := "hour_bell_tap"
const RING := "hour_bell"
const CRACKED := "hour_bell_cracked"
# Half steps from the recording, XII first: the five notes that sit over every chord of the machine's music.
const NOTES := [-14, -12, -9, -7, -5, -2, 0, 3, 5, 7, 10, 12]
const LOST_GAP := Vector2(1.3, 3.2)
const LOST_SOUR := Vector2(0.35, 0.8)
const LIFT_SHARE := 0.3
# The hall is wide and the music loud, so a bell is heard from this far off, on the line from the ball to its place.
const HEARD_OUT := 24.0
const PRIORITY := 2

var _sound
var _hub := Vector3.ZERO
var _hung := {}
var _lead := 0.0
var _hour := 0
var _from := 0
var _next := 0
var _blow := 0
var _falling := false
var _lost := false
var _wait := 0.0
var _rng := RandomNumberGenerator.new()


# The hour a way from the clock points at, 1 to 12. XII lies towards +Z and the hours run as on the floor.
static func hour_of(way: Vector3) -> int:
	var hour := posmod(roundi(atan2(-way.x, way.z) / (TAU / HOURS)), HOURS)
	return HOURS if hour == 0 else hour


static func way_of(hour: int) -> Vector3:
	var turn := TAU * hour / HOURS
	return Vector3(-sin(turn), 0.0, cos(turn))


static func pitch_of(hour: int) -> float:
	return pow(2.0, NOTES[hour % HOURS] / 12.0)


# `dress` may hold the bells as `Bells/Bell_1` to `Bell_12`, each with a `Hammer` and a clip `strike` that starts with
# the hammer raised and touches the bell after TOUCH seconds.
func hang(hub: Vector3, dress: Node, sound) -> void:
	_hub = hub
	_sound = sound
	_rng.seed = 12
	_hung.clear()
	var bells := dress.get_node_or_null(NODE) if dress != null else null
	for hour in range(1, HOURS + 1):
		var bell := bells.get_node_or_null("Bell_%d" % hour) as Node3D if bells != null else null
		if bell == null:
			continue
		var hammer := bell.find_child("Hammer", true, false) as Node3D
		var players := bell.find_children("*", "AnimationPlayer", true, false)
		if hammer == null or players.is_empty() or not players[0].has_animation(CLIP):
			push_warning("Mind: Bell_%d has no Hammer or no clip %s" % [hour, CLIP])
			continue
		var down := hammer.quaternion
		players[0].play(CLIP)
		players[0].seek(0.0, true)
		var raised := hammer.quaternion
		players[0].stop(true)
		hammer.quaternion = down
		_hung[hour] = {"bell": bell, "hammer": hammer, "player": players[0], "down": down, "raised": raised}


func place(hour: int) -> Vector3:
	return _hung[hour]["bell"].global_position if _hung.has(hour) else _hub + way_of(hour) * OUT + Vector3.UP * UP


# The hand has chosen its lane on count `from` and strikes on count `blow`.
func mark(way: Vector3, from: int, blow: int, ball: Vector3) -> void:
	quiet()
	_lead = AudioServer.get_output_latency()
	_hour = hour_of(way)
	_from = from
	_blow = blow
	_next = from + 1
	_say(TAP, _hour, ball)


# `position` is the clock's own count, so a sound is heard on the beat however long a tick or a count is.
func step(position: float, seconds: float, ball: Vector3) -> void:
	if _next == 0:
		return
	var left := (_blow - position) * seconds
	if left <= TOUCH:
		_fall()
	else:
		_lift((position - _from) / float(_blow - _from))
	while _next > 0 and (_next - position) * seconds <= _lead:
		_say(RING if _next == _blow else TAP, _hour, ball)
		_next = _next + 1 if _next < _blow else 0


# Nothing more is owed: the mark was let go. A bell that rings already rings out.
func quiet() -> void:
	if _next > 0 and not _falling and _hung.has(_hour):
		_hung[_hour]["hammer"].quaternion = _hung[_hour]["down"]
	_next = 0
	_falling = false
	_lost = false


# The clock has lost its time. The bells wait until the band has gone, for they are out of tune.
func lose_time(after: float) -> void:
	quiet()
	_lost = true
	_lead = AudioServer.get_output_latency()
	_wait = after
	_hour = _rng.randi_range(1, HOURS)


# A red mark on the floor is worth more than a lost bell, so none starts while one is shown.
func step_lost(delta: float, marked: bool, ball: Vector3) -> void:
	if not _lost or (marked and not _falling):
		return
	_wait -= delta
	if _wait <= TOUCH:
		_fall()
	if _wait > _lead:
		return
	var sour := _rng.randf_range(LOST_SOUR.x, LOST_SOUR.y) * (1.0 if _rng.randf() < 0.5 else -1.0)
	_say(CRACKED, _hour, ball, sour)
	_falling = false
	_wait = _rng.randf_range(LOST_GAP.x, LOST_GAP.y)
	_hour = 1 + posmod(_hour - 1 + _rng.randi_range(2, HOURS - 2), HOURS)


func _say(sound: String, hour: int, ball: Vector3, sour := 0.0) -> void:
	if _sound != null:
		var at := ball + (place(hour) - ball).limit_length(HEARD_OUT)
		_sound.play_at(sound, at, 0.0, pitch_of(hour) * pow(2.0, sour / 12.0), "SFX", sound, PRIORITY)


# One pull to a count, each quick and then still.
func _lift(share: float) -> void:
	if not _hung.has(_hour):
		return
	var pulls := float(_blow - _from)
	var pull := clampf(share, 0.0, 1.0) * pulls
	var up := (floorf(pull) + smoothstep(0.0, LIFT_SHARE, pull - floorf(pull))) / pulls
	var bell: Dictionary = _hung[_hour]
	bell["hammer"].quaternion = bell["down"].slerp(bell["raised"], minf(up, 1.0))


func _fall() -> void:
	if _falling:
		return
	_falling = true
	if _hung.has(_hour):
		_hung[_hour]["player"].stop(true)
		_hung[_hour]["player"].play(CLIP)
