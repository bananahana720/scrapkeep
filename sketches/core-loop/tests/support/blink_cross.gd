extends RefCounted

# Sends the ball across a place that counts it, in every way that a check of Kest's blink has to tell apart: as a fast roll, with the
# real blink key, beside the place, and put down behind it by something else, with no blink or right after one.

const AbilityState := preload("res://src/core/ability_state.gd")
const ChaseCamera := preload("res://src/movement/chase_camera.gd")
const GameEvents := preload("res://src/core/game_events.gd")
const Intent := preload("res://src/movement/intent.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const T := preload("res://tests/support/t.gd")

const KEST := 2
# As far as a blink and the roll of its tick carry the ball.
const STEP_M := 8.2
const ROLL_MPS := 12.0
const FAST_MPS := 30.0
const FAST_FROM_M := 12.0
const FAST_S := 0.8
const SETTLE_TICKS := 4
const WATCH_TICKS := 14
# A blink that is over well before the place.
const EARLY_M := 14.0
enum { ROLL, BLINK, BESIDE, PUT, PUT_IN_BLINK, PUT_AFTER_BLINK }
const NAMES: Array[String] = ["a fast roll", "a blink", "a blink beside it", "put down behind it", "put there in the tick of a blink", "put there in the tick after a blink"]


class Place:
	var name := ""
	# A point of the line that the ball crosses, and the level way across it.
	var at := Vector3.ZERO
	var way := Vector3.FORWARD
	# How far to the right of it a ball passes it by.
	var beside_m := 0.0
	# How much of a blink lies before the line.
	var before_m := STEP_M * 0.5
	# The longest step that the place takes for a roll.
	var roll_m := 0.0
	# Where the ball waits while the place gets ready.
	var away := Vector3.ZERO
	var wait_ticks := 10
	var ready := Callable()
	var count := Callable()

	func reading() -> int:
		var out: int = count.call()
		return out


var _tree: SceneTree
var _t: T
var _player: PlayerBall
var _camera: ChaseCamera
var _source := Intent.Scripted.new()
var _blinks := 0


func _init(tree: SceneTree, t: T, player: PlayerBall, camera: ChaseCamera, events: GameEvents) -> void:
	_tree = tree
	_t = t
	_player = player
	_camera = camera
	player.source = _source
	var _heard := events.blink_used.connect(func(_from: Vector3, _to: Vector3) -> void: _blinks += 1)
	var _premise := t.check("the ball is Kest's and blinks", player.kit.on("blink"))


func ticks(n: int) -> void:
	for i in n:
		await _tree.physics_frame


func all_ways(place: Place, hz: int) -> void:
	Engine.physics_ticks_per_second = hz
	for kind: int in NAMES.size():
		_player.reset_to(place.away)
		if place.ready.is_valid():
			await place.ready.call()
		await ticks(place.wait_ticks)
		await _cross(place, kind, hz)


func _cross(place: Place, kind: int, hz: int) -> void:
	var fast := kind == ROLL
	var abilities: AbilityState = _player.abilities
	abilities.refill()
	_camera.yaw = atan2(-place.way.x, -place.way.z)
	_camera.pitch = 0.0
	_blinks = 0
	var line := place.at + place.way.cross(Vector3.UP).normalized() * (place.beside_m if kind == BESIDE else 0.0)
	# The press is read in one tick and blinks in the next.
	var from := FAST_FROM_M if fast else place.before_m + ROLL_MPS * (SETTLE_TICKS + 1) / hz
	if kind == PUT_IN_BLINK or kind == PUT_AFTER_BLINK:
		from += EARLY_M
	var velocity := place.way * (FAST_MPS if fast else ROLL_MPS)
	# Putting the ball down before the place is no way across it either.
	var had := place.reading()
	_player.reset_to(line - place.way * from, velocity)
	await ticks(SETTLE_TICKS)
	var was := _player.ball_position()
	var start := (was - line).dot(place.way)
	if kind != ROLL and kind != PUT:
		_source.press = {"shift_pressed": true}
	var longest := 0.0
	var furthest := start
	var put_in := -1
	match kind:
		PUT, PUT_IN_BLINK:
			put_in = 0
		PUT_AFTER_BLINK:
			put_in = 1
	for i in ceili(FAST_S * hz) if fast else WATCH_TICKS:
		await _tree.physics_frame
		var now := _player.ball_position()
		longest = maxf(longest, was.distance_to(now))
		if put_in == 0:
			_player.reset_to(line + place.way * (STEP_M - place.before_m), velocity)
			now = _player.ball_position()
			longest = was.distance_to(now)
		if put_in >= 0 and (kind == PUT or _blinks > 0):
			put_in -= 1
		furthest = maxf(furthest, (now - line).dot(place.way))
		was = now
	var label := "%s, %d Hz, %s" % [place.name, hz, NAMES[kind]]
	var blinks := 0 if fast or kind == PUT else 1
	var _premise := _t.check("%s: the ball comes over the line as it should" % label, _blinks == blinks and start < 0.0
		and (longest <= place.roll_m if fast else longest > place.roll_m and furthest > 0.0),
		"from %.1f m to %.1f m, longest step %.2f m, a roll is up to %.2f m, %d blinks" % [start, furthest, longest, place.roll_m, _blinks])
	var _counted := _t.eq("%s: counts" % label, place.reading() - had, 1 if kind == ROLL or kind == BLINK else 0)
