extends RefCounted

# The pawl keeps the lift between pulls. Only the last tooth can open the lid.
const TURN := PI / 2.0
const MIN_ACROSS := 8.0
const SLACK := 0.4
const FUSE := 1.2
const BANK := 15.0
const TROUGH := 23.0
const RIM := 37.0
const RAM_RADIUS := 5.0
const HELP := 20.0
const REVERSE := 2.8
const CREST := 4.5

enum Beat { NONE, OPEN, EARLY, VENT, RAM, HELPING }

var phase := 1
var turn := 0.0
var return_left := 0.0
var _wait_for_ride := false
var _last_spin := 0.0
var lift := 0.0
var taut := false
var hooked := false
var heat := 0.0
var help_left := 0.0
var _wait := 0.0
var _offered := false
var _previous := Vector2.ZERO
var _caught := false
var _banked := false
var _burn := 0.0
var _extra := 0.0


func fuse_seconds() -> float:
	return FUSE - 0.30 * (phase - 1)


func open_seconds() -> float:
	return minf(8.0, 3.0 * (1.0 + _extra / TURN))


func minimum_radius() -> float:
	return [0.0, BANK, TROUGH][phase - 1]


func answer_height() -> float:
	if phase == 1:
		return 0.0
	var duration := REVERSE if phase == 2 else CREST
	return (9.0 - lift * 4.0) * sin(PI * return_left / duration)


func advance() -> void:
	phase += 1
	turn = -_last_spin if phase == 2 else 0.0
	return_left = REVERSE if phase == 2 else CREST
	_wait_for_ride = phase == 3
	help_left = 0.0
	lift = 0.0
	_banked = false
	_wait = 0.0
	_extra = 0.0
	_offered = false
	_clear_line()


func _clear_line() -> void:
	hooked = false
	taut = false
	_caught = false
	_burn = 0.0
	heat = 0.0


func ready() -> bool:
	return hooked and lift >= 1.0


# The first crest brings the handle down. Miss it and the next
# pulse returns it anyway, even for a rider who stayed on the floor.
func catch_crest() -> void:
	_wait_for_ride = false


func step(dt: float, offset: Vector2, motion: Vector2, attached: bool, gap: float, released: bool) -> Beat:
	return_left = maxf(CREST * 0.5 if _wait_for_ride else 0.0, return_left - dt)
	help_left = maxf(0.0, help_left - dt)
	var radius := offset.length()
	if not attached:
		if hooked:
			var opened := ready() and released
			_clear_line()
			if opened:
				return Beat.OPEN
			lift = minf(lift, 0.8)
			return Beat.EARLY
		if radius >= TROUGH and radius <= RIM and motion.dot(offset) < 0.0:
			_banked = true
		if radius < RAM_RADIUS and _banked:
			_banked = false
			if motion.length() >= 12.0 and motion.dot(offset.normalized()) < -6.0:
				lift = minf(1.0, lift + 0.34)
				return Beat.OPEN if lift >= 1.0 else Beat.RAM
		if not _offered:
			_wait += dt
			if _wait >= HELP:
				_offered = true
				help_left = 2.0
				return Beat.HELPING
		return Beat.NONE

	_offered = true
	_banked = false
	if not hooked:
		_extra = 0.0
		hooked = true
		_previous = offset
	if radius >= minimum_radius() and radius <= RIM:
		_caught = true
	# Once caught, follow the tightening spiral all the way in.
	var spin := offset.normalized().cross(motion)
	var across := absf(spin)
	var winds := turn == 0.0 or signf(spin) == turn
	taut = _caught and gap <= SLACK and across >= MIN_ACROSS and radius > 3.0 and winds and return_left <= 0.0
	var paid := 0.0
	if taut:
		_last_spin = signf(spin)
		paid = minf(absf(_previous.angle_to(offset)), across * dt / radius * 1.5)
		paid = minf(paid, dt * PI)
	if ready():
		_burn += dt
		if _burn + 0.000001 >= fuse_seconds():
			lift = 0.65
			if phase == 3:
				# The blow takes the handle back up. Keep the pawl
				# where it caught and ride the next crest to retry.
				return_left = CREST
				_wait_for_ride = true
			_clear_line()
			return Beat.VENT
		_extra += paid
	elif taut:
		var arc := lift * TURN + paid
		lift = 1.0 if arc >= TURN - 0.00001 else arc / TURN
		_extra = maxf(0.0, arc - TURN)
	_previous = offset
	heat = lift * 0.55 + 0.45 * _burn / fuse_seconds()
	return Beat.NONE
