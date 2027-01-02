extends "res://src/combat/crew_machine.gd"
# A bell that left its tower. It rings itself up: each swing goes higher and strikes louder, until the bell stands mouth
# up on its wooden stay. So it rolls after the ball, and it can stand like that for long. Then the stay cracks, and
# always the same second later the bell comes round and sends a low ring over the ground. A jump clears it. Whatever else
# stands there takes it. Ram the bell while it stands mouth up, and the stay breaks when you want it to.


# It struck, so loud, from 0 to 1.
signal tolled(at: Vector3, loud: float)

enum Swing { HANGS, RINGS_UP, STANDS, FALLS, RINGS_DOWN }

const HP := 78.0
# From the crack to the blow at the bottom.
const WARN := 1.0
const WAVE_RADIUS := 20.0
const WAVE_SPEED := 17.0
# Lower than a jump.
const WAVE_REACH := 1.9
const WAVE_DAMAGE := 14.0
const WAVE_SHOVE := 7.0
const PACK_DAMAGE := 30.0
const PACK_THROW := 10.0
# It begins to ring itself up from here, and lets the bell go from here.
const HEARS_M := 34.0
const STRIKE_M := 15.0
# So long it stands mouth up at least.
const STANDS_S := 0.9
const TIPPED_STUN := 2.6

# How fast this bell swings, as the square root of gravity over length. 4.6 gives the time from the top of its swing to
# the bottom that a real tower bell has.
const PACE := 4.6
# So high each half swing goes on the way up, in degrees from hanging. The last one carries it to the stay.
const CLIMB := [52.0, 104.0, 148.0]
const DRAG := 0.8
# Below this height, in degrees, it takes the next pull instead of swinging out.
const PULLS_AGAIN := 40.0
# A swing smaller than this stops.
const STILL := 0.05
# The clapper hangs in the bell and lags. It strikes when it has swung this far to one side of it.
const CLAPPER_PACE := 5.4
const CLAPPER_FREE := 0.40
const CLAPPER_DRAG := 0.9
# Softer than this it only leans on the bell.
const TAP := 1.2
# The swing is worked out in steps no longer than this, so it goes as high on a slow computer.
const STEP := 0.008

var tolls := 0
var tipped := 0
var toppled := 0
var swing := Swing.HANGS
# How far the bell is from hanging, and how fast it turns. Half a turn is mouth up. It falls toward its front.
var turned := 0.0
var _turning := 0.0
var _climbs := 0
var _clapper := 0.0
var _clapping := 0.0
var _side := 0
var _stood := 0.0
var _tips := false
var _struck: Dictionary = {}


func _configure(threat: float) -> void:
	_set_health(HP * threat)
	scrap_value = 6
	weight = 2.4
	walk_speed = 3.6
	keep_near = 6.0
	keep_far = 11.0
	attack_range = STRIKE_M
	warn_seconds = WARN
	live_seconds = WAVE_RADIUS / WAVE_SPEED + 0.2
	rest_seconds = 1.6
	recovery_seconds = 2.6
	interruptible = false


# The turn a bell has left when it goes from the stay, so that it is at the bottom exactly WARN later: this is how a
# pendulum falls that hardly had the speed to stand.
static func _off_top(seconds_left: float) -> float:
	return 4.0 * atan(exp(-PACE * seconds_left))


func _wants_attack(to_ball: Vector3) -> bool:
	return swing == Swing.STANDS and (_tips or (_stood >= STANDS_S and super(to_ball)))


func _commit(_to_ball: Vector3) -> Node3D:
	swing = Swing.FALLS
	_struck.clear()
	body.burst("crack_debris", global_position + Vector3.UP * 2.2, 10)
	return _seat_strike(Telegraph.wave(world_root, terrain, global_position, grown(WAVE_RADIUS), WAVE_SPEED, warn_seconds, WAVE_REACH))


func _go_live() -> void:
	tolls += 1
	swing = Swing.RINGS_DOWN
	turned = 0.0
	_turning = -2.0 * PACE
	_toll(1.0)
	body.burst("timber_dust", global_position)
	var wave := _mark()
	if wave != null:
		wave.age = warn_seconds


func _live(delta: float) -> bool:
	var wave := _mark()
	if wave == null:
		return false
	wave.step(delta)
	if wave.is_spent():
		return false
	var ball := _real_ball()
	if _player() != null and not _struck.has(0) and wave.contains(ball):
		_struck[0] = true
		hit_player.emit(WAVE_DAMAGE, _away(ball) * WAVE_SHOVE + Vector3.UP * 2.0)
	_shake_pack(wave)
	return true


func _away(at: Vector3) -> Vector3:
	return ((at - global_position) * Vector3(1.0, 0.0, 1.0)).normalized()


# The ring asks nobody whose side they are on.
func _shake_pack(wave: Mark) -> void:
	var before := toppled
	for other in _crew_near(global_position, grown(WAVE_RADIUS)):
		if _struck.has(other.get_instance_id()) or not wave.contains(other.global_position):
			continue
		_struck[other.get_instance_id()] = true
		toppled += 1
		_hit_crew(other, PACK_DAMAGE * (2.0 if _tips else 1.0), _away(other.global_position) + Vector3.UP * 0.4, PACK_THROW, _tips)
	if _tips and toppled > before:
		_discover("bell_tip", global_position)


func _on_end() -> void:
	if phase == Phase.LIVE and _tips:
		stun_left = maxf(stun_left, TIPPED_STUN)
	if swing == Swing.FALLS:
		swing = Swing.RINGS_DOWN
	_tips = false


func on_struck(kind_hit: String, _part: String, _result: Dictionary) -> void:
	note_player_bait(kind_hit)
	if swing == Swing.STANDS and phase == Phase.ROAM and kind_hit in ["ram", "slam"]:
		tipped += 1
		_tips = true
		_rest = 0.0
		stun_left = 0.0


func _pose() -> void:
	match swing:
		Swing.HANGS:
			if _rings_again():
				_first_pull()
		Swing.STANDS:
			_stood += passed
			turned = PI - _off_top(warn_seconds) + sin(_stood * 9.0) * 0.012 * _creature_motion()
		Swing.FALLS:
			turned = PI - _off_top(maxf(0.0, warn_seconds - _t))
			_turning = -2.0 * PACE * cos(turned * 0.5)
		Swing.RINGS_UP, Swing.RINGS_DOWN:
			pass
	var left := passed
	while left > 0.0:
		var dt := minf(left, STEP)
		left -= dt
		if swing in [Swing.RINGS_UP, Swing.RINGS_DOWN]:
			_swing(dt)
		_clap(dt)
	body.turn_part("Bell", turned)
	body.turn_part("Clapper", _clapper - turned)
	body.lend("Part_Stay", swing in [Swing.FALLS, Swing.RINGS_DOWN])


func _rings_again() -> bool:
	return phase == Phase.ROAM and _rest <= 0.0 and not stunned() and not recovering() and target != null and _flat_to_ball().length() < HEARS_M


# The first pull at its wheel, always to the same side: three more, and it stands on the other.
func _first_pull() -> void:
	swing = Swing.RINGS_UP
	_climbs = 0
	_turning = -_speed_for(CLIMB[0])


# The speed at the bottom that carries it so many degrees up.
static func _speed_for(degrees: float) -> float:
	return 2.0 * PACE * sin(deg_to_rad(degrees) * 0.5)


func _swing(dt: float) -> void:
	var before := turned
	_turning -= PACE * PACE * sin(turned) * dt
	if swing == Swing.RINGS_DOWN:
		_turning *= exp(-DRAG * dt)
	turned += _turning * dt
	if swing == Swing.RINGS_DOWN:
		# It never goes over the top: the wheel's rope holds it.
		if before > 0.0 and turned <= 0.0 and -_turning < _speed_for(PULLS_AGAIN) and _rings_again():
			_first_pull()
			return
		if absf(turned) < STILL and absf(_turning) < STILL * PACE:
			swing = Swing.HANGS
			turned = 0.0
			_turning = 0.0
		return
	if signf(before) != signf(turned) and before != 0.0:
		_climbs += 1
		_turning = signf(_turning) * (_speed_for(CLIMB[_climbs]) if _climbs < CLIMB.size() else 2.0 * PACE)
	var top := PI - _off_top(warn_seconds)
	if _climbs >= CLIMB.size() and turned >= top:
		swing = Swing.STANDS
		turned = top
		_turning = 0.0
		_stood = 0.0


# A second pendulum inside the first, that the bell carries along when it meets its side.
func _clap(dt: float) -> void:
	_clapping -= CLAPPER_PACE * CLAPPER_PACE * sin(_clapper) * dt
	_clapping *= exp(-CLAPPER_DRAG * dt)
	_clapper += _clapping * dt
	var apart := _clapper - turned
	if absf(apart) <= CLAPPER_FREE:
		return
	var side := int(signf(apart))
	var bell := _turning if swing != Swing.STANDS else 0.0
	var hard := absf(_clapping - bell)
	if hard > TAP and swing != Swing.FALLS and side != _side:
		_side = side
		_toll(clampf(absf(turned) / PI, 0.15, 0.7))
	_clapper = turned + CLAPPER_FREE * side
	_clapping = bell


func _toll(loud: float) -> void:
	tolled.emit(global_position + Vector3.UP * 2.0, loud)


func _reset_tool_for_pool() -> void:
	swing = Swing.HANGS
	turned = 0.0
	_turning = 0.0
	_clapper = 0.0
	_clapping = 0.0
	_side = 0
	_tips = false
	_struck.clear()
